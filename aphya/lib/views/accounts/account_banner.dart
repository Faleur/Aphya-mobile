import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import 'accounts_view.dart';

/// En haut de l'accueil, sur le compte d'un enfant : « Vous utilisez le compte de … ».
class AccountBanner extends StatelessWidget {
  const AccountBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final user = session.user;
    if (user == null || !user.managed) return const SizedBox.shrink();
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
          AccountAvatar(user.firstName, gender: user.gender, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                text: 'Vous utilisez le compte de ',
                children: [
                  TextSpan(
                    text: user.name,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  if (user.relationshipLabel.isNotEmpty)
                    TextSpan(text: ' (${user.relationshipLabel})'),
                ],
              ),
              style: const TextStyle(color: Color(0xFF1E3A8A), fontSize: 13.5),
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
}
