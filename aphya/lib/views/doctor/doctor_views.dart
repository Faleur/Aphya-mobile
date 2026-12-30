import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/aphya_logo.dart';
import '../../components/dynamic_form.dart';
import '../../components/pro_shell.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../core/dossier_view.dart';
import '../messages/care_link_views.dart';
import '../messages/messages_view.dart';
import '../pro/pro_home_view.dart';
import 'adherence_views.dart';
import '../../utils/altgr_input.dart';

/// Espace médecin : accueil, ordonnances, patients, messages.
class DoctorShell extends StatelessWidget {
  const DoctorShell({super.key});

  @override
  Widget build(BuildContext context) => const ProShell(
    raised: {1},
    tabs: [
      (
        icon: Icons.home_outlined,
        selected: Icons.home_rounded,
        label: 'Accueil',
        page: ProHomeView(),
      ),
      (
        icon: Icons.description_outlined,
        selected: Icons.description_rounded,
        label: 'Ordonnances',
        page: DoctorPrescriptionsView(),
      ),
      (
        icon: Icons.groups_outlined,
        selected: Icons.groups_rounded,
        label: 'Patients',
        page: DoctorPatientsView(),
      ),
      (
        icon: Icons.medication_outlined,
        selected: Icons.medication_rounded,
        label: 'Suivi',
        page: DoctorAdherenceView(),
      ),
      (
        icon: Icons.forum_outlined,
        selected: Icons.forum_rounded,
        label: 'Messages',
        page: MessagesView(embedded: true),
      ),
    ],
  );
}

Color rxColor(String status) => switch (status) {
  'served' => AppColors.success,
  'partial' => AppColors.warning,
  'cancelled' => AppColors.danger,
  _ => AppColors.primary,
};

class DoctorPrescriptionsView extends StatefulWidget {
  const DoctorPrescriptionsView({super.key});

  @override
  State<DoctorPrescriptionsView> createState() =>
      _DoctorPrescriptionsViewState();
}

class _DoctorPrescriptionsViewState extends State<DoctorPrescriptionsView> {
  final _loader = GlobalKey<ApiLoaderState>();

  Future<void> _cancel(String code) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text("Annuler l'ordonnance"),
        content: TextField(
          controller: reason,
          maxLength: 255,
          decoration: const InputDecoration(
            labelText: 'Motif (communiqué au patient)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Retour'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Annuler l’ordonnance'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final res = await SessionScope.read(
        context,
      ).api.post('doctor/prescriptions/$code/cancel/', {'reason': reason.text});
      if (mounted) showMessage(context, res['detail'] as String);
      _loader.currentState?.reload();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final created = await Navigator.of(context).push<bool>(
            MaterialPageRoute(builder: (_) => const NewPrescriptionView()),
          );
          if (created == true) _loader.currentState?.reload();
        },
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle ordonnance'),
      ),
      body: ApiLoader(
        key: _loader,
        load: () => api.get('doctor/prescriptions/'),
        builder: (context, data, reload) {
          final items = listOf(data['items']);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            children: [
              const TabHeader(
                'Ordonnances',
                eyebrow: 'Espace médecin',
                padded: false,
              ),
              if (items.isEmpty)
                const EmptyState(
                  icon: Icons.description_outlined,
                  title: 'Aucune ordonnance',
                  message:
                      'Vos ordonnances APHYA apparaîtront ici, avec leur statut en pharmacie.',
                ),
              for (final rx in items) ...[
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              rx['patient'] as String,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15.5,
                              ),
                            ),
                          ),
                          Text(
                            rx['date'] as String,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      StatusDot(
                        rx['status_label'] as String,
                        color: rxColor(rx['status'] as String),
                      ),
                      const SizedBox(height: 8),
                      for (final i in listOf(rx['items']))
                        Text(
                          '${i['name']}${(i['dosage'] as String).isEmpty ? '' : ' · ${i['dosage']}'}'
                          '  (${i['served']}/${i['prescribed']} servi)',
                        ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text(
                            'Code ${rx['code']}',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                          const Spacer(),
                          if (rx['is_open'] == true)
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.danger,
                              ),
                              onPressed: () => _cancel(rx['code'] as String),
                              child: const Text('Annuler'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ],
          );
        },
      ),
    );
  }
}

