import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/features/fotodokumentace/data/uloziste_fotek.dart';
import 'package:renoworkshop/src/features/fotodokumentace/domain/entities/fotka.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/controllers/fotky_providers.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';

import '../helpers/fake_service_order_data_source.dart';

const petr = 'petr@renocar.cz';
const jana = 'jana@renocar.cz';

final _prihlaseny = StateProvider<String?>((ref) => petr);

Uint8List obrazek(int n) => Uint8List.fromList([0xff, 0xd8, n]);

UlozenaFotka fotka(String klic, {String majitel = petr, String z = 'ZK-1'}) =>
    UlozenaFotka(
      klic: klic,
      majitel: majitel,
      orderId: z,
      kategorie: KategorieFotky.kola,
      jpeg: obrazek(1),
    );

void main() {
  late Directory zaklad;
  late SouboryFotek uloziste;
  late FakeServiceOrderDataSource zdroj;

  setUp(() async {
    zaklad = await Directory.systemTemp.createTemp('fotky_test');
    uloziste = SouboryFotek(zaklad: () async => zaklad);
    zdroj = FakeServiceOrderDataSource([
      buildOrderDto(id: 'ZK-1'),
      buildOrderDto(id: 'ZK-2'),
    ]);
  });
  tearDown(() => zaklad.delete(recursive: true));

  /// Nový kontejner = znovu spuštěná aplikace nad stejným telefonem.
  ProviderContainer spust({
    String? kdo = petr,
    UlozisteFotek? jine,
    Future<Uint8List?> Function(Uint8List)? priprava,
  }) {
    final k = ProviderContainer(
      overrides: [
        _prihlaseny.overrideWith((ref) => kdo),
        majitelFotekProvider.overrideWith((ref) => ref.watch(_prihlaseny)),
        serviceOrderDataSourceProvider.overrideWithValue(zdroj),
        ulozisteFotekProvider.overrideWithValue(jine ?? uloziste),
        pripravaFotkyProvider.overrideWithValue(priprava ?? (d) async => d),
      ],
    );
    addTearDown(k.dispose);
    return k;
  }

  NahravaniFotek fronta(ProviderContainer k, [String z = 'ZK-1']) =>
      k.read(nahravaniFotekProvider(z).notifier);
  List<NahravanaFotka> cekaji(ProviderContainer k, [String z = 'ZK-1']) =>
      k.read(nahravaniFotekProvider(z));

  /// Obnova běží na pozadí nad skutečnými soubory.
  Future<void> dokud(FutureOr<bool> Function() plati) async {
    for (var i = 0; i < 200; i++) {
      if (await plati()) return;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fail('Nedočkal se.');
  }

  group('soubory', () {
    test('uloží, najde jen fotky majitele od nejstarší a smaže', () async {
      await uloziste.uloz(fotka('2', z: 'Z 1/26'));
      await uloziste.uloz(fotka('1'));
      await uloziste.uloz(fotka('3', majitel: jana));

      final petrovy = await uloziste.nacti(petr);
      expect([for (final f in petrovy) f.klic], ['1', '2']);
      expect(petrovy.last.orderId, 'Z 1/26');
      expect(petrovy.last.kategorie, KategorieFotky.kola);
      expect(petrovy.last.jpeg, obrazek(1));

      await uloziste.smaz('1');
      await uloziste.smaz('1');
      expect(await uloziste.existuje('1'), isFalse);
      expect(await uloziste.nacti(petr), hasLength(1));
      expect(await uloziste.nacti(jana), hasLength(1));
    });

    test('poškozený soubor ostatní nezastaví', () async {
      await uloziste.uloz(fotka('1'));
      final slozka = '${zaklad.path}/nenahrane_fotky';
      await File('$slozka/2.json').writeAsString('{nesmysl');
      await File('$slozka/3.jpg').writeAsBytes([1]);
      expect(await uloziste.nacti(petr), hasLength(1));
    });
  });

  group('fronta', () {
    test('nahraná fotka v telefonu nezůstane', () async {
      final k = spust();
      await fronta(k).pridej(KategorieFotky.vin, [obrazek(1), obrazek(2)]);
      expect(zdroj.fotky['ZK-1'], hasLength(2));
      expect(await uloziste.nacti(petr), isEmpty);
      expect(
        await Directory('${zaklad.path}/nenahrane_fotky').list().isEmpty,
        isTrue,
      );
    });

    test(
      'nenahraná přežije zavření appky a po přihlášení se nahraje',
      () async {
        zdroj.nahravaniSelze = true;
        final minule = spust();
        await fronta(minule).pridej(KategorieFotky.vin, [obrazek(1)]);
        await fronta(minule, 'ZK-2').pridej(KategorieFotky.kola, [obrazek(2)]);
        expect(cekaji(minule).single.ulozena, isTrue);
        minule.dispose();

        zdroj.nahravaniSelze = false;
        final k = spust(kdo: null)..listen(obnovaFotekProvider, (_, _) {});
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(zdroj.fotky['ZK-1'], isNull);

        k.read(_prihlaseny.notifier).state = petr;
        await dokud(() async => (await uloziste.nacti(petr)).isEmpty);
        expect(zdroj.fotky['ZK-1']!.single.kategorie, KategorieFotky.vin);
        expect(zdroj.fotky['ZK-2']!.single.kategorie, KategorieFotky.kola);
        await dokud(() => cekaji(k).isEmpty && cekaji(k, 'ZK-2').isEmpty);
      },
    );

    test('když nejde ani podruhé, zůstane u zakázky s chybou', () async {
      await uloziste.uloz(fotka('1'));
      zdroj.nahravaniSelze = true;
      final k = spust()..listen(obnovaFotekProvider, (_, _) {});
      await dokud(() => cekaji(k).any((f) => f.selhala));
      expect(await uloziste.nacti(petr), hasLength(1));

      zdroj.nahravaniSelze = false;
      await fronta(k).znovu('1');
      expect(zdroj.fotky['ZK-1'], hasLength(1));
      expect(await uloziste.nacti(petr), isEmpty);
    });

    test('zahozená zmizí i z telefonu', () async {
      zdroj.nahravaniSelze = true;
      final k = spust();
      await fronta(k).pridej(KategorieFotky.vin, [obrazek(1)]);
      await fronta(k).zahod(cekaji(k).single.klic);
      expect(cekaji(k), isEmpty);
      expect(await uloziste.nacti(petr), isEmpty);
    });

    test('jiný člověk cizí fotky nevidí ani nenahraje', () async {
      zdroj.nahravaniSelze = true;
      final k = spust()..listen(obnovaFotekProvider, (_, _) {});
      await fronta(k).pridej(KategorieFotky.vin, [obrazek(1)]);
      expect(cekaji(k), hasLength(1));

      zdroj.nahravaniSelze = false;
      k.read(_prihlaseny.notifier).state = jana;
      expect(cekaji(k), isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(zdroj.fotky['ZK-1'], isNull);
      expect(await uloziste.nacti(petr), hasLength(1));

      k.read(_prihlaseny.notifier).state = petr;
      await dokud(() async => (await uloziste.nacti(petr)).isEmpty);
      expect(zdroj.fotky['ZK-1'], hasLength(1));
    });

    test('odhlášení během čekání fronty: nahraje se jen jednou', () async {
      final brana = Completer<void>();
      final k = spust(
        priprava: (d) async {
          if (d.last == 2) await brana.future;
          return d;
        },
      )..listen(obnovaFotekProvider, (_, _) {});
      final hotovo = fronta(
        k,
      ).pridej(KategorieFotky.vin, [obrazek(1), obrazek(2)]);
      await dokud(() => zdroj.fotky['ZK-1']?.length == 1);
      k.read(_prihlaseny.notifier).state = null;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      brana.complete();
      await hotovo;
      // Druhá se dopřipravila po odhlášení - čeká v telefonu.
      expect(zdroj.fotky['ZK-1'], hasLength(1));
      expect(await uloziste.nacti(petr), hasLength(1));

      k.read(_prihlaseny.notifier).state = petr;
      await dokud(() async => (await uloziste.nacti(petr)).isEmpty);
      expect(zdroj.fotky['ZK-1'], hasLength(2));
    });

    test('rozfocené čekají v telefonu a jdou až po konci focení', () async {
      final k = spust();
      fronta(k)
        ..vyfot(KategorieFotky.vin, obrazek(1))
        ..vyfot(KategorieFotky.vin, obrazek(2))
        ..vyfot(KategorieFotky.kola, obrazek(3));
      await dokud(() async => (await uloziste.nacti(petr)).length == 3);
      expect(zdroj.fotky['ZK-1'], isNull);

      await fronta(k).zahod(cekaji(k).first.klic);
      expect(await uloziste.nacti(petr), hasLength(2));

      // Jen kategorie, jejíž focení skončilo.
      await fronta(k).odesli(KategorieFotky.vin);
      expect(zdroj.fotky['ZK-1']!.single.kategorie, KategorieFotky.vin);
      expect(zdroj.bajtyFotek.values.single, obrazek(2));
      expect(cekaji(k).single.rozfocena, isTrue);
    });

    test('zahozená během přípravy v telefonu nezůstane', () async {
      final brana = Completer<void>();
      final k = spust(
        priprava: (d) async {
          await brana.future;
          return d;
        },
      );
      fronta(k).vyfot(KategorieFotky.vin, obrazek(1));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await fronta(k).zahod(cekaji(k).single.klic);
      brana.complete();
      // Další fotka projde, první nikde není.
      fronta(k).vyfot(KategorieFotky.vin, obrazek(2));
      await fronta(k).odesli(KategorieFotky.vin);
      expect(zdroj.bajtyFotek.values.single, obrazek(2));
      expect(await uloziste.nacti(petr), isEmpty);
    });

    test('appka zavřená při focení: fotky se nahrají příště', () async {
      final minule = spust();
      fronta(minule).vyfot(KategorieFotky.vin, obrazek(1));
      await dokud(() async => (await uloziste.nacti(petr)).length == 1);
      minule.dispose();

      final k = spust()..listen(obnovaFotekProvider, (_, _) {});
      await dokud(() async => (await uloziste.nacti(petr)).isEmpty);
      expect(zdroj.fotky['ZK-1'], hasLength(1));
      await dokud(() => cekaji(k).isEmpty);
    });

    test('po návratu do appky se nenahrané zkusí samy', () async {
      zdroj.nahravaniSelze = true;
      final k = spust();
      await fronta(k).pridej(KategorieFotky.vin, [obrazek(1), obrazek(2)]);
      expect(cekaji(k).every((f) => f.docasna), isTrue);

      zdroj.nahravaniSelze = false;
      k.read(navratDoAppkyProvider.notifier).state++;
      await dokud(() => cekaji(k).isEmpty);
      expect(zdroj.fotky['ZK-1'], hasLength(2));
      expect(await uloziste.nacti(petr), isEmpty);
    });

    test('ukázková data do telefonu nic neukládají', () async {
      final k = spust(kdo: null);
      await fronta(k).pridej(KategorieFotky.vin, [obrazek(1)]);
      expect(zdroj.fotky['ZK-1'], hasLength(1));
      expect(await zaklad.list().isEmpty, isTrue);
    });

    test('plný telefon: fotka se nahraje aspoň z paměti', () async {
      final k = spust(
        jine: SouboryFotek(
          zaklad: () async => throw const FileSystemException('plno'),
        ),
      );
      await fronta(k).pridej(KategorieFotky.vin, [obrazek(1)]);
      expect(zdroj.fotky['ZK-1'], hasLength(1));
    });
  });
}
