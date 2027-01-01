import 'dart:async';

import 'package:camera/camera.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:renoworkshop/src/core/platform/kanal_zarizeni.dart';
import 'package:renoworkshop/src/core/theme/app_theme.dart';
import 'package:renoworkshop/src/features/fotodokumentace/domain/entities/fotka.dart';
import 'package:renoworkshop/src/features/fotodokumentace/domain/entities/natocene_video.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/controllers/foceni_controller.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/controllers/fotky_providers.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/screens/seriove_foceni_screen.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/widgets/foceni_snimky.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/moje_prava.dart';
import 'package:renoworkshop/src/features/orders/domain/repositories/service_order_repository.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../helpers/fake_service_order_data_source.dart';
import '../helpers/falesna_kamera.dart';
import '../helpers/falesny_prehravac.dart';
import '../helpers/mp4.dart';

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
  late FalesnyPrehravac prehravac;
  final jpeg = Uint8List.fromList(
    img.encodeJpg(img.Image(width: 8, height: 8)),
  );

  setUp(() {
    puvodni = CameraPlatform.instance;
    kamera = FalesnaKamera()..maBlesk = true;
    CameraPlatform.instance = kamera;
    VideoPlayerPlatform.instance = prehravac = FalesnyPrehravac();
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
    int videi = 0,
    KategorieFotky kategorie = KategorieFotky.exterier,
    bool umiVidea = true,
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
    ])..prava = MojePrava(role: 'admin', poradace: const {}, videa: umiVidea);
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
                    builder: (_) => SerioveFoceniScreen(
                      orderId: 'ZK-1',
                      kategorie: kategorie,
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
    for (var i = 0; i < videi; i++) {
      k
          .read(nahravaniFotekProvider('ZK-1').notifier)
          .natoc(
            kategorie,
            const NatoceneVideo(
              cesta: '/neni/video.mp4',
              delka: Duration(seconds: 18),
              velikost: 12 * 1024 * 1024,
            ),
          );
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  /// Soubor fotky i videa se čte a maže doopravdy - to běží jen v runAsync.
  /// Čeká se na výsledek, ne na čas: na vytíženém počítači trvá déle.
  Future<void> dopis(WidgetTester tester, [Finder? naCo]) async {
    bool hotovo() =>
        tl('foceni-cas').evaluate().isEmpty &&
        (naCo == null || naCo.evaluate().isNotEmpty);
    for (var i = 0; i < 1000 && (i < 5 || !hotovo()); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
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
      await dopis(tester, tl('foceni-nahled'));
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
      await klepni(tester, find.byTooltip('Další'));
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

    // Poloha z nastavení platí jen na šířku.
    for (final (popis, velikost) in const [
      ('telefon', _telefon),
      ('tablet', _tabletNaVysku),
    ]) {
      for (final strana in UmisteniSpouste.values) {
        testWidgets('na výšku je vše dole: $popis, ${strana.name}', (
          tester,
        ) async {
          await otevri(
            tester,
            velikost: velikost,
            nastaveni: Nastaveni(spoust: strana),
          );
          final spoust = tester.getRect(tl('foceni-spoust'));
          final foto = tester.getRect(tl('foceni-rezim-foto'));
          final zoom = tester.getRect(tl('foceni-zoom'));
          expect(spoust.center.dx, closeTo(velikost.width / 2, 1));
          expect(spoust.bottom, greaterThan(velikost.height - 60));
          expect(foto.bottom, lessThanOrEqualTo(spoust.top));
          expect(zoom.bottom, lessThanOrEqualTo(foto.top));
          expect(zoom.top, greaterThan(velikost.height / 2));
        });
      }
    }
  });

  group('video', () {
    /// Přepne na video a spustí natáčení.
    Future<void> nataceni(WidgetTester tester) async {
      await klepni(tester, tl('foceni-rezim-video'));
      kamera.video = mp4(delka: const Duration(seconds: 12));
      await klepni(tester, tl('foceni-spoust'));
      expect(kamera.nataci, isTrue);
    }

    testWidgets('natočí se, přidá mezi snímky a nahraje', (tester) async {
      await otevri(tester, snimku: 5);
      expect(kamera.nastaveni!.resolutionPreset, ResolutionPreset.max);
      await nataceni(tester);
      expect(kamera.nastaveni!.resolutionPreset, ResolutionPreset.high);
      expect(kamera.nastaveni!.enableAudio, isFalse);
      expect(kamera.nastaveni!.videoBitrate, datovyTokVidea);
      expect(kanal.nezhasina.last, isTrue);

      expect(find.text('0:00 / 2:00'), findsOneWidget);
      await tester.pump(const Duration(seconds: 12));
      expect(find.text('0:12 / 2:00'), findsOneWidget);
      expect(find.text('Obejděte vůz pomalu dokola'), findsOneWidget);
      for (final skryte in [
        'foceni-zpet',
        'foceni-nahled',
        'foceni-hotovo',
        'foceni-rezim-foto',
      ]) {
        expect(tl(skryte), findsNothing, reason: skryte);
      }

      await tester.tap(tl('foceni-spoust'));
      await dopis(tester);
      expect(kamera.nataci, isFalse);
      expect(kanal.nezhasina.last, isFalse);
      expect(snimky().last.video!.delka, const Duration(seconds: 12));
      expect(tl('foceni-cas'), findsNothing);
      expect(zdroj.pokusyNahrani, 0);

      await klepni(tester, tl('foceni-hotovo'));
      expect(
        find.textContaining('Exteriér · 5 fotek a 1 video · asi'),
        findsOneWidget,
      );
      expect(find.text('0:12'), findsOneWidget);
      await klepni(tester, tl('foceni-zahodit-vse'));
      expect(
        find.text('Smaže se 5 fotek a 1 video. Obnovit to nepůjde.'),
        findsOneWidget,
      );
      await klepni(tester, find.text('Ponechat'));
      await klepni(tester, tl('foceni-nahrat'));
      await dopis(tester, find.text('Vše je na serveru'));
      await tester.pumpAndSettle();
      expect(find.text('Vše je na serveru'), findsOneWidget);
      expect(find.textContaining('5 fotek a 1 video · Exteriér'), findsOne);
      expect(zdroj.nahranaVidea, hasLength(1));
    });

    testWidgets('po dvou minutách se ukončí samo a zůstane', (tester) async {
      await otevri(tester);
      await nataceni(tester);
      await tester.pump(nejdelsiVideo - const Duration(seconds: 1));
      expect(find.text('1:59 / 2:00'), findsOneWidget);
      expect(kamera.nataci, isTrue);
      await tester.pump(const Duration(seconds: 1));
      await dopis(tester);
      expect(kamera.nataci, isFalse);
      expect(snimky().single.jeVideo, isTrue);
      expect(tl('foceni-cas'), findsNothing);
    });

    testWidgets('odchod z aplikace video ukončí a nechá', (tester) async {
      Future<void> odejdi(List<AppLifecycleState> stavy) async {
        for (final s in stavy) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        await dopis(tester);
      }

      await otevri(tester);
      await nataceni(tester);
      // Android: stažená lišta s upozorněními natáčení nepřeruší.
      await odejdi([AppLifecycleState.inactive]);
      expect(kamera.nataci, isTrue);
      await odejdi([AppLifecycleState.hidden]);
      expect(kamera.nataci, isFalse);
      expect(snimky(), hasLength(1));
      await odejdi([AppLifecycleState.inactive, AppLifecycleState.resumed]);

      // iPhone se musí ukončit hned, na pozadí už soubor nedopíše.
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await klepni(tester, tl('foceni-spoust'));
      expect(kamera.nataci, isTrue);
      await odejdi([AppLifecycleState.inactive]);
      expect(kamera.nataci, isFalse);
      expect(snimky(), hasLength(2));
      await odejdi([AppLifecycleState.resumed]);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('systémové zpět natáčení jen ukončí', (tester) async {
      await otevri(tester);
      await nataceni(tester);
      await tester.binding.handlePopRoute();
      await dopis(tester);
      expect(kamera.nataci, isFalse);
      expect(snimky(), hasLength(1));
      expect(obrazovka(), findsOneWidget);
    });

    testWidgets('když se video nepovede uložit, řekne to a jede dál', (
      tester,
    ) async {
      await otevri(tester);
      await nataceni(tester);
      kamera.video = null;
      await tester.tap(tl('foceni-spoust'));
      await dopis(tester);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Video se nepodařilo uložit.'),
        findsOneWidget,
      );
      expect(snimky(), isEmpty);
      expect(find.byType(CameraPreview), findsOneWidget);

      kamera.video = mp4(popis: false);
      await klepni(tester, tl('foceni-spoust'));
      await tester.tap(tl('foceni-spoust'));
      await dopis(tester);
      expect(snimky(), isEmpty);
      expect(tl('foceni-spoust'), findsOneWidget);
    });

    testWidgets('světlo svítí jen při natáčení', (tester) async {
      await otevri(tester);
      await klepni(tester, tl('foceni-blesk'));
      expect(kamera.blesk, FlashMode.auto);
      await klepni(tester, tl('foceni-rezim-video'));
      // Automaticky video nezná.
      expect(find.byTooltip('Blesk vypnutý'), findsOneWidget);
      await klepni(tester, tl('foceni-blesk'));
      expect(find.byTooltip('Blesk zapnutý'), findsOneWidget);
      expect(kamera.blesk, FlashMode.off);

      kamera.video = mp4();
      await klepni(tester, tl('foceni-spoust'));
      expect(kamera.blesk, FlashMode.torch);
      await klepni(tester, tl('foceni-blesk'));
      expect(kamera.blesk, FlashMode.off);
      await klepni(tester, tl('foceni-blesk'));
      expect(kamera.blesk, FlashMode.torch);
      await tester.tap(tl('foceni-spoust'));
      await dopis(tester);
      expect(kamera.blesk, FlashMode.off);

      await klepni(tester, tl('foceni-rezim-foto'));
      expect(kamera.blesk, FlashMode.always);
    });

    testWidgets('nápověda je jen u exteriéru', (tester) async {
      await otevri(tester, kategorie: KategorieFotky.kola);
      await nataceni(tester);
      expect(find.textContaining('Obejděte vůz'), findsNothing);
      await tester.tap(tl('foceni-spoust'));
      await dopis(tester);
    });

    testWidgets('bez podpory ve službě se nenabízí', (tester) async {
      await otevri(tester, umiVidea: false);
      expect(tl('foceni-rezim-video'), findsNothing);
      expect(tl('foceni-spoust'), findsOneWidget);
    });

    testWidgets('při kontrole jde přehrát, smazat a vrátit', (tester) async {
      await otevri(tester, snimku: 1, videi: 1);
      await klepni(tester, tl('foceni-hotovo'));
      await klepni(tester, find.byType(DlazdiceSnimku).first);
      expect(prehravac.adresy, isEmpty);
      await klepni(tester, find.byTooltip('Další'));
      expect(find.text('Video 2 z 2'), findsOneWidget);
      expect(prehravac.adresy.single, contains('video.mp4'));
      expect(prehravac.udalosti, contains('hraje 1'));
      await klepni(tester, find.byTooltip('Předchozí'));
      expect(prehravac.udalosti.last, isNot('hraje 1'));
      await klepni(tester, find.byTooltip('Další'));
      await klepni(tester, tl('snimek-smazat'));
      expect(find.text('Video smazáno'), findsOneWidget);
      await klepni(tester, tl('foceni-vratit'));
      expect(snimky(), hasLength(2));
    });

    testWidgets('když video nejde přehrát, jde to zkusit znovu', (
      tester,
    ) async {
      await otevri(tester, videi: 1);
      prehravac.selze = true;
      await klepni(tester, tl('foceni-hotovo'));
      await klepni(tester, find.byType(DlazdiceSnimku));
      expect(find.text('Video se nepodařilo přehrát.'), findsOneWidget);
      prehravac.selze = false;
      await klepni(tester, find.text('Zkusit znovu'));
      expect(find.text('0:00 / 0:18'), findsOneWidget);
    });

    testWidgets('tablet: přepínač je pod spouští a ta neuskočí', (
      tester,
    ) async {
      await otevri(tester, velikost: _tablet, snimku: 2);
      final spoust = tester.getCenter(tl('foceni-spoust'));
      expect(spoust.dy, closeTo(_tablet.height / 2, 40));
      final foto = tester.getCenter(tl('foceni-rezim-foto'));
      final video = tester.getCenter(tl('foceni-rezim-video'));
      expect(foto.dy, greaterThan(spoust.dy));
      expect(video.dy, greaterThan(foto.dy));
      expect(video.dx, foto.dx);
      expect(find.byIcon(Icons.photo_camera_rounded), findsOneWidget);
      expect(find.byIcon(Icons.videocam_rounded), findsOneWidget);

      await nataceni(tester);
      expect(tester.getCenter(tl('foceni-spoust')), spoust);
      expect(find.text('0:00 / 2:00'), findsOneWidget);
      for (final skryte in ['foceni-zpet', 'foceni-nahled', 'foceni-hotovo']) {
        expect(tl(skryte), findsNothing, reason: skryte);
      }
      await tester.tap(tl('foceni-spoust'));
      await dopis(tester);
      await tester.pumpAndSettle();
      await klepni(tester, tl('foceni-hotovo'));
      expect(find.textContaining('2 fotky a 1 video'), findsOneWidget);
    });
  });

  group('tablet na šířku', () {
    testWidgets('kontroluje se přes Hotovo jako na telefonu', (tester) async {
      await otevri(tester, velikost: _tablet, snimku: 2);
      expect(find.byType(DlazdiceSnimku), findsNothing);
      expect(tl('foceni-nahrat'), findsNothing);
      await klepni(tester, tl('foceni-hotovo'));
      expect(find.textContaining('jen v tabletu'), findsOneWidget);
      expect(find.byType(DlazdiceSnimku), findsNWidgets(2));

      await klepni(tester, find.byType(DlazdiceSnimku).first);
      expect(find.text('Fotka 1 z 2'), findsOneWidget);
      await klepni(tester, tl('snimek-zpet'));
      await klepni(tester, find.text('Nahrát na server (2)'));
      expect(find.text('Vše je na serveru'), findsOneWidget);
      await klepni(tester, find.text('Pokračovat ve focení'));
      expect(tl('foceni-spoust'), findsOneWidget);
    });

    testWidgets('odchod se zeptá, okno má 480 bodů', (tester) async {
      await otevri(tester, velikost: _tablet, snimku: 2);
      await klepni(tester, tl('foceni-zpet'));
      expect(find.textContaining('V tabletu máte 2 fotky.'), findsOneWidget);
      final okno = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(SingleChildScrollView),
      );
      expect(tester.getSize(okno).width, 480);
      await klepni(tester, find.text('Zkontrolovat a nahrát'));
      expect(find.text('Zkontrolujte před nahráním'), findsOneWidget);
    });
  });

  // Kolem obrazu nesmí být žádný pruh, ani když se natáčí.
  for (final (popis, velikost) in const [
    ('telefon', _telefon),
    ('malý telefon', _maly),
    ('telefon naležato', _telefonNaSirku),
    ('tablet na výšku', _tabletNaVysku),
    ('tablet na šířku', _tablet),
  ]) {
    testWidgets('obraz je přes celou obrazovku: $popis', (tester) async {
      void vyplnuje() {
        final videt = tester
            .getRect(find.byType(CameraPreview))
            .intersect(Offset.zero & velikost);
        expect(videt.width, closeTo(velikost.width, 0.5));
        expect(videt.height, closeTo(velikost.height, 0.5));
      }

      kamera.nahled = const Size(4032, 3024);
      await otevri(tester, velikost: velikost, snimku: 2);
      vyplnuje();
      kamera.nahled = const Size(1280, 720);
      await klepni(tester, tl('foceni-rezim-video'));
      kamera.video = mp4();
      await klepni(tester, tl('foceni-spoust'));
      vyplnuje();
      await tester.tap(tl('foceni-spoust'));
      await dopis(tester);
    });
  }

  group('přiblížení', () {
    testWidgets('tlačítkem jen 1× a 2×, po přepnutí na video zase 1×', (
      tester,
    ) async {
      await otevri(tester);
      expect(find.text('1×'), findsOneWidget);
      await klepni(tester, tl('foceni-zoom'));
      expect(find.text('2×'), findsOneWidget);
      await klepni(tester, tl('foceni-zoom'));
      expect(find.text('1×'), findsOneWidget);
      await klepni(tester, tl('foceni-zoom'));
      expect(kamera.zoomy, [2, 1, 2]);
      await klepni(tester, tl('foceni-rezim-video'));
      expect(find.text('1×'), findsOneWidget);
    });

    testWidgets('když fotoaparát 2× neumí, tlačítko není', (tester) async {
      kamera.zoomDo = 1.5;
      await otevri(tester);
      expect(tl('foceni-zoom'), findsNothing);
      expect(tl('foceni-spoust'), findsOneWidget);
    });
  });

  // Přiblížení nad spouští, Foto / Video pod ní; nic se nepřekrývá a při
  // natáčení spoušť ani přiblížení neuskočí.
  for (final (popis, velikost) in const [
    ('telefon', _telefonNaSirku),
    ('malý telefon', Size(640, 320)),
    ('tablet', _tablet),
  ]) {
    for (final strana in [UmisteniSpouste.vpravo, UmisteniSpouste.vlevo]) {
      testWidgets('ovládání na šířku: $popis, spoušť ${strana.name}', (
        tester,
      ) async {
        await otevri(
          tester,
          velikost: velikost,
          snimku: 2,
          nastaveni: Nastaveni(spoust: strana),
        );
        Rect r(String klic) => tester.getRect(tl(klic));
        final spoust = r('foceni-spoust');
        final zoom = r('foceni-zoom');
        expect(
          spoust.center.dx < velikost.width / 2,
          strana == UmisteniSpouste.vlevo,
        );
        expect(zoom.center.dx, spoust.center.dx);
        expect(zoom.bottom, lessThan(spoust.top));
        expect(r('foceni-rezim-foto').center.dx, spoust.center.dx);
        expect(r('foceni-rezim-foto').top, greaterThan(spoust.bottom));
        expect(
          r('foceni-rezim-video').top,
          greaterThanOrEqualTo(r('foceni-rezim-foto').bottom),
        );
        const klice = [
          'foceni-zpet',
          'foceni-blesk',
          'foceni-zoom',
          'foceni-spoust',
          'foceni-rezim-foto',
          'foceni-rezim-video',
          'foceni-nahled',
          'foceni-hotovo',
        ];
        for (final (i, a) in klice.indexed) {
          for (final b in klice.skip(i + 1)) {
            expect(r(a).overlaps(r(b)), isFalse, reason: '$a přes $b');
          }
        }

        await klepni(tester, tl('foceni-rezim-video'));
        kamera.video = mp4();
        await klepni(tester, tl('foceni-spoust'));
        expect(r('foceni-spoust'), spoust);
        expect(r('foceni-zoom'), zoom);
        await tester.tap(tl('foceni-spoust'));
        await dopis(tester);
      });
    }
  }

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
          snimku: 3,
          videi: 1,
          pismo: pismo,
          tmavy: pismo == 2,
        );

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

        velikosti([
          'foceni-zpet',
          'foceni-blesk',
          'foceni-spoust',
          'foceni-zoom',
          'foceni-rezim-foto',
          'foceni-rezim-video',
        ]);
        await klepni(tester, tl('foceni-rezim-video'));
        kamera.video = mp4(popis: false);
        await klepni(tester, tl('foceni-spoust'));
        velikosti(['foceni-spoust', 'foceni-blesk', 'foceni-zoom']);
        expect(find.text('Obejděte vůz pomalu dokola'), findsOneWidget);
        await tester.tap(tl('foceni-spoust'));
        await dopis(tester);
        // Hláška, že se video neuložilo, zase zmizí.
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await klepni(tester, tl('foceni-zpet'));
        velikosti([]);
        await klepni(tester, find.text('Zpět k focení'));
        velikosti(['foceni-hotovo', 'foceni-nahled']);
        await klepni(tester, tl('foceni-hotovo'));
        velikosti(['foceni-zpet', 'foceni-nahrat', 'foceni-zahodit-vse']);
        for (final dlazdice in [
          find.byType(DlazdiceSnimku).first,
          find.byType(DlazdiceSnimku).last,
        ]) {
          await klepni(tester, dlazdice);
          velikosti(['snimek-zpet', 'snimek-smazat']);
          await klepni(tester, tl('snimek-zpet'));
        }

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
        await dopis(tester, tl('foceni-navrat'));
        await tester.pumpAndSettle();
        velikosti(['foceni-navrat', 'foceni-zpet']);
      });
    }
  }
}
