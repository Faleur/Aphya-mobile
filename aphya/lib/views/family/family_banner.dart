import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import 'family_view.dart';

/// En haut de l'accueil : « Vous gérez le dossier de … » (profil famille),
/// ou l'invitation à créer le profil de l'enfant / du proche après l'inscription.
class FamilyBanner extends StatelessWidget {
  const FamilyBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final user = session.user;
    if (user == null) return const SizedBox.shrink();
    if (user.managed) {
      return Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        decoration: BoxDecoration(
          color: AppColors.primarySoft,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFBFDBFE)),
        ),
        child: Row(
          children: [
            FamilyAvatar(user.firstName, gender: user.gender, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: 'Vous gérez le dossier de ',
                  children: [
                    TextSpan(
                      text: user.name,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    if (user.relationshipLabel.isNotEmpty)
                      TextSpan(text: ' (${user.relationshipLabel})'),
                  ],
                ),
                style: const TextStyle(
                  color: Color(0xFF1E3A8A),
                  fontSize: 13.5,
                ),
              ),
            ),
            TextButton(
              onPressed: () async {
                try {
                  await session.switchProfile(null);
                } on ApiException catch (e) {
                  if (context.mounted) showMessage(context, e.message);
                }
              },
              child: const Text('Revenir à moi'),
            ),
          ],
        ),
      );
    }
    final pending = user.familyPending;
    if (pending == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const FamilyView(openForm: true)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.child_care_rounded, color: Color(0xFFB45309)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${pending['title']}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF78350F),
                        ),
                      ),
                      Text(
                        '${pending['text']}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFFB45309),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
