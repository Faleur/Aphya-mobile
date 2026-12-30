import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/pro_shell.dart';
import '../../components/page.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../core/dossier_view.dart';
import '../messages/chat_view.dart';
import '../treatments/adherence_widgets.dart';

/// Médecin : « Suivi des prises » (site : /doctor/suivi/).
/// Patients sous traitement, les plus à risque d'abord.
class DoctorAdherenceView extends StatelessWidget {
  const DoctorAdherenceView({super.key});

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api;
    return Column(
      children: [
        const TabHeader('Suivi des prises', eyebrow: 'Espace médecin'),
        Expanded(child: _list(api)),
      ],
    );
  }

  Widget _list(ApiClient api) {
    return ApiLoader(
      load: () => api.get('doctor/adherence/'),
      builder: (context, data, reload) {
        final items = listOf(data['items']);
        final high = items.where((i) => i['risk'] == 'high').length;
        final waiting = items.fold<int>(0, (n, i) => n + (i['waiting'] as int));
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              const Text(
                'Relancez vos patients, demandez-leur pourquoi une prise a été '
                'manquée et laissez vos recommandations.',
                style: TextStyle(color: AppColors.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: _Kpi('Patients suivis', '${items.length}')),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Kpi(
                      'À surveiller',
                      '$high',
                      color: high > 0 ? AppColors.danger : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: _Kpi('Sans réponse', '$waiting')),
                ],
              ),
              const SizedBox(height: 14),
              if (items.isEmpty)
                const EmptyState(
                  icon: Icons.medication_outlined,
                  title: 'Aucun traitement suivi',
                  message:
                      'Fixez des heures de prise dans vos ordonnances : quand le '
                      'patient démarre son traitement, ses prises apparaissent ici.',
                ),
              for (final p in items) ...[
                AppCard(
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DoctorAdherencePatientView(
                          patientId: p['patient_id'] as int,
                          name: '${p['name']}',
                        ),
                      ),
                    );
                    await reload();
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${p['name']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15.5,
                              ),
                            ),
                          ),
                          Tag(
                            '${p['risk_label']}',
                            color: _riskColor(p['risk']),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${p['medications']}',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 14,
                        runSpacing: 4,
                        children: [
                          _Fact('7 jours', _rate(p['week'])),
                          _Fact('30 jours', _rate(p['month'])),
                          _Fact(
                            "Oublis d'affilée",
                            '${p['streak']}',
                            danger: (p['streak'] as int) >= 3,
                          ),
                        ],
                      ),
                      if ((p['new_replies'] as int) > 0 ||
                          (p['waiting'] as int) > 0) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          children: [
                            if ((p['new_replies'] as int) > 0)
                              Tag(
                                '${p['new_replies']} réponse(s)',
                                icon: Icons.reply_rounded,
                              ),
                            if ((p['waiting'] as int) > 0)
                              Tag(
                                '${p['waiting']} en attente',
                                color: AppColors.warning,
                                icon: Icons.schedule_rounded,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        );
      },
    );
  }
}

String _rate(dynamic r) {
  final m = (r as Map?)?.cast<String, dynamic>();
  if (m == null || m['rate'] == null) return '—';
  return '${m['rate']} % (${m['taken']}/${m['due']})';
}

Color _riskColor(dynamic risk) => switch (risk) {
  'high' => AppColors.danger,
  'medium' => AppColors.warning,
  _ => AppColors.success,
};

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, {this.color, this.sub});

  final String label;
  final String value;
  final String? sub;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color == null ? Colors.white : AppColors.dangerSoft,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: color == null ? AppColors.border : const Color(0xFFFECACA),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: color ?? AppColors.textPrimary,
          ),
        ),
        if (sub != null)
          Text(
            sub!,
            style: const TextStyle(color: AppColors.textHint, fontSize: 11.5),
          ),
      ],
    ),
  );
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value, {this.danger = false});

  final String label;
  final String value;
  final bool danger;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: '$label : '),
        TextSpan(
          text: value,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: danger ? AppColors.danger : AppColors.textPrimary,
          ),
        ),
      ],
    ),
    style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
  );
}

/// Détail d'un patient : observance, 14 jours, dernières prises (filtres),
/// « Demander pourquoi », « Relancer », recommandations et échanges.
class DoctorAdherencePatientView extends StatefulWidget {
  const DoctorAdherencePatientView({
    super.key,
    required this.patientId,
    required this.name,
  });

  final int patientId;
  final String name;

  @override
  State<DoctorAdherencePatientView> createState() =>
      _DoctorAdherencePatientViewState();
}

