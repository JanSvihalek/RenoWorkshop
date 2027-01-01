import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/core/widgets/workshop_bottom_nav.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/orders/presentation/widgets/order_card.dart';
import 'package:renoworkshop/src/features/fotodokumentace/domain/entities/fotka.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/controllers/foceni_controller.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/controllers/fotky_providers.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/screens/fotodokumentace_screen.dart';
import 'package:renoworkshop/src/features/orders/presentation/screens/order_detail_screen.dart';
import 'package:renoworkshop/src/features/orders/presentation/screens/orders_list_screen.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/ziskani_fotek.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/widgets/dlazdice_videa.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/widgets/prohlizeni_fotek.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';
import 'package:renoworkshop/src/features/settings/presentation/screens/settings_screen.dart';

import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../helpers/fake_service_order_data_source.dart';
import '../helpers/falesny_prehravac.dart';
import '../helpers/zalozky.dart';

/// Galerie a fotoaparát bez zařízení: vrátí připravené JPEGy.
class _FalesneZiskani implements ZiskaniFotek {
  int zGalerieKusu = 2;

  static Uint8List jpeg() =>
      Uint8List.fromList(img.encodeJpg(img.Image(width: 8, height: 8)));

  /// Jedna fotka z fotoaparátu - u místa vozu.
  Uint8List? jednaFotkaVrati = jpeg();

  @override
  Future<Uint8List?> jednaFotka(BuildContext context) async => jednaFotkaVrati;

  @override
  Future<List<Uint8List>> zGalerie(BuildContext context) async => [
    for (var i = 0; i < zGalerieKusu; i++) jpeg(),
  ];

  /// Vyfotí tři snímky; bez [priFoceni] je rovnou nahraje.
  @override
  Future<void> foceni(
    BuildContext context, {
    required String orderId,
    required KategorieFotky kategorie,
    required String navrat,
    bool kontrola = false,
  }) async {
    otevreno.add((kategorie, kontrola));
    final ovladani = ProviderScope.containerOf(
      context,
    ).read(foceniProvider((orderId, kategorie)).notifier)..otevreno();
    if (!kontrola) {
      for (var i = 0; i < 3; i++) {
        ovladani.vyfoceno(jpeg());
      }
    }
    await (priFoceni ?? (o) => o.nahraj())(ovladani);
    ovladani.zavreno();
  }

  final List<(KategorieFotky, bool)> otevreno = [];

  /// Co se děje, než technik focení zavře.
  Future<void> Function(FoceniController ovladani)? priFoceni;
}

