import 'package:flutter/material.dart';

import '../../api/session.dart';
import '../../components/page.dart';
import '../../components/ui.dart';
import '../../models/user_role.dart';
import '../../utils/app_colors.dart';
import '../accounts/accounts_view.dart';
import '../core/dossier_view.dart';
import '../cycle/cycle_view.dart';
import '../doctor/adherence_views.dart';
import '../doctor/doctor_views.dart';
import '../find/find_view.dart';
import '../messages/chat_view.dart';
import '../messages/messages_view.dart';
import '../orders/orders_view.dart';
import '../pharmacy/pharmacy_views.dart';
import '../prescriptions/prescriptions_view.dart';
import '../treatments/treatments_view.dart';

/// Notifications. Un appui ouvre l'écran concerné (commande, ordonnance,
/// conversation…) par-dessus la liste : le retour ramène ici. Sans écran à
/// ouvrir, la notification reste mise en avant sur place.
class NotificationsView extends StatefulWidget {
  const NotificationsView({super.key});

  @override
  State<NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<NotificationsView> {
  int? _focused;

  /// Écran où mène la notification, selon l'espace de l'utilisateur.
  Widget? _page(Map<String, dynamic> target) {
    final role = SessionScope.read(context).user?.role;
    final id = target['id'] is int ? target['id'] as int : null;
    final name = (target['name'] as String?)?.trim() ?? '';
    Widget tab(String title, Widget body) => AppPage(title: title, body: body);
    return switch ((role, target['kind'])) {
      (UserRole.patient, 'order') when id != null => OrderDetailView(
        orderId: id,
      ),
      (UserRole.patient, 'orders') => const OrdersView(),
      (UserRole.patient, 'prescriptions') => const PrescriptionsView(),
      (UserRole.patient, 'treatments') => const TreatmentsView(),
      (UserRole.patient, 'cycle') => const CycleView(),
      (UserRole.patient, 'dossier') => const RecordOpen(
        'dossier',
        child: DossierView(standalone: true),
      ),
      (UserRole.patient, 'find') => const RecordOpen(
        'find',
        child: FindView(standalone: true),
      ),
      (UserRole.patient || UserRole.doctor, 'doctors' || 'messages') =>
        const RecordOpen('messages', child: MessagesView()),
      (_, 'chat') when id != null => ChatView(
        contactId: id,
        name: name.isEmpty ? 'Conversation' : name,
      ),
      (_, 'accounts') => const AccountsView(),
      (UserRole.doctor, 'adherence_patient') when id != null =>
        DoctorAdherencePatientView(
          patientId: id,
          name: name.isEmpty ? 'Patient' : name,
        ),
      (UserRole.doctor, 'adherence') => tab(
        'Suivi des prises',
        const DoctorAdherenceView(),
      ),
      (UserRole.doctor, 'patient') when id != null => DossierView(
        patientId: id,
      ),
      (UserRole.doctor, 'patients') => tab(
        'Mes patients',
        const DoctorPatientsView(),
      ),
      (UserRole.doctor, 'doctor_prescriptions') => tab(
        'Ordonnances',
        const DoctorPrescriptionsView(),
      ),
      (UserRole.pharmacy, 'pharmacy_order') when id != null =>
        PharmacyOrderView(orderId: id),
      (UserRole.pharmacy, 'pharmacy_orders') => tab(
        'Commandes',
        const PharmacyOrdersView(),
      ),
      (UserRole.pharmacy, 'stock') => tab('Stock', const StockView()),
      (UserRole.pharmacy, 'pos') => tab('Caisse', const PosView()),
      _ => null,
    };
  }

  Future<void> _open(Map<String, dynamic> n) async {
    final session = SessionScope.read(context);
    // Notification d'un enfant : son espace s'ouvre à la place du nôtre.
    final profile = n['profile'];
    if (profile is int && profile != session.user?.id) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Compte de ${n['profile_name'] ?? ''}'),
          content: const Text(
            'Cette notification concerne ce compte. Passer sur son espace pour la voir ?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Rester ici'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Ouvrir'),
            ),
          ],
        ),
      );
      if (go == true) {
        try {
          await session.switchProfile(profile);
        } catch (e) {
          if (mounted) showMessage(context, '$e');
        }
      }
      return;
    }
    final target = n['target'];
    final page = target is Map ? _page(target.cast<String, dynamic>()) : null;
    if (page == null) {
      // Rien d'autre à ouvrir : on reste sur la notification.
      setState(() => _focused = n['id'] as int?);
      return;
    }
    setState(() => _focused = n['id'] as int?);
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: ApiLoader(
        load: () async {
          final data = await session.api.get(
            'notifications/',
            query: {'mark': 'read'},
          );
          session.unread.value = 0;
          return data;
        },
        builder: (context, data, reload) {
          final items = listOf(data['items']);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              if (items.isEmpty)
                const EmptyState(
                  icon: Icons.notifications_none_rounded,
                  title: 'Aucune notification',
                )
              else
                for (final n in items) ...[
                  _NotificationCard(
                    data: n,
                    focused: n['id'] == _focused,
                    canOpen:
                        n['profile'] is int ||
                        (n['target'] is Map &&
                            _page(
                                  (n['target'] as Map).cast<String, dynamic>(),
                                ) !=
                                null),
                    onTap: () => _open(n),
                  ),
                  const SizedBox(height: 8),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.data,
    required this.focused,
    required this.canOpen,
    required this.onTap,
  });

  final Map<String, dynamic> data;
  final bool focused;
  final bool canOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unread = data['is_read'] != true;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: focused
            ? [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.25),
                  spreadRadius: 3,
                ),
              ]
            : const [],
      ),
      child: AppCard(
        onTap: onTap,
        borderColor: focused || unread ? AppColors.primaryLine : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: unread || focused
                    ? AppColors.primarySoft
                    : AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.notifications_rounded,
                size: 20,
                color: unread || focused
                    ? AppColors.primary
                    : AppColors.textHint,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data['title'] as String,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    data['message'] as String,
                    style: const TextStyle(
                      color: AppColors.textBody,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          data['date'] as String,
                          style: const TextStyle(
                            color: AppColors.textHint,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      if (canOpen)
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Ouvrir',
                              style: TextStyle(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                            SizedBox(width: 2),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: AppColors.primary,
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
