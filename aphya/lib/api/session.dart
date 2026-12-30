import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../models/app_user.dart';
import '../models/user_role.dart';
import 'api_client.dart';

/// Étape supplémentaire demandée par le serveur après le mot de passe :
/// vérification de l'e-mail (patient) ou code de connexion (deux étapes).
class LoginStep {
  const LoginStep({
    required this.kind,
    required this.challenge,
    required this.message,
    this.email = '',
  });

  factory LoginStep.fromJson(Map<String, dynamic> j) => LoginStep(
    kind: j['step'] as String,
    challenge: j['challenge'] as String,
    message: (j['detail'] ?? '') as String,
    email: (j['email'] ?? '') as String,
  );

  final String kind; // verify_email | two_factor
  final String challenge;
  final String message;
  final String email;

  String get title =>
      kind == 'two_factor' ? 'Code de connexion' : 'Vérifiez votre e-mail';
}

/// Autre compte ouvert sur ce téléphone.
class SavedAccount {
  const SavedAccount({
    required this.access,
    required this.refresh,
    required this.json,
    this.connected = true,
  });

  factory SavedAccount.fromJson(Map<String, dynamic> j) => SavedAccount(
    access: j['access'] as String,
    refresh: j['refresh'] as String,
    json: (j['user'] as Map).cast<String, dynamic>(),
    connected: j['connected'] as bool? ?? true,
  );

  final String access;
  final String refresh;

  /// Fiche `me/` du compte, telle que reçue du serveur.
  final Map<String, dynamic> json;

  /// Faux : le serveur a refusé ses jetons, il faut s'y reconnecter.
  final bool connected;

  AppUser get user => AppUser.fromJson(json);
  int get id => json['id'] as int;

  Map<String, dynamic> toJson() => {
    'access': access,
    'refresh': refresh,
    'user': json,
    'connected': connected,
  };
}

/// Utilisateur connecté, partagé par toute l'application.
class Session extends ChangeNotifier {
  Session({ApiClient? api}) : api = api ?? ApiClient() {
    this.api.onSessionExpired = () {
      _user = null;
      _owner = null;
      _others = const [];
      notifyListeners();
    };
    this.api.onProfileLost = () => unawaited(switchProfile(null));
  }

  /// Profil famille actuellement géré (null = le titulaire du compte).
  int? get profileId => api.profileId;

  /// Passe sur le dossier d'un enfant ou d'un proche, ou revient au titulaire (null).
  /// Tous les écrans (dossier, ordonnances, traitements, commandes…) suivent.
  Future<void> switchProfile(int? id) async {
    final previous = api.profileId;
    await api.setProfile(id);
    try {
      _setUser(await api.get('me/'));
    } on ApiException {
      await api.setProfile(previous);
      rethrow;
    }
    notifyListeners();
  }

  final ApiClient api;
  AppUser? _user;
  bool _restoring = true;

  /// Titulaire du compte utilisé (différent de [user] sur le compte d'un enfant).
  Map<String, dynamic>? _owner;
  List<SavedAccount> _others = const [];

  AppUser? get owner => _owner == null ? _user : AppUser.fromJson(_owner!);

  /// Autres comptes ouverts sur ce téléphone.
  List<SavedAccount> get others => _others;

  /// Notifications non lues (pastille de la cloche), donné par l'accueil.
  final unread = ValueNotifier<int>(0);

  AppUser? get user => _user;
  bool get isRestoring => _restoring;
  bool get isLoggedIn => _user != null;

  /// Reprend la session enregistrée sur le téléphone. L'utilisateur reste
  /// connecté tant qu'il ne s'est pas déconnecté lui-même (ou à distance) :
  /// sans réseau, l'application s'ouvre avec le dernier profil connu.
  Future<void> restore() async {
    try {
      await api.loadTokens();
      if (api.hasSession) {
        await _loadAccounts();
        try {
          _setUser(await api.get('me/'));
        } on ApiException catch (e) {
          if (e.isUnauthorized || !api.hasSession) {
            _user = null;
          } else {
            final cached = await api.readCachedUser();
            _user = cached == null
                ? null
                : AppUser.fromJson(jsonDecode(cached) as Map<String, dynamic>);
          }
        }
      }
    } catch (_) {
      _user = null;
    } finally {
      _restoring = false;
      notifyListeners();
    }
  }

  /// Renvoie null si la connexion est faite, sinon l'étape à compléter.
  Future<LoginStep?> login({
    required String identifier,
    required String password,
    UserRole? role,
  }) async {
    // Sans profil choisi, le serveur ouvre l'espace du compte (comme le site).
    final data = await api.post('login/', {
      'identifier': identifier,
      'password': password,
      if (role != null) 'role': role.code,
    });
    return _handle(data);
  }

  Future<LoginStep?> verifyCode(LoginStep step, String code) async => _handle(
    await api.post('login/code/', {'challenge': step.challenge, 'code': code}),
  );

  Future<String> resendCode(LoginStep step) async {
    final data = await api.post('login/resend/', {'challenge': step.challenge});
    return (data['detail'] ?? 'Code renvoyé.') as String;
  }

  /// Inscription patient : renvoie l'étape de vérification de l'e-mail (LoginStep).
  /// Pour un enfant, renvoie plutôt son code parent (`parent_code`).
  Future<Map<String, dynamic>> register(Map<String, dynamic> fields) =>
      api.post('register/', fields);

  Future<LoginStep?> _handle(Map<String, dynamic> data) async {
    if (data['step'] != null) return LoginStep.fromJson(data);
    // Un compte était déjà ouvert : il reste dans la liste.
    final id = (data['user'] as Map)['id'];
    final kept = [
      for (final a in [..._others, ?_currentAccount()])
        if (a.id != id) a,
    ];
    await api.setProfile(null);
    await _saveOthers(kept);
    await api.saveTokens(data['access'] as String, data['refresh'] as String);
    _setUser(data['user'] as Map<String, dynamic>);
    notifyListeners();
    return null;
  }

