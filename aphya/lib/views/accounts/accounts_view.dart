import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/page.dart';
import '../../components/ui.dart';
import '../../models/app_user.dart';
import '../../utils/app_colors.dart';
import '../auth/login_view.dart';
import '../auth/register_view.dart';
import 'parent_code.dart';

/// Comptes : le titulaire, ses enfants (code parent) et les autres comptes
/// ouverts sur ce téléphone. On passe de l'un à l'autre en un geste.
class AccountsView extends StatefulWidget {
  const AccountsView({super.key});

  @override
  State<AccountsView> createState() => _AccountsViewState();
}

class _AccountsViewState extends State<AccountsView> {
  final _loader = GlobalKey<ApiLoaderState>();
  bool _busy = false;

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  /// Une action à la fois ; l'erreur du serveur s'affiche en bas de l'écran.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _opened(NavigatorState nav, ScaffoldMessengerState bar, String name) {
    nav.popUntil((r) => r.isFirst);
    // L'ancien espace s'efface en fondu : le message attend, sinon les deux l'affichent.
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!bar.mounted) return;
      bar
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Vous utilisez le compte de $name.')),
        );
    });
  }

  Future<void> _openProfile(int? id, String name) => _run(() async {
    final nav = Navigator.of(context), bar = ScaffoldMessenger.of(context);
    await SessionScope.read(context).switchProfile(id);
    _opened(nav, bar, name);
  });

  Future<void> _openAccount(SavedAccount a) => _run(() async {
    final nav = Navigator.of(context), bar = ScaffoldMessenger.of(context);
    if (a.connected && await SessionScope.read(context).switchAccount(a)) {
      _opened(nav, bar, a.user.name);
      return;
    }
    bar.showSnackBar(
      const SnackBar(
        content: Text(
          'Ce compte a été déconnecté. Saisissez son mot de passe.',
        ),
      ),
    );
    nav.push(
      MaterialPageRoute(
        builder: (_) => LoginView(adding: true, identifier: a.user.username),
      ),
    );
  });

  Future<void> _enterCode() async {
    final session = SessionScope.read(context);
    final child = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => _CodeForm(api: session.api),
    );
    if (child == null || !mounted) return;
    if (child['create'] == true) {
      _push(const RegisterView(accountFor: 'child'));
      return;
    }
    await _openProfile(child['id'] as int, '${child['first_name']}');
  }

  Future<void> _newCode(String path, String name) => _run(() async {
    final res = await SessionScope.read(
      context,
    ).api.post(path, {'new_code': true});
    if (mounted) await showParentCode(context, name, '${res['parent_code']}');
  });

  Future<bool> _confirm(String title, String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _remove(Map<String, dynamic> p) async {
    final ok = await _confirm(
      'Retirer ${p['first_name']} de votre liste ?',
      p['has_code'] == true
          ? 'Son compte et son dossier sont conservés. Il faudra le code '
                'parent pour y revenir.'
          : 'Ce profil n’a ni mot de passe ni code parent : vous ne pourrez '
                'plus l’ouvrir. Son dossier est conservé.',
      'Retirer',
    );
    if (!ok || !mounted) return;
    await _run(() async {
      final session = SessionScope.read(context);
      await session.api.post('family/${p['id']}/', {'remove': true});
      if (session.profileId == p['id']) await session.switchProfile(null);
      await _loader.currentState?.reload();
    });
  }

  Future<void> _disconnect(SavedAccount a) async {
    final ok = await _confirm(
      'Déconnecter ${a.user.name} ?',
      'Il faudra son mot de passe pour rouvrir ce compte sur ce téléphone.',
      'Déconnecter',
    );
    if (!ok || !mounted) return;
    await _run(() => SessionScope.read(context).forgetAccount(a));
  }

  static String _line(AppUser u) => [
    u.email.isNotEmpty ? u.email : u.username,
    u.isChild ? 'Enfant' : u.role.label,
  ].where((s) => s.isNotEmpty).join(' · ');

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final active = session.profileId;
    final owner = session.owner;
    return AppPage(
      title: 'Comptes',
      body: ApiLoader(
        key: _loader,
        load: () => session.api.get('family/'),
        builder: (context, data, reload) {
          final children = listOf(data['profiles']);
          return PageList(
            children: [
              if (_busy) const LinearProgressIndicator(minHeight: 2),
              _Group([
                if (owner != null)
                  _AccountRow(
                    name: owner.name,
                    initial: owner.firstName,
                    subtitle: _line(owner),
                    active: active == null,
                    onTap: () => _openProfile(null, owner.name),
                    menu: {
                      if (owner.isChild)
                        'Nouveau code parent': () =>
                            _newCode('parent-code/', owner.firstName),
                    },
                  ),
                for (final p in children)
                  _AccountRow(
                    name: '${p['name']}',
                    gender: '${p['gender']}',
                    subtitle: [
                      p['relationship_label'],
                      p['age_label'],
                    ].where((s) => '$s'.isNotEmpty).join(' · '),
                    active: active == p['id'],
                    onTap: () =>
                        _openProfile(p['id'] as int, '${p['first_name']}'),
                    menu: {
                      if (p['has_code'] == true)
                        'Nouveau code parent': () => _newCode(
                          'family/${p['id']}/',
                          '${p['first_name']}',
                        ),
                      'Retirer de ma liste': () => _remove(p),
                    },
                  ),
                for (final a in session.others)
                  _AccountRow(
                    name: a.user.name,
                    initial: a.user.firstName,
                    subtitle: a.connected
                        ? _line(a.user)
                        : 'Déconnecté · ${_line(a.user)}',
                    warning: !a.connected,
                    onTap: () => _openAccount(a),
                    menu: {'Déconnecter ce compte': () => _disconnect(a)},
                  ),
              ]),
              const SizedBox(height: 24),
              const Text(
                'Se connecter à un autre compte',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              _Group([
                if (data['can_add_child'] == true)
                  _AddRow(
                    Icons.child_care_rounded,
                    'Compte de mon enfant',
                    'Avec son code parent',
                    _enterCode,
                  ),
                _AddRow(
                  Icons.person_add_alt_1_rounded,
                  'Ajouter un autre compte',
                  'Celui d’un proche, avec son identifiant et son mot de passe',
                  () => _push(const LoginView(adding: true)),
                ),
                _AddRow(
                  Icons.edit_note_rounded,
                  'Créer un compte pour un proche',
                  'Il aura son propre dossier',
                  () => _push(const RegisterView(accountFor: 'relative')),
                ),
              ]),
              const SizedBox(height: 12),
              const Text(
                '« Déconnexion » ferme tous les comptes ouverts sur ce téléphone.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Avatar rond avec l'initiale (rose : fille, bleu clair : garçon).
class AccountAvatar extends StatelessWidget {
  const AccountAvatar(this.name, {super.key, this.gender = '', this.size = 46});

  final String name;
  final String gender;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: switch (gender) {
        'F' => const Color(0xFFBE185D),
        'M' => const Color(0xFF0369A1),
        _ => const Color(0xFF1E3A8A),
      },
    ),
    child: Text(
      name.isEmpty ? '?' : name.characters.first.toUpperCase(),
      style: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w800,
        fontSize: size * 0.4,
      ),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group(this.rows);

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: AppColors.border),
    ),
    child: Column(
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) const Divider(height: 1, indent: 72),
          row,
        ],
      ],
    ),
  );
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.name,
    required this.subtitle,
    required this.onTap,
    this.initial,
    this.gender = '',
    this.active = false,
    this.warning = false,
    this.menu = const {},
  });

  final String name;
  final String subtitle;

  /// Prénom pour l'avatar (« Dr Patrick » donnerait « D »).
  final String? initial;
  final String gender;
  final bool active;
  final bool warning;
  final VoidCallback onTap;
  final Map<String, VoidCallback> menu;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: active,
    child: ListTile(
      contentPadding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      leading: Badge(
        isLabelVisible: warning,
        backgroundColor: const Color(0xFFB45309),
        label: const Text('!'),
        child: AccountAvatar(initial ?? name, gender: gender, size: 44),
      ),
      title: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: AppColors.textSecondary),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (active)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Icon(Icons.check_rounded, color: AppColors.primary),
            ),
          if (menu.isNotEmpty)
            PopupMenuButton<VoidCallback>(
              tooltip: 'Options de $name',
              icon: const Icon(Icons.more_horiz_rounded),
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                for (final e in menu.entries)
                  PopupMenuItem(value: e.value, child: Text(e.key)),
              ],
            ),
        ],
      ),
      onTap: onTap,
    ),
  );
}

