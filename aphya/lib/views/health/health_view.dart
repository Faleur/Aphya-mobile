import 'package:flutter/material.dart';

import '../../api/session.dart';
import '../../components/menu_list.dart';
import '../../components/page.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../bot/bot_view.dart';
import '../core/dossier_view.dart';
import '../cycle/cycle_view.dart';
import '../messages/messages_view.dart';
import '../prescriptions/prescriptions_view.dart';
import '../treatments/treatments_view.dart';

/// Onglet « Ma santé » (site : dossier, ordonnances, traitements, cycle, messages).
class HealthView extends StatelessWidget {
  const HealthView({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    void push(Widget page) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    return ApiLoader(
      load: () => session.api.get('patient/home/'),
      builder: (context, data, reload) {
        final dossier = data['dossier'] as Map<String, dynamic>;
        final rx = listOf(data['prescriptions']).length;
        final due = listOf(data['due']).length;
        return PageList(
          top: 0,
          bottom: 96,
          children: [
            MenuGroup(
              items: [
                MenuItem(
                  Icons.folder_shared_rounded,
                  'Aphya Core',
                  subtitle: 'Dossier médical · ${dossier['percent']} %',
                  onTap: () => push(
                    const RecordOpen(
                      'dossier',
                      child: DossierView(standalone: true),
                    ),
                  ),
                ),
                MenuItem(
                  Icons.smart_toy_rounded,
                  'Aphya Bot',
                  subtitle: 'Assistant santé',
                  color: const Color(0xFF7C3AED),
                  onTap: () => push(const BotView()),
                ),
                MenuItem(
                  Icons.description_rounded,
                  'Ordonnances',
                  subtitle: rx > 0 ? '$rx à servir' : null,
                  badge: rx,
                  onTap: () => push(const PrescriptionsView()),
                ),
                MenuItem(
                  Icons.alarm_rounded,
                  'Traitements et rappels',
                  subtitle: due > 0
                      ? '$due prise${due > 1 ? 's' : ''} à confirmer'
                      : null,
                  badge: due,
                  onTap: () => push(const TreatmentsView()),
                ),
              ],
            ),
            MenuGroup(
              title: 'Suivi',
              items: [
                if (session.user?.canTrackCycle ?? false)
                  MenuItem(
                    Icons.calendar_month_rounded,
                    'Mon cycle',
                    color: const Color(0xFFDB2777),
                    onTap: () => push(const CycleView()),
                  ),
                MenuItem(
                  Icons.medical_services_rounded,
                  'Mes médecins',
                  subtitle: 'Discussions, appels, rendez-vous',
                  color: AppColors.success,
                  onTap: () =>
                      push(const RecordOpen('messages', child: MessagesView())),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
