import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/page.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../messages/chat_common.dart';

/// Échanges médecin ↔ patient sur le suivi des prises (relance, question,
/// recommandation), partagés par l'écran patient et l'écran médecin.

IconData adherenceIcon(String kind) => switch (kind) {
  'question' => Icons.help_rounded,
  'reminder' => Icons.notifications_active_rounded,
  _ => Icons.medical_services_rounded,
};

Color adherenceColor(String kind) => switch (kind) {
  'question' => AppColors.warning,
  'reminder' => AppColors.primary,
  _ => AppColors.success,
};

/// Carte d'un message. [onReply] : bouton « Répondre » (côté patient).
class AdherenceMessageCard extends StatelessWidget {
  const AdherenceMessageCard({
    super.key,
    required this.message,
    this.onReply,
    this.forDoctor = false,
  });

  final Map<String, dynamic> message;
  final VoidCallback? onReply;
  final bool forDoctor;

  @override
  Widget build(BuildContext context) {
    final m = message;
    final kind = '${m['kind']}';
    final color = adherenceColor(kind);
    final intake = m['intake'] as Map<String, dynamic>?;
    final replied = '${m['replied']}'.isNotEmpty;
    final waiting = m['awaiting_reply'] == true;
    final answer = [
      if ('${m['reason_label']}'.isNotEmpty) '${m['reason_label']}',
      if ('${m['reply']}'.isNotEmpty) '${m['reply']}',
    ].join(' : ');
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: waiting && !forDoctor
              ? const Color(0xFFFCD34D)
              : AppColors.border,
          width: waiting && !forDoctor ? 1.6 : 1,
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(adherenceIcon(kind), size: 17, color: color),
              const SizedBox(width: 6),
              Text(
                '${m['kind_label']}',
                style: TextStyle(color: color, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              Text(
                forDoctor ? '${m['sent']}' : '${m['doctor']}',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          if ('${m['medication']}'.isNotEmpty || intake != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                [
                  if ('${m['medication']}'.isNotEmpty) '${m['medication']}',
                  if (intake != null) 'prise du ${intake['planned']}',
                ].join(' · '),
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
            ),
          const SizedBox(height: 6),
          Text('${m['message']}', style: const TextStyle(height: 1.4)),
          if (!forDoctor)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${m['sent']}',
                style: const TextStyle(
                  color: AppColors.textHint,
                  fontSize: 11.5,
                ),
              ),
            ),
          if (replied)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: forDoctor
                          ? 'Réponse du patient · ${m['replied']}\n'
                          : 'Votre réponse · ${m['replied']}\n',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                    TextSpan(text: answer),
                  ],
                ),
                style: const TextStyle(color: AppColors.navy, height: 1.35),
              ),
            )
          else if (waiting && forDoctor)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Tag(
                'En attente de la réponse du patient',
                color: AppColors.warning,
                icon: Icons.schedule_rounded,
              ),
            ),
          if (!replied && onReply != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: waiting
                  ? FilledButton.icon(
                      onPressed: onReply,
                      icon: const Icon(Icons.reply_rounded, size: 18),
                      label: const Text('Répondre'),
                    )
                  : OutlinedButton.icon(
                      onPressed: onReply,
                      icon: const Icon(Icons.reply_rounded, size: 18),
                      label: const Text('Répondre'),
                    ),
            ),
        ],
      ),
    );
  }
}

/// Le patient répond : motif (pour une question) et texte libre.
Future<bool> replyToDoctor(
  BuildContext context,
  Map<String, dynamic> message,
  List<Map<String, dynamic>> reasons,
) async {
  final question = message['kind'] == 'question';
  final text = TextEditingController();
  String reason = '';
  final api = SessionScope.read(context).api;
  final ok = await showChatSheet<bool>(
    context,
    title: question ? 'Pourquoi ?' : 'Répondre',
    action: 'Envoyer',
    onAction: () async {
      if (question && reason.isEmpty && text.text.trim().isEmpty) {
        throw SheetError('Choisissez un motif ou écrivez quelques mots.');
      }
      if (!question && text.text.trim().isEmpty) {
        throw SheetError('Écrivez votre réponse.');
      }
      try {
        await api.post('patient/treatments/messages/${message['id']}/', {
          'reason': reason,
          'reply': text.text.trim(),
        });
      } on ApiException catch (e) {
        throw SheetError(e.message);
      }
      return true;
    },
    builder: (context, setSheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${message['message']}',
          style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 14),
        if (question) ...[
          const SheetLabel('Motif'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in reasons)
                ChoiceChip(
                  label: Text('${r['label']}'),
                  selected: reason == r['value'],
                  onSelected: (on) =>
                      setSheet(() => reason = on ? '${r['value']}' : ''),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        SheetField(
          question ? 'Précisions (facultatif)' : 'Votre message',
          text,
          hint: question
              ? 'Effet ressenti, difficulté…'
              : 'Votre message au médecin',
          lines: 3,
          maxLength: 1000,
        ),
      ],
    ),
  );
  text.dispose();
  if (ok == true && context.mounted) {
    showMessage(context, 'Réponse envoyée à votre médecin.');
  }
  return ok == true;
}

