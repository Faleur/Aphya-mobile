import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'device_info.dart';

/// Erreur lisible par l'utilisateur, renvoyée par le serveur ou le réseau.
class ApiException implements Exception {
  ApiException(this.message, {this.status, this.data = const {}});

  final String message;
  final int? status;

  /// Réponse complète du serveur (champs en erreur, confirmation demandée…).
  final Map<String, dynamic> data;

  bool get isUnauthorized => status == 401;

  /// Aucune réponse : on ne sait pas si le serveur a reçu la demande.
  bool get isOffline => status == null;
  bool get priceChanged => data['price_changed'] == true;
  bool get needsConfirmation => data['needs_confirmation'] == true;
  bool get needsExpiryConfirmation => data['needs_expiry_confirmation'] == true;

  @override
  String toString() => message;
}

/// Où sont gardés les jetons de connexion.
abstract class TokenStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Stockage chiffré du téléphone : Keychain (iOS), Keystore (Android).
class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Stockage en mémoire (tests).
class MemoryTokenStore implements TokenStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// Issue d'un renouvellement de session.
enum _Renewal { renewed, rejected, unreachable }

/// Fichier à envoyer (pièce du dossier d'agrément).
class UploadFile {
  const UploadFile(this.field, this.name, this.bytes);

  final String field;
  final String name;
  final List<int> bytes;
}

/// Client HTTP de l'API mobile : jetons JWT (stockés chiffrés), renouvellement
/// automatique avec rotation, HTTPS obligatoire en production, erreurs en français.
class ApiClient {
  ApiClient({
    http.Client? httpClient,
    TokenStore? store,
    this.timeout = const Duration(seconds: 20),
  }) : _http = httpClient ?? http.Client(),
       _store = store ?? SecureTokenStore();

  static const _accessKey = 'aphya.access';
  static const _refreshKey = 'aphya.refresh';
  static const _userKey = 'aphya.user';
  static const _passKey = 'aphya.pass_sante';
  static const _profileKey = 'aphya.profile';

  final http.Client _http;
  final TokenStore _store;
  final Duration timeout;
  String? _access;
  String? _refresh;
  Future<_Renewal>? _renewing;

  /// Profil famille géré (enfant, proche) : envoyé dans l'en-tête X-Aphya-Profile.
  /// Null = le titulaire du compte lui-même.
  int? _profile;
  int? get profileId => _profile;

  /// Appelé quand le profil famille choisi n'existe plus (retiré, autre compte).
  void Function()? onProfileLost;

  Future<void> setProfile(int? id) async {
    _profile = id;
    try {
      if (id == null) {
        await _store.delete(_profileKey);
      } else {
        await _store.write(_profileKey, '$id');
      }
    } catch (_) {}
  }

  /// Appelé quand la session ne peut plus être renouvelée.
  void Function()? onSessionExpired;

  bool get hasSession => _refresh != null;
  String? get refreshToken => _refresh;

  Future<void> loadTokens() async {
    try {
      _access = await _store.read(_accessKey);
      _refresh = await _store.read(_refreshKey);
      _profile = int.tryParse(await _store.read(_profileKey) ?? '');
    } catch (_) {
      // Stockage illisible (téléphone restauré, clé perdue) : on repart de zéro.
      _access = _refresh = null;
    }
  }

  Future<void> saveTokens(String access, String refresh) async {
    _access = access;
    _refresh = refresh;
    await _store.write(_accessKey, access);
    await _store.write(_refreshKey, refresh);
  }

  Future<void> clearTokens() async {
    _access = null;
    _refresh = null;
    await _store.delete(_accessKey);
    await _store.delete(_refreshKey);
    await _store.delete(_userKey);
    await _store.delete(_passKey);
    await _store.delete(_profileKey);
    _profile = null;
  }

  /// Dernier profil reçu, gardé chiffré pour ouvrir l'application hors ligne.
  Future<String?> readCachedUser() async {
    try {
      return await _store.read(_userKey);
    } catch (_) {
      return null;
    }
  }

  Future<void> cacheUser(String json) => _store.write(_userKey, json);

  /// Dernier Pass santé reçu, gardé chiffré : il s'affiche même sans réseau.
  Future<String?> readCachedPass() async {
    try {
      return await _store.read(_passKey);
    } catch (_) {
      return null;
    }
  }

  Future<void> cachePass(String json) async {
    // Réponse arrivée après la déconnexion : rien ne reste sur le téléphone.
    if (hasSession) await _store.write(_passKey, json);
  }

  Future<Map<String, dynamic>> get(String path, {Map<String, String>? query}) =>
      _send('GET', path, query: query);

  Future<Map<String, dynamic>> post(
    String path, [
    Map<String, dynamic>? body,
  ]) => _send('POST', path, body: body);

  /// Ferme la session sur le serveur. Le jeton est lu au moment de l'envoi :
  /// il a pu être renouvelé juste avant, et l'ancien ne fermerait rien.
  Future<Map<String, dynamic>> logout() =>
      _send('POST', 'logout/', bodyOf: () => {'refresh': _refresh});

