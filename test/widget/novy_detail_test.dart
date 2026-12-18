import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/core/theme/app_theme.dart';
import 'package:renoworkshop/src/core/utils/kontakt_odkazy.dart';
import 'package:renoworkshop/src/features/orders/presentation/screens/order_detail_screen.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/fotodokumentace/domain/entities/fotka.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/zavada.dart';
import 'package:renoworkshop/src/features/orders/presentation/novy_detail/barvy_noveho_detailu.dart';
import 'package:renoworkshop/src/features/orders/presentation/novy_detail/info_panel.dart';
import 'package:renoworkshop/src/features/orders/presentation/novy_detail/qr_kolegovi.dart';
import 'package:share_plus/share_plus.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/domain/nastaveni_uctu.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../helpers/fake_service_order_data_source.dart';

/// Nový vzhled detailu zakázky (přechod od 1. 12. 2026) - přepínač
/// a kostra. Další části doplní vlastní testy.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('cs_CZ');
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
  });

  late PametoveNastaveni uloziste;

  Future<void> otevriDetail(
    WidgetTester tester, {
    // Detail je na tabletu vedle seznamu (380 px + navigace) - aby měl
    // přes 900 px, musí být obrazovka široká.
    Size velikost = const Size(1500, 1000),
    bool novy = false,
  }) async {
    tester.view.physicalSize = velikost;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    uloziste = PametoveNastaveni(Nastaveni(novyDetail: novy));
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
            FakeServiceOrderDataSource([
              buildOrderDto(licensePlate: '7AL 5000', model: 'BMW X5'),
            ]),
          ),
          nastaveniUlozisteProvider.overrideWithValue(uloziste),
        ],
        child: const RenoWorkshopApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('7AL 5000').first);
    await tester.pumpAndSettle();
  }

  testWidgets('tablet: přepínač jen v Nastavení, ne v detailu', (tester) async {
    await otevriDetail(tester);
    expect(find.byKey(const Key('novy-detail-panel')), findsNothing);
    expect(find.text('Nový vzhled detailu'), findsNothing);
  });

  testWidgets('tablet: panel 300 px, v menu ⋯ přepínač vzhledu není', (
    tester,
  ) async {
    await otevriDetail(tester, novy: true);
    expect(find.byKey(const Key('novy-detail-panel')), findsOneWidget);
    expect(find.byKey(const Key('novy-detail-spz')), findsOneWidget);
    // Panel má pevnou šířku 300 px.
    expect(
      tester.getSize(find.byKey(const Key('novy-detail-panel'))).width,
      RozmeryNovehoDetailu.sirkaPanelu,
    );
    // V menu ⋯ přepínač vzhledu není.
    await tester.tap(find.byKey(const Key('novy-detail-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Nový vzhled detailu'), findsNothing);
  });

  testWidgets('telefon: tmavá hlavička se SPZ a menu ⋯', (tester) async {
    await otevriDetail(tester, velikost: const Size(390, 844), novy: true);
    expect(find.byKey(const Key('novy-detail-hlavicka')), findsOneWidget);
    expect(find.byKey(const Key('novy-detail-panel')), findsNothing);
    // Menu ⋯ v hlavičce i ve sbalené liště (ta je zatím schovaná).
    expect(find.byKey(const Key('novy-detail-menu')), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('volba na účtu: výchozí nový se neposílá, dokud tam nic není', () {
    Map<String, Object?> casti(bool novy, [Map<String, Object?>? z]) =>
        castiAplikace(
          Nastaveni(novyDetail: novy),
          const PohledPlanu(),
          z ?? {},
        );
    expect(casti(true).containsKey('newDetail'), isFalse);
    expect(casti(false)['newDetail'], isFalse);
    expect(casti(true, {'newDetail': false})['newDetail'], isTrue);
    expect(
      nastaveniZUctu(const Nastaveni(), {'newDetail': false}).novyDetail,
      isFalse,
    );
    // Kdo nikdy nevolil, má nový.
    expect(nastaveniZUctu(const Nastaveni(), {}).novyDetail, isTrue);
  });

  test('barva v panelu: stejný kód laku jako v Průběhu opravy', () {
    const plan = {
      'from': '2026-08-20',
      'to': '2026-08-22',
      'paintCode': '416',
      'note': '',
      'status': 'naplanovano',
      'blocks': <Object>[],
    };
    const helios = {'code': '475', 'name': 'Black Sapphire'};
    String? barva({Map<String, dynamic>? plan, Map<String, dynamic>? color}) =>
        popisBarvy(
          buildOrderDto(bodyshopPlan: plan, vehicleColor: color).toDomain(),
        );
    expect(barva(), isNull);
    expect(barva(color: helios), '475 · Black Sapphire');
    // Kód z plánovače, i když Helios barvu nemá.
    expect(barva(plan: plan), '416');
    expect(barva(plan: plan, color: helios), '416');
    expect(
      barva(plan: {...plan, 'paintCode': '475'}, color: helios),
      '475 · Black Sapphire',
    );
  });

  test('barvy: tmavý vzhled odvozený, panel zůstává tmavý', () {
    expect(BarvyNovehoDetailu.svetle.panel, const Color(0xFF0E1B2C));
    expect(BarvyNovehoDetailu.svetle.primarni, const Color(0xFF1F6FD1));
    expect(BarvyNovehoDetailu.tmave.panel.computeLuminance(), lessThan(0.05));
    expect(
      BarvyNovehoDetailu.tmave.pozadi.computeLuminance(),
      lessThan(BarvyNovehoDetailu.svetle.pozadi.computeLuminance()),
    );
  });

  group('panel', () {
    late List<Uri> otevrene;
    late List<ShareParams> sdilene;

    Future<void> otevri(
      WidgetTester tester, {
      Size velikost = const Size(900, 1100),
      Map<String, dynamic>? kontakt,
      Map<String, dynamic>? pojistovna,
    }) async {
      otevrene = [];
      sdilene = [];
      tester.view.physicalSize = velikost;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      uloziste = PametoveNastaveni(const Nastaveni(novyDetail: true));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serviceOrderDataSourceProvider.overrideWithValue(
              FakeServiceOrderDataSource([
                buildOrderDto(
                  id: 'ZK-26-0001',
                  licensePlate: '7AL 5000',
                  customerName: 'Bonton a.s.',
                  handoverContact: kontakt,
                  insurer: pojistovna,
                  insuranceClaimNumber: '5405939226',
                ),
              ]),
            ),
            nastaveniUlozisteProvider.overrideWithValue(uloziste),
            otevritOdkazProvider.overrideWithValue((odkaz) async {
              otevrene.add(odkaz);
              return true;
            }),
            sdiletProvider.overrideWithValue((p) async => sdilene.add(p)),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: OrderDetailScreen(
              orderId: 'ZK-26-0001',
              onBack: () {},
              onFotodokumentace: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('údaje a akce v panelu, volat a e-mail kontaktu', (
      tester,
    ) async {
      await otevri(
        tester,
        kontakt: const {
          'id': 7,
          'name': 'Zdeněk Kozák',
          'phone': '+420 603 118 442',
          'email': 'z.kozak@example.cz',
        },
        pojistovna: const {'name': 'UNIQA'},
      );
      // Detail 900 px (bez seznamu vedle) - panel, ne telefon.
      expect(find.byKey(const Key('novy-detail-panel')), findsOneWidget);
      // Stav Helios jen v horní liště, ne v panelu.
      // Stav Helios pod číslem zakázky i na tabletu, ne v liště.
      expect(find.text('Helios: Zpracováváno'), findsOneWidget);
      expect(find.byKey(const Key('nd-helios-hlavicka')), findsOneWidget);
      expect(find.text('Bonton a.s.'), findsOneWidget);
      expect(find.text('Zdeněk Kozák'), findsOneWidget);
      expect(find.text('UNIQA · PU 5405939226'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('novy-detail-panel')),
          matching: find.text('Stání 1'),
        ),
        findsOneWidget,
      );
      // Odkaz pro zákazníka jen v menu ⋯, pod číslem zakázky ne.
      expect(find.byKey(const Key('nd-odkaz-zakaznika')), findsNothing);
      await tester.tap(find.byKey(const Key('novy-detail-menu')).first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('nd-menu-odkaz')), findsOneWidget);
      // Odkaz pro kolegu: okno s QR kódem a sdílením odkazu na zakázku.
      await tester.tap(find.byKey(const Key('nd-menu-qr')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('qr-kolegovi')), findsOneWidget);
      expect(find.byKey(const Key('qr-kolegovi-kod')), findsOneWidget);
      await tester.tap(find.byKey(const Key('qr-kolegovi-sdilet')));
      await tester.pump();
      expect(sdilene, hasLength(1));
      expect(
        sdilene.single.subject,
        startsWith('RenoWorkshop · Zakázka ZK-26-0001 · 7AL 5000'),
      );
      expect(
        sdilene.single.text,
        endsWith('\nhttps://renoworkshop.web.app/z/ZK-26-0001'),
      );
      await tester.tap(find.text('Zavřít'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('qr-kolegovi')), findsNothing);
      // Kopíruje se klepnutím přímo na VIN / SPZ, tlačítko Kopírovat není.
      expect(find.byKey(const Key('nd-kopirovat-vin')), findsNothing);
      String? schranka;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (volani) async {
          if (volani.method == 'Clipboard.setData') {
            schranka = (volani.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await tester.tap(find.byKey(const Key('nd-vin')));
      await tester.pump();
      expect(find.text('VIN zkopírován'), findsOneWidget);
      expect(schranka, isNotEmpty);
      await tester.tap(find.byType(SpzStitek));
      await tester.pump();
      expect(find.text('SPZ zkopírována'), findsOneWidget);
      ScaffoldMessenger.of(
        tester.element(find.byType(SpzStitek)),
      ).hideCurrentSnackBar();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('nd-prevzit')), findsOneWidget);
      expect(find.byKey(const Key('nd-obalka-priradit')), findsOneWidget);
      expect(find.text('Nepřiřazena'), findsOneWidget);

      // Panel (tablet): Telefon otevře nabídku s celým číslem, Volat volá.
      expect(find.text('Telefon'), findsOneWidget);
      await tester.tap(find.byKey(const Key('nd-volat')));
      await tester.pumpAndSettle();
      expect(otevrene, isEmpty);
      expect(find.text('+420 603 118 442'), findsOneWidget);
      await tester.tap(find.byKey(const Key('nd-kontakt-akce')));
      await tester.pumpAndSettle();
      // E-mail: Napsat a Kopírovat.
      await tester.tap(find.byKey(const Key('nd-email')));
      await tester.pumpAndSettle();
      expect(find.text('z.kozak@example.cz'), findsOneWidget);
      expect(find.text('Napsat'), findsOneWidget);
      await tester.tap(find.byKey(const Key('nd-kontakt-akce')));
      await tester.pumpAndSettle();
      expect(otevrene.map((o) => '$o'), [
        'tel:+420603118442',
        'mailto:z.kozak@example.cz',
      ]);
      await tester.tap(find.byKey(const Key('nd-email')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nd-kontakt-kopirovat')));
      await tester.pumpAndSettle();
      expect(find.text('E-mail zkopírován'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('telefon: Telefon ukáže nabídku s číslem jako na tabletu', (
      tester,
    ) async {
      await otevri(
        tester,
        velikost: const Size(390, 844),
        kontakt: const {
          'id': 7,
          'name': 'Zdeněk Kozák',
          'phone': '+420 603 118 442',
          'email': 'z.kozak@example.cz',
        },
      );
      // Klepnutí nevolá rovnou - nabídka s číslem, Volat a Kopírovat.
      await tester.tap(find.byKey(const Key('nd-volat')));
      await tester.pumpAndSettle();
      expect(otevrene, isEmpty);
      expect(find.text('+420 603 118 442'), findsOneWidget);
      await tester.tap(find.byKey(const Key('nd-kontakt-akce')));
      await tester.pumpAndSettle();
      expect(otevrene.map((o) => '$o'), ['tel:+420603118442']);

      await tester.tap(find.byKey(const Key('nd-volat')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nd-kontakt-kopirovat')));
      await tester.pumpAndSettle();
      expect(find.text('Telefon zkopírován'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('bez kontaktu Telefon a E-mail nejdou, Skrýt údaje z menu', (
      tester,
    ) async {
      await otevri(tester);
      final volat = tester.widget<TextButton>(
        find.descendant(
          of: find.byKey(const Key('nd-volat')),
          matching: find.byType(TextButton),
        ),
      );
      expect(volat.onPressed, isNull);

      // Zpracovává: skupina a člověk pod sebou, každý s vlastním tlačítkem.
      final skupina = find.byKey(const Key('nd-skupina-zmenit'));
      final clovek = find.byKey(const Key('nd-zpracovatel-zmenit'));
      expect(skupina, findsOneWidget);
      expect(clovek, findsOneWidget);
      expect(
        tester.getTopLeft(clovek).dy,
        greaterThan(tester.getBottomLeft(skupina).dy - 1),
      );

      // Skrýt údaje tlačítkem pod vozem, jako v původním detailu.
      await tester.tap(find.byKey(const Key('nd-skryt-udaje')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('nd-zakaznik')), findsNothing);
      expect(find.byKey(const Key('novy-detail-spz')), findsOneWidget);
      expect(find.text('Zobrazit údaje'), findsOneWidget);
      expect(uloziste.nacti().skrytUdaje, isTrue);
      await tester.tap(find.byKey(const Key('nd-skryt-udaje')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('nd-zakaznik')), findsOneWidget);
    });

    testWidgets('telefon: hlavička se údaji, po odrolování sbalená', (
      tester,
    ) async {
      await otevri(tester, velikost: const Size(390, 844));
      expect(find.byKey(const Key('novy-detail-hlavicka')), findsOneWidget);
      expect(find.byKey(const Key('novy-detail-panel')), findsNothing);
      expect(find.byKey(const Key('nd-karta-vozu')), findsOneWidget);
      // VIN hned pod modelem, nad barvou - jako na tabletu a webu.
      expect(find.byKey(const Key('nd-vin')), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const Key('nd-vin'))).dy,
        lessThan(tester.getTopLeft(find.byKey(const Key('nd-barva'))).dy),
      );
      // Stav Helios v hlavičce (horní lišta na telefonu není).
      expect(find.byKey(const Key('nd-helios-hlavicka')), findsOneWidget);
      expect(find.text('Helios: Zpracováváno'), findsOneWidget);
      final sbalena = find.byKey(const Key('nd-sbalena-hlavicka'));
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.ancestor(
                of: sbalena,
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity,
        0,
      );

      // Nad zákazníkem číslo zakázky a model.
      expect(
        tester.widget<Text>(find.byKey(const Key('nd-sbalena-zakazka'))).data,
        'ZK-26-0001 · BMW 320d',
      );

      await tester.drag(find.byType(NestedScrollView), const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.ancestor(
                of: sbalena,
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity,
        1,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('karta probíhajícího kroku', () {
    Future<void> otevri(
      WidgetTester tester, {
      Size velikost = const Size(1000, 1100),
    }) async {
      tester.view.physicalSize = velikost;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      uloziste = PametoveNastaveni(const Nastaveni(novyDetail: true));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serviceOrderDataSourceProvider.overrideWithValue(
              FakeServiceOrderDataSource([buildOrderDto(id: 'ZK-26-0001')]),
            ),
            nastaveniUlozisteProvider.overrideWithValue(uloziste),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: OrderDetailScreen(
              orderId: 'ZK-26-0001',
              onBack: () {},
              onFotodokumentace: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('běží krok: Dokončit, hláška bez Zpět, karta se vymění', (
      tester,
    ) async {
      await otevri(tester);
      final karta = find.byKey(const Key('nd-karta-kroku'));
      expect(
        find.descendant(of: karta, matching: find.text('Právě probíhá')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: karta, matching: find.text('Klempířské práce')),
        findsOneWidget,
      );
      // Kdo a kdy krok naposledy změnil - pod krokem v kartě i v ose.
      final zmena = find.descendant(
        of: karta,
        matching: find.byKey(const Key('nd-zmena-kroku')),
      );
      expect(zmena, findsOneWidget);
      expect(
        tester.widget<Text>(zmena).textSpan!.toPlainText(),
        matches(RegExp(r'^\S* ?zahájeno · .+ · .+\d:\d\d$')),
      );
      // V kartě jediné plné tlačítko - Dokončit. (Pod kartou je zatím
      // původní osa průběhu s vlastním Dokončit - nahradí ji část 4.)
      expect(
        find.descendant(of: karta, matching: find.byType(FilledButton)),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('nd-dokoncit')));
      await tester.pumpAndSettle();
      expect(find.text('Klempířské práce dokončen'), findsOneWidget);
      expect(find.widgetWithText(SnackBarAction, 'Zpět'), findsNothing);
      // Nic dalšího není (zakázka bez plánu) - nabídne Přidat stav.
      expect(find.byKey(const Key('nd-dokoncit')), findsNothing);
      expect(find.byKey(const Key('nd-krok-dokonceny')), findsOneWidget);
      expect(find.byKey(const Key('nd-pridat-stav')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('telefon: karta se vejde, tlačítka pod textem', (tester) async {
      await otevri(tester, velikost: const Size(390, 844));
      expect(find.byKey(const Key('nd-karta-kroku')), findsOneWidget);
      expect(find.byKey(const Key('nd-dokoncit')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('průběh opravy', () {
    Map<String, dynamic> ukon(int id, String od, String do_, String typ) => {
      'id': id,
      'type': {'code': typ, 'label': typ.toUpperCase(), 'color': '#000'},
      'from': od,
      'to': do_,
      'note': '',
      'status': 'naplanovano',
    };

    Future<void> otevri(WidgetTester tester, Size velikost) async {
      tester.view.physicalSize = velikost;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      uloziste = PametoveNastaveni(const Nastaveni(novyDetail: true));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serviceOrderDataSourceProvider.overrideWithValue(
              FakeServiceOrderDataSource([
                buildOrderDto(
                  id: 'ZK-26-0001',
                  utvar: '11215',
                  canPlanBodyshop: true,
                  bodyshopPlan: {
                    'from': '2026-08-20',
                    'to': '2026-08-22',
                    'paintCode': '416',
                    'note': '',
                    'status': 'naplanovano',
                    'blocks': [
                      ukon(1, '2026-08-20', '2026-08-21', 'klempirna'),
                      ukon(2, '2026-08-22', '2026-08-22', 'lakovna'),
                    ],
                  },
                ),
              ]),
            ),
            nastaveniUlozisteProvider.overrideWithValue(uloziste),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: OrderDetailScreen(
              orderId: 'ZK-26-0001',
              onBack: () {},
              onFotodokumentace: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('tablet: vodorovná osa, Zaplánovat, ⋯ u kroku', (tester) async {
      await otevri(tester, const Size(1300, 1100));
      final prubeh = find.byKey(const Key('nd-prubeh'));
      expect(prubeh, findsOneWidget);
      // Přijato, dva kroky, mezera do termínu (26. 8.); bod Dokončení není.
      expect(
        find.descendant(of: prubeh, matching: find.text('Dokončení')),
        findsNothing,
      );
      for (final nazev in ['Přijato', 'KLEMPIRNA', 'LAKOVNA']) {
        expect(
          find.descendant(of: prubeh, matching: find.text(nazev)),
          findsOneWidget,
          reason: nazev,
        );
      }
      expect(find.byKey(const Key('nd-bod-zaplanovat')), findsOneWidget);
      expect(find.byKey(const Key('nd-otevrit-planovac')), findsOneWidget);
      // Plán v srpnu: klempírna běží přes plán, lakovna nezačala (červený
      // okraj bodu); v kartě probíhajícího kroku stejný štítek jako v ose.
      expect(find.byKey(const Key('nd-bod-po-planu')), findsOneWidget);
      expect(
        find.descendant(
          of: prubeh,
          matching: find.byKey(const Key('nd-stitek-cervena')),
        ),
        findsNWidgets(2),
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('nd-karta-kroku')),
          matching: find.textContaining('přes plán o '),
        ),
        findsOneWidget,
      );
      // Úkony z plánovače mají nenápadný štítek Plánovač, Přijato ne.
      expect(
        find.descendant(
          of: prubeh,
          matching: find.byKey(const Key('stitek-planovac')),
        ),
        findsNWidgets(2),
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('nd-karta-kroku')),
          matching: find.text('Plánovač'),
        ),
        findsOneWidget,
      );
      // Starou osu nový detail nemá.
      expect(find.byKey(const Key('osa-prubehu')), findsNothing);

      await tester.tap(find.byKey(const Key('nd-menu-kroku-2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('osa-upravit-ukon')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('telefon: svislá osa obráceně, dny do termínu', (tester) async {
      await otevri(tester, const Size(390, 1600));
      // Nejnovější nahoře, Přijato dole.
      final lakovna = tester.getTopLeft(find.text('LAKOVNA')).dy;
      final prijato = tester.getTopLeft(find.text('Přijato')).dy;
      expect(lakovna, lessThan(prijato));
      expect(find.byKey(const Key('nd-do-terminu')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('závady a úkony', () {
    const zavada = Zavada(
      id: '77',
      nazev: 'Oprava předního nárazníku',
      text: '-----\nVýměna: P nárazník\nLakování: -\n-----\nKontrola kapoty.',
    );

    Future<void> otevri(
      WidgetTester tester,
      Size velikost, {
      List<Fotka> fotky = const [],
    }) async {
      tester.view.physicalSize = velikost;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      uloziste = PametoveNastaveni(const Nastaveni(novyDetail: true));
      final zdroj = FakeServiceOrderDataSource([
        buildOrderDto(id: 'ZK-26-0001', defects: const [zavada]),
      ]);
      zdroj.fotky['ZK-26-0001'] = [...fotky];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serviceOrderDataSourceProvider.overrideWithValue(zdroj),
            nastaveniUlozisteProvider.overrideWithValue(uloziste),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: OrderDetailScreen(
              orderId: 'ZK-26-0001',
              onBack: () {},
              onFotodokumentace: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('původní karta závad, fotka místa v panelu, bez fotek', (
      tester,
    ) async {
      await otevri(
        tester,
        const Size(1400, 1400),
        fotky: [
          Fotka(
            id: 'f1',
            kategorie: KategorieFotky.umisteni,
            nahranoAt: DateTime(2026, 12, 1, 9),
          ),
        ],
      );
      // Kde stojí v panelu s fotkou místa.
      expect(
        find.descendant(
          of: find.byKey(const Key('nd-kde-stoji')),
          matching: find.byKey(const Key('fotka-mista')),
        ),
        findsOneWidget,
      );
      // Fotodokumentace jen v záložce Dokumenty.
      expect(find.byKey(const Key('otevrit-fotodokumentaci')), findsNothing);
      // Široký detail: pracovní list jako pravý sloupec vedle kroku,
      // průběhu i závad.
      expect(find.byKey(const Key('nd-bocni-list')), findsOneWidget);
      expect(find.byKey(const Key('nd-dvojice')), findsNothing);
      final list = tester.getRect(find.text('PRACOVNÍ LIST / POZNÁMKY'));
      final krok = tester.getRect(find.byKey(const Key('nd-karta-kroku')));
      expect(list.left, greaterThan(krok.right));
      // Text z Heliosu beze změny jako v původním detailu.
      expect(find.textContaining('Lakování: -'), findsOneWidget);

      final zahajit = find.byKey(const Key('zavada-zahajit-77'));
      await tester.ensureVisible(zahajit);
      await tester.pumpAndSettle();
      await tester.tap(zahajit);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Zahájit'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('zavada-dokoncit-77')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('střední šířka: závady vedle pracovního listu', (tester) async {
      await otevri(tester, const Size(1150, 1200));
      expect(find.byKey(const Key('nd-dvojice')), findsOneWidget);
      expect(find.byKey(const Key('nd-bocni-list')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('telefon: závady pod sebou, nic nepřeteče', (tester) async {
      await otevri(tester, const Size(390, 844));
      expect(find.byKey(const Key('nd-dvojice')), findsNothing);
      expect(find.byKey(const Key('nd-bocni-list')), findsNothing);
      // Posouvá se celá stránka (hlavička odjede, pak obsah) - jako prstem.
      await tester.scrollUntilVisible(
        find.byKey(const Key('zavady-karta')),
        300,
        scrollable: find
            .descendant(
              of: find.byType(NestedScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('dlouhá osa se posune k probíhajícímu kroku', (tester) async {
    tester.view.physicalSize = const Size(1000, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    uloziste = PametoveNastaveni(const Nastaveni(novyDetail: true));
    // Osm úkonů před probíhajícími klempířskými pracemi (20. 8.).
    final bloky = [
      for (var i = 1; i <= 8; i++)
        {
          'id': i,
          'type': {'code': 'u$i', 'label': 'UKON$i', 'color': '#000'},
          'from': '2026-08-${(9 + i).toString().padLeft(2, '0')}',
          'to': '2026-08-${(9 + i).toString().padLeft(2, '0')}',
          'note': '',
          'status': 'naplanovano',
        },
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serviceOrderDataSourceProvider.overrideWithValue(
            FakeServiceOrderDataSource([
              buildOrderDto(
                id: 'ZK-26-0001',
                canPlanBodyshop: true,
                bodyshopPlan: {
                  'from': '2026-08-10',
                  'to': '2026-08-17',
                  'paintCode': null,
                  'note': '',
                  'status': 'naplanovano',
                  'blocks': bloky,
                },
              ),
            ]),
          ),
          nastaveniUlozisteProvider.overrideWithValue(uloziste),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: OrderDetailScreen(
            orderId: 'ZK-26-0001',
            onBack: () {},
            onFotodokumentace: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final posun = find.byKey(const Key('nd-osa-posun'));
    expect(posun, findsOneWidget);
    final ovladac = tester.widget<SingleChildScrollView>(posun).controller!;
    expect(ovladac.offset, greaterThan(0));
    // Probíhající krok je v okně osy, ne za okrajem.
    final okno = tester.getRect(posun);
    final krok = tester.getCenter(
      find.descendant(of: posun, matching: find.text('Klempířské práce')),
    );
    expect(okno.contains(krok), isTrue);
    expect(tester.takeException(), isNull);
  });
}
