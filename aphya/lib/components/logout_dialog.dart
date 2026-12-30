import 'package:flutter/material.dart';

import '../api/session.dart';
import '../utils/app_colors.dart';

/// Demande confirmation avant de fermer la session, puis déconnecte.
/// Renvoie true si l'utilisateur a confirmé.
Future<bool> confirmLogout(BuildContext context) async {
  final session = SessionScope.read(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      icon: Container(
        width: 56,
        height: 56,
        decoration: const BoxDecoration(
          color: AppColors.dangerSoft,
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.logout_rounded,
          color: AppColors.danger,
          size: 28,
        ),
      ),
      title: const Text('Déconnexion'),
      content: Text(
        session.others.isEmpty
            ? 'Êtes-vous sûr de vouloir quitter votre session actuelle ?'
            : 'Tous les comptes ouverts sur ce téléphone seront déconnectés.',
        textAlign: TextAlign.center,
      ),
      actionsAlignment: MainAxisAlignment.center,
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger,
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('Oui, déconnexion'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.pop(c, false),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('Annuler'),
            ),
          ],
        ),
      ],
    ),
  );
  if (ok != true) return false;
  await session.logout();
  return true;
}