void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  late FakeServiceOrderDataSource zdroj;
  late _FalesneZiskani ziskani;

  Widget buildApp({Nastaveni nastaveni = const Nastaveni(novyDetail: false)}) {
    ziskani = _FalesneZiskani();
    zdroj = FakeServiceOrderDataSource([
      buildOrderDto(id: 'ZK-26-0001', licensePlate: '2BK 9485'),
      buildOrderDto(id: 'ZK-26-0002', licensePlate: '8AB 4721'),
    ]);
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          PlaceholderAuthRepository(
            ssoDelay: Duration.zero,
            biometricDelay: Duration.zero,
          ),
        ),
        serviceOrderDataSourceProvider.overrideWithValue(zdroj),
        ziskaniFotekProvider.overrideWithValue(ziskani),
        pripravaFotkyProvider.overrideWithValue((data) async => data),
        nastaveniUlozisteProvider.overrideWithValue(
          PametoveNastaveni(nastaveni),
        ),
      ],
      child: const RenoWorkshopApp(),
    );
  }

  Future<void> naZakazky(
    WidgetTester tester, {
    Nastaveni nastaveni = const Nastaveni(novyDetail: false),
  }) async {
    await tester.pumpWidget(buildApp(nastaveni: nastaveni));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();
  }

  Future<void> napis(WidgetTester tester, String text) async {
    await tester.enterText(
      find.descendant(
        of: find.byType(OrdersListScreen),
        matching: find.byType(TextField),
      ),
      text,
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
  }

  Finder vKarte(String klic, Finder finder) =>
      find.descendant(of: find.byKey(Key('kategorie-$klic')), matching: finder);

  /// Karty jsou pod sebou a spodní bývají pod okrajem obrazovky.
  Future<void> klepni(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Karta fotek je v záložce Dokumenty; na nízkém displeji může být pod
  /// okrajem a seznam ji do té doby nepostaví.
  Future<Finder> naKartuFotek(WidgetTester tester) async {
    final karta = find.byKey(const Key('otevrit-fotodokumentaci'));
    if (karta.evaluate().isEmpty) await naSekci(tester, 'dokumenty');
    await tester.scrollUntilVisible(
      karta,
      200,
      // Svislý seznam - VIN v hlavičce má vlastní vodorovný posuvník.
      scrollable: find
          .descendant(
            of: find.byType(OrderDetailScreen),
            matching: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            ),
          )
          .first,
    );
    await tester.pumpAndSettle();
    return karta;
  }

  Future<void> otevriDetail(
    WidgetTester tester, {
    Nastaveni nastaveni = const Nastaveni(novyDetail: false),
  }) async {
    await naZakazky(tester, nastaveni: nastaveni);
    await napis(tester, '2BK 9485');
    await tester.tap(find.byType(OrderCard));
    await tester.pumpAndSettle();
  }

  Future<void> otevriZakazku(
    WidgetTester tester, {
    Nastaveni nastaveni = const Nastaveni(novyDetail: false),
  }) async {
    await otevriDetail(tester, nastaveni: nastaveni);
    await klepni(tester, await naKartuFotek(tester));
  }

  Future<void> zpet(WidgetTester tester) async {
    tester.state<NavigatorState>(find.byType(Navigator).last).pop();
    await tester.pumpAndSettle();
  }

  testWidgets('fotodokumentace se otevírá z detailu zakázky', (tester) async {
    await naZakazky(tester);
    await napis(tester, '2BK 9485');
    await tester.tap(find.byType(OrderCard));
    await tester.pumpAndSettle();
    final karta = await naKartuFotek(tester);
    expect(
      find.descendant(
        of: karta,
        matching: find.text('Zatím bez fotek a dokumentů.'),
      ),
      findsOneWidget,
    );

    await klepni(tester, karta);
    expect(find.byType(FotodokumentaceScreen), findsOneWidget);
    expect(find.text('Exteriér (dokola vozu)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Ostatní dokumentace'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Ostatní dokumentace'), findsOneWidget);
  });

  testWidgets('karta v detailu ukáže počet a kategorie fotek', (tester) async {
    await otevriZakazku(tester);
    await klepni(
      tester,
      vKarte('exterier', find.byTooltip('Přidat z galerie')),
    );
    await klepni(tester, vKarte('poskozeni', find.byTooltip('Vyfotit')));
    await zpet(tester);

    final karta = await naKartuFotek(tester);
    expect(
      find.descendant(
        of: karta,
        matching: find.text('5 fotek · Exteriér, Zjištěná poškození'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('vybrané fotky jdou smazat najednou', (tester) async {
    await otevriZakazku(tester);
    await klepni(
      tester,
      vKarte('exterier', find.byTooltip('Přidat z galerie')),
    );
    await klepni(
      tester,
      vKarte('poskozeni', find.byTooltip('Přidat z galerie')),
    );
    expect(zdroj.fotky['ZK-26-0001'], hasLength(4));

    // Dlouhý stisk zapne výběr, klepnutí přidává další fotky - i z jiné
    // kategorie.
    // Seznam kategorií je líný - po práci s druhou kartou je ta první
    // mimo paměť, tak se k ní vrátíme posunem nahoru.
    await tester.scrollUntilVisible(
      find.byKey(const Key('kategorie-exterier')),
      -300,
      scrollable: find
          .descendant(
            of: find.byType(FotodokumentaceObsah),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    final prvni = vKarte('exterier', find.byType(Image)).first;
    await tester.longPress(prvni);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('vyber-fotek')), findsOneWidget);
    expect(find.text('Vybráno: 1'), findsOneWidget);

    await klepni(tester, vKarte('poskozeni', find.byType(Image)).first);
    expect(find.text('Vybráno: 2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('smazat-vybrane')));
    await tester.pumpAndSettle();
    // „Smazat" je i na tlačítku v liště - potvrzuje se to v dialogu,
    // který je v seznamu widgetů poslední.
    expect(find.text('Smazat 2 fotky?'), findsOneWidget);
    await tester.tap(find.text('Smazat').last);
    await tester.pumpAndSettle();

    expect(zdroj.fotky['ZK-26-0001'], hasLength(2));
    expect(find.byKey(const Key('vyber-fotek')), findsNothing);
  });

  /// Tři fotky exteriéru a dvě poškození - listovat se má jen v sekci.
  Future<void> otevriPrvniExterier(WidgetTester tester) async {
    await otevriZakazku(tester);
    ziskani.zGalerieKusu = 2;
    await klepni(
      tester,
      vKarte('poskozeni', find.byTooltip('Přidat z galerie')),
    );
    ziskani.zGalerieKusu = 3;
    await tester.scrollUntilVisible(
      find.byKey(const Key('kategorie-exterier')),
      -300,
      scrollable: find
          .descendant(
            of: find.byType(FotodokumentaceObsah),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await klepni(
      tester,
      vKarte('exterier', find.byTooltip('Přidat z galerie')),
    );
    await klepni(tester, vKarte('exterier', find.byType(Image)).first);
  }

  testWidgets('otevřenou fotkou jde listovat v rámci sekce', (tester) async {
    await otevriPrvniExterier(tester);

    expect(find.byType(ProhlizeniFotek), findsOneWidget);
    // Jen tři fotky exteriéru, ne i dvě poškození.
    expect(find.text('1 / 3'), findsOneWidget);
    expect(find.byKey(const Key('fotka-predchozi')), findsNothing);

    await tester.tap(find.byKey(const Key('fotka-dalsi')));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);

    // Prstem doleva na další.
    await tester.fling(
      find.byKey(const Key('fotky-stranky')),
      const Offset(-400, 0),
      1500,
    );
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);
    expect(find.byKey(const Key('fotka-dalsi')), findsNothing);

    await tester.tap(find.byKey(const Key('fotka-predchozi')));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('po smazání v prohlížeči zůstane další fotka sekce', (
    tester,
  ) async {
    await otevriPrvniExterier(tester);
    expect(zdroj.fotky['ZK-26-0001'], hasLength(5));

    await tester.tap(find.byTooltip('Smazat fotku'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Smazat').last);
    await tester.pumpAndSettle();

    expect(zdroj.fotky['ZK-26-0001'], hasLength(4));
    expect(find.byType(ProhlizeniFotek), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
  });

  testWidgets('video je mezi fotkami, jde přehrát a smazat', (tester) async {
    final prehravac = FalesnyPrehravac();
    VideoPlayerPlatform.instance = prehravac;
    await naZakazky(tester);
    await zdroj.nahrajFotku(
      'ZK-26-0001',
      KategorieFotky.exterier,
      _FalesneZiskani.jpeg(),
    );
    await zdroj.nahrajVideo('ZK-26-0001', KategorieFotky.exterier, 'v.mp4');
    await napis(tester, '2BK 9485');
    await tester.tap(find.byType(OrderCard));
    await tester.pumpAndSettle();
    final karta = await naKartuFotek(tester);
    expect(find.textContaining('1 fotka a 1 video'), findsOneWidget);
    await klepni(tester, karta);
    expect(find.text('1 fotka a 1 video'), findsOneWidget);
    expect(prehravac.adresy, isEmpty);

    await tester.tap(find.byType(DlazdiceVidea).last);
    await tester.pumpAndSettle();
    expect(prehravac.adresy, ['https://sluzba.test/api/videos/podpis']);
    expect(find.text('0:00 / 0:18'), findsOneWidget);

    await tester.tap(find.byTooltip('Smazat video'));
    await tester.pumpAndSettle();
    expect(find.text('Smazat video?'), findsOneWidget);
    await tester.tap(find.text('Smazat').last);
    await tester.pumpAndSettle();
    expect(zdroj.fotky['ZK-26-0001']!.single.jeVideo, isFalse);
    expect(find.byTooltip('Smazat fotku'), findsOneWidget);
  });

  testWidgets('karta v detailu hlásí fotky, které se nenahrály', (
    tester,
  ) async {
    await otevriZakazku(tester);
    zdroj.nahravaniSelze = true;
    await klepni(tester, vKarte('vin', find.byTooltip('Přidat z galerie')));
    await zpet(tester);

    final karta = await naKartuFotek(tester);
    expect(
      find.descendant(of: karta, matching: find.text('Nenahráno: 2')),
      findsOneWidget,
    );
  });

  testWidgets('fotky z galerie se nahrají do své kategorie', (tester) async {
    await otevriZakazku(tester);

    await klepni(
      tester,
      vKarte('exterier', find.byTooltip('Přidat z galerie')),
    );

    expect(vKarte('exterier', find.text('2 fotky')), findsOneWidget);
    expect(zdroj.fotky['ZK-26-0001'], hasLength(2));
    // Jiná kategorie zůstala prázdná.
    expect(vKarte('poskozeni', find.textContaining('fot')), findsNothing);
  });

  testWidgets('sériové focení nahraje každou fotku', (tester) async {
    await otevriZakazku(tester);

    await klepni(tester, vKarte('poskozeni', find.byTooltip('Vyfotit')));

    expect(vKarte('poskozeni', find.text('3 fotky')), findsOneWidget);
  });

  testWidgets('nepotvrzené fotky čekají na kontrolu a samy se neodešlou', (
    tester,
  ) async {
    await otevriZakazku(tester);
    ziskani.priFoceni = (_) async {};

    await klepni(tester, vKarte('poskozeni', find.byTooltip('Vyfotit')));
    expect(zdroj.pokusyNahrani, 0);
    // Mezi nahrávanými se neukazují.
    expect(find.byKey(const Key('fotka-nahrava')), findsNothing);
    expect(
      vKarte('poskozeni', find.text('Nenahráno: 3 fotky – zkontrolovat')),
      findsOneWidget,
    );

    // Klepnutím ke kontrole a odtud na server.
    ziskani.priFoceni = null;
    await klepni(tester, find.byKey(const Key('fotky-nepotvrzene')));
    expect(ziskani.otevreno.last, (KategorieFotky.poskozeni, true));
    expect(zdroj.fotky['ZK-26-0001'], hasLength(3));
    expect(find.byKey(const Key('fotky-nepotvrzene')), findsNothing);
    expect(vKarte('poskozeni', find.text('3 fotky')), findsOneWidget);
  });

  Future<void> naKartuNastaveni(WidgetTester tester, Finder cil) async {
    await tester.tap(find.text('Nastavení'));
    await tester.pumpAndSettle();
    // Karta je pod okrajem a seznam ji do té doby nepostaví.
    await tester.scrollUntilVisible(
      cil,
      200,
      scrollable: find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('fotka, která nešla nahrát, jde poslat znovu', (tester) async {
    await otevriZakazku(tester);
    zdroj.nahravaniSelze = true;

    await klepni(tester, vKarte('vin', find.byTooltip('Přidat z galerie')));
    expect(vKarte('vin', find.byKey(const Key('fotka-selhala'))), findsWidgets);

    zdroj.nahravaniSelze = false;
    await klepni(
      tester,
      vKarte('vin', find.byKey(const Key('fotka-selhala'))).first,
    );
    await tester.tap(find.text('Zkusit znovu'));
    await tester.pumpAndSettle();

    expect(zdroj.fotky['ZK-26-0001'], hasLength(1));
  });

  testWidgets('poloha spouště naležato je jen vlevo, nebo vpravo', (
    tester,
  ) async {
    await naZakazky(tester);
    await naKartuNastaveni(tester, find.text('Poloha spouště naležato'));
    final k = ProviderScope.containerOf(
      tester.element(find.byType(SettingsScreen)),
    );
    expect(k.read(nastaveniProvider).spoust, UmisteniSpouste.vpravo);
    expect(find.text('Dole'), findsNothing);
    await klepni(tester, find.byKey(const Key('spoust-vlevo')));
    expect(k.read(nastaveniProvider).spoust, UmisteniSpouste.vlevo);
    await klepni(tester, find.byKey(const Key('spoust-vpravo')));
    expect(k.read(nastaveniProvider).spoust, UmisteniSpouste.vpravo);
  });

  testWidgets('pobočka zvolená v nastavení jde s fotkou na server', (
    tester,
  ) async {
    await naZakazky(tester);
    final vyber = find.byKey(const Key('slozka-fotek'));
    await naKartuNastaveni(tester, vyber);
    expect(
      find.descendant(of: vyber, matching: find.text('Podle pořadače')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: vyber,
        matching: find.byType(DropdownButton<String?>),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cestlice').last);
    await tester.pumpAndSettle();

    // V liště - „Zakázky" je v nastavení i ve volbě úvodní záložky.
    await tester.tap(
      find.descendant(
        of: find.byType(WorkshopBottomNav),
        matching: find.text('Zakázky'),
      ),
    );
    await tester.pumpAndSettle();
    await napis(tester, '2BK 9485');
    await tester.tap(find.byType(OrderCard));
    await tester.pumpAndSettle();
    await klepni(tester, await naKartuFotek(tester));
    await klepni(tester, vKarte('vin', find.byTooltip('Přidat z galerie')));

    expect(zdroj.posledniPobocka, 'Cestlice');
  });

  group('příjem ze seznamu zakázek', () {
    testWidgets('nenalezenou zakázku jde dotáhnout z Heliosu a otevře se', (
      tester,
    ) async {
      await naZakazky(tester);
      zdroj.poSynchronizaci = [
        buildOrderDto(id: 'ZK-26-0003', licensePlate: '9Z9 1234'),
      ];
      await napis(tester, '9Z9 1234');

      expect(find.byType(OrderCard), findsNothing);
      await tester.tap(find.text('Načíst nové zakázky z Heliosu'));
      await tester.pumpAndSettle();

      expect(zdroj.pocetSynchronizaci, 1);
      // Kvůli ní se načítalo - otevře se rovnou.
      expect(find.byType(OrderDetailScreen), findsOneWidget);
      expect(find.textContaining('ZK-26-0003'), findsWidgets);
    });

    testWidgets('bez hledaného textu se Helios nenabízí', (tester) async {
      await naZakazky(tester);
      await napis(tester, 'xx');
      expect(find.text('Načíst nové zakázky z Heliosu'), findsNothing);
    });

    testWidgets('po naskenování se jediná zakázka otevře rovnou', (
      tester,
    ) async {
      await naZakazky(tester);

      final kontejner = ProviderScope.containerOf(
        tester.element(find.byType(OrdersListScreen)),
      );
      // Tak to po naskenování dělá router.
      kontejner.read(otevritJedinouZakazkuProvider.notifier).state = true;
      kontejner.read(orderFilterProvider.notifier).setQuery('2BK 9485');
      await tester.pumpAndSettle();

      expect(find.byType(OrderDetailScreen), findsOneWidget);

      // Po návratu je naskenovaná SPZ v poli hledání a zakázka se znovu
      // sama neotvírá.
      await zpet(tester);
      expect(find.byType(OrderDetailScreen), findsNothing);
      final pole = tester.widget<TextField>(
        find.descendant(
          of: find.byType(OrdersListScreen),
          matching: find.byType(TextField),
        ),
      );
      expect(pole.controller!.text, '2BK 9485');
    });

    testWidgets('po naskenování víc zakázek zůstane seznam', (tester) async {
      await naZakazky(tester);

      final kontejner = ProviderScope.containerOf(
        tester.element(find.byType(OrdersListScreen)),
      );
      kontejner.read(otevritJedinouZakazkuProvider.notifier).state = true;
      // „ZK-26" mají obě zakázky.
      kontejner.read(orderFilterProvider.notifier).setQuery('ZK-26');
      await tester.pumpAndSettle();

      expect(find.byType(OrderDetailScreen), findsNothing);
      expect(find.byType(OrderCard), findsNWidgets(2));
    });
  });
}