class _DoctorAdherencePatientViewState
    extends State<DoctorAdherencePatientView> {
  final _loader = GlobalKey<ApiLoaderState>();
  String _period = '30';
  String _status = '';

  Future<void> _reload() async => _loader.currentState?.reload();

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.name),
        actions: [
          IconButton(
            tooltip: 'Messagerie',
            icon: const Icon(Icons.chat_bubble_outline_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    ChatView(contactId: widget.patientId, name: widget.name),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Dossier médical',
            icon: const Icon(Icons.folder_shared_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => DossierView(patientId: widget.patientId),
              ),
            ),
          ),
        ],
      ),
      body: ApiLoader(
        key: _loader,
        load: () => api.get(
          'doctor/adherence/${widget.patientId}/',
          query: {'period': _period, 'status': _status},
        ),
        builder: (context, d, reload) {
          final info = (d['insights'] as Map).cast<String, dynamic>();
          final days = listOf(d['days']);
          final schedules = listOf(d['schedules']);
          final log = listOf(d['log']);
          final msgs = listOf(d['messages']);
          final suggest = (d['suggest'] as Map).cast<String, dynamic>();
          final streak = info['streak'] as int;
          final week = (info['week'] as Map).cast<String, dynamic>();
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
              children: [
                if (streak >= 3)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.dangerSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '$streak prises manquées d\'affilée. Demandez au patient '
                      'ce qui se passe : effet indésirable, rupture, oubli ?',
                      style: const TextStyle(color: AppColors.dangerText),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: _Kpi(
                        '7 jours',
                        week['rate'] == null ? '—' : '${week['rate']} %',
                        sub: '${week['taken']}/${week['due']} prises',
                        color: (week['rate'] != null && week['rate'] < 50)
                            ? AppColors.danger
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _Kpi(
                        "Oublis d'affilée",
                        '$streak',
                        color: streak >= 3 ? AppColors.danger : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _Kpi(
                        'Retard moyen',
                        info['avg_delay'] == null
                            ? '—'
                            : '${info['avg_delay']} min',
                      ),
                    ),
                  ],
                ),
                const SectionTitle('14 derniers jours'),
                AppCard(child: _Chart(days: days)),
                if (listOf(info['reasons']).isNotEmpty ||
                    listOf(info['missed_hours']).isNotEmpty) ...[
                  const SizedBox(height: 10),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (listOf(info['missed_hours']).isNotEmpty) ...[
                          const Text(
                            'Heures les plus oubliées',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final h in listOf(info['missed_hours']))
                                Tag(
                                  '${h['time']} · ${h['count']} fois',
                                  color: AppColors.danger,
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                        ],
                        if (listOf(info['reasons']).isNotEmpty) ...[
                          const Text(
                            'Motifs donnés par le patient',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final r in listOf(info['reasons']))
                                Tag('${r['label']} · ${r['count']}'),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (schedules.isNotEmpty) ...[
                  const SectionTitle('Traitements'),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (final (i, s) in schedules.indexed) ...[
                          if (i > 0) const Divider(height: 1, indent: 16),
                          ListTile(
                            title: Text(
                              '${s['medication']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              '${(s['times'] as List).join(', ')} · '
                              '${s['taken']}/${s['due']} prises · '
                              '${s['missed']} manquée(s)',
                            ),
                            trailing: Text(
                              s['rate'] == null ? '—' : '${s['rate']} %',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SectionTitle('Dernières prises'),
                FilterPills<String>(
                  options: const [
                    ('7', '7 jours'),
                    ('30', '30 jours'),
                    ('90', '3 mois'),
                    ('all', 'Tout'),
                  ],
                  value: _period,
                  onChanged: (v) {
                    setState(() => _period = v);
                    _reload();
                  },
                ),
                const SizedBox(height: 8),
                FilterPills<String>(
                  options: const [
                    ('', 'Toutes'),
                    ('not_taken', 'Manquées'),
                    ('taken', 'Prises'),
                  ],
                  value: _status,
                  onChanged: (v) {
                    setState(() => _status = v);
                    _reload();
                  },
                ),
                const SizedBox(height: 10),
                if (log.isEmpty)
                  const EmptyState(
                    icon: Icons.event_note_outlined,
                    title: 'Aucune prise pour ces critères',
                  )
                else
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (final (i, x) in log.indexed) ...[
                          if (i > 0) const Divider(height: 1, indent: 16),
                          _LogRow(
                            row: x,
                            onAsk: () async {
                              if (await writeToPatient(
                                context,
                                patientId: widget.patientId,
                                kind: 'question',
                                suggest: suggest,
                                intakeId: x['id'] as int,
                                subtitle:
                                    '${x['medication']} · ${x['planned']}',
                                prefill:
                                    'Bonjour, je vois que la prise de ${x['medication']} '
                                    'prévue le ${x['planned']} n\'a pas été faite. '
                                    'Pouvez-vous me dire pourquoi ? Cela m\'aide à '
                                    'adapter votre traitement.',
                              )) {
                                await reload();
                              }
                            },
                            onRemind: () async {
                              if (await writeToPatient(
                                context,
                                patientId: widget.patientId,
                                kind: 'reminder',
                                suggest: suggest,
                                scheduleId: x['schedule_id'] as int,
                                subtitle: '${x['medication']}',
                              )) {
                                await reload();
                              }
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                const SectionTitle('Échanges'),
                if (msgs.isEmpty)
                  const EmptyState(
                    icon: Icons.forum_outlined,
                    title: 'Aucun échange pour l\'instant',
                  )
                else
                  for (final m in msgs) ...[
                    AdherenceMessageCard(message: m, forDoctor: true),
                    const SizedBox(height: 10),
                  ],
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () async {
                    if (await writeToPatient(
                      context,
                      patientId: widget.patientId,
                      kind: 'advice',
                      suggest: suggest,
                      schedules: schedules,
                    )) {
                      await reload();
                    }
                  },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  icon: const Icon(Icons.edit_note_rounded),
                  label: const Text('Écrire'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({
    required this.row,
    required this.onAsk,
    required this.onRemind,
  });

  final Map<String, dynamic> row;
  final VoidCallback onAsk;
  final VoidCallback onRemind;

  @override
  Widget build(BuildContext context) {
    final status = '${row['status']}';
    final taken = status == 'taken';
    final q = (row['question'] as Map?)?.cast<String, dynamic>();
    final color = taken
        ? AppColors.success
        : status == 'skipped'
        ? AppColors.danger
        : AppColors.warning;
    final label = taken
        ? 'Prise à ${row['taken_at']}'
        : '${row['status_label']}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 84,
                child: Text(
                  '${row['planned']}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Expanded(child: Text('${row['medication']}')),
              Tag(label, color: color),
            ],
          ),
          if ((row['delay'] as int) > 60 ||
              '${row['note']}'.isNotEmpty ||
              q != null)
            Padding(
              padding: const EdgeInsets.only(left: 84, top: 4),
              child: Text(
                [
                  if ((row['delay'] as int) > 60)
                    '${row['delay']} min de retard',
                  if ('${row['note']}'.isNotEmpty) '${row['note']}',
                  if (q != null && q['awaiting'] == true)
                    'Question envoyée, en attente de réponse',
                  if (q != null &&
                      q['awaiting'] != true &&
                      '${q['answer']}'.isNotEmpty &&
                      '${q['answer']}' != '${row['note']}')
                    'Réponse : ${q['answer']}',
                ].join(' · '),
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
            ),
          if (!taken)
            Padding(
              padding: const EdgeInsets.only(left: 76, top: 4),
              child: Wrap(
                spacing: 0,
                children: [
                  if (q == null || q['awaiting'] != true)
                    TextButton.icon(
                      style: _compact,
                      onPressed: onAsk,
                      icon: const Icon(Icons.help_outline_rounded, size: 18),
                      label: const Text('Demander pourquoi'),
                    ),
                  TextButton.icon(
                    style: _compact,
                    onPressed: onRemind,
                    icon: const Icon(
                      Icons.notifications_active_outlined,
                      size: 18,
                    ),
                    label: const Text('Relancer'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

final _compact = TextButton.styleFrom(
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 6),
  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
);

class _Chart extends StatelessWidget {
  const _Chart({required this.days});

  final List<Map<String, dynamic>> days;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 110,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final d in days)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Tooltip(
                    message: '${d['label']} : ${d['taken']}/${d['due']}',
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          _seg(d, 'missed', const Color(0xFFFCA5A5)),
                          _seg(d, 'taken', AppColors.primary),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          for (final (i, d) in days.indexed)
            Expanded(
              child: Text(
                i.isEven ? '${d['label']}'.substring(0, 2) : '',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10, color: AppColors.textHint),
              ),
            ),
        ],
      ),
      const SizedBox(height: 6),
      const Row(
        children: [
          _Legend(AppColors.primary, 'Prises'),
          SizedBox(width: 14),
          _Legend(Color(0xFFFCA5A5), 'Manquées'),
        ],
      ),
    ],
  );

  Widget _seg(Map<String, dynamic> d, String key, Color color) {
    final due = d['due'] as int;
    if (due == 0 || (d[key] as int) == 0) return const SizedBox.shrink();
    return SizedBox(
      width: double.infinity,
      height: 110 * (d[key] as int) / due,
      child: ColoredBox(color: color),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 5),
      Text(
        label,
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
    ],
  );
}
