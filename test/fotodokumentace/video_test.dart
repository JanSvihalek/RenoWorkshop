import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/core/platform/kanal_zarizeni.dart';
import 'package:renoworkshop/src/core/widgets/prehravac_videa.dart';
import 'package:renoworkshop/src/features/fotodokumentace/data/popis_mp4.dart';
import 'package:renoworkshop/src/features/fotodokumentace/data/uloziste_fotek.dart';
import 'package:renoworkshop/src/features/fotodokumentace/domain/entities/fotka.dart';
import 'package:renoworkshop/src/features/fotodokumentace/domain/entities/natocene_video.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/controllers/foceni_controller.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/controllers/fotky_providers.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';

import '../helpers/fake_service_order_data_source.dart';
import '../helpers/mp4.dart';

const petr = 'petr@renocar.cz';

/// „iPhone", který převádí HEVC do H.264.
class _Kanal extends KanalZarizeni {
  bool umi = true;
  int prevodu = 0;

  @override
  Future<bool> prevedVideo({required String z, required String na}) async {
    prevodu++;
    if (!umi) return false;
    await File(na).writeAsBytes(mp4(obraz: 40));
    return true;
  }
}

void main() {
  const klic = ('ZK-1', KategorieFotky.exterier);
  late Directory zaklad;
  late SouboryFotek uloziste;
  late FakeServiceOrderDataSource zdroj;
  late _Kanal kanal;

  setUp(() async {
    zaklad = await Directory.systemTemp.createTemp('video_test');
    uloziste = SouboryFotek(zaklad: () async => zaklad);
    zdroj = FakeServiceOrderDataSource([buildOrderDto(id: 'ZK-1')]);
    kanal = _Kanal();
  });
  tearDown(() => zaklad.delete(recursive: true));

  /// Nový kontejner = znovu spuštěná aplikace nad stejným telefonem.
  ProviderContainer spust({String? kdo = petr, UlozisteFotek? jine}) {
    final k = ProviderContainer(
      overrides: [
        majitelFotekProvider.overrideWithValue(kdo),
        serviceOrderDataSourceProvider.overrideWithValue(zdroj),
        ulozisteFotekProvider.overrideWithValue(jine ?? uloziste),
        pripravaFotkyProvider.overrideWithValue((d) async => d),
        kanalZarizeniProvider.overrideWithValue(kanal),
      ],
    );
    addTearDown(k.dispose);
    return k;
  }

  Future<String> natoc([Uint8List? data]) async {
    final soubor = File('${zaklad.path}/REC1.mp4');
    await soubor.writeAsBytes(data ?? mp4());
    return soubor.path;
  }

  List<NahravanaFotka> snimky(ProviderContainer k) =>
      k.read(rozfoceneFotkyProvider(klic));
  Future<void> pripraveno(ProviderContainer k) =>
      k.read(nahravaniFotekProvider('ZK-1').notifier).pripraveno;
  Future<List<String>> soubory() async => [
    await for (final f in zaklad.list(recursive: true))
      if (f is File) f.uri.pathSegments.last,
  ];

  group('hlavičky MP4', () {
    test('délka, velikost a kódování', () async {
      final data = mp4(delka: const Duration(seconds: 45));
      final video = (await prectiVideo(await natoc(data)))!;
      expect(casVidea(video.delka), '0:45');
      expect(video.velikost, data.length);
      expect(video.prevest, isFalse);
      for (final kodek in ['hvc1', 'hev1']) {
        final hevc = await prectiVideo(await natoc(mp4(kodek: kodek)));
        expect(hevc!.prevest, isTrue, reason: kodek);
      }
    });

    test('nedopsané video není video', () async {
      expect(await prectiVideo(await natoc(mp4(popis: false))), isNull);
      final cele = mp4();
      final kus = Uint8List.sublistView(cele, 0, cele.length - 5);
      expect(await prectiVideo(await natoc(kus)), isNull);
      expect(await prectiVideo(await natoc(Uint8List(0))), isNull);
      expect(await prectiVideo(await natoc(Uint8List(200))), isNull);
      expect(await prectiVideo('${zaklad.path}/neni.mp4'), isNull);
    });
  });

  test('počty fotek a videí se skloňují', () {
    expect(pocetFotekAVidei(5, 1), '5 fotek a 1 video');
    expect(pocetFotekAVidei(1, 2), '1 fotka a 2 videa');
    expect(pocetFotekAVidei(3, 4), '3 fotky a 4 videa');
    expect(pocetFotekAVidei(0, 5), '5 videí');
    expect(pocetFotekAVidei(2, 0), '2 fotky');
    expect(pocetFotekAVidei(0, 0), '0 fotek');
    expect(casVidea(nejdelsiVideo), '2:00');
  });

  test('video se uloží k nenahraným, odešle a z telefonu zmizí', () async {
    final k = spust();
    final ovladani = k.read(foceniProvider(klic).notifier)..otevreno();
    final cesta = await natoc();
    ovladani.vyfoceno(Uint8List.fromList([1, 2, 3]));
    expect(await ovladani.natoceno(cesta), isTrue);
    await pripraveno(k);

    expect(await File(cesta).exists(), isFalse);
    final video = snimky(k).last;
    expect(video.ulozena, isTrue);
    expect(video.video!.cesta, contains('nenahrane_fotky'));
    expect(snimky(k).popisPoctu, '1 fotka a 1 video');
    expect(kanal.prevodu, 0);
    expect(zdroj.pokusyNahrani, 0);

    await ovladani.nahraj();
    expect(k.read(foceniProvider(klic)).faze, FazeFoceni.hotovo);
    expect(k.read(foceniProvider(klic)).popisDavky, '1 fotka a 1 video');
    expect(zdroj.nahranaVidea, [video.video!.cesta]);
    expect(await soubory(), isEmpty);
  });

  test('nedopsané video se nepřidá', () async {
    final k = spust();
    final ovladani = k.read(foceniProvider(klic).notifier)..otevreno();
    expect(await ovladani.natoceno(await natoc(mp4(popis: false))), isFalse);
    expect(snimky(k), isEmpty);
  });

  test('smazané video jde vrátit, po zahození nezůstane soubor', () async {
    for (final kdo in [petr, null]) {
      final k = spust(kdo: kdo);
      final ovladani = k.read(foceniProvider(klic).notifier)..otevreno();
      await ovladani.natoceno(await natoc());
      await pripraveno(k);
      ovladani.smaz(snimky(k).single.klic);
      expect(k.read(foceniProvider(klic)).smazana!.jeVideo, isTrue);
      ovladani.vrat();
      expect(snimky(k), hasLength(1));
      ovladani.zahodVse();
      for (var i = 0; i < 100 && (await soubory()).isNotEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(await soubory(), isEmpty, reason: '$kdo');
    }
  });

  test('nenahrané video přežije zavření aplikace a čeká na kontrolu', () async {
    final minule = spust();
    await (minule.read(
      foceniProvider(klic).notifier,
    )..otevreno()).natoceno(await natoc());
    await pripraveno(minule);
    minule.dispose();

    final k = spust()..listen(obnovaFotekProvider, (_, _) {});
    for (var i = 0; i < 100 && snimky(k).isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final video = snimky(k).single;
    expect(video.video!.delka, const Duration(seconds: 18));
    expect(video.ulozena, isTrue);
    expect(zdroj.pokusyNahrani, 0);
    await (k.read(foceniProvider(klic).notifier)..otevreno()).nahraj();
    expect(zdroj.nahranaVidea, hasLength(1));
  });

  group('HEVC z iPhonu', () {
    test('se převede a odešle převedené', () async {
      final k = spust();
      final ovladani = k.read(foceniProvider(klic).notifier)..otevreno();
      final hevc = mp4(kodek: 'hvc1', obraz: 5000);
      await ovladani.natoceno(await natoc(hevc));
      await pripraveno(k);
      final video = snimky(k).single.video!;
      expect(video.prevest, isFalse);
      expect(video.velikost, lessThan(hevc.length));
      expect((await prectiVideo(video.cesta))!.prevest, isFalse);
      expect(await soubory(), hasLength(2), reason: 'video a jeho popis');
      await ovladani.nahraj();
      expect(kanal.prevodu, 1);
      expect(zdroj.nahranaVidea, hasLength(1));
    });

    test('nepovedený převod se zkusí znovu před nahráním', () async {
      kanal.umi = false;
      final k = spust();
      final ovladani = k.read(foceniProvider(klic).notifier)..otevreno();
      await ovladani.natoceno(await natoc(mp4(kodek: 'hvc1')));
      await pripraveno(k);
      expect(snimky(k).single.video!.prevest, isTrue);

      await ovladani.nahraj();
      expect(zdroj.nahranaVidea, isEmpty);
      final chyba = k.read(foceniProvider(klic)).chyba!;
      expect(chyba.zprava, contains('převést'));
      expect(chyba.docasna, isFalse);

      kanal.umi = true;
      await ovladani.nahrajZbyvajici();
      expect(k.read(foceniProvider(klic)).faze, FazeFoceni.hotovo);
      expect(zdroj.nahranaVidea, hasLength(1));
    });
  });

  test('když video nejde uložit, nahraje se z dočasné složky', () async {
    final k = spust(jine: _PlnyTelefon());
    final ovladani = k.read(foceniProvider(klic).notifier)..otevreno();
    final cesta = await natoc();
    await ovladani.natoceno(cesta);
    await pripraveno(k);
    expect(snimky(k).single.ulozena, isFalse);
    await ovladani.nahraj();
    expect(zdroj.nahranaVidea, [cesta]);
    expect(await File(cesta).exists(), isFalse);
  });

  test('když se nepodaří zapsat popis, video zůstane na svém místě', () async {
    final cesta = await natoc();
    // Popis nejde přejmenovat na místo, kde je složka.
    await Directory(
      '${zaklad.path}/nenahrane_fotky/7.json',
    ).create(recursive: true);
    final video = (await prectiVideo(cesta))!;
    await expectLater(
      uloziste.uloz(
        UlozenaFotka(
          klic: '7',
          majitel: petr,
          orderId: 'ZK-1',
          kategorie: KategorieFotky.kola,
          video: video,
        ),
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(await prectiVideo(cesta), isNotNull);
  });
}

class _PlnyTelefon implements UlozisteFotek {
  @override
  Future<UlozenaFotka> uloz(UlozenaFotka fotka) async =>
      throw const FileSystemException('Plno');

  @override
  Future<List<UlozenaFotka>> nacti(String majitel) async => const [];

  @override
  Future<bool> existuje(String klic) async => false;

  @override
  Future<void> potvrd(String klic, bool potvrzena) async {}

  @override
  Future<void> smaz(String klic) async {}
}
