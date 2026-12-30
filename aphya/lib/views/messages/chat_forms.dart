import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import 'chat_common.dart';

/// Envoie un message ; renvoie la réponse du serveur ou lève une erreur.
typedef ChatSend =
    Future<Map<String, dynamic>> Function(
      String kind,
      Map<String, dynamic> body,
    );

Future<T> _guard<T>(Future<T> Function() run) async {
  try {
    return await run();
  } on ApiException catch (e) {
    throw SheetError(e.message);
  }
}

Future<void> contactForm(BuildContext context, ChatSend send) {
  final name = TextEditingController();
  final phone = TextEditingController();
  final note = TextEditingController();
  return showChatSheet(
    context,
    title: 'Partager un contact',
    action: 'Envoyer',
    onAction: () => _guard(
      () => send('contact', {
        'data': {'name': name.text, 'phone': phone.text, 'note': note.text},
      }),
    ),
    builder: (_, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetHero(
          Icons.contact_phone_rounded,
          'Partagez le numéro d\'un proche, d\'un laboratoire ou d\'un soignant.',
        ),
        SheetField('Nom', name, hint: 'Prénom et nom', maxLength: 120),
        SheetField(
          'Numéro de téléphone',
          phone,
          hint: '+243…',
          keyboard: TextInputType.phone,
          maxLength: 30,
        ),
        SheetField(
          'Précision (facultatif)',
          note,
          hint: 'Ex. : infirmier, laboratoire…',
          maxLength: 120,
        ),
      ],
    ),
  );
}

Future<void> dossierForm(BuildContext context, ChatSend send) {
  final msg = TextEditingController();
  return showChatSheet(
    context,
    title: 'Partager mon dossier',
    action: 'Partager',
    onAction: () => _guard(() => send('dossier', {'message': msg.text})),
    builder: (_, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetHero(
          Icons.medical_information_rounded,
          'Votre médecin recevra un résumé : âge, groupe sanguin, allergies, maladies chroniques et traitements.',
          color: AppColors.danger,
        ),
        SheetField('Message (facultatif)', msg, lines: 2, maxLength: 500),
      ],
    ),
  );
}

Future<void> prescriptionForm(
  BuildContext context,
  ChatSend send,
  List<Map<String, dynamic>> prescriptions,
) {
  if (prescriptions.isEmpty) {
    showMessage(context, 'Aucune ordonnance entre vous.');
    return Future.value();
  }
  var code = prescriptions.first['code'] as String;
  return showChatSheet(
    context,
    title: 'Partager une ordonnance',
    action: 'Envoyer',
    onAction: () => _guard(
      () => send('prescription', {
        'data': {'code': code},
      }),
    ),
    builder: (_, setSheet) => SheetSelect<String>('Ordonnance', code, [
      for (final p in prescriptions)
        (p['code'] as String, p['label'] as String),
    ], (v) => setSheet(() => code = v ?? code)),
  );
}

Future<void> pollForm(BuildContext context, ChatSend send) {
  final question = TextEditingController();
  final options = [
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
  ];
  var multiple = false;
  return showChatSheet(
    context,
    title: 'Créer un sondage',
    action: 'Envoyer',
    onAction: () => _guard(
      () => send('poll', {
        'data': {
          'question': question.text,
          'options': [
            for (final o in options)
              if (o.text.trim().isNotEmpty) o.text.trim(),
          ],
          'multiple': multiple,
        },
      }),
    ),
    builder: (_, setSheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetField('Question', question, hint: 'Posez une question'),
        const SheetLabel('Options'),
        for (final (i, o) in options.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: o,
              maxLength: 100,
              decoration: sheetInput('Option ${i + 1}'),
            ),
          ),
        if (options.length < 12)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  setSheet(() => options.add(TextEditingController())),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Ajouter une option'),
            ),
          ),
        SheetSwitch(
          'Autoriser plusieurs réponses',
          multiple,
          (v) => setSheet(() => multiple = v),
        ),
      ],
    ),
  );
}

