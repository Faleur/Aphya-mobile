import 'dart:async';

import 'package:flutter/material.dart';

import '../../components/logout_dialog.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/aphya_logo.dart';
import '../../components/dynamic_form.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';
import '../accounts/accounts_view.dart';
import '../me/devices_view.dart';
import '../me/help_view.dart';
import '../me/invite_view.dart';
import '../messages/chat_common.dart';
import 'notifications_view.dart';

/// Mon profil : mêmes blocs que le site, chacun modifiable dans une fenêtre.
class ProfileView extends StatefulWidget {
  const ProfileView({super.key});

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  final _loader = GlobalKey<ApiLoaderState>();

  Future<void> _edit(String key) async {
    final saved = await editProfileSection(context, key);
    if (saved) _loader.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    if (session.user == null) return const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(title: const Text('Mon profil')),
      body: ApiLoader(
        key: _loader,
        load: () => session.api.get('profile/'),
        builder: (context, d, reload) {
          final sections = ((d['sections'] as List?) ?? const [])
              .cast<Map<String, dynamic>>();
          final facts = ((d['facts'] as List?) ?? const []).cast<String>();
          final completion = (d['completion'] as num?)?.toInt() ?? 0;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              _Header(
                data: d,
                facts: facts,
                completion: completion,
                onPhoto: () => _edit('photo'),
              ),
              for (final s in sections) ...[
                const SizedBox(height: 12),
                _SectionCard(section: s, onEdit: () => _edit('${s['key']}')),
              ],
              const SizedBox(height: 12),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _Link(
                      Icons.switch_account_rounded,
                      'Se connecter à un autre compte',
                      () => _open(const AccountsView()),
                    ),
                    const Divider(height: 1, indent: 56),
                    _Link(
                      Icons.notifications_none_rounded,
                      'Notifications',
                      () => _open(const NotificationsView()),
                    ),
                    const Divider(height: 1, indent: 56),
                    _Link(
                      Icons.devices_rounded,
                      'Appareils connectés',
                      () => _open(const DevicesView()),
                    ),
                    const Divider(height: 1, indent: 56),
                    _Link(
                      Icons.help_outline_rounded,
                      'Aide et commentaires',
                      () => _open(const HelpView()),
                    ),
                    const Divider(height: 1, indent: 56),
                    _Link(
                      Icons.person_add_alt_1_outlined,
                      'Inviter un contact',
                      () => _open(const InviteView()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () async {
                  if (!await confirmLogout(context)) return;
                  if (context.mounted) {
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  }
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                ),
                icon: const Icon(Icons.power_settings_new_rounded),
                label: const Text('Déconnexion'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
}

class _Header extends StatelessWidget {
  const _Header({
    required this.data,
    required this.facts,
    required this.completion,
    required this.onPhoto,
  });

  final Map<String, dynamic> data;
  final List<String> facts;
  final int completion;
  final VoidCallback onPhoto;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      children: [
        GestureDetector(
          onTap: onPhoto,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              PersonAvatar({
                'photo': absoluteUrl('${data['photo'] ?? ''}'),
                'initials': data['initials'] ?? '?',
              }, size: 92),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                  child: const Icon(
                    Icons.photo_camera_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '${data['name'] ?? ''}',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: AppTheme.titleFont,
            fontSize: 21,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${data['role'] ?? ''}',
          style: const TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (facts.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final f in facts)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    f,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: completion / 100,
                  minHeight: 7,
                  backgroundColor: AppColors.surfaceMuted,
                  color: completion >= 100
                      ? AppColors.success
                      : AppColors.primary,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Profil complet à $completion %',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.section, required this.onEdit});

  final Map<String, dynamic> section;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final rows = ((section['rows'] as List?) ?? const [])
        .cast<Map<String, dynamic>>();
    final filled = section['filled'] ?? 0;
    final total = section['total'] ?? 0;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${section['title'] ?? ''}',
                      style: const TextStyle(
                        fontFamily: AppTheme.titleFont,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '$filled / $total renseignés',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Modifier'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 7, 10, 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(
                      '${r['label'] ?? ''}',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: Text(
                      '${r['value'] ?? ''}'.isEmpty ? '—' : '${r['value']}',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: '${r['value'] ?? ''}'.isEmpty
                            ? AppColors.textSecondary
                            : AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link(this.icon, this.label, this.onTap);

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, color: AppColors.primary),
    title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}

/// Ouvre la fenêtre de modification d'un bloc du profil (`photo`, `urgence`…).
/// Renvoie vrai si l'utilisateur a enregistré.
Future<bool> editProfileSection(BuildContext context, String key) async {
  final session = SessionScope.read(context);
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (_) => _EditSheet(sectionKey: key),
  );
  // Le Pass santé gardé sur le téléphone suit la modification.
  if (saved == true && key == 'urgence') unawaited(session.refreshPass());
  return saved == true;
}

/// Fenêtre de modification d'un bloc : champs fournis par le serveur.
class _EditSheet extends StatefulWidget {
  const _EditSheet({required this.sectionKey});

  final String sectionKey;

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  Map<String, dynamic>? _data;
  List<FieldSpec>? _fields;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_data == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final d = await SessionScope.of(
        context,
      ).api.get('profile/${widget.sectionKey}/');
      if (!mounted) return;
      setState(() {
        _data = d;
        _fields = _parse(d['fields']);
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  List<FieldSpec> _parse(dynamic raw) => ((raw as List?) ?? const [])
      .cast<Map<String, dynamic>>()
      .map(FieldSpec.fromJson)
      .toList();

  Future<void> _save(
    Map<String, dynamic> values,
    List<UploadFile> files,
  ) async {
    final session = SessionScope.of(context);
    final fields = <String, String>{};
    values.forEach((k, v) {
      if (v == null || v == false) return;
      fields[k] = v == true ? 'on' : '$v';
    });
    try {
      final res = await session.api.upload(
        'profile/${widget.sectionKey}/',
        fields,
        files,
      );
      if (res['user'] is Map<String, dynamic>) {
        session.updateUser(res['user'] as Map<String, dynamic>);
      }
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(true);
      messenger.showSnackBar(
        SnackBar(content: Text('${res['detail'] ?? 'Enregistré.'}')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        if (e.data['fields'] != null) _fields = _parse(e.data['fields']);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final intro = '${_data?['intro'] ?? ''}';
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * .9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Annuler'),
                  ),
                  Expanded(
                    child: Text(
                      '${_data?['title'] ?? 'Modifier'}',
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTheme.titleFont,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 72),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (intro.isNotEmpty)
                      SheetHero(Icons.badge_outlined, intro),
                    if (_error != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.danger.withValues(alpha: .08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: AppColors.danger,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    if (_fields == null && _error == null)
                      const Padding(
                        padding: EdgeInsets.all(30),
                        child: Center(child: AphyaLoader()),
                      )
                    else if (_fields != null)
                      DynamicForm(fields: _fields!, onSubmit: _save),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
