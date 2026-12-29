import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:renoworkshop/src/core/platform/kanal_zarizeni.dart';
import 'package:renoworkshop/src/core/theme/app_theme.dart';
import 'package:renoworkshop/src/features/fotodokumentace/domain/entities/fotka.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/controllers/foceni_controller.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/controllers/fotky_providers.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/screens/seriove_foceni_screen.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/widgets/foceni_snimky.dart';
import 'package:renoworkshop/src/features/orders/domain/repositories/service_order_repository.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

import '../helpers/fake_service_order_data_source.dart';
import '../helpers/falesna_kamera.dart';

class _Kanal extends KanalZarizeni {
  final List<bool> nezhasina = [];
  int nastaveni = 0;

  @override
  Future<void> nezhasinej(bool zapnuto) async => nezhasina.add(zapnuto);

  @override
  Future<void> otevriNastaveni() async => nastaveni++;
}

const _telefon = Size(390, 844);
const _telefonNaSirku = Size(844, 390);
const _maly = Size(360, 640);
const _tabletNaVysku = Size(820, 1180);
const _tablet = Size(1180, 820);

void main() {
  const klic = ('ZK-1', KategorieFotky.exterier);
  late CameraPlatform puvodni;
  late FalesnaKamera kamera;
  late FakeServiceOrderDataSource zdroj;
  late ProviderContainer k;
  late _Kanal kanal;
  final jpeg = Uint8List.fromList(
    img.encodeJpg(img.Image(width: 8, height: 8)),
  );

  setUp(() {
    puvodni = CameraPlatform.instance;
    kamera = FalesnaKamera()..maBlesk = true;
    CameraPlatform.instance = kamera;
  });
  tearDown(() {
    CameraPlatform.instance = puvodni;
    kamera.uklid();
  });

  FoceniController ovladani() => k.read(foceniProvider(klic).notifier);
  List<NahravanaFotka> snimky() => k.read(rozfoceneFotkyProvider(klic));
  Finder tl(String klic) => find.byKey(Key(klic));

  /// Focení otevřené přes jinou obrazovku - jde z něj tedy odejít.
  Future<void> otevri(
    WidgetTester tester, {
    Size velikost = _telefon,
    int snimku = 0,
    double pismo = 1,
    bool tmavy = false,
    Nastaveni nastaveni = const Nastaveni(),
  }) async {
    tester.view
      ..physicalSize = velikost
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = pismo;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    kanal = _Kanal();
    zdroj = FakeServiceOrderDataSource([
      buildOrderDto(id: 'ZK-1', licensePlate: '8B4 2197'),
    ]);
    k = ProviderContainer(
      overrides: [
        serviceOrderDataSourceProvider.overrideWithValue(zdroj),
        pripravaFotkyProvider.overrideWithValue((d) async => d),
        kanalZarizeniProvider.overrideWithValue(kanal),
        nastaveniUlozisteProvider.overrideWithValue(
          PametoveNastaveni(nastaveni),
        ),
      ],
    );
    addTearDown(k.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: k,
        child: MaterialApp(
          theme: tmavy ? AppTheme.dark() : AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SerioveFoceniScreen(
                      orderId: 'ZK-1',
                      kategorie: KategorieFotky.exterier,
                    ),
                  ),
                ),
                child: const Text('Fotit'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Fotit'));
    await tester.pumpAndSettle();
    for (var i = 0; i < snimku; i++) {
      ovladani().vyfoceno(jpeg);
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<void> klepni(WidgetTester tester, Finder co) async {
    // Na nízkém displeji s velkým písmem se obsah okna posouvá.
    await tester.ensureVisible(co);
    await tester.pumpAndSettle();
    await tester.tap(co);
    await tester.pumpAndSettle();
  }

  Finder obrazovka() => find.byType(SerioveFoceniScreen);

  group('telefon', () {
    testWidgets('spoušť přidá snímek a nic neodešle', (tester) async {
      await otevri(tester);
      expect(find.byType(CameraPreview), findsOneWidget);
      expect(find.text('Exteriér (dokola vozu)'), findsOneWidget);
      expect(find.textContaining('8B4 2197'), findsOneWidget);
      expect(tl('foceni-nahled'), findsNothing);
      expect(tl('foceni-hotovo'), findsNothing);

      await tester.tap(tl('foceni-spoust'));
      // Fotka se čte ze souboru - skutečné I/O běží jen v runAsync.
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      expect(snimky(), hasLength(1));
      expect(tl('foceni-nahled'), findsOneWidget);
      expect(tl('foceni-hotovo'), findsOneWidget);
      expect(zdroj.pokusyNahrani, 0);
      // Odeslat jde až z kontroly.
      expect(find.textContaining('Nahrát na server'), findsNothing);
    });

    testWidgets('kontrola, nahrání a zpět na zakázku', (tester) async {
      await otevri(tester, snimku: 5);
      await klepni(tester, tl('foceni-hotovo'));
      expect(find.text('Zkontrolujte před nahráním'), findsOneWidget);
      expect(find.text('Exteriér · 5 fotek · asi 0,1 MB'), findsOneWidget);
      expect(
        find.text('Zatím je vše jen v telefonu. Klepnutím snímek zvětšíte.'),
        findsOneWidget,
      );

      await klepni(tester, find.text('Nahrát na server (5)'));
      expect(find.text('Vše je na serveru'), findsOneWidget);
      expect(find.textContaining('5 fotek · Exteriér'), findsOneWidget);
      expect(find.textContaining('Zakázka ZK-1'), findsOneWidget);
      expect(zdroj.fotky['ZK-1'], hasLength(5));
      expect(kanal.nezhasina, [true, false]);

      await klepni(tester, find.text('Zpět na zakázku'));
      expect(obrazovka(), findsNothing);
    });

    testWidgets('po nahrání jde fotit dál od nuly', (tester) async {
      await otevri(tester, snimku: 1);
      await klepni(tester, tl('foceni-hotovo'));
      await klepni(tester, tl('foceni-nahrat'));
      await klepni(tester, find.text('Pokračovat ve focení'));
      expect(tl('foceni-spoust'), findsOneWidget);
      expect(tl('foceni-nahled'), findsNothing);
    });

    testWidgets('z kontroly vede zpět šipka, Dofotit i systémové zpět', (
      tester,
    ) async {
      await otevri(tester, snimku: 1);
      for (final zpet in <Future<void> Function()>[
        () => tester.tap(tl('foceni-zpet')),
        () => tester.tap(tl('foceni-dofotit')),
        () => tester.binding.handlePopRoute(),
      ]) {
        await klepni(tester, tl('foceni-nahled'));
        expect(tl('foceni-spoust'), findsNothing);
        await zpet();
        await tester.pumpAndSettle();
        expect(tl('foceni-spoust'), findsOneWidget);
      }
    });

    testWidgets('křížek na náhledu smaže a Vrátit vrátí', (tester) async {
      await otevri(tester, snimku: 2);
      await klepni(tester, tl('foceni-hotovo'));
      await klepni(tester, find.bySemanticsLabel('Smazat: Fotka 1 z 2'));
      expect(find.text('Fotka smazána'), findsOneWidget);
      expect(snimky(), hasLength(1));
      await klepni(tester, tl('foceni-vratit'));
      expect(snimky(), hasLength(2));
      expect(find.text('Fotka smazána'), findsNothing);

      await klepni(tester, find.bySemanticsLabel('Smazat: Fotka 1 z 2'));
      await klepni(tester, find.bySemanticsLabel('Smazat: Fotka 1 z 1'));
      expect(find.text('Nahrát na server'), findsOneWidget);
      expect(tl('foceni-zahodit-vse'), findsNothing);
      await tester.pump(FoceniController.dobaVraceni);
      await tester.pump();
      expect(find.text('Fotka smazána'), findsNothing);
      // Bez snímků se nic neposílá a odejít jde bez ptaní.
      await klepni(tester, tl('foceni-nahrat'));
      expect(zdroj.pokusyNahrani, 0);
      await klepni(tester, tl('foceni-zpet'));
      await klepni(tester, tl('foceni-zpet'));
      expect(obrazovka(), findsNothing);
    });

    testWidgets('zvětšený snímek jde smazat', (tester) async {
      await otevri(tester, snimku: 3);
      await klepni(tester, tl('foceni-hotovo'));
      await klepni(tester, find.byType(DlazdiceSnimku).at(1));
      expect(find.text('Fotka 2 z 3'), findsOneWidget);
      await klepni(tester, find.byTooltip('Další fotka'));
      expect(find.text('Fotka 3 z 3'), findsOneWidget);
      final posledni = snimky().last.klic;
      await klepni(tester, tl('snimek-smazat'));
      expect(snimky().map((f) => f.klic), isNot(contains(posledni)));
      expect(find.text('Fotka smazána'), findsOneWidget);
      await tester.pump(FoceniController.dobaVraceni);
    });

    testWidgets('bez snímků se zavře rovnou', (tester) async {
      await otevri(tester);
      await klepni(tester, tl('foceni-zpet'));
      expect(obrazovka(), findsNothing);
    });

    testWidgets('odchod s nenahranými se zeptá', (tester) async {
      await otevri(tester, snimku: 2);
      await klepni(tester, tl('foceni-zpet'));
      expect(find.text('Odejít bez nahrání?'), findsOneWidget);
      expect(
        find.text('V telefonu máte 2 fotky. Na serveru zatím nic z toho není.'),
        findsOneWidget,
      );
      // Klepnutí mimo okno ho jen zavře.
      await tester.tapAt(const Offset(200, 100));
      await tester.pumpAndSettle();
      expect(find.text('Odejít bez nahrání?'), findsNothing);
      expect(tl('foceni-spoust'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await klepni(tester, find.text('Zpět k focení'));
      expect(snimky(), hasLength(2));

      await klepni(tester, tl('foceni-zpet'));
      await klepni(tester, find.text('Zkontrolovat a nahrát'));
      expect(find.text('Zkontrolujte před nahráním'), findsOneWidget);

      await klepni(tester, tl('foceni-zpet'));
      await klepni(tester, tl('foceni-zpet'));
      await klepni(tester, find.text('Zahodit a odejít'));
      expect(obrazovka(), findsNothing);
      expect(snimky(), isEmpty);
      expect(zdroj.pokusyNahrani, 0);
    });

    testWidgets('zahodit vše se zeptá a zavře focení', (tester) async {
      await otevri(tester, snimku: 5);
      await klepni(tester, tl('foceni-hotovo'));
      await klepni(tester, tl('foceni-zahodit-vse'));
      expect(
        find.text('Smaže se 5 fotek. Obnovit to nepůjde.'),
        findsOneWidget,
      );
      await klepni(tester, find.text('Ponechat'));
      expect(snimky(), hasLength(5));
      await klepni(tester, tl('foceni-zahodit-vse'));
      await klepni(tester, find.text('Zahodit'));
      expect(obrazovka(), findsNothing);
      expect(snimky(), isEmpty);
    });

    testWidgets('zastavení nahrávání', (tester) async {
      await otevri(tester, snimku: 3);
      var brana = Completer<void>();
      zdroj.branaNahravani = () => brana.future;
      await klepni(tester, tl('foceni-hotovo'));
      await tester.tap(tl('foceni-nahrat'));
      await tester.pumpAndSettle();
      expect(find.text('Na serveru 0 z 3'), findsOneWidget);
      final prvni = brana;
      brana = Completer<void>();
      prvni.complete();
      await tester.pumpAndSettle();
      expect(find.text('Na serveru 1 z 3'), findsOneWidget);
      expect(find.text('50 %'), findsOneWidget);

      // Systémové zpět nahrávání nezavře, zeptá se.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Zastavit nahrávání?'), findsOneWidget);
      expect(find.textContaining('Na serveru už je 1 z 3'), findsOneWidget);
      await klepni(tester, find.text('Pokračovat v nahrávání'));
      expect(find.text('Nahrává se na server'), findsOneWidget);

      await klepni(tester, tl('foceni-zastavit'));
      await klepni(tester, find.text('Zastavit'));
      expect(find.text('Zkontrolujte před nahráním'), findsOneWidget);
      expect(find.text('Nahrát na server (2)'), findsOneWidget);
      expect(zdroj.fotky['ZK-1'], hasLength(1));
    });

    testWidgets('otázka zmizí, když se mezitím vše nahrálo', (tester) async {
      await otevri(tester, snimku: 1);
      final brana = Completer<void>();
      zdroj.branaNahravani = () => brana.future;
      await klepni(tester, tl('foceni-hotovo'));
      await klepni(tester, tl('foceni-nahrat'));
      await klepni(tester, tl('foceni-zastavit'));
      expect(find.text('Zastavit nahrávání?'), findsOneWidget);
      brana.complete();
      await tester.pumpAndSettle();
      expect(find.text('Zastavit nahrávání?'), findsNothing);
      expect(find.text('Vše je na serveru'), findsOneWidget);
    });

    testWidgets('výpadek a nahrání zbytku', (tester) async {
      await otevri(tester, snimku: 2);
      zdroj.nahravaniSelze = true;
      await klepni(tester, tl('foceni-hotovo'));
      await klepni(tester, tl('foceni-nahrat'));
      expect(find.text('Nahrávání se nedokončilo'), findsOneWidget);
      expect(find.text('Na serveru 0 z 2'), findsOneWidget);
      expect(
        find.text('Vypadlo připojení. Co se nenahrálo, zůstalo v telefonu.'),
        findsOneWidget,
      );
      zdroj.nahravaniSelze = false;
      await klepni(tester, find.text('Nahrát zbývající (2)'));
      expect(find.text('Vše je na serveru'), findsOneWidget);
    });

    testWidgets('po výpadku jde odejít a nechat to na později', (tester) async {
      await otevri(tester, snimku: 2);
      zdroj.nahravaniSelze = true;
      await klepni(tester, tl('foceni-hotovo'));
      await klepni(tester, tl('foceni-nahrat'));
      await klepni(tester, tl('foceni-pozdeji'));
      expect(obrazovka(), findsNothing);
      zdroj.nahravaniSelze = false;
      await tester.pump(NahravaniFotek.intervalOpakovani);
      await tester.pumpAndSettle();
      expect(zdroj.fotky['ZK-1'], hasLength(2));
    });

    testWidgets('jiný důvod než spojení se napíše', (tester) async {
      await otevri(tester, snimku: 1);
      zdroj.chybaNahravani = const ServiceOrderException(
        'K zakázce máte jen čtení.',
      );
      await klepni(tester, tl('foceni-hotovo'));
      await klepni(tester, tl('foceni-nahrat'));
      expect(find.textContaining('K zakázce máte jen čtení.'), findsOneWidget);
      expect(find.textContaining('Vypadlo připojení'), findsNothing);
      expect(tl('foceni-pozdeji'), findsNothing);
      await klepni(tester, find.text('Zpět ke kontrole'));
      expect(find.text('Nahrát na server (1)'), findsOneWidget);
    });

    testWidgets('blesk se přepíná vypnuto, automaticky, zapnuto', (
      tester,
    ) async {
      await otevri(tester);
      expect(kamera.blesk, FlashMode.off);
      for (final rezim in [FlashMode.auto, FlashMode.always, FlashMode.off]) {
        await klepni(tester, tl('foceni-blesk'));
        expect(kamera.blesk, rezim);
      }
    });

    testWidgets('bez povolení vede tlačítko do nastavení', (tester) async {
      kamera
        ..startSelze = true
        ..kodChyby = 'CameraAccessDenied';
      await otevri(tester);
      expect(find.textContaining('nemá přístup k fotoaparátu'), findsOneWidget);
      await klepni(tester, tl('foceni-nastaveni'));
      expect(kanal.nastaveni, 1);

      // Povolil a vrátil se.
      kamera.startSelze = false;
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pumpAndSettle();
      expect(find.byType(CameraPreview), findsOneWidget);
    });

    testWidgets('spoušť je tam, kam si ji technik dal', (tester) async {
      await otevri(
        tester,
        nastaveni: const Nastaveni(spoust: UmisteniSpouste.vlevo),
      );
      expect(tester.getCenter(tl('foceni-spoust')).dx, lessThan(100));
    });
  });

  group('tablet na šířku', () {
    testWidgets('snímky jsou hned v panelu a nahrává se z něj', (tester) async {
      await otevri(tester, velikost: _tablet);
      expect(find.textContaining('Zatím nic nevyfoceno.'), findsOneWidget);
      ovladani().vyfoceno(jpeg);
      ovladani().vyfoceno(jpeg);
      await tester.pumpAndSettle();
      expect(find.text('2 fotky'), findsOneWidget);
      expect(find.text('Zatím jen v tabletu · asi 0,1 MB'), findsOneWidget);
      expect(find.byType(DlazdiceSnimku), findsNWidgets(2));
      expect(tl('foceni-spoust'), findsOneWidget);
      expect(tl('foceni-hotovo'), findsNothing);

      final brana = Completer<void>();
      zdroj.branaNahravani = () => brana.future;
      await klepni(tester, find.text('Nahrát na server (2)'));
      expect(
        find.text('Focení je pozastavené, dokud se nahrává.'),
        findsOneWidget,
      );
      expect(tl('foceni-spoust'), findsNothing);
      brana.complete();
      await tester.pumpAndSettle();
      expect(find.text('Vše je na serveru'), findsOneWidget);
      await klepni(tester, find.text('Pokračovat ve focení'));
      expect(tl('foceni-spoust'), findsOneWidget);
    });

    testWidgets('nový snímek je vidět, i když se mřížka posouvá', (
      tester,
    ) async {
      await otevri(tester, velikost: _tablet, snimku: 30);
      final posledni = tester.getRect(find.byType(DlazdiceSnimku).last);
      final patka = tester.getRect(tl('foceni-nahrat'));
      expect(posledni.bottom, lessThanOrEqualTo(patka.top));
      expect(
        find.byKey(ValueKey('snimek-${snimky().last.klic}')).hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets('zvětšený snímek nechá panel vidět', (tester) async {
      await otevri(tester, velikost: _tablet, snimku: 2);
      await klepni(tester, find.byType(DlazdiceSnimku).first);
      expect(find.text('Fotka 1 z 2'), findsOneWidget);
      expect(tl('foceni-nahrat').hitTestable(), findsOneWidget);
      // Klepnutí na jiný náhled přepne.
      await klepni(tester, find.byType(DlazdiceSnimku).last);
      expect(find.text('Fotka 2 z 2'), findsOneWidget);
      await klepni(tester, find.text('Zpět k focení'));
      expect(tl('foceni-spoust').hitTestable(), findsOneWidget);
    });

    testWidgets('odchod nabídne rovnou nahrání, okno má 480 bodů', (
      tester,
    ) async {
      await otevri(tester, velikost: _tablet, snimku: 2);
      await klepni(tester, tl('foceni-zpet'));
      expect(find.textContaining('V tabletu máte 2 fotky.'), findsOneWidget);
      final okno = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(SingleChildScrollView),
      );
      expect(tester.getSize(okno).width, 480);
      await klepni(tester, find.text('Nahrát na server (2)').last);
      expect(find.text('Vše je na serveru'), findsOneWidget);
    });

    testWidgets('po výpadku jde pokračovat ve focení', (tester) async {
      await otevri(tester, velikost: _tablet, snimku: 1);
      zdroj.nahravaniSelze = true;
      await klepni(tester, tl('foceni-nahrat'));
      expect(find.text('Focení je pozastavené.'), findsOneWidget);
      await klepni(tester, find.text('Pokračovat ve focení'));
      expect(tl('foceni-spoust'), findsOneWidget);
      expect(snimky(), hasLength(1));
    });
  });

  testWidgets('tablet na výšku má rozložení telefonu', (tester) async {
    await otevri(tester, velikost: _tabletNaVysku, snimku: 1);
    expect(tl('foceni-nahrat'), findsNothing);
    await klepni(tester, tl('foceni-hotovo'));
    expect(find.textContaining('jen v tabletu'), findsOneWidget);
  });

  // Nic nepřeteče ani s velkým písmem, dotykové plochy mají velikost
  // a tmavý vzhled se vykreslí.
  for (final (popis, velikost) in const [
    ('telefon', _telefon),
    ('malý telefon', _maly),
    ('telefon naležato', _telefonNaSirku),
    ('tablet na výšku', _tabletNaVysku),
    ('tablet na šířku', _tablet),
  ]) {
    for (final pismo in [1.0, 2.0]) {
      testWidgets('vejde se všechno: $popis, písmo $pismo', (tester) async {
        await otevri(
          tester,
          velikost: velikost,
          snimku: 4,
          pismo: pismo,
          tmavy: pismo == 2,
        );
        final sirokyTablet = velikost == _tablet;

        void velikosti(List<String> klice) {
          expect(tester.takeException(), isNull);
          for (final klic in klice) {
            final r = tester.getRect(tl(klic));
            expect(r.width, greaterThanOrEqualTo(48), reason: klic);
            expect(r.height, greaterThanOrEqualTo(48), reason: klic);
            expect(r.left, greaterThanOrEqualTo(0), reason: klic);
            expect(r.right, lessThanOrEqualTo(velikost.width), reason: klic);
            expect(r.bottom, lessThanOrEqualTo(velikost.height), reason: klic);
          }
        }

        velikosti(['foceni-zpet', 'foceni-blesk', 'foceni-spoust']);
        await klepni(tester, tl('foceni-zpet'));
        velikosti([]);
        await klepni(tester, find.text('Zpět k focení'));
        if (!sirokyTablet) {
          velikosti(['foceni-hotovo', 'foceni-nahled']);
          await klepni(tester, tl('foceni-hotovo'));
        }
        velikosti(['foceni-zpet', 'foceni-nahrat', 'foceni-zahodit-vse']);
        await klepni(tester, find.byType(DlazdiceSnimku).first);
        velikosti(['snimek-zpet', 'snimek-smazat']);
        await klepni(tester, tl('snimek-zpet'));

        final brana = Completer<void>();
        zdroj
          ..branaNahravani = (() => brana.future)
          ..nahravaniSelze = true;
        await klepni(tester, tl('foceni-nahrat'));
        velikosti(['foceni-zastavit']);
        await klepni(tester, tl('foceni-zastavit'));
        velikosti([]);
        await klepni(tester, find.text('Pokračovat v nahrávání'));
        brana.complete();
        await tester.pumpAndSettle();
        velikosti(['foceni-nahrat-zbytek', 'foceni-pozdeji']);
        zdroj.nahravaniSelze = false;
        await klepni(tester, tl('foceni-nahrat-zbytek'));
        velikosti(['foceni-navrat', 'foceni-zpet']);
      });
    }
  }
}
