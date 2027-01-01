import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/kod_vozidla.dart';
import 'package:renoworkshop/src/features/orders/presentation/screens/skener_screen.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

void main() {
  /// Skener bez kamery - v testu se nespustí, ovládání se ale vykreslí
  /// stejně.
  Future<void> otevri(
    WidgetTester tester,
    UmisteniSpouste spoust, {
    Size velikost = const Size(1280, 800),
  }) async {
    tester.view.physicalSize = velikost;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nastaveniUlozisteProvider.overrideWithValue(
            PametoveNastaveni(Nastaveni(spoust: spoust)),
          ),
        ],
        child: MaterialApp(
          home: SkenerScreen(onNalezeno: (_) {}, onBack: () {}),
        ),
      ),
    );
    // Ne pumpAndSettle: kamera se v testu nespustí a načítací kolečko by
    // se točilo navždy. Ovládání je vykreslené hned v prvním snímku.
    await tester.pump();
  }

  Offset stredSpouste(WidgetTester tester) =>
      tester.getCenter(find.bySemanticsLabel('Vyfotit'));

  testWidgets('spoušť vpravo je u pravého kraje v polovině výšky', (
    tester,
  ) async {
    final semantika = tester.ensureSemantics();
    await otevri(tester, UmisteniSpouste.vpravo);

    final stred = stredSpouste(tester);
    expect(stred.dx, greaterThan(1100));
    expect(stred.dy, closeTo(400, 80));
    semantika.dispose();
  });

  testWidgets('spoušť vlevo je u levého kraje', (tester) async {
    final semantika = tester.ensureSemantics();
    await otevri(tester, UmisteniSpouste.vlevo);

    expect(stredSpouste(tester).dx, lessThan(180));
    semantika.dispose();
  });

  for (final strana in UmisteniSpouste.values) {
    testWidgets('na výšku je spoušť vždy dole: ${strana.name}', (tester) async {
      final semantika = tester.ensureSemantics();
      await otevri(tester, strana, velikost: const Size(390, 844));

      final stred = stredSpouste(tester);
      expect(stred.dx, closeTo(195, 1));
      expect(stred.dy, greaterThan(700));
      semantika.dispose();
    });
  }

  testWidgets('nahoře je vidět, že jde načíst i QR kód zakázky', (
    tester,
  ) async {
    await otevri(tester, UmisteniSpouste.vpravo);
    expect(
      find.text('Naskenujte SPZ, VIN nebo QR kód zakázky'),
      findsOneWidget,
    );
  });

  group('rámeček', () {
    Future<void> ramecek(WidgetTester tester, {KodVozidla? nacteno}) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              backgroundColor: Colors.black,
              body: RamecekNahledu(
                ramecek: const Rect.fromLTWH(40, 200, 300, 120),
                napoveda: 'Namiřte na SPZ nebo QR kód. VIN vyfoťte spouští.',
                ukazNapovedu: true,
                nacteno: nacteno,
                onTahni: (_, _) {},
              ),
            ),
          ),
        );

    testWidgets('při míření modrý s nápovědou', (tester) async {
      await ramecek(tester);
      expect(find.byKey(const Key('skener-ramecek')), findsOneWidget);
      expect(find.byKey(const Key('napoveda-skeneru')), findsOneWidget);
      expect(find.byKey(const Key('skener-nacteno')), findsNothing);
    });

    for (final (kod, text) in [
      (
        const KodVozidla(druh: DruhKodu.zakazka, hodnota: 'Z2212610259'),
        'Zakázka Z2212610259 · otevírám…',
      ),
      (
        const KodVozidla(druh: DruhKodu.spz, hodnota: '1AB2345'),
        'SPZ 1AB2345 · hledám…',
      ),
      (
        const KodVozidla(druh: DruhKodu.vin, hodnota: 'WBA11AA010CH12345'),
        'VIN WBA11AA010CH12345 · hledám…',
      ),
      (
        const KodVozidla(druh: DruhKodu.obalka, hodnota: 'KBSL-023'),
        'Obálka KBSL-023 · načteno',
      ),
    ]) {
      testWidgets('načtená ${kod.druh.label}: zelený a co se děje', (
        tester,
      ) async {
        await ramecek(tester, nacteno: kod);
        expect(find.byKey(const Key('skener-ramecek-nacteno')), findsOneWidget);
        expect(find.text(text), findsOneWidget);
        expect(find.byKey(const Key('napoveda-skeneru')), findsNothing);
        expect(
          find.text('Táhněte za strany rámečku, dvojklik ho vrátí zpět'),
          findsNothing,
        );
      });
    }
  });
}
