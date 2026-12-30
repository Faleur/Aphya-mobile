import 'package:flutter/material.dart';

import '../../api/session.dart';
import '../../components/dynamic_form.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';

/// Profil du service d'urgence : nom, type, téléphone de garde, adresse, disponibilité.
class EmergencyProfileView extends StatelessWidget {
  const EmergencyProfileView({super.key});

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api;
    return Scaffold(
      appBar: AppBar(title: const Text('Profil Urgences')),
      body: ApiLoader(
        load: () => api.get('emergency/profile/'),
        builder: (context, d, reload) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d['name'] as String,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                  if ((d['service'] as String).isNotEmpty)
                    Text(d['service'] as String),
                  const SizedBox(height: 6),
                  StatusDot(
                    d['available'] == true ? 'Disponible' : 'Indisponible',
                    color: d['available'] == true
                        ? AppColors.success
                        : AppColors.danger,
                  ),
                  if ((d['dispatch'] as String).isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text('Garde : ${d['dispatch']}'),
                  ],
                ],
              ),
            ),
            const SectionTitle('Interventions'),
            EmptyState(
              icon: Icons.emergency_outlined,
              title: 'Aucune intervention',
              message: d['note'] as String,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () async {
                final ok = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => ServerFormView(
                      title: 'Modifier le profil',
                      intro:
                          'Ces informations décrivent votre service dans APHYA.',
                      load: () => api.get('emergency/profile/'),
                      save: (v, _) => api.post('emergency/profile/', v),
                    ),
                  ),
                );
                if (ok == true) reload();
              },
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Modifier'),
            ),
          ],
        ),
      ),
    );
  }
}