  /// Envoi de formulaire avec fichiers (multipart).
  Future<Map<String, dynamic>> upload(
    String path,
    Map<String, String> fields,
    List<UploadFile> files,
  ) => _send('POST', path, fields: fields, files: files);

  Future<http.Response> _request(
    String method,
    Uri uri, {
    Map<String, dynamic>? body,
    Map<String, String>? fields,
    List<UploadFile>? files,
  }) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'X-Aphya-Device': await DeviceDescription.header(),
      if (_access != null) 'Authorization': 'Bearer $_access',
      if (_profile != null) 'X-Aphya-Profile': '$_profile',
    };
    if (files != null) {
      final req = http.MultipartRequest(method, uri)
        ..headers.addAll(headers)
        ..fields.addAll(fields ?? const {});
      for (final f in files) {
        req.files.add(
          http.MultipartFile.fromBytes(f.field, f.bytes, filename: f.name),
        );
      }
      return http.Response.fromStream(await _http.send(req).timeout(timeout));
    }
    if (method == 'GET') {
      return _http.get(uri, headers: headers).timeout(timeout);
    }
    return _http
        .post(
          uri,
          headers: {...headers, 'Content-Type': 'application/json'},
          body: jsonEncode(body ?? {}),
        )
        .timeout(timeout);
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    Map<String, dynamic> Function()? bodyOf,
    Map<String, String>? fields,
    List<UploadFile>? files,
    bool retried = false,
  }) async {
    if (!ApiConfig.isSecure) {
      throw ApiException(
        'Connexion non sécurisée refusée : le serveur doit utiliser HTTPS.',
      );
    }
    final uri = ApiConfig.uri(path, query);
    http.Response res;
    try {
      res = await _request(
        method,
        uri,
        body: bodyOf?.call() ?? body,
        fields: fields,
        files: files,
      );
    } on TimeoutException {
      throw ApiException(
        'Le serveur (${ApiConfig.baseUrl}) ne répond pas. '
        'Vérifiez qu\'il est démarré et joignable, puis réessayez.',
      );
    } catch (_) {
      throw ApiException(
        'Connexion impossible au serveur (${ApiConfig.baseUrl}). '
        'Vérifiez votre réseau.',
      );
    }

    // Profil famille retiré entre-temps : on revient sur le titulaire, sans
    // fermer la session.
    if (res.statusCode == 401 &&
        _profile != null &&
        _decode(res)['code'] == 'profile_unavailable') {
      await setProfile(null);
      onProfileLost?.call();
      return _send(
        method,
        path,
        query: query,
        body: body,
        bodyOf: bodyOf,
        fields: fields,
        files: files,
        retried: retried,
      );
    }

    if (res.statusCode == 401 &&
        !retried &&
        _refresh != null &&
        !path.startsWith('login')) {
      final renewal = await _renewOnce();
      if (renewal == _Renewal.renewed) {
        return _send(
          method,
          path,
          query: query,
          body: body,
          bodyOf: bodyOf,
          fields: fields,
          files: files,
          retried: true,
        );
      }
      if (renewal == _Renewal.unreachable) {
        // Réseau coupé ou serveur indisponible : on garde la session,
        // l'utilisateur reste connecté et pourra réessayer.
        throw ApiException('Connexion impossible. Vérifiez votre réseau.');
      }
      // Seul le serveur peut mettre fin à la session : jeton refusé,
      // appareil déconnecté à distance, compte désactivé.
      await clearTokens();
      onSessionExpired?.call();
      throw ApiException(
        'Votre session a expiré. Reconnectez-vous.',
        status: 401,
      );
    }

    final data = _decode(res);
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    final detail = data['detail'];
    throw ApiException(
      detail is String && detail.isNotEmpty
          ? detail
          : 'Une erreur est survenue (${res.statusCode}).',
      status: res.statusCode,
      data: data,
    );
  }

  /// Un seul renouvellement à la fois : le jeton de renouvellement change à chaque fois.
  Future<_Renewal> _renewOnce() {
    final running = _renewing;
    if (running != null) return running;
    final future = _renew().whenComplete(() => _renewing = null);
    _renewing = future;
    return future;
  }

  Future<_Renewal> _renew() async {
    try {
      final res = await _http
          .post(
            ApiConfig.uri('token/refresh/'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'X-Aphya-Device': await DeviceDescription.header(),
            },
            body: jsonEncode({'refresh': _refresh}),
          )
          .timeout(timeout);
      if (res.statusCode == 401 || res.statusCode == 400) {
        return _Renewal.rejected;
      }
      if (res.statusCode != 200) return _Renewal.unreachable;
      final data = _decode(res);
      await saveTokens(
        data['access'] as String,
        (data['refresh'] as String?) ?? _refresh!,
      );
      return _Renewal.renewed;
    } catch (_) {
      return _Renewal.unreachable;
    }
  }

  Map<String, dynamic> _decode(http.Response res) {
    if (res.body.isEmpty) return {};
    try {
      final value = jsonDecode(utf8.decode(res.bodyBytes));
      return value is Map<String, dynamic> ? value : {'items': value};
    } catch (_) {
      return {};
    }
  }
}
