import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';

/// Code parent en grand, avec un bouton pour le copier.
class ParentCodeCard extends StatelessWidget {
  const ParentCodeCard(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
    decoration: BoxDecoration(
      color: AppColors.primarySoft,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xFFBFDBFE)),
    ),
    child: Column(
      children: [
        const Text(
          'Code parent',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 6),
        FittedBox(
          child: SelectableText(
            code,
            style: const TextStyle(
              fontFamily: AppTheme.titleFont,
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: 3,
              color: Color(0xFF1E3A8A),
            ),
          ),
        ),
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: code));
            if (context.mounted) showMessage(context, 'Code copié.');
          },
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text('Copier'),
        ),
      ],
    ),
  );
}

/// Nouveau code parent : affiché une seule fois.
Future<void> showParentCode(BuildContext context, String name, String code) =>
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Compte de $name'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ParentCodeCard(code),
            const SizedBox(height: 12),
            const Text(
              'Notez-le maintenant : il ne sera plus affiché. '
              'L’ancien code ne fonctionne plus.',
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('C’est noté'),
          ),
        ],
      ),
    );
