import 'dart:convert';

import 'package:aphya/api/device_info.dart';
import 'package:aphya/api/api_client.dart';
import 'package:aphya/api/cart.dart';
import 'package:aphya/api/session.dart';
import 'package:aphya/main.dart';
import 'package:aphya/components/auth_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Faux serveur : seules la connexion et l'accueil patient répondent.
MockClient fakeServer(List<Map<String, dynamic>> logins) {
  http.Response json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  return MockClient((request) async {
    final path = request.url.path;
    if (path.endsWith('/login/')) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      logins.add(body);
      if (body['password'] == 'Code#2026') {
        return json({
          'step': 'two_factor',
          'challenge': 'signed-challenge',
          'detail': 'Un code de connexion vous a été envoyé par e-mail.',
        });
      }
      if (body['password'] != 'Bon#2026') {
        return json({'detail': 'Identifiant ou mot de passe incorrect.'}, 401);
      }
      if (body.containsKey('role') && body['role'] != 'patient') {
        return json({
          'detail':
              'Ce compte est un compte « Patient ». Choisissez ce profil.',
        }, 403);
      }
      return json({
        'access': 'a',
        'refresh': 'r',
        'user': {
          'id': 1,
          'role': 'patient',
          'name': 'Marie Lukusa',
          'first_name': 'Marie',
        },
      });
    }
    if (path.endsWith('/login/code/')) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      logins.add(body);
      if (body['code'] != '123456' || body['challenge'] != 'signed-challenge') {
        return json({'detail': 'Code incorrect.'}, 400);
      }
      return json({
        'access': 'a',
        'refresh': 'r',
        'user': {
          'id': 1,
          'role': 'patient',
          'name': 'Marie Lukusa',
          'first_name': 'Marie',
        },
      });
    }
    if (path.endsWith('/patient/home/')) {
      return json({
        'greeting': 'Bonjour',
        'first_name': 'Marie',
        'unread': 0,
        'due': [],
        'prescriptions': [],
        'dossier': {'percent': 100, 'missing': [], 'done': 7, 'total': 7},
      });
    }
    return json({'detail': 'Indisponible dans le test.'}, 503);
  });
}

void main() {
  DeviceDescription.debugHeader = '{"name":"Test","os":"","app":"Aphya"}';
  late List<Map<String, dynamic>> logins;

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    logins = [];
    final session = Session(
      api: ApiClient(httpClient: fakeServer(logins), store: MemoryTokenStore()),
    );
    await tester.pumpWidget(
      AphyaApp(session: session, cart: Cart(persist: false)),
    );
    await session.restore();
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder field(String key) => find.byKey(ValueKey(key));
  final password = find.byType(TextFormField).last;

  testWidgets('les champs vides sont signalés sans appel au serveur', (
    tester,
  ) async {
    await pumpApp(tester);
    await tapVisible(tester, find.text('Se connecter'));
    expect(find.text('Entrez votre numéro de téléphone'), findsOneWidget);
    expect(find.text('Entrez votre mot de passe'), findsOneWidget);
    expect(logins, isEmpty);

    await tester.enterText(field('phone'), '8100');
    await tapVisible(tester, find.text('Se connecter'));
    expect(
      find.text('Pour RD Congo (+243), le numéro a 9 chiffres'),
      findsOneWidget,
    );
  });

  testWidgets('le numéro est formaté, sans profil à choisir', (tester) async {
    await pumpApp(tester);
    await tester.enterText(field('phone'), '810009999');
    final phone = tester.widget<EditableText>(
      find.descendant(of: field('phone'), matching: find.byType(EditableText)),
    );
    expect(phone.controller.text, '81 000 99 99');

    expect(find.text('Professionnel'), findsNothing);
    await tester.enterText(password, 'Bon#2026');
    await tapVisible(tester, find.text('Se connecter'));

    expect(logins.single['identifier'], '+243810009999');
    expect(logins.single.containsKey('role'), isFalse);
    expect(find.text('Bonjour, Marie'), findsOneWidget);
  });

  testWidgets('un numéro collé avec son indicatif remplace +243', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.enterText(field('phone'), '+33 6 12 34 56 78');
    await tester.pump();
    await tester.pump();
    final phone = tester.widget<EditableText>(
      find.descendant(of: field('phone'), matching: find.byType(EditableText)),
    );
    expect(phone.controller.text, '612 345 678');
    expect(find.text('+33'), findsOneWidget);
    await tester.enterText(password, 'Bon#2026');
    await tapVisible(tester, find.text('Se connecter'));
    expect(logins.single['identifier'], '+33612345678');

    // Même numéro collé au format 00 : le 0 national est retiré.
    expect(PhoneCountry.split('00243 0812 345 678')?.$2, '0812345678');
  });

  testWidgets('une connexion réussie ouvre l\'accueil patient', (tester) async {
    await pumpApp(tester);
    await tester.enterText(field('phone'), '810009999');
    await tester.enterText(password, 'Faux');
    await tapVisible(tester, find.text('Se connecter'));
    expect(find.text('Identifiant ou mot de passe incorrect.'), findsOneWidget);

    await tester.enterText(password, 'Bon#2026');
    await tapVisible(tester, find.text('Se connecter'));
    expect(find.text('Bonjour, Marie'), findsOneWidget);
  });

  testWidgets('connexion par e-mail sur un petit téléphone', (tester) async {
    await pumpApp(tester, size: const Size(320, 640));
    await tapVisible(tester, find.text('Utiliser mon e-mail'));
    await tester.enterText(field('email'), 'marie@exemple.cd');
    await tester.enterText(password, 'Bon#2026');
    await tapVisible(tester, find.text('Se connecter'));

    expect(logins.single['identifier'], 'marie@exemple.cd');
    expect(find.text('Bonjour, Marie'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la double authentification demande le code reçu', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.enterText(field('phone'), '810009999');
    await tester.enterText(password, 'Code#2026');
    await tapVisible(tester, find.text('Se connecter'));
    expect(find.text('Code de connexion'), findsWidgets);

    // Le code est validé tout seul au 6e chiffre.
    await tester.enterText(field('code'), '000000');
    await tester.pumpAndSettle();
    expect(find.text('Code incorrect.'), findsOneWidget);

    await tester.enterText(field('code'), '123456');
    await tester.pumpAndSettle();
    expect(logins.last['challenge'], 'signed-challenge');
    expect(find.text('Bonjour, Marie'), findsOneWidget);
  });
}
