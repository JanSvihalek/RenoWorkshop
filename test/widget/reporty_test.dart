import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/moje_prava.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/reporty/domain/reporty.dart';
import 'package:renoworkshop/src/features/reporty/presentation/reporty_screen.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';
import 'package:renoworkshop/src/features/uzivatele/domain/uzivatele.dart';

import '../helpers/fake_service_order_data_source.dart';

/// Reporty pro vedoucí - stejné jako stránka Reporty na webu.
void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  late FakeServiceOrderDataSource zdroj;

  Future<void> spust(
    WidgetTester tester, {
    required MojePrava prava,
    double sirka = 420,
  }) async {
    tester.view.physicalSize = Size(sirka, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    zdroj = FakeServiceOrderDataSource([buildOrderDto()])..prava = prava;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nastaveniUlozisteProvider.overrideWithValue(
            PametoveNastaveni(const Nastaveni()),
          ),
          authRepositoryProvider.overrideWithValue(
            PlaceholderAuthRepository(
              ssoDelay: Duration.zero,
              biometricDelay: Duration.zero,
            ),
          ),
          serviceOrderDataSourceProvider.overrideWithValue(zdroj),
        ],
        child: const RenoWorkshopApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();
  }

  testWidgets('vedoucí s právem: záložka Reporty, doby stavů a zakázky', (
    tester,
  ) async {
    await spust(
      tester,
      prava: const MojePrava(
        role: 'user',
        poradace: {'16015': 'R', '10026': 'W'},
        reporty: {'16015'},
      ),
    );

    // Admin ne, Reporty ano.
    expect(find.text('Admin'), findsNothing);
    await tester.tap(find.text('Reporty').first);
    await tester.pumpAndSettle();

    expect(find.byType(ReportyScreen), findsOneWidget);
    expect(zdroj.dotazyReportu, hasLength(1));
    expect(zdroj.dotazyReportu.single.$1.rychlaVolba(), 90);
    expect(find.text('Odvoz do Čestlic'), findsOneWidget);
    // Tabulka jako na webu.
    for (final sloupec in ['Stav', 'Počet', 'Průměr', 'Medián', 'Probíhá']) {
      expect(find.text(sloupec), findsOneWidget, reason: sloupec);
    }
    expect(find.text('4 h 10 min'), findsOneWidget);

    // Období Rok - nový dotaz.
    await tester.tap(find.text('Rok'));
    await tester.pumpAndSettle();
    expect(zdroj.dotazyReportu.last.$1.rychlaVolba(), 365);

    // Jen jeden pořadač.
    await tester.tap(find.byKey(const Key('reporty-poradac')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BMW CLI').last);
    await tester.pumpAndSettle();
    expect(zdroj.dotazyReportu.last.$1.poradac, '16015');

    // Vlastní začátek období z kalendáře - žádná rychlá volba.
    await tester.tap(find.text('3 měsíce'));
    await tester.pumpAndSettle();
    final den = zdroj.dotazyReportu.last.$1.od.day == 15 ? 16 : 15;
    await tester.tap(find.byKey(const Key('reporty-od')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('$den'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(zdroj.dotazyReportu.last.$1.od.day, den);
    expect(zdroj.dotazyReportu.last.$1.rychlaVolba(), isNull);

    // Rozkliknutí stavu - jednotlivé zakázky, nejdelší nahoře.
    await tester.ensureVisible(
      find.byKey(const Key('report-stav-odvoz_cestlice')),
    );
    await tester.tap(find.text('Odvoz do Čestlic'));
    await tester.pumpAndSettle();
    expect(find.byType(OknoVyskytu), findsOneWidget);
    expect(zdroj.dotazyReportu.last.$2, 'odvoz_cestlice');
    expect(find.text('8AZ 4512'), findsOneWidget);
    expect(find.text('3 d 2 h'), findsWidgets);
    expect(find.textContaining('→ Montáž'), findsWidgets);
    expect(find.textContaining('probíhá'), findsWidgets);

    // Klepnutí na SPZ otevře zakázku, po návratu je okno pořád otevřené.
    await tester.tap(find.text('8AZ 4512'));
    await tester.pumpAndSettle();
    expect(find.byType(OknoVyskytu), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(OknoVyskytu), findsOneWidget);
    await tester.tap(find.byTooltip('Zavřít'));
    await tester.pumpAndSettle();
    expect(find.byType(OknoVyskytu), findsNothing);
    expect(find.byType(ReportyScreen), findsOneWidget);
  });

  testWidgets('bez práva k reportům záložka není', (tester) async {
    await spust(
      tester,
      prava: const MojePrava(role: 'user', poradace: {'10026': 'W'}),
    );
    expect(find.text('Reporty'), findsNothing);
  });

  test('doby čitelně a rychlá volba období', () {
    expect(formatDoby(null), '–');
    expect(formatDoby(45), '45 min');
    expect(formatDoby(60), '1 h');
    expect(formatDoby(200), '3 h 20 min');
    expect(formatDoby(24 * 60), '1 d');
    expect(formatDoby(52 * 60 + 10), '2 d 4 h');

    final dnes = DateTime(2026, 12, 3);
    final dotaz = DotazReportu.poslednich(30, dnes: dnes);
    expect(dotaz.parametry(), {'from': '2026-11-04', 'to': '2026-12-03'});
    expect(dotaz.rychlaVolba(dnes: dnes), 30);
    expect(dotaz.copyWith(poradac: () => '16015').parametry(stav: 'lakovna'), {
      'from': '2026-11-04',
      'to': '2026-12-03',
      'folder': '16015',
      'status': 'lakovna',
    });
    expect(
      DotazReportu(od: DateTime(2026, 11), do_: dnes).rychlaVolba(dnes: dnes),
      isNull,
    );
  });

  test('odpověď služby a práva z /me a /users', () {
    final r = ReportDobStavu.fromJson({
      'from': '2026-09-05',
      'to': '2026-12-03',
      'folder': null,
      'folders': [
        {'code': '16015', 'label': 'BMW CLI'},
      ],
      'statuses': [
        {
          'code': 'odvoz_cestlice',
          'label': 'Odvoz do Čestlic',
          'count': 3,
          'running': 1,
          'avgMinutes': 180,
          'medianMinutes': 120,
          'minMinutes': 60,
          'maxMinutes': 360,
        },
      ],
      'cases': [
        {
          'orderId': 'ZK1',
          'plate': '1AB 2345',
          'model': null,
          'startedAt': '2026-11-02T14:30:00',
          'endedAt': '2026-11-03T08:00:00',
          'endedBy': 'next',
          'nextLabel': 'Montáž',
          'minutes': 1050,
        },
        {
          'orderId': 'ZK2',
          'plate': null,
          'model': null,
          'startedAt': '2026-11-04T10:00:00',
          'endedAt': null,
          'endedBy': null,
          'nextLabel': null,
          'minutes': null,
        },
      ],
    });
    expect(r.poradace.single.nazev, 'BMW CLI');
    expect(r.stavy.single.median, 120);
    expect(r.maxPrumer, 180);
    expect(r.vyskyty.first.konec, KonecStavu.dalsiStav);
    expect(r.vyskyty.last.konec, KonecStavu.probiha);

    final ja = MojePrava.fromJson({
      'role': 'user',
      'folders': [
        {'code': '16015', 'access': 'R', 'reports': true},
        {'code': '10026', 'access': 'W', 'reports': false},
      ],
    });
    expect(ja.reporty, {'16015'});
    expect(ja.vidiReporty, isTrue);
    expect(const MojePrava(role: 'admin', poradace: {}).vidiReporty, isTrue);

    final u = UzivatelSpravy.fromJson({
      'email': 'v@renocar.cz',
      'role': 'user',
      'access': {'16015': 'R'},
      'reports': {'16015': true},
    });
    expect(u.reporty, {'16015'});
  });
}
