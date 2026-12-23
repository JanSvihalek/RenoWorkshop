import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/features/akce/presentation/akce_providers.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/moje_prava.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';
import 'package:renoworkshop/src/features/zarizeni/domain/zarizeni.dart';

import '../helpers/fake_service_order_data_source.dart';

/// Admin › Zařízení v appce - povolit, zablokovat, pojmenovat jako na webu.
void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  late FakeServiceOrderDataSource zdroj;

  Future<void> spust(WidgetTester tester, {double sirka = 1180}) async {
    tester.view.physicalSize = Size(sirka, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    zdroj = FakeServiceOrderDataSource([buildOrderDto()])
      ..prava = MojePrava.vse;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nastaveniUlozisteProvider.overrideWithValue(
            PametoveNastaveni(const Nastaveni()),
          ),
          authRepositoryProvider.overrideWithValue(
            PlaceholderAuthRepository(
              ssoDelay: Duration.zero,
              biometricDelay: Duration.zero,
            ),
          ),
          serviceOrderDataSourceProvider.overrideWithValue(zdroj),
          dnesProvider.overrideWithValue(DateTime(2026, 12, 22)),
        ],
        child: const RenoWorkshopApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-aplikace')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('aplikace-admin')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin-zarizeni')));
    await tester.pumpAndSettle();
  }

  testWidgets('čekající zařízení jde povolit rovnou z řádku', (tester) async {
    await spust(tester);
    expect(find.textContaining('musí povolit admin'), findsOneWidget);
    await tester.tap(find.byKey(const Key('zarizeni-povolit-4')));
    await tester.pumpAndSettle();
    expect(zdroj.zarizeni.first.stav, StavZarizeni.povoleno);
    expect(find.byKey(const Key('zarizeni-povolit-4')), findsNothing);
  });

  testWidgets('zablokování se potvrzuje, tohle zařízení nejde', (tester) async {
    await spust(tester);
    expect(find.byKey(const Key('zarizeni-zablokovat-1')), findsNothing);

    Future<void> zablokuj(Finder odpoved) async {
      await tester.tap(find.byKey(const Key('zarizeni-zablokovat-2')));
      await tester.pumpAndSettle();
      await tester.tap(odpoved);
      await tester.pumpAndSettle();
    }

    await zablokuj(find.text('Ponechat'));
    expect(zdroj.zarizeni.last.stav, StavZarizeni.povoleno);
    await zablokuj(find.byKey(const Key('zarizeni-zablokovat-ano')));
    expect(zdroj.zarizeni.last.stav, StavZarizeni.blokovano);
    expect(find.text('Zablokováno'), findsOneWidget);
  });

  testWidgets('telefon: k tlačítkům se tabulka posune do strany', (
    tester,
  ) async {
    await spust(tester, sirka: 390);
    final povolit = find.byKey(const Key('zarizeni-povolit-4'));
    await tester.ensureVisible(povolit);
    await tester.pumpAndSettle();
    await tester.tap(povolit);
    await tester.pumpAndSettle();
    expect(zdroj.zarizeni.first.stav, StavZarizeni.povoleno);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pojmenování a hledání podle uživatele', (tester) async {
    await spust(tester);
    await tester.tap(find.byKey(const Key('zarizeni-pojmenovat-2')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('zarizeni-nazev')),
      'Telefon mistr',
    );
    await tester.tap(find.text('Uložit'));
    await tester.pumpAndSettle();
    expect(find.text('Telefon mistr'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('zarizeni-hledat')), 'dvorak');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('zarizeni-2')), findsOneWidget);
    expect(find.byKey(const Key('zarizeni-1')), findsNothing);
  });

  testWidgets('název počítače a adresa, hledá se i podle nich', (tester) async {
    await spust(tester);
    expect(find.text('PC-BRNO-12'), findsOneWidget);
    expect(
      find.text('č. 4 · Web · Chrome 131, Windows · 10.0.0.25'),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const Key('zarizeni-hledat')),
      '10.0.0.25',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('zarizeni-4')), findsOneWidget);
    expect(find.byKey(const Key('zarizeni-1')), findsNothing);
  });

  test('data ze služby', () {
    final prehled = PrehledZarizeni.fromJson({
      'enforced': false,
      'devices': [
        {
          'id': 7,
          'name': null,
          'client': 'aplikace',
          'description': 'iPad, iOS 18.1',
          'computer': null,
          'ip': '10.0.0.40',
          'status': 'blocked',
          'lastUser': {'email': 'eva@example.cz', 'name': null},
          'lastSeenAt': '2026-12-22T10:05:00',
          'current': false,
        },
        {'id': 8, 'status': 'neco-noveho'},
      ],
    });
    expect(prehled.vynucovat, isFalse);
    final [prvni, druhe] = prehled.zarizeni;
    expect(prvni.popisek, 'iPad, iOS 18.1');
    expect(prvni.ip, '10.0.0.40');
    expect(prvni.stav, StavZarizeni.blokovano);
    expect(prvni.posledniKdo, 'eva@example.cz');
    expect(prvni.naposledy, DateTime(2026, 12, 22, 10, 5));
    expect(druhe.stav, StavZarizeni.ceka);
    expect(druhe.popisek, 'Zařízení č. 8');
  });
}