Future<void> eventForm(
  BuildContext context,
  ChatSend send,
  Map<String, dynamic> meta,
  String contactName,
) {
  final title = TextEditingController();
  final description = TextEditingController();
  final place = TextEditingController();
  final soon = DateTime.now().add(const Duration(hours: 2));
  var day = DateTime(soon.year, soon.month, soon.day);
  var start = TimeOfDay(hour: soon.hour, minute: 0);
  TimeOfDay? end;
  var kind = 'consultation';
  var video = false;
  var reminder = 1440;
  String two(int n) => n.toString().padLeft(2, '0');
  String iso(TimeOfDay t) =>
      '${day.year}-${two(day.month)}-${two(day.day)}T${two(t.hour)}:${two(t.minute)}';
  final kinds = [
    for (final k in listOf(meta['event_kinds']))
      (k['value'] as String, k['label'] as String),
  ];
  final reminders = [
    for (final r in listOf(meta['reminders']))
      (r['value'] as int, r['label'] as String),
  ];
  return showChatSheet(
    context,
    title: 'Créer un événement',
    action: 'Envoyer',
    onAction: () => _guard(
      () => send('event', {
        'data': {
          'kind': kind,
          'title': title.text,
          'description': description.text,
          'start': iso(start),
          'end': end == null ? '' : iso(end!),
          'place': place.text,
          'video': video,
          'reminder': reminder,
        },
      }),
    ),
    builder: (ctx, setSheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetSelect<String>(
          'Type',
          kind,
          kinds,
          (v) => setSheet(() => kind = v ?? kind),
        ),
        SheetField(
          "Nom de l'événement",
          title,
          hint: 'Ex. : Consultation de suivi',
          maxLength: 120,
        ),
        SheetField(
          'Description (facultatif)',
          description,
          lines: 2,
          maxLength: 500,
        ),
        const SheetLabel('Commence'),
        Row(
          children: [
            Expanded(
              child: _PickBox(
                '${two(day.day)}/${two(day.month)}/${day.year}',
                Icons.calendar_today_rounded,
                () async {
                  final now = DateTime.now();
                  final d = await showDatePicker(
                    context: ctx,
                    initialDate: day,
                    firstDate: DateTime(now.year, now.month, now.day),
                    lastDate: now.add(const Duration(days: 365)),
                  );
                  if (d != null) setSheet(() => day = d);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PickBox(
                start.format(ctx),
                Icons.schedule_rounded,
                () async {
                  final t = await showTimePicker(
                    context: ctx,
                    initialTime: start,
                  );
                  if (t != null) setSheet(() => start = t);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SheetSwitch("Inclure l'heure de fin", end != null, (v) {
          setSheet(
            () => end = v
                ? TimeOfDay(hour: (start.hour + 1) % 24, minute: start.minute)
                : null,
          );
        }),
        if (end != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _PickBox(
              'Fin : ${end!.format(ctx)}',
              Icons.schedule_rounded,
              () async {
                final t = await showTimePicker(context: ctx, initialTime: end!);
                if (t != null) setSheet(() => end = t);
              },
            ),
          ),
        SheetField(
          'Lieu (facultatif)',
          place,
          hint: 'Cabinet, hôpital…',
          maxLength: 200,
        ),
        SheetSwitch(
          "Lien d'appel vidéo APHYA",
          video,
          (v) => setSheet(() => video = v),
        ),
        SheetSelect<int>(
          'Rappel',
          reminder,
          reminders,
          (v) => setSheet(() => reminder = v ?? reminder),
        ),
        Text(
          'Vous et $contactName recevrez une notification de rappel.',
          style: const TextStyle(
            fontSize: 12.5,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    ),
  );
}

/// Demande de consultation à un médecin : il accepte ou refuse dans la messagerie.
/// Renvoie la réponse du serveur si la demande est partie.
Future<Map<String, dynamic>?> consultationForm(
  BuildContext context,
  ChatSend send, {
  required String doctor,
  String place = '',
}) {
  final reason = TextEditingController();
  final now = DateTime.now();
  var day = DateTime(now.year, now.month, now.day + 1);
  var time = const TimeOfDay(hour: 9, minute: 0);
  var kind = 'consultation';
  String two(int n) => n.toString().padLeft(2, '0');
  return showChatSheet<Map<String, dynamic>>(
    context,
    title: 'Consultation',
    action: 'Envoyer',
    onAction: () {
      if (reason.text.trim().isEmpty) {
        throw SheetError('Écrivez le motif de la consultation.');
      }
      final video = kind == 'teleconsultation';
      return _guard(
        () => send('event', {
          'data': {
            'kind': kind,
            'title': 'Demande de consultation',
            'description': reason.text,
            'start':
                '${day.year}-${two(day.month)}-${two(day.day)}T${two(time.hour)}:${two(time.minute)}',
            'place': video ? '' : place,
            'video': video,
            'reminder': 1440,
          },
        }),
      );
    },
    builder: (ctx, setSheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(
            doctor,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ),
        SheetSelect<String>('Où', kind, const [
          ('consultation', 'Au cabinet'),
          ('teleconsultation', 'En vidéo'),
        ], (v) => setSheet(() => kind = v ?? kind)),
        SheetField(
          'Motif',
          reason,
          hint: 'Ex. : fièvre depuis deux jours',
          lines: 3,
          maxLength: 500,
        ),
        const SheetLabel('Date et heure'),
        Row(
          children: [
            Expanded(
              child: _PickBox(
                '${two(day.day)}/${two(day.month)}/${day.year}',
                Icons.calendar_today_rounded,
                () async {
                  final d = await showDatePicker(
                    context: ctx,
                    initialDate: day,
                    firstDate: DateTime(now.year, now.month, now.day),
                    lastDate: now.add(const Duration(days: 365)),
                  );
                  if (d != null) setSheet(() => day = d);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PickBox(
                time.format(ctx),
                Icons.schedule_rounded,
                () async {
                  final t = await showTimePicker(
                    context: ctx,
                    initialTime: time,
                  );
                  if (t != null) setSheet(() => time = t);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          "Le médecin accepte ou refuse. En cas d'urgence, appelez les secours.",
          style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
        ),
      ],
    ),
  );
}

class _PickBox extends StatelessWidget {
  const _PickBox(this.text, this.icon, this.onTap);

  final String text;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(14),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    ),
  );
}

Future<void> locationForm(BuildContext context, ChatSend send) async {
  Position pos;
  try {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      if (context.mounted) {
        showMessage(
          context,
          "Autorisez l'accès à la position pour la partager.",
        );
      }
      return;
    }
    if (context.mounted) showMessage(context, 'Recherche de votre position…');
    pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
  } catch (_) {
    if (context.mounted) {
      showMessage(context, 'Position indisponible. Activez la localisation.');
    }
    return;
  }
  if (!context.mounted) return;
  final label = TextEditingController();
  final lat = pos.latitude.toStringAsFixed(6);
  final lng = pos.longitude.toStringAsFixed(6);
  await showChatSheet(
    context,
    title: 'Envoyer ma position',
    action: 'Envoyer',
    onAction: () => _guard(
      () => send('location', {
        'data': {'lat': lat, 'lng': lng, 'label': label.text},
      }),
    ),
    builder: (_, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHero(
          Icons.location_on_rounded,
          '$lat, $lng (précision ${pos.accuracy.round()} m)',
          color: AppColors.success,
        ),
        SheetField(
          'Nom du lieu (facultatif)',
          label,
          hint: 'Ex. : Domicile, Clinique…',
          maxLength: 120,
        ),
      ],
    ),
  );
}

/// Demande de paiement : montant, motif et compte de réception.
Future<void> paymentForm(
  BuildContext context,
  ChatSend send,
  Map<String, dynamic> meta,
) async {
  var accounts = listOf(meta['accounts']);
  if (accounts.isEmpty) {
    final added = await addAccountFlow(
      context,
      (meta['providers'] as List? ?? const []).cast<String>(),
    );
    if (added == null || !context.mounted) return;
    accounts = added;
    meta['accounts'] = added;
  }
  final amount = TextEditingController();
  final reason = TextEditingController();
  var currency = 'CDF';
  var account = accounts.first['id'] as int;
  await showChatSheet(
    context,
    title: 'Demande de paiement',
    action: 'Envoyer',
    onAction: () => _guard(
      () => send('payment', {
        'data': {
          'amount': amount.text.replaceAll(' ', ''),
          'currency': currency,
          'reason': reason.text,
          'account_id': account,
        },
      }),
    ),
    builder: (ctx, setSheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: SheetField(
                'Montant',
                amount,
                hint: '0',
                keyboard: const TextInputType.numberWithOptions(decimal: true),
                maxLength: 12,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: SheetSelect<String>('Devise', currency, const [
                ('CDF', 'CDF'),
                ('USD', 'USD'),
              ], (v) => setSheet(() => currency = v ?? currency)),
            ),
          ],
        ),
        SheetField(
          'Motif',
          reason,
          hint: 'Ex. : Consultation du 12/01',
          maxLength: 200,
        ),
        SheetSelect<int>('Recevoir sur', account, [
          for (final a in accounts)
            (a['id'] as int, '${a['provider']} · ${a['number']}'),
        ], (v) => setSheet(() => account = v ?? account)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () async {
              final list = await addAccountFlow(
                ctx,
                (meta['providers'] as List? ?? const []).cast<String>(),
              );
              if (list != null) {
                setSheet(() {
                  accounts
                    ..clear()
                    ..addAll(list);
                  account = list.first['id'] as int;
                  meta['accounts'] = list;
                });
              }
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Ajouter un compte'),
          ),
        ),
      ],
    ),
  );
}

/// « Ajouter un compte de paiement » : bancaire ou argent mobile. Renvoie la liste à jour.
Future<List<Map<String, dynamic>>?> addAccountFlow(
  BuildContext context,
  List<String> providers,
) async {
  final kind = await showChatSheet<String>(
    context,
    title: 'Ajouter un compte de paiement',
    builder: (ctx, _) => Column(
      children: [
        SheetChoice(
          Icons.account_balance_rounded,
          'Compte bancaire',
          onTap: () => Navigator.of(ctx).pop('bank'),
        ),
        SheetChoice(
          Icons.phone_android_rounded,
          'Argent mobile',
          onTap: () => Navigator.of(ctx).pop('mobile'),
        ),
      ],
    ),
  );
  if ((kind != 'bank' && kind != 'mobile') || !context.mounted) return null;
  final bank = kind == 'bank';
  final provider = TextEditingController();
  final number = TextEditingController();
  final holder = TextEditingController();
  var chosen = providers.isEmpty ? '' : providers.first;
  List<Map<String, dynamic>>? result;
  final api = SessionScope.read(context).api;
  await showChatSheet(
    context,
    title: bank ? 'Ajouter un compte bancaire' : 'Argent mobile',
    action: 'Ajouter',
    onAction: () => _guard(() async {
      final data = await api.post('messages/accounts/', {
        'kind': kind,
        'provider': bank ? provider.text : chosen,
        'number': number.text,
        'holder': holder.text,
      });
      result = listOf(data['items']);
      return data;
    }),
    builder: (_, setSheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHero(
          bank ? Icons.account_balance_rounded : Icons.phone_android_rounded,
          'Ajoutez des informations de paiement pour pouvoir les partager rapidement dans vos discussions. Elles sont chiffrées sur nos serveurs.',
          color: AppColors.success,
        ),
        if (bank)
          SheetField(
            'Banque',
            provider,
            hint: 'Ex. : Rawbank, Equity BCDC…',
            maxLength: 60,
          )
        else
          SheetSelect<String>('Prestataire de paiement mobile', chosen, [
            for (final p in providers) (p, p),
          ], (v) => setSheet(() => chosen = v ?? chosen)),
        SheetField(
          bank ? 'RIB' : 'Numéro de téléphone',
          number,
          hint: bank ? 'RIB' : '+243…',
          keyboard: bank ? null : TextInputType.phone,
          maxLength: 40,
        ),
        SheetField(
          'Nom complet associé au compte',
          holder,
          hint: 'Prénom et nom',
          maxLength: 120,
        ),
      ],
    ),
  );
  return result;
}

Future<String?> askText(
  BuildContext context,
  String title, {
  String initial = '',
  String action = 'OK',
  String? hint,
  bool optional = false,
}) async {
  final c = TextEditingController(text: initial);
  final r = await showChatSheet<Object>(
    context,
    title: title,
    action: action,
    onAction: () async {
      if (!optional && c.text.trim().isEmpty) {
        throw SheetError('Ce champ est obligatoire.');
      }
      return c.text.trim();
    },
    builder: (_, _) => TextField(
      controller: c,
      autofocus: true,
      minLines: 2,
      maxLines: 5,
      maxLength: 1000,
      textCapitalization: TextCapitalization.sentences,
      decoration: sheetInput(hint),
    ),
  );
  return r is String ? r : null;
}
