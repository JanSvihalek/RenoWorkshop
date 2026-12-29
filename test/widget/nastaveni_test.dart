import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/stav_serveru.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

import '../helpers/fake_service_order_data_source.dart';

void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  late FakeServiceOrderDataSource zdroj;
  late PametoveNastaveni uloziste;

  Future<void> spust(WidgetTester tester) async {
    zdroj = FakeServiceOrderDataSource([buildOrderDto(id: 'ZK-26-0001')]);
    uloziste = PametoveNastaveni();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            PlaceholderAuthRepository(
              ssoDelay: Duration.zero,
              biometricDelay: Duration.zero,
            ),
          ),
          serviceOrderDataSourceProvider.overrideWithValue(zdroj),
          nastaveniUlozisteProvider.overrideWithValue(uloziste),
          pouzivaApiProvider.overrideWithValue(true),
          verzeAplikaceProvider.overrideWith((ref) async => '1.2.0 (80)'),
        ],
        child: const RenoWorkshopApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();
  }

  Future<void> naNastaveni(WidgetTester tester) async {
    await tester.tap(find.text('Nastavení'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('nastaveni-stav-serveru')),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('u uživatele není role, zdroj dat je Helios, server připojen', (
    tester,
  ) async {
    await spust(tester);
    await naNastaveni(tester);

    expect(find.text('Mechanik'), findsNothing);
    expect(find.text('Helios Data'), findsOneWidget);
    expect(find.text('Připojeno'), findsOneWidget);
    expect(find.text('1.2.0 (80)'), findsOneWidget);
  });

  testWidgets('nedostupný server poradí wi-fi a klepnutím zkusí znovu', (
    tester,
  ) async {
    await spust(tester);
    // Bez služby by se nepřihlásil - vypadne až potom.
    zdroj.serverOdpovida = false;
    await naNastaveni(tester);

    expect(find.text('Nedostupný'), findsOneWidget);
    expect(find.textContaining('RenPriv, ISPA nebo ISPI'), findsOneWidget);

    zdroj.serverOdpovida = true;
    await tester.tap(find.byKey(const Key('nastaveni-stav-serveru')));
    await tester.pumpAndSettle();

    expect(find.text('Připojeno'), findsOneWidget);
    expect(find.textContaining('RenPriv'), findsNothing);
  });

  testWidgets('výpadek spojení se v nastavení ukáže sám', (tester) async {
    await spust(tester);
    await naNastaveni(tester);
    expect(find.text('Připojeno'), findsOneWidget);

    // Technik odejde z dosahu firemní wi-fi.
    zdroj.serverOdpovida = false;
    await tester.pump(kontrolaSpojeni + const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(find.text('Nedostupný'), findsOneWidget);
  });

  testWidgets('z nabídky u iniciál se jde do Nastavení', (tester) async {
    await spust(tester);
    await tester.tap(find.byKey(const Key('menu-uzivatele')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nastaveni-stav-serveru')), findsNothing);

    await tester.tap(find.byKey(const Key('ucet-nastaveni')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('nabidka-uctu')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const Key('nastaveni-stav-serveru')),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.byKey(const Key('nastaveni-stav-serveru')), findsOneWidget);
  });

  testWidgets('vzhled jde přepnout v Nastavení', (tester) async {
    await spust(tester);
    await tester.tap(find.text('Nastavení'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(RezimVzhledu.tmavy.label));
    await tester.pumpAndSettle();

    expect(uloziste.nacti().vzhled, RezimVzhledu.tmavy);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
  });

  testWidgets('SPZ bez spouště jde zapnout, výchozí je vypnuté', (
    tester,
  ) async {
    await spust(tester);
    await tester.tap(find.text('Nastavení'));
    await tester.pumpAndSettle();

    final prepinac = find.byKey(const Key('samo-rozpoznat-spz'));
    await tester.scrollUntilVisible(
      prepinac,
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('Rozpoznat SPZ bez spouště'), findsOneWidget);
    expect(uloziste.nacti().samoRozpoznatSpz, isFalse);

    await tester.tap(prepinac);
    await tester.pumpAndSettle();
    expect(uloziste.nacti().samoRozpoznatSpz, isTrue);
  });

  testWidgets('nový vzhled detailu je výchozí, vypíná se v Nastavení', (
    tester,
  ) async {
    await spust(tester);
    await tester.tap(find.text('Nastavení'));
    await tester.pumpAndSettle();

    final prepinac = find.byKey(const Key('novy-detail-prepinac'));
    await tester.scrollUntilVisible(
      prepinac,
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('Nový vzhled detailu zakázky'), findsOneWidget);
    expect(uloziste.nacti().novyDetail, isTrue);

    await tester.tap(prepinac);
    await tester.pumpAndSettle();
    expect(uloziste.nacti().novyDetail, isFalse);
    await tester.tap(prepinac);
    await tester.pumpAndSettle();
    expect(uloziste.nacti().novyDetail, isTrue);
  });
}
