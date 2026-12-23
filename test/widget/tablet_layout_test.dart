import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/core/theme/app_colors.dart';
import 'package:renoworkshop/src/core/theme/app_theme.dart';
import 'package:renoworkshop/src/core/widgets/workshop_bottom_nav.dart';
import 'package:renoworkshop/src/core/widgets/workshop_side_nav.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/orders/presentation/widgets/order_card.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

import '../helpers/fake_service_order_data_source.dart';

void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  Widget buildApp({
    RezimVzhledu vzhled = RezimVzhledu.podleSystemu,
    bool novyDetail = false,
  }) {
    return ProviderScope(
      overrides: [
        nastaveniUlozisteProvider.overrideWithValue(
          // Detail vedle seznamu má na tabletu jen původní detail; nový
          // je přes celou obrazovku (test na konci souboru).
          PametoveNastaveni(Nastaveni(vzhled: vzhled, novyDetail: novyDetail)),
        ),
        authRepositoryProvider.overrideWithValue(
          PlaceholderAuthRepository(
            ssoDelay: Duration.zero,
            biometricDelay: Duration.zero,
          ),
        ),
        serviceOrderDataSourceProvider.overrideWithValue(
          FakeServiceOrderDataSource([
            buildOrderDto(id: 'ZK-26-0001', licensePlate: '8AB 4721'),
            buildOrderDto(
              id: 'ZK-26-0002',
              licensePlate: '2SC 9014',
              customerName: 'Lucie Marková',
            ),
          ]),
        ),
      ],
      child: const RenoWorkshopApp(),
    );
  }

  /// Rozměr dílenského tabletu na šířku.
  Future<void> tabletovaObrazovka(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> prihlas(
    WidgetTester tester, {
    RezimVzhledu vzhled = RezimVzhledu.podleSystemu,
    bool novyDetail = false,
  }) async {
    await tester.pumpWidget(buildApp(vzhled: vzhled, novyDetail: novyDetail));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();
  }

  testWidgets('tablet na výšku: lišta dole i s Aplikacemi, u nadpisu nejsou', (
    tester,
  ) async {
    await tabletovaObrazovka(tester);
    tester.view.physicalSize = const Size(744, 1133);
    await prihlas(tester);

    expect(find.byType(WorkshopBottomNav), findsOneWidget);
    expect(find.byType(WorkshopSideNav), findsNothing);
    final aplikace = find.byKey(const Key('nav-aplikace'));
    expect(aplikace, findsOneWidget);
    expect(tester.getCenter(aplikace).dy, greaterThan(1050));
    expect(tester.takeException(), isNull);
  });

  testWidgets('na tabletu je navigace pruhem vlevo, ne lištou dole', (
    tester,
  ) async {
    await tabletovaObrazovka(tester);
    await prihlas(tester);

    expect(find.byType(WorkshopSideNav), findsOneWidget);
    // Dvě navigace najednou by braly místo a mátly.
    expect(find.byType(WorkshopBottomNav), findsNothing);
    // Iniciály přihlášeného jsou v hlavičce zakázek, ne ještě v pruhu.
    expect(
      find.descendant(
        of: find.byType(WorkshopSideNav),
        matching: find.text('JD'),
      ),
      findsNothing,
    );
  });

  testWidgets('na telefonu zůstává lišta dole', (tester) async {
    // Výchozí velikost testovacího plátna je 800x600, tedy pod prahem.
    await prihlas(tester);

    expect(find.byType(WorkshopBottomNav), findsOneWidget);
    expect(find.byType(WorkshopSideNav), findsNothing);
  });

  testWidgets('detail se na tabletu otevře vedle seznamu, ne přes něj', (
    tester,
  ) async {
    await tabletovaObrazovka(tester);
    await prihlas(tester);

    // Dokud si člověk nevybere, je pravý sloupec prázdný.
    expect(find.text('Vyberte zakázku ze seznamu'), findsOneWidget);

    await tester.tap(find.byType(OrderCard).first);
    await tester.pumpAndSettle();

    // Seznam zůstal: druhá zakázka je pořád vidět vedle otevřeného detailu.
    expect(find.text('2SC 9014'), findsOneWidget);
    expect(find.text('Vyberte zakázku ze seznamu'), findsNothing);
    // Detail je vedle seznamu, ne nad ním - není kam se vracet.
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Icon &&
            (widget.icon == Icons.arrow_back_rounded ||
                widget.icon == Icons.arrow_back_ios_new_rounded),
      ),
      findsNothing,
    );
  });

  testWidgets('s novým detailem karty v mřížce, detail přes celou obrazovku', (
    tester,
  ) async {
    await tabletovaObrazovka(tester);
    await prihlas(tester, novyDetail: true);

    // Žádný prázdný sloupec pro detail - karty vedle sebe přes celou šířku.
    expect(find.text('Vyberte zakázku ze seznamu'), findsNothing);
    final prvni = tester.getTopLeft(find.byType(OrderCard).at(0));
    final druha = tester.getTopLeft(find.byType(OrderCard).at(1));
    expect(druha.dy, prvni.dy);
    expect(druha.dx, greaterThan(prvni.dx));

    await tester.tap(find.byType(OrderCard).first);
    await tester.pumpAndSettle();
    // Detail překryl seznam - druhá zakázka už vidět není.
    expect(find.text('2SC 9014'), findsNothing);
  });

  testWidgets('vybraná zakázka je v seznamu poznat', (tester) async {
    await tabletovaObrazovka(tester);
    await prihlas(tester);

    OrderCard karta(int index) =>
        tester.widgetList<OrderCard>(find.byType(OrderCard)).elementAt(index);

    expect(karta(0).jeVybrana, isFalse);

    await tester.tap(find.byType(OrderCard).first);
    await tester.pumpAndSettle();

    expect(karta(0).jeVybrana, isTrue);
    expect(karta(1).jeVybrana, isFalse);
  });

  /// Barva podkladu hlavičky seznamu - nejbližší obarvený Container nad
  /// nadpisem.
  Color barvaHlavicky(WidgetTester tester) {
    final kontejnery = tester.widgetList<Container>(
      find.ancestor(
        of: find.text('Zakázky na dílně'),
        matching: find.byType(Container),
      ),
    );
    // Barva je buď přímo v kontejneru, nebo v jeho dekoraci.
    Color? barva(Container c) =>
        c.color ??
        (c.decoration is BoxDecoration
            ? (c.decoration! as BoxDecoration).color
            : null);
    return barva(kontejnery.firstWhere((c) => barva(c) != null))!;
  }

  testWidgets('na tabletu má hlavička seznamu stejnou šedou jako seznam', (
    tester,
  ) async {
    await tabletovaObrazovka(tester);
    await prihlas(tester);

    final palette = tester.element(find.text('Zakázky na dílně')).palette;
    expect(barvaHlavicky(tester), palette.background);

    // Pole hledání nesmí mít bílý text - na šedém by nebyl vidět.
    final pole = tester.widget<TextField>(find.byType(TextField).first);
    expect(pole.style!.color, isNot(Colors.white));
  });

  testWidgets('na telefonu je hlavička ve tmavém vzhledu tmavomodrá', (
    tester,
  ) async {
    await prihlas(tester, vzhled: RezimVzhledu.tmavy);
    expect(barvaHlavicky(tester), AppColors.primary);
  });

  testWidgets('ve světlém vzhledu je hlavička bílá a text tmavý', (
    tester,
  ) async {
    await prihlas(tester, vzhled: RezimVzhledu.svetly);
    expect(barvaHlavicky(tester), AppColors.surfaceWhite);

    final nadpis = tester.widget<Text>(find.text('Zakázky na dílně'));
    expect(nadpis.style!.color, AppColors.primary);
    // Pole hledání ve světlé variantě - bílý text by na bílé zmizel.
    final pole = tester.widget<TextField>(find.byType(TextField).first);
    expect(pole.style!.color, isNot(Colors.white));
  });

  testWidgets('na tabletu přes celou šířku je hledání v řádku s nadpisem', (
    tester,
  ) async {
    await tabletovaObrazovka(tester);
    await prihlas(tester, novyDetail: true);
    expect(find.byKey(const Key('hlavicka-v-radku')), findsOneWidget);
    final nadpis = tester.getCenter(find.text('Zakázky na dílně'));
    final pole = tester.getCenter(find.byType(TextField).first);
    expect((pole.dy - nadpis.dy).abs(), lessThan(2));
    expect(pole.dx, greaterThan(nadpis.dx));
    expect(
      tester.getSize(find.byKey(const Key('hlavicka-v-radku'))).height,
      56,
    );
    // Přepínač aplikací jen v liště vlevo, ne podruhé u nadpisu.
    expect(find.byIcon(Icons.apps_rounded), findsOneWidget);
    expect(find.byKey(const Key('nav-aplikace')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ve sloupci vedle detailu zůstává hledání pod nadpisem', (
    tester,
  ) async {
    await tabletovaObrazovka(tester);
    await prihlas(tester);
    expect(find.byKey(const Key('hlavicka-v-radku')), findsNothing);
    final nadpis = tester.getCenter(find.text('Zakázky na dílně'));
    final pole = tester.getCenter(find.byType(TextField).first);
    expect(pole.dy, greaterThan(nadpis.dy + 20));
  });

  testWidgets('telefon na šířku: úzká lišta vlevo, hlavička v řádku, '
      'akce čipem, karty ve dvou sloupcích', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await prihlas(tester, vzhled: RezimVzhledu.svetly);

    // Navigace vlevo 72 px, lišta dole není; rozdělené zobrazení ne.
    expect(find.byType(WorkshopBottomNav), findsNothing);
    expect(tester.getSize(find.byType(WorkshopSideNav)), const Size(72, 390));
    expect(find.text('Vyberte zakázku ze seznamu'), findsNothing);
    // Výřez iPhonu vlevo pruh rozšíří, obsah zůstane 72 px vedle něj.
    tester.view.padding = const FakeViewPadding(left: 47);
    addTearDown(tester.view.resetPadding);
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(WorkshopSideNav)),
      const Size(72 + 47, 390),
    );
    expect(
      tester.getTopLeft(find.byKey(const Key('nav-vyhledat'))).dx,
      greaterThanOrEqualTo(47),
    );
    tester.view.resetPadding();
    await tester.pumpAndSettle();
    // Hlavička 56 px v jednom řádku, filtry pod ní - dohromady do 105 px.
    final hlavicka = find.byKey(const Key('hlavicka-v-radku'));
    expect(tester.getSize(hlavicka).height, 56);
    // Aplikace v liště i tady - a celá vidět, i když má admin všechny záložky.
    final aplikace = tester.getRect(find.byKey(const Key('nav-aplikace')));
    expect(aplikace.right, lessThanOrEqualTo(72));
    expect(aplikace.bottom, lessThanOrEqualTo(390));
    expect(find.byIcon(Icons.apps_rounded), findsOneWidget);
    expect(tester.getTopLeft(find.byType(OrderCard).first).dy, lessThan(125));
    // Pruh marketingových akcí nahradil čip v liště (akce_test.dart).
    expect(find.byKey(const Key('akce-pruh')), findsNothing);
    // Dvě kompaktní karty vedle sebe, každá kolem 130 px.
    final prvni = find.byType(OrderCard).at(0);
    final druha = find.byType(OrderCard).at(1);
    expect(tester.getTopLeft(druha).dy, tester.getTopLeft(prvni).dy);
    expect(
      tester.getTopLeft(druha).dx,
      greaterThan(tester.getTopLeft(prvni).dx),
    );
    expect(tester.getSize(prvni).height, inInclusiveRange(110, 140));
    expect(find.byKey(const Key('karta-kdo')), findsNWidgets(2));
    expect(tester.takeException(), isNull);

    // Klepnutí na kartu otevře detail jako dosud.
    await tester.tap(prvni);
    await tester.pumpAndSettle();
    expect(find.text('2SC 9014'), findsNothing);
  });

  testWidgets('boční lišta tabletu se řídí vzhledem', (tester) async {
    await tabletovaObrazovka(tester);
    await prihlas(tester, vzhled: RezimVzhledu.svetly);

    Color? barvaListy() {
      final lista = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(WorkshopSideNav),
              matching: find.byType(Container),
            )
            .first,
      );
      return (lista.decoration! as BoxDecoration).color;
    }

    expect(barvaListy(), AppColors.surfaceWhite);
  });
}