class _AddRow extends StatelessWidget {
  const _AddRow(this.icon, this.title, this.subtitle, this.onTap);

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
    leading: CircleAvatar(
      radius: 22,
      backgroundColor: AppColors.primarySoft,
      child: Icon(icon, color: AppColors.primary),
    ),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: Text(
      subtitle,
      style: const TextStyle(color: AppColors.textSecondary),
    ),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}

/// Saisie du code parent. Renvoie l'enfant, ou `{create: true}`.
class _CodeForm extends StatefulWidget {
  const _CodeForm({required this.api});

  final ApiClient api;

  @override
  State<_CodeForm> createState() => _CodeFormState();
}

class _CodeFormState extends State<_CodeForm> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      final res = await widget.api.post('family/code/', {'code': _code.text});
      nav.pop((res['profile'] as Map).cast<String, dynamic>());
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      20,
      22,
      20,
      20 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Compte de mon enfant',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        const Text(
          'Saisissez le code parent reçu à la création de son compte. '
          'Plusieurs enfants ? Ajoutez-les un par un, chacun avec son code.',
          style: TextStyle(color: AppColors.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _code,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: 2,
          ),
          decoration: InputDecoration(
            labelText: 'Code parent',
            hintText: 'ABCD-2345',
            errorText: _error,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Connexion…' : 'Se connecter'),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => Navigator.pop(context, {'create': true}),
          child: const Text('Mon enfant n’a pas encore de compte'),
        ),
      ],
    ),
  );
}
