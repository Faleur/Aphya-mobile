import 'dart:convert';

import 'package:aphya/api/api_client.dart';
import 'package:aphya/api/cart.dart';
import 'package:aphya/api/device_info.dart';
import 'package:aphya/api/session.dart';
import 'package:aphya/utils/app_theme.dart';
import 'package:aphya/utils/responsive.dart';
import 'package:aphya/views/pharmacy/pharmacy_views.dart';
import 'package:aphya/views/pro/pro_home_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:responsive_framework/responsive_framework.dart';

/// Tableau de bord des professionnels : pastille des notifications, commandes
/// cliquables, poches de sang modifiables, pas de titre vide.
http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> _home(String role) => {
  'name': 'Pro',
  'role': role,
  'is_approved': true,
  'unread': 3,
  'stats': [
    {'label': 'Commandes à traiter', 'value': 1},
  ],
  'items_title': role == 'emergency' ? '' : 'Liste',
  'items': [
    if (role == 'pharmacy')
      {
        'title': 'Grace Ilunga',
        'subtitle': '3 500 CDF',
        'meta': '',
        'badge': 'Paiement à vérifier',
        'order_id': 7,
      },
  ],
  if (role == 'blood_bank')
    'blood': [
      {'type': 'A+', 'units': 4},
      {'type': 'O+', 'units': 12},
    ],
};

Future<Session> _session(
  String role,
  List<http.Request> sent, {
  http.Response Function(http.Request)? blood,
}) async {
  DeviceDescription.debugHeader = '{}';
  final store = MemoryTokenStore()
    ..values['aphya.access'] = 'a'
    ..values['aphya.refresh'] = 'r';
  final s = Session(
    api: ApiClient(
      store: store,
      httpClient: MockClient((r) async {
        sent.add(r);
        final path = r.url.path.replaceFirst('/api/mobile/', '');
        return switch (path) {
          'me/' => _json({'id': 1, 'role': role, 'is_approved': true}),
          'pro/home/' => _json(_home(role)),
          'pro/blood/' =>
            blood?.call(r) ?? _json({'detail': 'Stock mis à jour.'}),
          _ => _json({'detail': 'absent'}, 404),
        };
      }),
    ),
  );
  await s.restore();
  return s;
}

Widget _host(Session s) => SessionScope(
  session: s,
  child: CartScope(
    cart: Cart(persist: false),
    child: MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (_, w) => ResponsiveBreakpoints.builder(
        breakpoints: AppResponsive.breakpoints,
        child: w!,
      ),
      home: const ProHomeView(),
    ),
  ),
);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  setUp(() {});

  testWidgets('pastille des notifications non lues', (t) async {
    final s = await _session('doctor', []);
    await t.pumpWidget(_host(s));
    await _settle(t);
    expect(s.unread.value, 3);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('une commande à traiter s\'ouvre', (t) async {
    t.view.physicalSize = const Size(480, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s = await _session('pharmacy', []);
    await t.pumpWidget(_host(s));
    await _settle(t);
    expect(find.text('Paiement à vérifier'), findsOneWidget);
    await t.tap(find.text('Grace Ilunga'));
    await _settle(t);
    expect(find.byType(PharmacyOrderView), findsOneWidget);
  });

  testWidgets('urgences : pas de titre de liste vide', (t) async {
    final s = await _session('emergency', []);
    await t.pumpWidget(_host(s));
    await _settle(t);
    expect(find.text(''), findsNothing);
  });

  testWidgets('banque de sang : poches modifiées depuis l\'application', (
    t,
  ) async {
    t.view.physicalSize = const Size(480, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final sent = <http.Request>[];
    var refuse = true;
    final s = await _session(
      'blood_bank',
      sent,
      blood: (_) => refuse
          ? _json({'detail': 'Quantité invalide pour le groupe A+.'}, 400)
          : _json({'detail': 'Stock mis à jour.'}),
    );
    await t.pumpWidget(_host(s));
    await _settle(t);
    expect(find.textContaining('sur le site'), findsNothing);
    await t.tap(find.text('Mettre à jour les poches'));
    await _settle(t);
    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(2));
    await t.enterText(fields.first, '-2');
    await t.tap(find.text('Enregistrer le stock'));
    await t.pump();
    expect(find.text('De 0 à 9999'), findsOneWidget);
    await t.enterText(fields.first, '9');
    await t.tap(find.text('Enregistrer le stock'));
    await _settle(t);
    expect(find.text('Quantité invalide pour le groupe A+.'), findsOneWidget);
    refuse = false;
    await t.tap(find.text('Enregistrer le stock'));
    await _settle(t);
    final post = sent.lastWhere((r) => r.url.path.endsWith('pro/blood/'));
    expect(jsonDecode(post.body), {
      'units': {'A+': 9, 'O+': 12},
    });
    expect(find.text('Enregistrer le stock'), findsNothing);
  });
}
