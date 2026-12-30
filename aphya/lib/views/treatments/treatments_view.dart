import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/page.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import 'adherence_widgets.dart';

/// Mes traitements (site : patient/medications/) : prises du jour, rappels,
/// traitements en cours, arrêt, et démarrage du suivi d'une ordonnance.
class TreatmentsView extends StatelessWidget {
  const TreatmentsView({super.key});

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api;
    return AppPage(
      title: 'Mes traitements',
      body: ApiLoader(
        load: () => api.get('patient/treatments/'),
        builder: (context, data, reload) {
          final today = listOf(data['today']);
          final active = listOf(data['active']);
          final done = listOf(data['done']);
          final startable = listOf(data['startable']);
          final rate = data['rate'];
          return PageList(
            top: 4,
            children: [
              if (rate != null || active.isNotEmpty)
                _Summary(rate: rate, active: active.length),
              DoctorMessagesSection(
                messages: listOf(data['doctor_messages']),
                reasons: listOf(data['reasons']),
                awaiting: (data['awaiting'] ?? 0) as int,
                onChanged: reload,
              ),
              for (final rx in startable) ...[
                const SizedBox(height: 12),
                _StartCard(rx: rx, onDone: reload),
              ],
              SectionTitle("Aujourd'hui"),
              if (today.isEmpty)
                const EmptyState(
                  icon: Icons.event_available_rounded,
                  title: 'Aucune prise prévue',
                )
              else
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (i, t) in today.indexed) ...[
                        if (i > 0) const Divider(height: 1, indent: 72),
                        _IntakeRow(intake: t, onDone: reload),
                      ],
                    ],
                  ),
                ),
              const SectionTitle('Traitements en cours'),
              if (active.isEmpty)
                const EmptyState(
                  icon: Icons.medication_outlined,
                  title: 'Aucun traitement en cours',
                )
              else
                for (final s in active) ...[
                  _ScheduleCard(schedule: s, onChanged: reload),
                  const SizedBox(height: 12),
                ],
              if (done.isNotEmpty) ...[
                const SectionTitle('Terminés'),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (i, s) in done.indexed) ...[
                        if (i > 0) const Divider(height: 1, indent: 16),
                        ListTile(
                          title: Text(
                            s['medication'] as String,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            (s['stop_reason'] as String).isNotEmpty
                                ? 'Arrêté : ${s['stop_reason']}'
                                : '${s['start']} → ${s['end']}',
                          ),
                          trailing: Text(
                            '${s['done']}/${s['total']}',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.rate, required this.active});

  final Object? rate;
  final int active;

  @override
  Widget build(BuildContext context) => HeroCard(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
    child: Row(
      children: [
        SizedBox(
          width: 64,
          height: 64,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CircularProgressIndicator(
                value: rate is num ? (rate as num) / 100 : 0,
                strokeWidth: 6,
                backgroundColor: Colors.white24,
                color: Colors.white,
                strokeCap: StrokeCap.round,
              ),
              Center(
                child: Text(
                  rate is num ? '$rate%' : '—',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Prises respectées',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              Text(
                '$active traitement${active > 1 ? 's' : ''} en cours',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.8)),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _IntakeRow extends StatefulWidget {
  const _IntakeRow({required this.intake, required this.onDone});

  final Map<String, dynamic> intake;
  final Future<void> Function() onDone;

  @override
  State<_IntakeRow> createState() => _IntakeRowState();
}

class _IntakeRowState extends State<_IntakeRow> {
  bool _busy = false;

  Future<void> _record(String action) async {
    setState(() => _busy = true);
    try {
      final res = await SessionScope.read(context).api.post(
        'patient/treatments/${widget.intake['id']}/',
        {'action': action},
      );
      if (mounted) showMessage(context, res['message'] as String);
      await widget.onDone();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.intake;
    final status = t['status'] as String;
    final pending = status == 'pending';
    final color = switch (status) {
      'taken' => AppColors.success,
      'missed' => AppColors.danger,
      'skipped' => AppColors.textSecondary,
      _ => t['late'] == true ? AppColors.warning : AppColors.primary,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          Container(
            width: 46,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              t['time'] as String,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t['medication'] as String,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  pending
                      ? (t['dosage'] as String)
                      : t['status_label'] as String,
                  style: TextStyle(
                    color: pending ? AppColors.textSecondary : color,
                    fontSize: 12.5,
                    fontWeight: pending ? FontWeight.w500 : FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (pending) ...[
            IconButton(
              tooltip: 'Pas prise',
              onPressed: _busy ? null : () => _record('skipped'),
              icon: const Icon(
                Icons.close_rounded,
                color: AppColors.textSecondary,
              ),
            ),
            FilledButton(
              onPressed: _busy ? null : () => _record('taken'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: const Text('Prise'),
            ),
          ] else
            Icon(
              status == 'taken'
                  ? Icons.check_circle_rounded
                  : Icons.remove_circle_outline_rounded,
              color: color,
            ),
        ],
      ),
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({required this.schedule, required this.onChanged});

  final Map<String, dynamic> schedule;
  final Future<void> Function() onChanged;

  Future<void> _post(
    BuildContext context,
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await SessionScope.read(
        context,
      ).api.post('patient/treatments/schedule/${schedule['id']}/$path/', body);
      if (context.mounted) showMessage(context, res['detail'] as String);
      await onChanged();
    } on ApiException catch (e) {
      if (context.mounted) showMessage(context, e.message);
    }
  }

  Future<void> _stop(BuildContext context) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Arrêter ${schedule['medication']} ?'),
        content: TextField(
          controller: reason,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Pourquoi ? (votre médecin est informé)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Arrêter'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await _post(context, 'stop', {'reason': reason.text});
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = schedule;
    final reminders = s['reminders'] == true;
    final times = (s['times'] as List? ?? const []).cast<String>();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const IconTile(Icons.medication_rounded, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s['medication'] as String,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                      ),
                    ),
                    Text(
                      [
                        s['dosage'],
                        if ((s['doctor'] as String).isNotEmpty) s['doctor'],
                      ].join(' · '),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (reminders)
                const Tag(
                  'Rappels',
                  icon: Icons.notifications_active_rounded,
                  color: AppColors.success,
                ),
            ],
          ),
          if (times.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in times) Tag(t, icon: Icons.schedule_rounded),
              ],
            ),
          ],
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ((s['progress'] as num?) ?? 0) / 100,
              minHeight: 7,
              backgroundColor: AppColors.surfaceMuted,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                '${s['done']} / ${s['total']} prises',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if ((s['next'] as String).isNotEmpty)
                Text(
                  'Prochaine : ${s['next']}',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () =>
                      _post(context, 'reminders', {'enabled': !reminders}),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 42),
                  ),
                  icon: Icon(
                    reminders
                        ? Icons.notifications_off_outlined
                        : Icons.notifications_active_outlined,
                    size: 18,
                  ),
                  label: Text(reminders ? 'Couper' : 'Rappels'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: 'Arrêter le traitement',
                onPressed: () => _stop(context),
                style: IconButton.styleFrom(
                  side: const BorderSide(color: AppColors.border),
                  minimumSize: const Size(42, 42),
                ),
                icon: const Icon(
                  Icons.stop_circle_outlined,
                  color: AppColors.danger,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ordonnance avec horaires : démarrer le suivi (rappels à chaque prise).
class _StartCard extends StatelessWidget {
  const _StartCard({required this.rx, required this.onDone});

  final Map<String, dynamic> rx;
  final Future<void> Function() onDone;

  Future<void> _start(BuildContext context) async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      helpText: 'Début du traitement',
      initialDate: now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 30)),
    );
    if (day == null || !context.mounted) return;
    try {
      final res = await SessionScope.read(context).api.post(
        'patient/treatments/start/${rx['code']}/',
        {'start_date': day.toIso8601String().substring(0, 10)},
      );
      if (context.mounted) showMessage(context, res['detail'] as String);
      await onDone();
    } on ApiException catch (e) {
      if (context.mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = listOf(rx['items']);
    return AppCard(
      color: AppColors.primarySoft,
      borderColor: AppColors.primaryLine,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ordonnance de ${rx['doctor']}',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            items.map((i) => i['name']).join(', '),
            style: const TextStyle(color: AppColors.textBody, fontSize: 13),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () => _start(context),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Démarrer le suivi'),
          ),
        ],
      ),
    );
  }
}
