import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';
import 'chat_common.dart';
import 'chat_forms.dart';

/// Fiche du contact (médecin ou patient) : appels, informations, fichiers partagés,
/// ordonnances, consultations, messages importants / épinglés, notes, réglages.
class ContactInfoView extends StatefulWidget {
  const ContactInfoView({
    super.key,
    required this.contactId,
    required this.onCall,
    required this.onSearch,
    required this.onGoto,
  });

  final int contactId;
  final void Function(String mode) onCall;
  final VoidCallback onSearch;
  final void Function(int id) onGoto;

  @override
  State<ContactInfoView> createState() => _ContactInfoViewState();
}

class _ContactInfoViewState extends State<ContactInfoView> {
  final _loader = GlobalKey<ApiLoaderState>();

  String get _path => 'messages/${widget.contactId}/info/';

  void _back(VoidCallback then) {
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) => then());
  }

  Future<void> _mute(bool muted) async {
    try {
      await SessionScope.read(context).api.post(_path, {'muted': muted});
      await _loader.currentState?.reload();
      if (mounted) {
        showMessage(
          context,
          muted ? 'Notifications coupées.' : 'Notifications activées.',
        );
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _accounts() async {
    final api = SessionScope.read(context).api;
    Map<String, dynamic> data;
    try {
      data = await api.get('messages/accounts/');
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
      return;
    }
    if (!mounted) return;
    var items = listOf(data['items']);
    final providers = (data['providers'] as List? ?? const []).cast<String>();
    await showChatSheet<void>(
      context,
      title: 'Mes comptes de paiement',
      builder: (ctx, setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Aucun compte enregistré.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          for (final a in items)
            SheetChoice(
              a['kind'] == 'bank'
                  ? Icons.account_balance_rounded
                  : Icons.phone_android_rounded,
              a['provider'] as String,
              subtitle: '${a['number']} · ${a['holder']}',
              trailing: IconButton(
                tooltip: 'Retirer',
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.danger,
                ),
                onPressed: () async {
                  final r = await api.post('messages/accounts/', {
                    'delete': a['id'],
                  });
                  setSheet(() => items = listOf(r['items']));
                },
              ),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () async {
              final r = await addAccountFlow(ctx, providers);
              if (r != null) setSheet(() => items = r);
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Ajouter un compte'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api;
    return Scaffold(
      backgroundColor: AppColors.surfaceMuted,
      appBar: AppBar(title: const Text('Infos du contact')),
      body: ApiLoader(
        key: _loader,
        load: () => api.get(_path),
        builder: (context, d, reload) {
          final c = (d['contact'] as Map).cast<String, dynamic>();
          final n = (d['counts'] as Map).cast<String, dynamic>();
          final doctorView = d['is_doctor_view'] == true;
          final facts = (c['facts'] as List? ?? const []);
          final media = listOf(d['media']);
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                child: Column(
                  children: [
                    PersonAvatar(c, size: 112),
                    const SizedBox(height: 12),
                    Text(
                      c['name'] as String,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: AppTheme.titleFont,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      c['subtitle'] as String,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 15,
                      ),
                    ),
                    if ((c['phone'] ?? '').toString().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          c['phone'] as String,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        _Quick(
                          Icons.call_outlined,
                          'Voix',
                          () => _back(() => widget.onCall('audio')),
                        ),
                        const SizedBox(width: 8),
                        _Quick(
                          Icons.videocam_outlined,
                          'Vidéo',
                          () => _back(() => widget.onCall('video')),
                        ),
                        const SizedBox(width: 8),
                        _Quick(
                          Icons.search_rounded,
                          'Rechercher',
                          () => _back(widget.onSearch),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (facts.isNotEmpty)
                _Group(doctorView ? 'Patient' : 'À propos', [
                  for (final f in facts)
                    ListTile(
                      dense: true,
                      title: Text(
                        (f as List)[0] as String,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                      subtitle: Text(
                        f[1] as String,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                        ),
                      ),
                    ),
                ]),
              _Group('Médias, liens et docs · ${n['media']}', [
                if (media.isEmpty)
                  const _Empty('Aucun fichier partagé.')
                else
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      mainAxisSpacing: 4,
                      crossAxisSpacing: 4,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        for (final x in media.take(9))
                          InkWell(
                            onTap: () => openLink(context, x['link'] as String),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: x['kind'] == 'photo'
                                  ? Image.network(
                                      absoluteUrl(x['link'] as String),
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          const Icon(Icons.image_outlined),
                                    )
                                  : Container(
                                      color: AppColors.surfaceMuted,
                                      padding: const EdgeInsets.all(6),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(
                                            Icons.description_rounded,
                                            color: AppColors.primary,
                                          ),
                                          Text(
                                            x['name'] as String,
                                            maxLines: 2,
                                            textAlign: TextAlign.center,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ]),
              if (doctorView && '${d['dossier_url'] ?? ''}'.isNotEmpty)
                _Group('Dossier', [
                  _Row(
                    Icons.folder_open_rounded,
                    'Dossier médical du patient',
                    onTap: () => openLink(context, d['dossier_url'] as String),
                  ),
                ]),
              _Group(
                '${doctorView ? 'Ordonnances rédigées' : 'Ordonnances de ce médecin'} · ${n['prescriptions']}',
                [
                  for (final p in listOf(d['prescriptions']))
                    _Row(
                      Icons.receipt_long_rounded,
                      '${p['date']} · ${p['status']}',
                      sub: ((p['items'] as List?) ?? const []).join(', '),
                    ),
                  if (listOf(d['prescriptions']).isEmpty)
                    const _Empty('Aucune ordonnance.'),
                ],
              ),
              _Group('Consultations et événements · ${n['events']}', [
                for (final e in listOf(d['events']))
                  _Row(
                    Icons.event_rounded,
                    e['title'] as String,
                    sub: '${e['kind']} · ${e['start']}',
                    end: switch (e['status']) {
                      'accepted' => 'Accepté',
                      'declined' => 'Refusé',
                      'cancelled' => 'Annulé',
                      _ => 'En attente',
                    },
                    onTap: () => _back(() => widget.onGoto(e['id'] as int)),
                  ),
                if (listOf(d['events']).isEmpty)
                  const _Empty(
                    'Aucun événement. Utilisez + puis Événement pour proposer une consultation.',
                  ),
              ]),
              _Group('Messages importants · ${n['starred']}', [
                for (final s in listOf(d['starred']))
                  _Row(
                    Icons.star_rounded,
                    s['preview'] as String,
                    sub: s['date'] as String,
                    iconColor: const Color(0xFFF59E0B),
                    onTap: () => _back(() => widget.onGoto(s['id'] as int)),
                  ),
                if (listOf(d['starred']).isEmpty) const _Empty('Aucun.'),
              ]),
              _Group('Messages épinglés · ${n['pinned']}', [
                for (final s in listOf(d['pinned']))
                  _Row(
                    Icons.push_pin_rounded,
                    s['preview'] as String,
                    sub: s['date'] as String,
                    onTap: () => _back(() => widget.onGoto(s['id'] as int)),
                  ),
                if (listOf(d['pinned']).isEmpty) const _Empty('Aucun.'),
              ]),
              _Group('Mes notes · ${n['notes']}', [
                for (final s in listOf(d['notes']))
                  _Row(
                    Icons.sticky_note_2_outlined,
                    s['note'] as String,
                    sub: s['preview'] as String,
                    onTap: () => _back(() => widget.onGoto(s['id'] as int)),
                  ),
                if (listOf(d['notes']).isEmpty)
                  const _Empty(
                    'Aucune note. Restez appuyé sur un message puis « Ajouter une note ».',
                  ),
              ]),
              _Group('Réglages', [
                SwitchListTile(
                  secondary: const Icon(
                    Icons.notifications_none_rounded,
                    color: AppColors.primary,
                  ),
                  title: const Text('Notifications'),
                  subtitle: Text(
                    c['muted'] == true
                        ? 'Coupées pour cette discussion'
                        : 'Activées',
                  ),
                  value: c['muted'] != true,
                  onChanged: (v) => _mute(!v),
                ),
                _Row(
                  Icons.account_balance_wallet_outlined,
                  'Mes comptes de paiement',
                  onTap: _accounts,
                ),
                const _Row(
                  Icons.lock_outline_rounded,
                  'Chiffrement',
                  sub:
                      'Les messages et fichiers sont chiffrés sur les serveurs APHYA.',
                ),
              ]),
            ],
          );
        },
      ),
    );
  }
}

class _Quick extends StatelessWidget {
  const _Quick(this.icon, this.label, this.onTap);

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              Icon(icon, color: AppColors.primary),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group(this.title, this.children);

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
          child: Text(
            title.toUpperCase(),
            style: const TextStyle(
              fontSize: 11.5,
              letterSpacing: .6,
              fontWeight: FontWeight.w800,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        ...children,
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(
    this.icon,
    this.title, {
    this.sub,
    this.end,
    this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final String title;
  final String? sub;
  final String? end;
  final VoidCallback? onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    leading: Icon(icon, color: iconColor ?? AppColors.primary),
    title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
    subtitle: sub == null || sub!.isEmpty
        ? null
        : Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis),
    trailing: end != null
        ? Text(
            end!,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
            ),
          )
        : (onTap != null ? const Icon(Icons.chevron_right_rounded) : null),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
    child: Text(
      text,
      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
    ),
  );
}
