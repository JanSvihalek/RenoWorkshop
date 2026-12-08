import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/orders/presentation/screens/order_detail_screen.dart';
import 'package:renoworkshop/src/features/orders/presentation/screens/orders_list_screen.dart';
import 'package:renoworkshop/src/features/orders/presentation/screens/rozdelene_zakazky_screen.dart';
import 'package:renoworkshop/src/features/orders/presentation/widgets/order_card.dart';
import 'package:renoworkshop/src/features/orders/presentation/widgets/tabulka_zakazek.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

import '../helpers/fake_service_order_data_source.dart';

void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  late PametoveNastaveni uloziste;
  late FakeServiceOrderDataSource zdroj;

  Future<void> spust(
    WidgetTester tester, {
    Nastaveni nastaveni = const Nastaveni(),
    Size velikost = const Size(800, 1200),
  }) async {
    tester.view.physicalSize = velikost;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    uloziste = PametoveNastaveni(nastaveni);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            PlaceholderAuthRepository(
              ssoDelay: Duration.zero,
              biometricDelay: Duration.zero,
            ),
          ),
          serviceOrderDataSourceProvider.overrideWithValue(
            zdroj = FakeServiceOrderDataSource(
              [
                buildOrderDto(
                  id: 'ZK-26-0001',
                  licensePlate: '2BK 9485',
                  customerName: 'Petr Novák',
                ),
                // Poslední stav dokončen, další nezahájen.
                buildOrderDto(
                  id: 'ZK-26-0002',
                  licensePlate: '8AB 4721',
                  customerName: 'MIFAL SE',
                ).copyWith(
                  statusHistory: [
                    {
                      'id': 's1',
                      'code': 'klempirna',
                      'label': 'Klempířské práce',
                      'author': 'Jan',
                      'createdAt': '2026-08-28T10:00:00',
                      'finishedAt': '2026-08-28T14:00:00',
                    },
                  ],
                ),
              ],
              archiv: [
                // Ukončená zakázka stejného vozu - najde ji hledání v archivu.
                buildOrderDto(
                  id: 'ZK-23-0777',
                  licensePlate: '8AB 4721',
                  customerName: 'MIFAL SE',
                  heliosStatus: 'Ukončeno',
                ),
              ],
            ),
          ),
          nastaveniUlozisteProvider.overrideWithValue(uloziste),
        ],
        child: const RenoWorkshopApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();
  }

  Future<void> naTabulku(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('zobrazeni-tabulka')));
    await tester.pumpAndSettle();
  }

  testWidgets('přepínač přepne karty na tabulku a volbu si zapamatuje', (
    tester,
  ) async {
    await spust(tester);
    expect(find.byType(OrderCard), findsNWidgets(2));
    expect(find.byType(TabulkaZakazek), findsNothing);

    await naTabulku(tester);

    expect(find.byType(TabulkaZakazek), findsOneWidget);
    expect(find.byType(OrderCard), findsNothing);
    // Sloupce v dohodnutém pořadí a data z obou zakázek.
    expect(sloupceZakazek.map((s) => s.nazev).toList(), [
      'Přijato',
      'Zodpovídá',
      'Skupina',
      'Zpracovává',
      'Organizace',
      'Zakázka',
      'SPZ',
      'Obálka',
      'Model',
      'VIN',
      'Stav Helios',
      'Stav dílna',
      'Typ',
      'Ukončení',
      'Útvar',
    ]);
    expect(find.text('ORGANIZACE'), findsOneWidget);
    expect(find.text('ZK-26-0001'), findsOneWidget);
    expect(find.text('MIFAL SE'), findsOneWidget);
    // Volba přežije restart aplikace.
    expect(uloziste.nacti().zobrazeniZakazek, ZobrazeniZakazek.tabulka);

    await tester.tap(find.byKey(const Key('zobrazeni-karty')));
    await tester.pumpAndSettle();
    expect(find.byType(OrderCard), findsNWidgets(2));
  });

  testWidgets('klepnutí na hlavičku řadí: vzestupně, sestupně, bez řazení', (
    tester,
  ) async {
    await spust(
      tester,
      nastaveni: const Nastaveni(zobrazeniZakazek: ZobrazeniZakazek.tabulka),
    );
    double y(String text) => tester.getTopLeft(find.text(text)).dy;
    Future<void> klepni() async {
      await tester.tap(find.byKey(const Key('tabulka-hlavicka-organizace')));
      await tester.pumpAndSettle();
    }

    await klepni();
    expect(y('MIFAL SE'), lessThan(y('Petr Novák')));
    expect(find.byKey(const Key('tabulka-sipka-nahoru')), findsOneWidget);
    // Jako na webu se řazení pamatuje v zařízení.
    expect(uloziste.nacti().razeniTabulky, const RazeniTabulky('organizace'));

    await klepni();
    expect(y('Petr Novák'), lessThan(y('MIFAL SE')));
    expect(find.byKey(const Key('tabulka-sipka-dolu')), findsOneWidget);

    await klepni();
    expect(uloziste.nacti().razeniTabulky, isNull);
    expect(find.byKey(const Key('tabulka-sipka-nahoru')), findsNothing);
    expect(find.byKey(const Key('tabulka-sipka-dolu')), findsNothing);
  });

  test('řazení textu bez diakritiky a čísla podle hodnoty', () {
    expect(porovnejText('ZK-26-9', 'ZK-26-10'), lessThan(0));
    expect(porovnejText('Čermák', 'Dvořák'), lessThan(0));
    expect(porovnejText('šimek', 'Sova'), lessThan(0));
    expect(porovnejText('', 'A'), lessThan(0));
    expect(RazeniTabulky.dalsi(null, 'spz'), const RazeniTabulky('spz'));
    expect(
      RazeniTabulky.dalsi(const RazeniTabulky('spz'), 'spz'),
      const RazeniTabulky('spz', sestupne: true),
    );
    expect(
      RazeniTabulky.dalsi(const RazeniTabulky('spz', sestupne: true), 'spz'),
      isNull,
    );
    expect(
      RazeniTabulky.dalsi(const RazeniTabulky('spz', sestupne: true), 'vin'),
      const RazeniTabulky('vin'),
    );
  });

  testWidgets('stažení prstem obnoví i tabulku', (tester) async {
    await spust(
      tester,
      nastaveni: const Nastaveni(zobrazeniZakazek: ZobrazeniZakazek.tabulka),
    );
    final predObnovou = zdroj.pocetNacteni;

    await tester.fling(find.text('ZK-26-0001'), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();

    // Dřív tah po řádcích tabulky obnovu vůbec nespustil.
    expect(zdroj.pocetNacteni, greaterThan(predObnovou));
  });

  testWidgets('stav dílna: probíhá s tečkou, dokončený světle s fajfkou', (
    tester,
  ) async {
    await spust(
      tester,
      nastaveni: const Nastaveni(zobrazeniZakazek: ZobrazeniZakazek.tabulka),
    );
    expect(find.byKey(const Key('stitek-stavu-probiha')), findsOneWidget);
    expect(find.byKey(const Key('stitek-stavu-dokonceny')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('stitek-stavu-dokonceny')),
        matching: find.byIcon(Icons.check_rounded),
      ),
      findsOneWidget,
    );
  });

  testWidgets('filtr platí i v tabulce', (tester) async {
    await spust(
      tester,
      nastaveni: const Nastaveni(zobrazeniZakazek: ZobrazeniZakazek.tabulka),
    );

    await tester.enterText(
      find.descendant(
        of: find.byType(OrdersListScreen),
        matching: find.byType(TextField),
      ),
      '8AB 4721',
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.text('ZK-26-0002'), findsOneWidget);
    expect(find.text('ZK-26-0001'), findsNothing);
  });

  testWidgets('hledání v tabulce zůstane tabulkou i s ukončenými', (
    tester,
  ) async {
    await spust(
      tester,
      nastaveni: const Nastaveni(zobrazeniZakazek: ZobrazeniZakazek.tabulka),
    );

    await tester.enterText(
      find.descendant(
        of: find.byType(OrdersListScreen),
        matching: find.byType(TextField),
      ),
      '8AB 4721',
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    // Dřív se při hledání přepnulo na karty.
    expect(find.byKey(const Key('tabulka-hledani')), findsOneWidget);
    expect(find.byType(OrderCard), findsNothing);
    expect(find.text('OTEVŘENÉ · 1'), findsOneWidget);
    expect(find.text('UKONČENÉ · 1'), findsOneWidget);
    expect(find.text('ZK-26-0002'), findsOneWidget);

    // Ukončená zakázka je řádek tabulky a otevře se stejně.
    await tester.tap(find.text('ZK-23-0777'));
    await tester.pumpAndSettle();
    expect(find.byType(OrderDetailScreen), findsOneWidget);
  });

  testWidgets('hledání v kartách zůstává v kartách', (tester) async {
    await spust(tester);

    await tester.enterText(
      find.descendant(
        of: find.byType(OrdersListScreen),
        matching: find.byType(TextField),
      ),
      '8AB 4721',
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('tabulka-hledani')), findsNothing);
    expect(find.byType(OrderCard), findsNWidgets(2));
  });

  testWidgets('klepnutí na řádek otevře detail přes celou obrazovku', (
    tester,
  ) async {
    await spust(tester);
    await naTabulku(tester);

    await tester.tap(find.text('ZK-26-0001'));
    await tester.pumpAndSettle();

    expect(find.byType(OrderDetailScreen), findsOneWidget);
    // Přes celou obrazovku - seznam pod ním není vidět.
    expect(find.byType(TabulkaZakazek), findsNothing);
  });

  testWidgets('na tabletu je tabulka místo rozděleného zobrazení', (
    tester,
  ) async {
    // Rozdělené zobrazení má na tabletu jen původní detail.
    await spust(
      tester,
      velikost: const Size(1280, 800),
      nastaveni: const Nastaveni(novyDetail: false),
    );
    expect(find.byType(RozdeleneZakazkyScreen), findsOneWidget);

    await naTabulku(tester);
    expect(find.byType(RozdeleneZakazkyScreen), findsNothing);
    expect(find.byType(TabulkaZakazek), findsOneWidget);

    await tester.tap(find.text('ZK-26-0001'));
    await tester.pumpAndSettle();
    expect(find.byType(OrderDetailScreen), findsOneWidget);
    expect(find.byType(TabulkaZakazek), findsNothing);
  });
}
