import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/features/akce/presentation/akce_providers.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/material/domain/material_zakazky.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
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

  for (final (novy, telefon) in [
    (false, false),
    (true, false),
    (false, true),
  ]) {
    testWidgets('${novy ? 'nový' : 'původní'} detail'
        '${telefon ? ' na telefonu' : ''}: záložka před uloženkami, '
        'celkem a skupiny', (tester) async {
      tester.view.physicalSize = telefon
          ? const Size(390, 844)
          : const Size(1280, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final zdroj = FakeServiceOrderDataSource([buildOrderDto()])
        ..material = {
          'ZK-26-0001': MaterialZakazky(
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
        expect(find.byKey(Key('material-pruh-$klic')), findsOneWidget);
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
