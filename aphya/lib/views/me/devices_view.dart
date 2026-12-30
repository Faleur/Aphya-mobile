import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';

/// Appareils connectés : téléphones et navigateurs où le compte est ouvert.
/// La session reste ouverte jusqu'à une déconnexion, ici ou sur l'appareil.
class DevicesView extends StatefulWidget {
  const DevicesView({super.key});

  @override
  State<DevicesView> createState() => _DevicesViewState();
}

class _DevicesViewState extends State<DevicesView> {
  final _loader = GlobalKey<ApiLoaderState>();
  Map<String, dynamic>? _override;

  Future<void> _post(Map<String, dynamic> body, String confirm) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Déconnecter'),
        content: Text(confirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Déconnecter'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final data = await SessionScope.read(context).api.post('devices/', body);
      setState(() => _override = data);
      messenger.showSnackBar(SnackBar(content: Text('${data['detail']}')));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Appareils connectés')),
      body: ApiLoader(
        key: _loader,
        load: () async {
          final data = await session.api.get('devices/');
          _override = null;
          return data;
        },
        builder: (context, loaded, reload) {
          final d = _override ?? loaded;
          final items = ((d['items'] as List?) ?? const [])
              .cast<Map<String, dynamic>>();
          final others = items.where((i) => i['current'] != true).length;
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              children: [
                const Text(
                  'Vous restez connecté sur chaque appareil, même après avoir '
                  'fermé l\'application ou le navigateur, jusqu\'à ce que vous '
                  'vous déconnectiez. Si vous ne reconnaissez pas un appareil, '
                  'déconnectez-le et changez votre mot de passe.',
                  style: TextStyle(color: AppColors.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 16),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var n = 0; n < items.length; n++) ...[
                        if (n > 0) const Divider(height: 1, indent: 68),
                        _DeviceTile(
                          item: items[n],
                          onRevoke: () => _post(
                            {'revoke': items[n]['id']},
                            'Déconnecter « ${items[n]['name']} » ? '
                            'Il faudra se reconnecter sur cet appareil.',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (others > 0) ...[
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    onPressed: () => _post(
                      {'revoke_others': true},
                      'Déconnecter les $others autres appareils ? '
                      'Seul ce téléphone restera connecté.',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      side: const BorderSide(color: Color(0xFFFECACA)),
                      minimumSize: const Size.fromHeight(50),
                    ),
                    icon: const Icon(Icons.phonelink_erase_rounded),
                    label: const Text('Déconnecter les autres'),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.item, required this.onRevoke});

  final Map<String, dynamic> item;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final current = item['current'] == true;
    final mobile = item['kind'] == 'mobile';
    final details = [
      if ('${item['os'] ?? ''}'.isNotEmpty && !mobile) '${item['os']}',
      if (mobile && '${item['os'] ?? ''}'.isNotEmpty) '${item['os']}',
      if ('${item['ip'] ?? ''}'.isNotEmpty) '${item['ip']}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 21,
            backgroundColor: current
                ? AppColors.success.withValues(alpha: 0.14)
                : AppColors.primarySoft,
            child: Icon(
              mobile ? Icons.smartphone_rounded : Icons.laptop_rounded,
              color: current ? AppColors.success : AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${item['name']}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (current)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.success.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Cet appareil',
                          style: TextStyle(
                            color: AppColors.success,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                if (details.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      details,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                const SizedBox(height: 2),
                Text(
                  current
                      ? 'Connecté depuis le ${item['since']}'
                      : 'Dernière activité le ${item['last_seen']}',
                  style: const TextStyle(
                    color: AppColors.textHint,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (!current)
            IconButton(
              tooltip: 'Déconnecter',
              onPressed: onRevoke,
              icon: const Icon(Icons.logout_rounded, color: AppColors.danger),
            ),
        ],
      ),
    );
  }
}