class DoctorPatientsView extends StatefulWidget {
  const DoctorPatientsView({super.key});

  @override
  State<DoctorPatientsView> createState() => _DoctorPatientsViewState();
}

class _DoctorPatientsViewState extends State<DoctorPatientsView> {
  final _loader = GlobalKey<ApiLoaderState>();
  String _q = '';
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api;
    return Column(
      children: [
        const TabHeader('Mes patients', eyebrow: 'Espace médecin'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () async {
                if (await addPatientDialog(context)) {
                  _loader.currentState?.reload();
                }
              },
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 19),
              label: const Text('Ajouter'),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Rechercher un patient',
            ),
            onChanged: (v) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 400), () {
                _q = v.trim();
                _loader.currentState?.reload();
              });
            },
          ),
        ),
        Expanded(
          child: ApiLoader(
            key: _loader,
            load: () => api.get(
              'doctor/patients/',
              query: {if (_q.isNotEmpty) 'q': _q},
            ),
            builder: (context, data, reload) {
              final items = listOf(data['items']);
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  if (items.isEmpty)
                    const EmptyState(
                      icon: Icons.groups_outlined,
                      title: 'Aucun patient',
                      message:
                          'Ajoutez un patient avec son téléphone complet ou son N° de dossier : il pourra vous écrire et vous pourrez lui prescrire.',
                    ),
                  for (final p in items) ...[
                    AppCard(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              DossierView(patientId: p['id'] as int),
                        ),
                      ),
                      child: Row(
                        children: [
                          InitialsAvatar(_initials(p['name'] as String)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p['name'] as String,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  [
                                    '${p['prescriptions']} ordonnance(s)',
                                    if ((p['last'] as String).isNotEmpty)
                                      'dernière le ${p['last']}',
                                  ].join(' · '),
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 12.5,
                                  ),
                                ),
                                if ((p['allergies'] as List).isNotEmpty)
                                  Text(
                                    'Allergies : ${(p['allergies'] as List).join(', ')}',
                                    style: const TextStyle(
                                      color: AppColors.danger,
                                      fontSize: 12.5,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            color: AppColors.textHint,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

String _initials(String name) {
  final parts = name.split(' ').where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  return parts.take(2).map((p) => p[0].toUpperCase()).join();
}

/// Une ligne de médicament dans l'ordonnance en cours de rédaction.
class _Item {
  final name = TextEditingController();
  final dosage = TextEditingController();
  final boxes = TextEditingController(text: '1');
  final times = TextEditingController(text: '08:00, 14:00, 20:00');
  final days = TextEditingController(text: '7');
  final instructions = TextEditingController();
  String frequency = '3';
  String meal = '';
  List<String> alerts = const [];
  List<String> suggestions = const [];

  Map<String, dynamic> toJson() => {
    'medication_name': name.text.trim(),
    'dosage': dosage.text.trim(),
    'boxes': boxes.text.trim(),
    'frequency': frequency,
    'dose_times': times.text.trim(),
    'duration_days': days.text.trim(),
    'meal_timing': meal,
    'instructions': instructions.text.trim(),
  };

  void dispose() {
    for (final c in [name, dosage, boxes, times, days, instructions]) {
      c.dispose();
    }
  }
}

/// Rédaction d'une ordonnance : patient APHYA (recherche) ou patient hors application,
/// médicaments avec horaires de prise, alerte allergie à confirmer comme sur le site.
class NewPrescriptionView extends StatefulWidget {
  const NewPrescriptionView({super.key});

  @override
  State<NewPrescriptionView> createState() => _NewPrescriptionViewState();
}

class _NewPrescriptionViewState extends State<NewPrescriptionView> {
  Map<String, dynamic>? _meta;
  Map<String, dynamic>? _patient;
  bool _external = false;
  final _search = TextEditingController();
  final _extName = TextEditingController();
  final _extPhone = TextEditingController();
  List<Map<String, dynamic>> _found = const [];
  final _items = [_Item()];
  String? _error;
  bool _busy = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    SessionScope.read(context).api
        .get('doctor/prescriptions/new/')
        .then(
          (m) => setState(() => _meta = m),
          onError: (Object e) =>
              setState(() => _error = e is ApiException ? e.message : '$e'),
        );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final i in _items) {
      i.dispose();
    }
    _search.dispose();
    _extName.dispose();
    _extPhone.dispose();
    super.dispose();
  }

  void _findPatients(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      if (q.trim().length == 1) return setState(() => _found = const []);
      try {
        final res = await SessionScope.read(
          context,
        ).api.get('doctor/patients/', query: {'scope': 'all', 'q': q.trim()});
        if (mounted) setState(() => _found = listOf(res['items']));
      } on ApiException catch (_) {}
    });
  }

  void _checkDrug(_Item item) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final res = await SessionScope.read(context).api.get(
          'doctor/drug-check/',
          query: {
            'q': item.name.text.trim(),
            if (_patient != null) 'patient': '${_patient!['id']}',
          },
        );
        if (!mounted) return;
        setState(() {
          item.suggestions = (res['suggestions'] as List).cast<String>();
          item.alerts = (res['alerts'] as List).cast<String>();
        });
      } on ApiException catch (_) {}
    });
  }

  Future<void> _submit({bool confirm = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = SessionScope.read(context).api;
    try {
      final res = await api.post('doctor/prescriptions/new/', {
        if (!_external && _patient != null) 'patient_id': _patient!['id'],
        if (_external) ...{
          'patient_name_ext': _extName.text.trim(),
          'patient_phone_ext': _extPhone.text.trim(),
        },
        'items': [for (final i in _items) i.toJson()],
        'confirm_allergy': confirm,
      });
      if (!mounted) return;
      final rx = res['prescription'] as Map<String, dynamic>;
      showMessage(context, 'Ordonnance ${rx['code']} créée.');
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.needsConfirmation) {
        final alerts = ((e.data['alerts'] as List?) ?? const []).cast<String>();
        final go = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Alerte allergie'),
            content: Text(alerts.join('\n')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Modifier'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.danger,
                ),
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Prescrire malgré tout'),
              ),
            ],
          ),
        );
        if (go == true) return _submit(confirm: true);
      } else {
        setState(() => _error = e.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _patientBlock() {
    if (_patient != null) {
      final allergies = (_patient!['allergies'] as List).cast<String>();
      return AppCard(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _patient!['name'] as String,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    [
                      _patient!['phone'],
                      _patient!['city'],
                    ].where((s) => (s as String).isNotEmpty).join(' · '),
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                  Text(
                    allergies.isNotEmpty
                        ? 'Allergies : ${allergies.join(', ')}'
                        : (_patient!['allergies_known'] == true
                              ? 'Aucune allergie'
                              : 'Allergies non renseignées'),
                    style: TextStyle(
                      color: allergies.isNotEmpty
                          ? AppColors.danger
                          : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => setState(() => _patient = null),
              child: const Text('Changer'),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Patient APHYA')),
            ButtonSegment(value: true, label: Text('Hors application')),
          ],
          selected: {_external},
          onSelectionChanged: (s) => setState(() => _external = s.first),
        ),
        const SizedBox(height: 10),
        if (_external) ...[
          TextField(
            controller: _extName,
            decoration: const InputDecoration(labelText: 'Nom du patient'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _extPhone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Téléphone (facultatif)',
            ),
          ),
        ] else ...[
          TextField(
            controller: _search,
            onChanged: _findPatients,
            onTap: () {
              if (_found.isEmpty) _findPatients(_search.text);
            },
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Mon patient (nom), téléphone complet ou N° APHYA-…',
            ),
          ),
          for (final p in _found)
            ListTile(
              title: Text(p['name'] as String),
              subtitle: Text(
                [
                  p['mine'] == true ? 'Mon patient' : 'Nouveau patient',
                  p['phone'],
                  p['city'],
                ].where((s) => (s as String).isNotEmpty).join(' · '),
              ),
              onTap: () => setState(() {
                _patient = p;
                _found = const [];
              }),
            ),
        ],
      ],
    );
  }

  Widget _itemCard(int n, _Item item) {
    final freqs = listOf(_meta!['frequencies']);
    final meals = listOf(_meta!['meal_timings']);
    final presets = (_meta!['presets'] as Map<String, dynamic>);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Médicament ${n + 1}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              if (_items.length > 1)
                IconButton(
                  tooltip: 'Retirer',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _items.removeAt(n).dispose()),
                ),
            ],
          ),
          TextField(
            controller: item.name,
            onChanged: (_) => _checkDrug(item),
            decoration: const InputDecoration(
              labelText: 'Médicament',
              hintText: 'Doliprane 500 mg',
            ),
          ),
          if (item.suggestions.isNotEmpty)
            Wrap(
              spacing: 6,
              children: [
                for (final s in item.suggestions.take(5))
                  ActionChip(
                    label: Text(s, style: const TextStyle(fontSize: 12)),
                    onPressed: () => setState(() {
                      item.name.text = s;
                      item.suggestions = const [];
                    }),
                  ),
              ],
            ),
          for (final a in item.alerts)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                a,
                style: const TextStyle(
                  color: AppColors.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: item.dosage,
                  decoration: const InputDecoration(
                    labelText: 'Dose par prise',
                    hintText: '1 comprimé',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: item.boxes,
                  inputFormatters: const [AsciiDigitsFormatter()],
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Boîtes'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: item.frequency,
            decoration: const InputDecoration(labelText: 'Prises par jour'),
            items: [
              for (final f in freqs)
                DropdownMenuItem(
                  value: f['value'] as String,
                  child: Text(f['label'] as String),
                ),
            ],
            onChanged: (v) => setState(() {
              item.frequency = v ?? '3';
              final preset = presets[item.frequency];
              if (preset is List) item.times.text = preset.join(', ');
            }),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: item.times,
            decoration: const InputDecoration(
              labelText: 'Heures de prise',
              hintText: '08:00, 14:00, 20:00',
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: item.days,
                  inputFormatters: const [AsciiDigitsFormatter()],
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Durée (jours, max ${_meta!['max_days']})',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: item.meal.isEmpty ? null : item.meal,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Moment'),
                  items: [
                    for (final m in meals)
                      DropdownMenuItem(
                        value: m['value'] as String,
                        child: Text(m['label'] as String),
                      ),
                  ],
                  onChanged: (v) => setState(() => item.meal = v ?? ''),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: item.instructions,
            decoration: const InputDecoration(
              labelText: 'Consignes (facultatif)',
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nouvelle ordonnance')),
      body: _meta == null
          ? Center(child: _error == null ? const AphyaLoader() : Text(_error!))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                const SectionTitle('Patient'),
                _patientBlock(),
                const SectionTitle('Médicaments'),
                for (final (n, item) in _items.indexed) ...[
                  _itemCard(n, item),
                  const SizedBox(height: 10),
                ],
                if (_items.length < 20)
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _items.add(_Item())),
                    icon: const Icon(Icons.add),
                    label: const Text('Médicament'),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  ErrorBox(_error!),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : () => _submit(),
                  child: Text(_busy ? 'Envoi…' : 'Envoyer'),
                ),
                const SizedBox(height: 8),
                const Text(
                  "Le patient APHYA est notifié. Il présente le code de l'ordonnance en pharmacie et peut lancer le suivi de ses prises.",
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
    );
  }
}
