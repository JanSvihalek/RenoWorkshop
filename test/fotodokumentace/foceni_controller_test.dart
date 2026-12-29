import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/features/fotodokumentace/domain/entities/fotka.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/controllers/foceni_controller.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/controllers/fotky_providers.dart';
import 'package:renoworkshop/src/features/orders/domain/repositories/service_order_repository.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';

import '../helpers/fake_service_order_data_source.dart';

void main() {
  const klic = ('ZK-1', KategorieFotky.exterier);
  late FakeServiceOrderDataSource zdroj;
  late ProviderContainer k;

  setUp(() {
    zdroj = FakeServiceOrderDataSource([buildOrderDto(id: 'ZK-1')]);
    k = ProviderContainer(
      overrides: [
        serviceOrderDataSourceProvider.overrideWithValue(zdroj),
        pripravaFotkyProvider.overrideWithValue((d) async => d),
      ],
    );
    addTearDown(k.dispose);
  });

  FoceniController ovladani() => k.read(foceniProvider(klic).notifier);
  StavFoceni stav() => k.read(foceniProvider(klic));
  List<NahravanaFotka> snimky() => k.read(rozfoceneFotkyProvider(klic));
  int naServeru() => zdroj.fotky['ZK-1']?.length ?? 0;

  void vyfot(int kolik) {
    ovladani().otevreno();
    for (var i = 0; i < kolik; i++) {
      ovladani().vyfoceno(Uint8List.fromList([0xff, 0xd8, i, 0]));
    }
  }

  /// Nechá doběhnout, co běžet může; zavřená brána dál drží.
  Future<void> dobehni() async {
    for (var i = 0; i < 30; i++) {
      await Future<void>.value();
      await Future<void>.delayed(Duration.zero);
    }
  }

  /// Brána, kterou se pouští jedna fotka po druhé.
  Completer<void> zavriBranu() {
    var brana = Completer<void>();
    zdroj.branaNahravani = () => brana.future;
    return brana;
  }

  test('focení nic neodešle, dokud se nahrání nepotvrdí', () async {
    vyfot(3);
    await dobehni();
    expect(zdroj.pokusyNahrani, 0);

    await ovladani().nahraj();
    expect(naServeru(), 3);
    expect(stav().faze, FazeFoceni.hotovo);
    expect(snimky(), isEmpty);
  });

  testWidgets('smazaný snímek jde 6 vteřin vrátit', (tester) async {
    vyfot(2);
    final prvni = snimky().first.klic;
    ovladani().smaz(prvni);
    expect(snimky(), hasLength(1));

    await tester.pump(const Duration(seconds: 5));
    ovladani().vrat();
    expect(snimky().first.klic, prvni);

    ovladani().smaz(prvni);
    await tester.pump(FoceniController.dobaVraceni);
    expect(stav().smazana, isNull);
    ovladani().vrat();
    expect(snimky(), hasLength(1));
    // Zmizel i z fronty, ne jen z očí.
    expect(k.read(nahravaniFotekProvider('ZK-1')), hasLength(1));
    await tester.pump(const Duration(milliseconds: 1));
  });

  test('smazaný snímek se nenahraje, ani když ještě jde vrátit', () async {
    vyfot(2);
    ovladani().smaz(snimky().first.klic);
    await ovladani().nahraj();
    expect(naServeru(), 1);
  });

  test('zahození vyprázdní všechno', () {
    vyfot(3);
    ovladani().smaz(snimky().last.klic);
    ovladani().zahodVse();
    expect(snimky(), isEmpty);
    expect(k.read(nahravaniFotekProvider('ZK-1')), isEmpty);
  });

  test(
    'zastavení uprostřed: hotové zůstanou, zbytek jde ke kontrole',
    () async {
      vyfot(3);
      final prvni = zavriBranu();
      final hotovo = ovladani().nahraj();
      await dobehni();
      expect(stav().davka.map((s) => s.stav), [
        StavSnimku.nahravaSe,
        StavSnimku.ceka,
        StavSnimku.ceka,
      ]);
      expect(stav().podil, closeTo(1 / 6, 0.01));

      zavriBranu();
      prvni.complete();
      await dobehni();
      expect(stav().naServeru, 1);

      ovladani().zastav();
      expect(stav().zastavuje, isTrue);
      await hotovo;
      expect(stav().faze, FazeFoceni.foceni);
      expect(naServeru(), 1);
      expect(snimky(), hasLength(2));

      // Znovu a tentokrát celé.
      zdroj.branaNahravani = null;
      await ovladani().nahraj();
      expect(naServeru(), 3);
    },
  );

  test('dokud je otázka otevřená, další snímek se posílat nezačne', () async {
    vyfot(3);
    final brana = zavriBranu();
    final hotovo = ovladani().nahraj();
    await dobehni();
    ovladani().pozastav();
    zdroj.branaNahravani = null;
    brana.complete();
    await dobehni();
    expect(zdroj.pokusyNahrani, 1);
    expect(stav().naServeru, 1);

    ovladani().pokracuj();
    await hotovo;
    expect(naServeru(), 3);
  });

  test('poslední snímek doběhne i při otevřené otázce', () async {
    vyfot(1);
    final brana = zavriBranu();
    final hotovo = ovladani().nahraj();
    await dobehni();
    ovladani().pozastav();
    brana.complete();
    await hotovo;
    expect(stav().faze, FazeFoceni.hotovo);
  });

  test('po výpadku se nahraje jen zbytek a nic dvakrát', () async {
    vyfot(3);
    final brana = zavriBranu();
    final hotovo = ovladani().nahraj();
    await dobehni();
    zdroj
      ..branaNahravani = null
      // První se uložila, ale telefon se to nedozvěděl.
      ..ztratiOdpoved = true;
    brana.complete();
    await hotovo;
    expect(stav().faze, FazeFoceni.nedokonceno);
    expect(stav().chyba!.bezSpojeni, isTrue);
    expect(stav().zbyva, 3);
    // Bez spojení ostatní nemá smysl zkoušet.
    expect(zdroj.pokusyNahrani, 1);

    await ovladani().nahrajZbyvajici();
    expect(stav().faze, FazeFoceni.hotovo);
    expect(naServeru(), 3);
  });

  test('zpět ke kontrole po výpadku', () async {
    vyfot(2);
    zdroj.nahravaniSelze = true;
    await ovladani().nahraj();
    await ovladani().zpetKeKontrole();
    expect(stav().faze, FazeFoceni.foceni);
    expect(snimky(), hasLength(2));
    expect(snimky().any((f) => f.selhala), isFalse);
  });

  testWidgets('odejít a nahrát později: zkusí to appka sama', (tester) async {
    vyfot(2);
    zdroj.nahravaniSelze = true;
    await ovladani().nahraj();
    expect(stav().jdePozdeji, isTrue);
    ovladani()
      ..pozdeji()
      ..zavreno();
    expect(snimky(), isEmpty);
    expect(
      k.read(nahravaniFotekProvider('ZK-1')).where((f) => f.selhala),
      hasLength(2),
    );

    zdroj.nahravaniSelze = false;
    await tester.pump(NahravaniFotek.intervalOpakovani);
    await tester.pump();
    expect(naServeru(), 2);
  });

  test('jiný důvod než spojení se řekne a ostatní se zkusí taky', () async {
    vyfot(2);
    zdroj.chybaNahravani = const ServiceOrderException('Nemáte právo zápisu.');
    await ovladani().nahraj();
    expect(stav().chyba!.zprava, 'Nemáte právo zápisu.');
    expect(stav().chyba!.bezSpojeni, isFalse);
    expect(stav().jdePozdeji, isFalse);
    expect(zdroj.pokusyNahrani, 2);
  });

  test('zavřená obrazovka nahrávání nezastaví ani nenechá viset', () async {
    vyfot(2);
    final brana = zavriBranu();
    final hotovo = ovladani().nahraj();
    await dobehni();
    ovladani()
      ..pozastav()
      ..zavreno();
    zdroj.branaNahravani = null;
    brana.complete();
    await hotovo;
    expect(naServeru(), 2);
    expect(stav().faze, FazeFoceni.foceni);
  });

  test('velikost se skloňuje a zaokrouhluje', () {
    const mb = 1024 * 1024;
    expect(pribliznaVelikost(15 * mb), 'asi 15 MB');
    expect(pribliznaVelikost(1.25 * mb ~/ 1), 'asi 1,3 MB');
    expect(pribliznaVelikost(2 * mb), 'asi 2 MB');
    expect(pribliznaVelikost(10), 'asi 0,1 MB');
    expect(pocetFotek(1), '1 fotka');
    expect(pocetFotek(4), '4 fotky');
    expect(pocetFotek(5), '5 fotek');
  });
}
