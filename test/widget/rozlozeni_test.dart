import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/core/theme/app_theme.dart';
import 'package:renoworkshop/src/features/orders/data/datasources/mock_service_order_data_source.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/branch.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/dilensky_stav.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/service_order.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/typ_zakazky.dart';
import 'package:renoworkshop/src/features/orders/presentation/screens/orders_list_screen.dart';
import 'package:renoworkshop/src/features/orders/presentation/widgets/order_card.dart';
import 'package:renoworkshop/src/features/orders/presentation/widgets/plate_chip.dart';

/// Rozložení na úzkém displeji.
///
/// Skutečná data z Heliosu mají delší čísla zakázek (`Z1212608412`) a jiné
/// formáty SPZ, než na jaké byl návrh kreslený. Flutter hlásí přetečení
/// jako chybu testu, takže tenhle test odhalí rozsypanou kartu dřív,
/// než se objeví na telefonu.
void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  testWidgets('seznam se vejde na úzký displej i s reálnými daty', (
    tester,
  ) async {
    // Nejužší telefon, který dnes někdo reálně používá (iPhone SE).
    tester.view.physicalSize = const Size(750, 1334);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serviceOrderDataSourceProvider.overrideWithValue(
            MockServiceOrderDataSource(latency: Duration.zero),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: OrdersListScreen(onOpenOrder: (_) {}, onScanCode: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Nejdelší číslo zakázky i nejdelší název útvaru se musí vejít.
    expect(find.textContaining('Z121260'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dlouhý název řady zakázky kartu nerozsype', (tester) async {
    tester.view.physicalSize = const Size(750, 1334);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final zakazka = ServiceOrder(
      id: 'Z1212608412',
      licensePlate: '2BK9485',
      model: 'BMW - 320d xDrive Touring',
      customerName: 'RENOCAR, a.s.',
      stav: const DilenskyStav(kod: 'prijato', nazev: 'Přijato'),
      // Řady se v Heliosu jmenují popisně, ne zkratkou.
      typZakazky: const TypZakazky(
        kod: 'KL',
        nazev: 'Klempířsko-lakýrnické práce - karoserie',
      ),
      receivedAt: DateTime(2026, 8, 20),
      dueAt: DateTime(2026, 8, 26),
      vin: 'WBAJN51070G980042',
      mechanicName: 'Jan Dvořák',
      department: const Department(code: '11211', label: 'Servis BMW Brno'),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: OrderCard(order: zakazka, onTap: () {}),
          ),
        ),
      ),
    );

    final stitek = find.text('Klempířsko-lakýrnické práce - karoserie');
    expect(stitek, findsOneWidget, reason: 'typ zakázky má být na kartě');

    // Wrap dlouhý text nepřetéct nenechá - zalomí ho do dvou řádků
    // a štítek naroste do výšky. Právě to se hlídá: musí zůstat na
    // jednom řádku a zabrat nejvýš necelou polovinu šířky.
    final sirkaObrazovky =
        tester.view.physicalSize.width / tester.view.devicePixelRatio;
    final rozmer = tester.getSize(stitek);

    expect(rozmer.width, lessThanOrEqualTo(sirkaObrazovky * 0.42));
    expect(
      rozmer.height,
      lessThan(24),
      reason: 'zkrácený štítek se musí vejít na jeden řádek',
    );
  });

  // U data z jiného roku píše karta i rok - pevný by od Nového roku neseděl.
  final letos = DateTime.now().year;

  testWidgets('karta podle návrhu: stav v rámečku, Helios, termín, příjem', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(750, 1334);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final zakazka = ServiceOrder(
      id: 'Z1212608412',
      licensePlate: '2BK9485',
      model: 'BMW - 320d',
      customerName: 'RENOCAR, a.s.',
      stav: const DilenskyStav(kod: 'klempirna', nazev: 'Klempířské práce'),
      historieStavu: [
        DilenskyStav(
          kod: 'klempirna',
          nazev: 'Klempířské práce',
          autor: 'Petr Kříž',
          zadano: DateTime(letos, 3, 5, 9, 30),
        ),
      ],
      heliosStatus: 'Zpracováváno',
      receivedAt: DateTime(letos, 3, 4),
      dueAt: DateTime(letos, 8, 26),
      vin: 'WBAJN51070G980042',
      mechanicName: 'Jan Dvořák',
      department: const Department(code: '11211', label: 'Servis BMW Brno'),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: OrderCard(order: zakazka, onTap: () {}),
          ),
        ),
      ),
    );

    // SPZ v rámečku značky, stejně jako v detailu.
    expect(
      find.descendant(
        of: find.byType(SpzRamecek),
        matching: find.text('2BK9485'),
      ),
      findsOneWidget,
    );
    // Dílenský stav v rámečku, pod ním kdy a kdo ho zahájil.
    expect(
      find.descendant(
        of: find.byKey(const Key('karta-stav')),
        matching: find.text('Klempířské práce'),
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('karta-stav-kdo'))).data,
      'zahájeno 5. 3. 9:30 · Petr Kříž',
    );
    // Probíhající stav (bez Dokončit) - tečka pulzuje jako v detailu.
    expect(find.byKey(const Key('karta-stav-probiha')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('karta-helios')),
        matching: find.text('Zpracováváno'),
      ),
      findsOneWidget,
    );
    // Jméno i útvar zároveň - podle útvaru se filtruje, tak musí být vidět.
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('karta-zodpovida')),
              matching: find.byType(Text),
            ),
          )
          .data,
      contains('Jan Dvořák'),
    );
    // Termín dokončení i datum příjmu (Jan 8. 12. 2026).
    expect(find.byKey(const Key('karta-termin')), findsOneWidget);
    expect(find.text('přij. 4. 3.'), findsOneWidget);
  });

  testWidgets(
    'karta: dokončený stav (další nezahájen) má fajfku a čas dokončení',
    (tester) async {
      final zakazka = ServiceOrder(
        id: 'Z1212608412',
        licensePlate: '2BK9485',
        model: 'BMW - 320d',
        customerName: 'RENOCAR, a.s.',
        stav: const DilenskyStav(kod: 'klempirna', nazev: 'Klempířské práce'),
        historieStavu: [
          DilenskyStav(
            kod: 'klempirna',
            nazev: 'Klempířské práce',
            autor: 'Petr Kříž',
            zadano: DateTime(letos, 3, 5, 9, 30),
            dokonceno: DateTime(letos, 3, 5, 14),
            dokoncil: 'Eva Malá',
          ),
        ],
        vin: 'WBAJN51070G980042',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: OrderCard(order: zakazka, onTap: () {}),
          ),
        ),
      );

      // Stejně jako štítek stavu: zelená fajfka, žádná tečka.
      expect(find.byKey(const Key('karta-stav-dokonceno')), findsOneWidget);
      expect(find.byKey(const Key('karta-stav-probiha')), findsNothing);
      expect(find.byKey(const Key('karta-stav-tecka')), findsNothing);
      // Pod ním kdy a kdo ho dokončil, ne zahájil.
      expect(
        tester.widget<Text>(find.byKey(const Key('karta-stav-kdo'))).data,
        'dokončeno 5. 3. 14:00 · Eva Malá',
      );
    },
  );
}
