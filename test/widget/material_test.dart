import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/features/akce/presentation/akce_providers.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/material/domain/material_zakazky.dart';
import 'package:renoworkshop/src/features/material/presentation/material_karta.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/orders/presentation/novy_detail/info_panel.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

import '../helpers/fake_service_order_data_source.dart';
import '../helpers/zalozky.dart';

/// Materiál - díly skladnické objednávky z Heliosu v detailu zakázky.
void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  test('z API: počty a časy bez zóny, chybějící počet je nula', () {
    final m = MaterialZakazky.fromJson({
      'requested': 8,
      'pending': 1,
      'ordered': 2,
      'reserved': 3,
      'waitingSince': '2026-11-24T08:36:47',
      'lastDeliveredAt': null,
      'updatedAt': '2026-12-10T14:05:00',
    });
    expect(m.pozadano, 8);
    expect(m.vRezervaci, 3);
    expect(m.vydano, 0);
    // Starší služba bez available: k dispozici jen rezervace a vydané.
    expect(m.kDispozici, 3);
    expect(
      MaterialZakazky.fromJson({
        'requested': 8,
        'reserved': 3,
        'pendingInStock': 1,
        'available': 4,
      }).kDispozici,
      4,
    );
    expect(m.cekaOd, DateTime(2026, 11, 24, 8, 36, 47));
    expect(m.dodanoPosledni, isNull);
    expect(m.aktualizovano, DateTime(2026, 12, 10, 14, 5));
  });

  test('hlavička: předložka, kolik se čeká, vše k dispozici, bez dílů nic', () {
    expect(
      [1, 2, 5, 6, 7, 8, 12, 15, 21, 36, 58, 100, 250, 1000].map(predlozkaZ),
      [
        'z',
        'ze',
        'z',
        'ze',
        'ze',
        'z',
        'ze',
        'z',
        'ze',
        'ze',
        'z',
        'ze',
        'ze',
        'z',
      ],
    );
    final ted = DateTime(2026, 12, 11);
    final m = MaterialZakazky(
      pozadano: 6,
      nevyrizeno: 1,
      objednano: 0,
      vRezervaci: 3,
      vydano: 2,
      nevyrizenoSkladem: 1,
      kDispozici: 6,
    );
    expect(souhrnDilu(m, ted: ted), (
      nadpis: 'Všech 6 dílů k dispozici',
      radek: '3 v rezervaci · 2 vydáno · 1 na skladě',
      vse: true,
    ));
    final ceka = MaterialZakazky(
      pozadano: 6,
      nevyrizeno: 2,
      objednano: 2,
      vRezervaci: 1,
      vydano: 1,
      nevyrizenoSkladem: 1,
      cekaOd: DateTime(2026, 11, 24),
    );
    expect(souhrnDilu(ceka, ted: ted), (
      nadpis: 'Čeká se na 3 ze 6',
      radek: '1 nevyřízeno · 2 objednáno · od 24. 11.',
      vse: false,
    ));
    expect(
      souhrnDilu(
        const MaterialZakazky(
          pozadano: 0,
          nevyrizeno: 0,
          objednano: 0,
          vRezervaci: 0,
          vydano: 0,
        ),
      ),
      isNull,
    );
    expect(souhrnDilu(null), isNull);
  });

  Future<void> otevriDetail(
    WidgetTester tester, {
    required bool novy,
    required bool telefon,
    MaterialZakazky? material,
  }) async {
    tester.view.physicalSize = telefon
        ? const Size(390, 844)
        : const Size(1280, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final zdroj = FakeServiceOrderDataSource([buildOrderDto()])
      ..material = {
        'ZK-26-0001':
            material ??
            MaterialZakazky(
              pozadano: 8,
              nevyrizeno: 1,
              objednano: 2,
              vRezervaci: 3,
              vydano: 2,
              nevyrizenoSkladem: 1,
              cekaOd: DateTime(2025, 12, 24, 8, 36),
              objednanoUDodavatele: 5,
              dodanoOdDodavatele: 3,
              dodanoPosledni: DateTime(2025, 12, 27, 7, 10),
              aktualizovano: DateTime(2026, 10, 14, 9, 40),
            ),
      };
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nastaveniUlozisteProvider.overrideWithValue(
            PametoveNastaveni(Nastaveni(novyDetail: novy)),
          ),
          authRepositoryProvider.overrideWithValue(
            PlaceholderAuthRepository(
              ssoDelay: Duration.zero,
              biometricDelay: Duration.zero,
            ),
          ),
          serviceOrderDataSourceProvider.overrideWithValue(zdroj),
          dnesProvider.overrideWithValue(DateTime(2026, 10, 14)),
        ],
        child: const RenoWorkshopApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();
  }

  for (final telefon in [false, true]) {
    testWidgets('nový detail${telefon ? ' na telefonu' : ''}: náhradní díly '
        'v hlavičce pod vozem, klepnutí otevře Materiál', (tester) async {
      await otevriDetail(tester, novy: true, telefon: telefon);
      final dily = find.byKey(const Key('nd-dily'));
      expect(dily, findsOneWidget);
      // Pod vozem (barva je poslední řádek vozu), nad Skrýt údaje.
      expect(
        tester.getTopLeft(dily).dy,
        greaterThan(tester.getBottomLeft(find.byKey(const Key('nd-barva'))).dy),
      );
      expect(
        tester.getBottomLeft(dily).dy,
        lessThanOrEqualTo(
          tester.getTopLeft(find.byKey(const Key('nd-skryt-udaje'))).dy,
        ),
      );
      Finder vDilech(Finder f) => find.descendant(of: dily, matching: f);
      // 8 − 6 k dispozici = 2, obojí objednané.
      expect(vDilech(find.text('Čeká se na 2 z 8')), findsOneWidget);
      expect(
        vDilech(find.text('2 objednáno · od 24. 12. 2025')),
        findsOneWidget,
      );
      // Jako ostatní údaje na každé šířce: popisek nahoře, stav pod ním,
      // vpravo jen šipka, bez rámečku.
      expect(vDilech(find.text('Materiál ›')), findsNothing);
      expect(vDilech(find.byIcon(Icons.chevron_right_rounded)), findsOneWidget);
      expect(vDilech(find.byIcon(Icons.inventory_2_outlined)), findsOneWidget);
      expect(
        tester.getCenter(find.byKey(const Key('nd-dily-nadpis'))).dy,
        greaterThan(
          tester.getBottomLeft(vDilech(find.text('Náhradní díly'))).dy,
        ),
      );
      expect(
        find.descendant(of: dily, matching: find.byType(Material)),
        findsNothing,
      );
      // Údaje s ikonou; na telefonu mřížka o dvou sloupcích (Zodpovídá
      // vedle Kde stojí), na tabletu pod sebou.
      expect(
        find.descendant(
          of: find.byKey(const Key('nd-kde-stoji')),
          matching: find.byIcon(Icons.place_outlined),
        ),
        findsOneWidget,
      );
      final poradce = tester.getTopLeft(find.byKey(const Key('nd-poradce')));
      final misto = tester.getTopLeft(find.byKey(const Key('nd-kde-stoji')));
      if (telefon) {
        // SPZ svisle uprostřed vedle modelu, VINu a barvy.
        final barva = find.byKey(const Key('nd-barva'));
        final vuz = find.ancestor(of: barva, matching: find.byType(Row)).last;
        final spz = find.descendant(of: vuz, matching: find.byType(SpzStitek));
        expect(spz, findsOneWidget);
        expect(
          tester.getCenter(spz).dy,
          moreOrLessEquals(tester.getCenter(vuz).dy, epsilon: 1),
        );
        expect(
          tester.getSize(vuz).height,
          greaterThan(tester.getSize(spz).height + 10),
        );
        expect(misto.dy, poradce.dy);
        expect(misto.dx, greaterThan(poradce.dx));
      } else {
        expect(misto.dy, greaterThan(poradce.dy));
      }
      expect(vDilech(find.text('BETA')), findsNothing);
      // Pruh je opravdu vidět (dřív úseky měly výšku 0).
      expect(
        tester.getSize(find.byKey(const Key('nd-dily-pruh-objednano'))).height,
        6,
      );
      // Údaje bez rámečků, tlačítko vpravo, všechna stejně
      // široká (ne podle textu). Pracovník je zvlášť od skupiny.
      final sirky = <double>{};
      for (final (udaj, tlacitko) in [
        ('nd-kde-stoji', 'nd-kde-stoji-zmenit'),
        ('nd-zpracovava', 'nd-skupina-zmenit'),
        ('nd-pracovnik', 'nd-zpracovatel-zmenit'),
        ('nd-obalka', 'nd-obalka-priradit'),
      ]) {
        final bunka = tester.getRect(find.byKey(Key(udaj)));
        final t = tester.getRect(find.byKey(Key(tlacitko)));
        expect(t.right, moreOrLessEquals(bunka.right, epsilon: 0.5));
        if (telefon) {
          // Pod popiskem, vedle hodnoty.
          expect(t.top, greaterThan(bunka.top + 10), reason: udaj);
        } else {
          // Svisle uprostřed vedle popisku i hodnoty.
          expect(t.center.dy, moreOrLessEquals(bunka.center.dy, epsilon: 1));
        }
        sirky.add(t.width);
      }
      expect(sirky, hasLength(1));
      // Mezi údaji čáry (na telefonu mezi řádky mřížky, pod každým
      // sloupcem zvlášť).
      final cary = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('nd-udaj-cara-'),
      );
      expect(cary, findsWidgets);
      if (telefon) {
        expect(
          find.descendant(of: cary.first, matching: find.byType(Divider)),
          findsNWidgets(2),
        );
      }
      expect(find.text('klíč bez obálky'), findsNothing);
      expect(find.byKey(const Key('material-karta')), findsNothing);
      await tester.tap(dily);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('material-karta')), findsOneWidget);
      if (telefon) {
        // Hlavička se odrolovala - záložky jsou nahoře, karta pod nimi.
        expect(
          tester.getTopLeft(find.byKey(const Key('nd-zalozka-material'))).dy,
          lessThan(200),
        );
        expect(
          tester.getTopLeft(find.byKey(const Key('material-karta'))).dy,
          lessThan(844),
        );
      }
    });
  }

  for (final telefon in [false, true]) {
    testWidgets('nový detail${telefon ? ' na telefonu' : ''}: všechny díly '
        'k dispozici', (tester) async {
      await otevriDetail(
        tester,
        novy: true,
        telefon: telefon,
        material: const MaterialZakazky(
          pozadano: 12,
          nevyrizeno: 0,
          objednano: 0,
          vRezervaci: 10,
          vydano: 2,
        ),
      );
      final nadpis = find.byKey(const Key('nd-dily-nadpis'));
      expect(tester.widget<Text>(nadpis).data, 'Všech 12 dílů k dispozici');
      expect(find.text('10 v rezervaci · 2 vydáno'), findsOneWidget);
    });
  }

  testWidgets('původní detail: náhradní díly v hlavičce nejsou', (
    tester,
  ) async {
    await otevriDetail(tester, novy: false, telefon: false);
    expect(find.byKey(const Key('nd-dily')), findsNothing);
  });

  for (final (novy, telefon) in [
    (false, false),
    (true, false),
    (false, true),
  ]) {
    testWidgets('${novy ? 'nový' : 'původní'} detail'
        '${telefon ? ' na telefonu' : ''}: záložka před uloženkami, '
        'celkem a skupiny', (tester) async {
      await otevriDetail(tester, novy: novy, telefon: telefon);

      if (novy) {
        // Záložka s počtem, vpravo od ní uloženky.
        final zalozka = find.byKey(const Key('nd-zalozka-material'));
        expect(
          find.descendant(of: zalozka, matching: find.text('Materiál 6/8')),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(zalozka).dx,
          lessThan(
            tester.getTopLeft(find.byKey(const Key('nd-zalozka-ulozenky'))).dx,
          ),
        );
        await tester.tap(zalozka);
        await tester.pumpAndSettle();
      } else {
        await naSekci(tester, 'material');
        // V menu k dispozici/celkem: 3 v rezervaci + 2 vydané + 1 skladem. Pořadí: před uloženkami
        // (menu svisle, na telefonu vodorovně).
        expect(
          find.descendant(
            of: find.byKey(const Key('sekce-material')),
            matching: find.text('6/8'),
          ),
          findsOneWidget,
        );
        final material = tester.getTopLeft(
          find.byKey(const Key('sekce-material')),
        );
        final ulozenky = tester.getTopLeft(
          find.byKey(const Key('sekce-ulozenky')),
        );
        expect(
          telefon ? material.dx : material.dy,
          lessThan(telefon ? ulozenky.dx : ulozenky.dy),
        );
      }
      final karta = find.byKey(const Key('material-karta'));
      await tester.ensureVisible(karta);
      await tester.pumpAndSettle();
      Finder vKarte(Finder f) => find.descendant(of: karta, matching: f);
      expect(vKarte(find.text('ND celkem')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('material-celkem')),
          matching: find.text('K dispozici na skladě 6'),
        ),
        findsOneWidget,
      );
      expect(vKarte(find.text('BETA')), findsOneWidget);
      expect(vKarte(find.text('dílů')), findsNothing);
      expect(vKarte(find.textContaining('aktualizováno')), findsOneWidget);
      for (final (klic, pocet) in [
        ('nevyrizeno', '1'),
        ('objednano', '2'),
        ('rezervace', '3'),
        ('vydano', '2'),
      ]) {
        expect(
          find.descendant(
            of: find.byKey(Key('material-$klic')),
            matching: find.text(pocet),
          ),
          findsOneWidget,
        );
        expect(
          tester.getSize(find.byKey(Key('material-pruh-$klic'))).height,
          10,
        );
      }
      // Dlaždice v řádku stejně vysoké, i když má Objednáno víc řádků.
      double vyska(String klic) =>
          tester.getSize(find.byKey(Key('material-$klic'))).height;
      expect(vyska('nevyrizeno'), vyska('objednano'));
      expect(vyska('rezervace'), vyska('vydano'));
      if (telefon) {
        // Na telefonu po dvou: Objednáno vedle Nevyřízeno, V rezervaci pod nimi.
        expect(
          tester.getTopLeft(find.byKey(const Key('material-rezervace'))).dy,
          greaterThan(
            tester.getTopLeft(find.byKey(const Key('material-objednano'))).dy,
          ),
        );
      }
      // Od kdy se čeká a kolik objednaných přišlo - rok, protože není letošní.
      for (final radek in ['Od 24. 12. 2025', 'Dodáno 3 z 5 · 27. 12. 2025']) {
        expect(
          find.descendant(
            of: find.byKey(const Key('material-objednano')),
            matching: find.text(radek),
          ),
          findsOneWidget,
        );
      }
    });
  }
}