  // ---------------------------------------------------------------------
  // Plusieurs comptes
  // ---------------------------------------------------------------------
  SavedAccount? _currentAccount() {
    final access = api.accessToken, refresh = api.refreshToken, owner = _owner;
    return access == null || refresh == null || owner == null
        ? null
        : SavedAccount(access: access, refresh: refresh, json: owner);
  }

  Future<void> _loadAccounts() async {
    try {
      final owner = await api.readOwner();
      if (owner != null) _owner = jsonDecode(owner) as Map<String, dynamic>;
      final raw = await api.readAccounts();
      _others = [
        for (final a in (raw == null ? const [] : jsonDecode(raw) as List))
          SavedAccount.fromJson((a as Map).cast<String, dynamic>()),
      ];
    } catch (_) {
      _others = const [];
    }
  }

  Future<void> _saveOthers(List<SavedAccount> list) async {
    _others = List.unmodifiable(list);
    await api.writeAccounts(jsonEncode([for (final a in list) a.toJson()]));
  }

  /// Passe sur un autre compte de la liste, sans mot de passe. Renvoie faux si
  /// le serveur l'a déconnecté : il faut alors s'y reconnecter.
  Future<bool> switchAccount(SavedAccount account) async {
    final current = _currentAccount();
    final profile = api.profileId;
    final rest = [
      for (final a in _others)
        if (a.id != account.id) a,
    ];
    final Map<String, dynamic> me;
    try {
      me = await api.tryTokens(account.access, account.refresh);
    } on ApiException catch (e) {
      // Ses jetons ont pu être renouvelés avant l'échec : on garde les derniers.
      final kept = SavedAccount(
        access: api.accessToken ?? account.access,
        refresh: api.refreshToken ?? account.refresh,
        json: account.json,
        connected: !e.isUnauthorized,
      );
      if (current != null) {
        await api.saveTokens(current.access, current.refresh);
      }
      await api.setProfile(profile);
      await _saveOthers([...rest, kept]);
      notifyListeners();
      if (e.isUnauthorized) return false;
      rethrow;
    }
    await _saveOthers([...rest, ?current]);
    _setUser(me);
    notifyListeners();
    return true;
  }

  /// Déconnecte un autre compte de ce téléphone.
  Future<void> forgetAccount(SavedAccount account) async {
    await _saveOthers([
      for (final a in _others)
        if (a.id != account.id) a,
    ]);
    notifyListeners();
    await api.closeOther(account.refresh);
  }

  /// Met à jour l'utilisateur (après activation du compte, par exemple).
  void updateUser(Map<String, dynamic> json) {
    _setUser(json);
    notifyListeners();
  }

  void _setUser(Map<String, dynamic> json) {
    _user = AppUser.fromJson(json);
    api.cacheUser(jsonEncode(json)).catchError((_) {});
    if (api.profileId == null) {
      _owner = json;
      api.writeOwner(jsonEncode(json)).catchError((_) {});
    }
    if (_user!.role == UserRole.patient) unawaited(refreshPass());
  }

  /// Dossier du patient. Au passage, son Pass santé est gardé sur le téléphone
  /// pour s'afficher en urgence, même sans réseau.
  Future<Map<String, dynamic>> loadDossier() async {
    final owner = _user?.id;
    final data = await api.get('patient/dossier/');
    final emergency = data['emergency'];
    // Le Pass santé gardé hors ligne est celui du titulaire, pas d'un proche géré.
    if (emergency is Map && owner != null && _user?.managed != true) {
      final pass = {
        'owner': owner,
        'saved_at': DateTime.now().toIso8601String(),
        'emergency': emergency,
      };
      // Stockage indisponible : le dossier s'affiche tout de même.
      await api.cachePass(jsonEncode(pass)).catchError((_) {});
    }
    return data;
  }

  /// Met à jour le Pass santé gardé sur le téléphone, sans gêner l'utilisateur.
  Future<void> refreshPass() async {
    try {
      await loadDossier();
    } on ApiException {
      // Hors ligne : la dernière version enregistrée reste disponible.
    }
  }

  /// Pass santé enregistré : {emergency, saved_at}, ou null s'il n'y en a pas.
  Future<Map<String, dynamic>?> savedPass() async {
    final raw = await api.readCachedPass();
    if (raw == null) return null;
    try {
      final pass = jsonDecode(raw) as Map<String, dynamic>;
      return pass['owner'] == _user?.id && pass['emergency'] is Map
          ? pass
          : null;
    } catch (_) {
      return null;
    }
  }

  /// Déconnecte tous les comptes ouverts sur ce téléphone.
  Future<void> logout() async {
    if (api.hasSession) {
      await Future.wait([
        for (final a in _others)
          if (a.connected) api.closeOther(a.refresh),
      ]);
      try {
        // Le serveur annule le jeton : il ne pourra plus servir, même volé.
        await api.logout();
      } on ApiException {
        // Hors ligne : les jetons sont tout de même effacés du téléphone.
      }
    }
    await api.clearTokens();
    _user = null;
    _owner = null;
    _others = const [];
    unread.value = 0;
    notifyListeners();
  }
}

/// Accès à la session depuis n'importe quel écran.
class SessionScope extends InheritedNotifier<Session> {
  const SessionScope({
    super.key,
    required Session session,
    required super.child,
  }) : super(notifier: session);

  static Session of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;

  static Session read(BuildContext context) =>
      (context.getElementForInheritedWidgetOfExactType<SessionScope>()!.widget
              as SessionScope)
          .notifier!;
}
