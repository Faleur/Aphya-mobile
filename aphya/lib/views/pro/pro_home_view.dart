import 'package:flutter/material.dart';

import '../../api/session.dart';
import '../../components/page.dart';
import '../../components/pro_shell.dart';
import '../../components/ui.dart';
import '../../models/app_user.dart';
import '../../models/user_role.dart';
import '../../utils/app_colors.dart';
import '../../api/api_client.dart';
import '../emergency/emergency_view.dart';
import '../pharmacy/pharmacy_views.dart';
import '../profile/notifications_view.dart';

/// Tableau de bord des médecins, pharmacies et banques de sang :
/// les mêmes chiffres que sur le site, en lecture.
class ProHomeView extends StatefulWidget {
  const ProHomeView({super.key});

  @override
  State<ProHomeView> createState() => _ProHomeViewState();
}

class _ProHomeViewState extends State<ProHomeView> {
  /// Gardé pendant le fondu de sortie : à la déconnexion, la session n'a plus
  /// d'utilisateur alors que cet écran est encore visible un instant.
  AppUser? _user;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final user = _user = session.user ?? _user;
    if (user == null) return const SizedBox.shrink();
    final (icon, hint) = switch (user.role) {
      UserRole.doctor => (Icons.medical_services_outlined, ''),
      UserRole.pharmacy => (Icons.storefront_outlined, ''),
      UserRole.bloodBank => (Icons.bloodtype_outlined, ''),
      UserRole.emergency => (Icons.emergency_outlined, ''),
      UserRole.patient => (Icons.person_outline, ''),
    };
    return Scaffold(
      body: PageBody(
        child: ApiLoader(
          load: () async {
            final data = await session.api.get('pro/home/');
            session.unread.value = (data['unread'] as int?) ?? 0;
            return data;
          },
          builder: (context, data, reload) {
            final stats = listOf(data['stats']);
            final items = listOf(data['items']);
            final title = (data['items_title'] ?? '') as String;
            final blood = listOf(data['blood']);
            return ListView(
              padding: EdgeInsets.zero,
              children: [
                TabHeader(
                  data['name'] as String,
                  actions: [
                    ValueListenableBuilder<int>(
                      valueListenable: session.unread,
                      builder: (_, count, _) => TopIconButton(
                        icon: Icons.notifications_none_rounded,
                        tooltip: 'Notifications',
                        badge: count,
                        onPressed: () async {
                          // Ouvrir la liste les marque comme lues.
                          session.unread.value = 0;
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const NotificationsView(),
                            ),
                          );
                          reload();
                        },
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (data['is_approved'] != true) ...[
                        const AppCard(
                          color: AppColors.warningSoft,
                          child: Text(
                            "Votre compte est en cours de vérification par l'équipe APHYA.",
                            style: TextStyle(
                              color: AppColors.warning,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      LayoutBuilder(
                        builder: (context, c) {
                          final w = (c.maxWidth - 10) / 2;
                          return Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              for (final s in stats)
                                SizedBox(
                                  width: w,
                                  child: StatTile(
                                    label: s['label'] as String,
                                    value: s['value'] as Object,
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                      if (user.role == UserRole.emergency) ...[
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const EmergencyProfileView(),
                            ),
                          ),
                          icon: const Icon(Icons.badge_outlined),
                          label: const Text('Profil du service'),
                        ),
                      ],
                      if (blood.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () async {
                            if (await _editBlood(context, blood)) reload();
                          },
                          icon: const Icon(Icons.edit_rounded),
                          label: const Text('Mettre à jour les poches'),
                        ),
                      ],
                      if (title.isNotEmpty) SectionTitle(title),
                      if (items.isEmpty)
                        EmptyState(
                          icon: icon,
                          title: 'Rien pour le moment',
                          message: data['hint'] as String?,
                        )
                      else
                        AppCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (final (i, it) in items.indexed) ...[
                                if (i > 0) const Divider(),
                                ListTile(
                                  // Une commande s'ouvre pour être traitée.
                                  onTap: it['order_id'] is int
                                      ? () async {
                                          await Navigator.of(context).push(
                                            MaterialPageRoute(
                                              builder: (_) => PharmacyOrderView(
                                                orderId: it['order_id'] as int,
                                              ),
                                            ),
                                          );
                                          reload();
                                        }
                                      : null,
                                  title: Text(
                                    it['title'] as String,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    [it['subtitle'], it['meta']]
                                        .where((s) => (s as String).isNotEmpty)
                                        .join(' · '),
                                  ),
                                  trailing: (it['badge'] as String).isEmpty
                                      ? null
                                      : StatusDot(
                                          it['badge'] as String,
                                          color: switch (it['badge']) {
                                            'Épuisé' ||
                                            'Annulée' => AppColors.danger,
                                            'Paiement à vérifier' =>
                                              AppColors.warning,
                                            _ => AppColors.primary,
                                          },
                                        ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      if (hint.isNotEmpty) const SizedBox(height: 14),
                      if (hint.isNotEmpty)
                        Text(
                          hint,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Poches par groupe sanguin, comme le formulaire du site. Vrai si enregistré.
Future<bool> _editBlood(
  BuildContext context,
  List<Map<String, dynamic>> blood,
) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _BloodSheet(blood: blood),
    ) ??
    false;

class _BloodSheet extends StatefulWidget {
  const _BloodSheet({required this.blood});

  final List<Map<String, dynamic>> blood;

  @override
  State<_BloodSheet> createState() => _BloodSheetState();
}

class _BloodSheetState extends State<_BloodSheet> {
  late final _fields = {
    for (final b in widget.blood)
      b['type'] as String: TextEditingController(text: '${b['units']}'),
  };
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await SessionScope.read(context).api.post('pro/blood/', {
        'units': {
          for (final e in _fields.entries) e.key: int.parse(e.value.text),
        },
      });
      if (!mounted) return;
      showMessage(context, res['detail'] as String);
      Navigator.pop(context, true);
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
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Poches disponibles',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text(
              'Les patients et les médecins voient ce stock.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final e in _fields.entries)
                  SizedBox(
                    width: 120,
                    child: TextFormField(
                      controller: e.value,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: e.key),
                      validator: (v) {
                        final n = int.tryParse((v ?? '').trim());
                        return n == null || n < 0 || n > 9999
                            ? 'De 0 à 9999'
                            : null;
                      },
                    ),
                  ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(
                  color: AppColors.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 18),
            if (_busy)
              const SizedBox(
                height: 48,
                child: Center(child: CircularProgressIndicator()),
              )
            else
              FilledButton(
                onPressed: _save,
                child: const Text('Enregistrer le stock'),
              ),
          ],
        ),
      ),
    ),
  );
}
