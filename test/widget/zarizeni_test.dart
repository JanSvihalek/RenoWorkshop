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

  Future<void> spust(WidgetTester tester, {double sirka = 400}) async {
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
    await tester.tap(find.text('Admin').first);
    await tester.pumpAndSettle();
    // Na telefonu je záložka až za okrajem posouvací lišty.
    await tester.ensureVisible(find.byKey(const Key('admin-zarizeni')));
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
    await tester.tap(find.byKey(const Key('zarizeni-menu-1')));
    await tester.pumpAndSettle();
    expect(find.text('Zablokovat'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    Future<void> zablokuj(String odpoved) async {
      await tester.tap(find.byKey(const Key('zarizeni-menu-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zablokovat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(odpoved));
      await tester.pumpAndSettle();
    }

    await zablokuj('Ponechat');
    expect(zdroj.zarizeni.last.stav, StavZarizeni.povoleno);
    await zablokuj('Zablokovat');
    expect(zdroj.zarizeni.last.stav, StavZarizeni.blokovano);
    expect(find.text('Zablokováno'), findsOneWidget);
  });

  testWidgets('pojmenování a hledání podle uživatele', (tester) async {
    await spust(tester);
    await tester.tap(find.byKey(const Key('zarizeni-menu-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pojmenovat'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('zarizeni-nazev')),
      'Telefon mistr',
    );
    await tester.tap(find.text('Uložit'));
    await tester.pumpAndSettle();
    expect(find.text('Telefon mistr'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('zarizeni-hledat')), 'dvořák');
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
