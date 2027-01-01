import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/core/theme/app_theme.dart';
import 'package:renoworkshop/src/core/widgets/kostra.dart';
import 'package:renoworkshop/src/features/orders/data/datasources/mock_service_order_data_source.dart';
import 'package:renoworkshop/src/features/orders/data/datasources/service_order_data_source.dart';
import 'package:renoworkshop/src/features/orders/data/dtos/service_order_dto.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/orders/presentation/screens/orders_list_screen.dart';
import 'package:renoworkshop/src/features/orders/presentation/widgets/kostra_karty.dart';
import 'package:renoworkshop/src/features/orders/presentation/widgets/order_card.dart';
import 'package:renoworkshop/src/features/orders/presentation/widgets/tabulka_zakazek.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

import '../helpers/fake_service_order_data_source.dart';

/// Zdroj, který zakázky vydá, až když test otevře bránu.
class _PomalyZdroj extends FakeServiceOrderDataSource {
  _PomalyZdroj() : super([buildOrderDto(id: 'ZK-26-0001')]);

  final brana = Completer<void>();

  @override
  Future<List<ServiceOrderDto>> fetchOrders() async {
    await brana.future;
    return super.fetchOrders();
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  Future<_PomalyZdroj> spust(
    WidgetTester tester, {
    Size velikost = const Size(400, 850),
    ZobrazeniZakazek zobrazeni = ZobrazeniZakazek.karty,
    bool bezAnimaci = false,
    ServiceOrderDataSource? zdroj,
  }) async {
    tester.view.physicalSize = velikost;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final pomaly = _PomalyZdroj();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serviceOrderDataSourceProvider.overrideWithValue(zdroj ?? pomaly),
          nastaveniUlozisteProvider.overrideWithValue(
            PametoveNastaveni(Nastaveni(zobrazeniZakazek: zobrazeni)),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: bezAnimaci),
            child: child!,
          ),
          home: OrdersListScreen(onOpenOrder: (_) {}, onScanCode: () {}),
        ),
      ),
    );
    // Animace kostry je nekonečná - pumpAndSettle by nedoběhl.
    await tester.pump(const Duration(milliseconds: 700));
    return pomaly;
  }

  testWidgets('karty: kostra při načítání, pak zakázky', (tester) async {
    final zdroj = await spust(tester);
    expect(find.byType(KostraKarty), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.bySemanticsLabel('Načítám zakázky'), findsOneWidget);
    final kostra = tester.getRect(find.byType(KostraKarty).first);

    zdroj.brana.complete();
    await tester.pumpAndSettle();
    expect(find.byType(Kostra), findsNothing);
    // Karta přijde na místo kostry a skoro stejně vysoká.
    final karta = tester.getRect(find.byType(OrderCard));
    expect(karta.topLeft, kostra.topLeft);
    expect(karta.width, kostra.width);
    expect(karta.height, closeTo(kostra.height, 25));
  });

  testWidgets('telefon na šířku: nízké kostry ve dvou sloupcích', (
    tester,
  ) async {
    final zdroj = await spust(tester, velikost: const Size(850, 390));
    final kostra = tester.getRect(find.byType(KostraKarty).first);
    expect(tester.getTopLeft(find.byType(KostraKarty).at(1)).dy, kostra.top);

    zdroj.brana.complete();
    await tester.pumpAndSettle();
    final karta = tester.getRect(find.byType(OrderCard));
    expect(karta.height, closeTo(kostra.height, 15));
  });

  testWidgets('tabulka: skutečná hlavička a šedé řádky', (tester) async {
    final zdroj = await spust(
      tester,
      velikost: const Size(1200, 850),
      zobrazeni: ZobrazeniZakazek.tabulka,
    );
    expect(find.byType(TabulkaZakazek), findsOneWidget);
    expect(find.text('ORGANIZACE'), findsOneWidget);
    expect(find.byType(KostraPlocha), findsWidgets);

    zdroj.brana.complete();
    await tester.pumpAndSettle();
    expect(find.byType(KostraPlocha), findsNothing);
    expect(find.text('ZK-26-0001'), findsOneWidget);
  });

  testWidgets('ukázková data: kostra je vidět přes sekundu, obnova je rychlá', (
    tester,
  ) async {
    final zdroj = MockServiceOrderDataSource();
    await spust(tester, zdroj: zdroj);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(KostraKarty), findsWidgets);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(Kostra), findsNothing);
    expect(find.byType(OrderCard), findsWidgets);

    var nacteno = false;
    unawaited(zdroj.fetchOrders().then((_) => nacteno = true));
    await tester.pump(const Duration(milliseconds: 400));
    expect(nacteno, isTrue);
  });

  testWidgets('s omezením pohybu kostra stojí', (tester) async {
    await spust(tester, bezAnimaci: true);
    expect(find.byType(KostraKarty), findsWidgets);
    // Bez animace se obrazovka ustálí.
    await tester.pumpAndSettle();
    expect(find.byType(KostraKarty), findsWidgets);
  });
}