/// Le médecin écrit : relance, question ou recommandation.
Future<bool> writeToPatient(
  BuildContext context, {
  required int patientId,
  required String kind,
  required Map<String, dynamic> suggest,
  List<Map<String, dynamic>> schedules = const [],
  int? intakeId,
  int? scheduleId,
  String? subtitle,
  String? prefill,
}) async {
  final api = SessionScope.read(context).api;
  final text = TextEditingController(text: prefill ?? '${suggest[kind] ?? ''}');
  var currentKind = kind;
  int? schedule = scheduleId;
  final titles = {
    'advice': 'Recommandation',
    'reminder': 'Relancer',
    'question': 'Demander pourquoi',
  };
  final ok = await showChatSheet<bool>(
    context,
    title: titles[currentKind]!,
    action: 'Envoyer',
    onAction: () async {
      try {
        await api.post('doctor/adherence/$patientId/', {
          'kind': currentKind,
          'message': text.text.trim(),
          'intake_id': ?intakeId,
          'schedule_id': ?(intakeId == null ? schedule : null),
        });
      } on ApiException catch (e) {
        throw SheetError(e.message);
      }
      return true;
    },
    builder: (context, setSheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              subtitle,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
        if (intakeId == null) ...[
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'advice',
                label: Text('Conseil'),
                icon: Icon(Icons.medical_services_rounded, size: 16),
              ),
              ButtonSegment(
                value: 'reminder',
                label: Text('Relance'),
                icon: Icon(Icons.notifications_active_rounded, size: 16),
              ),
              ButtonSegment(
                value: 'question',
                label: Text('Question'),
                icon: Icon(Icons.help_rounded, size: 16),
              ),
            ],
            selected: {currentKind},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setSheet(() {
              final old = '${suggest[currentKind] ?? ''}';
              currentKind = v.first;
              if (text.text.trim().isEmpty || text.text == old) {
                text.text = '${suggest[currentKind] ?? ''}';
              }
            }),
          ),
          const SizedBox(height: 14),
          if (schedules.isNotEmpty)
            SheetSelect<int?>('Traitement concerné', schedule, [
              (null, 'Tous les traitements'),
              for (final s in schedules) (s['id'] as int, '${s['medication']}'),
            ], (v) => setSheet(() => schedule = v)),
        ],
        SheetField(
          'Message',
          text,
          lines: 4,
          maxLength: 1000,
          hint: 'Votre message au patient',
        ),
        const Text(
          'Le patient reçoit une notification (et un e-mail pour les relances et les questions).',
          style: TextStyle(color: AppColors.textHint, fontSize: 12),
        ),
      ],
    ),
  );
  text.dispose();
  if (ok == true && context.mounted) {
    showMessage(context, 'Message envoyé au patient.');
  }
  return ok == true;
}

/// Section « Messages de votre médecin » de l'écran Mes traitements.
class DoctorMessagesSection extends StatelessWidget {
  const DoctorMessagesSection({
    super.key,
    required this.messages,
    required this.reasons,
    required this.awaiting,
    required this.onChanged,
  });

  final List<Map<String, dynamic>> messages;
  final List<Map<String, dynamic>> reasons;
  final int awaiting;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Messages de votre médecin'),
        if (awaiting > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Tag(
              awaiting > 1
                  ? '$awaiting questions attendent votre réponse'
                  : 'Une question attend votre réponse',
              color: AppColors.warning,
              icon: Icons.help_rounded,
            ),
          ),
        for (final m in messages.take(10)) ...[
          AdherenceMessageCard(
            message: m,
            onReply: m['can_reply'] == true
                ? () async {
                    if (await replyToDoctor(context, m, reasons)) {
                      await onChanged();
                    }
                  }
                : null,
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
