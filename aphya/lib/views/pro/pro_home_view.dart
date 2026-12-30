import 'package:flutter/material.dart';

import '../../api/session.dart';
import '../../components/page.dart';
import '../../components/pro_shell.dart';
import '../../components/ui.dart';
import '../../models/app_user.dart';
import '../../models/user_role.dart';
import '../../utils/app_colors.dart';
import '../emergency/emergency_view.dart';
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
      UserRole.bloodBank => (
        Icons.bloodtype_outlined,
        'La mise à jour des poches se fait pour l’instant sur le site.',
      ),
      UserRole.emergency => (Icons.emergency_outlined, ''),
      UserRole.patient => (Icons.person_outline, ''),
    };
    return Scaffold(
      body: PageBody(
        child: ApiLoader(
          load: () => session.api.get('pro/home/'),
          builder: (context, data, reload) {
            final stats = listOf(data['stats']);
            final items = listOf(data['items']);
            return ListView(
              padding: EdgeInsets.zero,
              children: [
                TabHeader(
                  data['name'] as String,
                  actions: [
                    TopIconButton(
                      icon: Icons.notifications_none_rounded,
                      tooltip: 'Notifications',
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const NotificationsView(),
                        ),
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
                      SectionTitle(data['items_title'] as String),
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
                                          color:
                                              it['badge'] == 'Épuisé' ||
                                                  it['badge'] == 'Annulée'
                                              ? AppColors.danger
                                              : AppColors.primary,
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
