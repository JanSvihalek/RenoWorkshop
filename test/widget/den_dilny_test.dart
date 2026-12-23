import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/features/akce/presentation/akce_providers.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/moje_prava.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/plan_klempirny.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/plan/domain/denni_plan.dart';
import 'package:renoworkshop/src/features/plan/domain/kapacita.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

import '../helpers/fake_service_order_data_source.dart';

/// Záložka Den v plánovači - denní plán dílny jako na webu.
void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  final dnes = DateTime(2026, 10, 14);
  late FakeServiceOrderDataSource zdroj;

  PraceDne prace(
    int id,
    int clovek,
    int od,
    int do_, {
    UkolPrace? ukol,
    PrubehUkolu? prubeh,
  }) => PraceDne(
    id: id,
    zakazkaId: 'ZK-26-0001',
    clovekId: clovek,
    od: od,
    do_: do_,
    spz: '1AA 1111',
    model: 'BMW 320d',
    ukol: ukol,
    prubeh: prubeh,
  );

  Future<void> spust(
    WidgetTester tester, {
    Size velikost = const Size(390, 844),
    MojePrava? prava,
    List<PraceDne> naDnes = const [],
    bool smiPlanovat = true,
  }) async {
    tester.view.physicalSize = velikost;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    zdroj = FakeServiceOrderDataSource([
      buildOrderDto(
        utvar: '11215',
        canPlanBodyshop: true,
        bodyshopPlan: {
          'from': '2026-10-14',
          'to': '2026-10-14',
          'paintCode': null,
          'note': '',
          'status': 'naplanovano',
          'plannedBy': 'Jan Dvořák',
          'blocks': [
            {
              'id': 7,
              'type': {'code': 'lakovna', 'label': 'Lakovna', 'color': '#BE1'},
              'from': '2026-10-14',
              'to': '2026-10-14',
              'note': '',
              'status': 'naplanovano',
              'plannedBy': 'Jan Dvořák',
              'workshop': 'lakovna',
              'aw': 28,
            },
          ],
        },
      ),
    ]);
    if (prava != null) zdroj.prava = prava;
    zdroj
      ..smiDenniPlan = smiPlanovat
      ..lideKapacity[zdroj.pobockyPlanu.first.kod] = [
        const ClovekKapacity(
          id: 1,
          jmeno: 'Dvořák Pavel',
          dilnaPodleTarifu: Dilna.klempirna,
        ),
        ClovekKapacity(
          id: 2,
          jmeno: 'Novotný Tomáš',
          dilnaPodleTarifu: Dilna.klempirna,
          nepritomnosti: [NepritomnostCloveka(id: 1, od: dnes, do_: dnes)],
        ),
        const ClovekKapacity(
          id: 4,
          jmeno: 'Černý Ondřej',
          dilnaPodleTarifu: Dilna.lakovna,
        ),
      ]
      ..denniPrace[(zdroj.pobockyPlanu.first.kod, dnes)] = [...naDnes];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nastaveniUlozisteProvider.overrideWithValue(
            PametoveNastaveni(const Nastaveni(novyDetail: false)),
          ),
          authRepositoryProvider.overrideWithValue(
            PlaceholderAuthRepository(
              ssoDelay: Duration.zero,
              biometricDelay: Duration.zero,
            ),
          ),
          serviceOrderDataSourceProvider.overrideWithValue(zdroj),
          dnesProvider.overrideWithValue(dnes),
          tedProvider.overrideWithValue(DateTime(2026, 10, 14, 10)),
        ],
        child: const RenoWorkshopApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-aplikace')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('aplikace-plan')));
    await tester.pumpAndSettle();
  }

  Future<void> naDen(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('plan-nav-den')));
    await tester.pumpAndSettle();
  }

  List<PraceDne> ulozene([DateTime? den]) =>
      zdroj.denniPrace[(zdroj.pobockyPlanu.first.kod, den ?? dnes)] ?? [];

  /// Bod v řádku člověka na čase [minut].
  Offset bod(WidgetTester tester, int clovek, int minut) {
    final r = tester.getRect(find.byKey(Key('den-volno-$clovek')));
    return Offset(r.left + (minut - 480) / 600 * r.width + 3, r.center.dy);
  }

  group('výpočty', () {
    const hodiny = HodinyDne();

    test('položení, délka podle AW a překryv', () {
      expect(polozeni(600, 60, hodiny), (od: 600, do_: 660));
      // Na konci dne se posune dřív.
      expect(polozeni(1050, 120, hodiny), (od: 960, do_: 1080));
      UkolKPrirazeni ukon(int? aw) =>
          UkolKPrirazeni(druh: DruhUkolu.ukon, id: 1, nazev: 'X', aw: aw);
      expect(vychoziDelka(null, hodiny), 60);
      expect(vychoziDelka(ukon(28), hodiny), 150);
      expect(vychoziDelka(ukon(1), hodiny), 30);
      expect(vychoziDelka(ukon(900), hodiny), 600);
      final p = [prace(1, 1, 480, 600)];
      expect(prekryva(p, (od: 600, do_: 660)), isNull);
      expect(prekryva(p, (od: 570, do_: 660))?.id, 1);
      expect(prekryva(p, (od: 570, do_: 660), ignorovat: 1), isNull);
    });

    test('stav bloku: hotovo, přes plán, nezahájeno; celá zakázka nic', () {
      const ukol = (druh: DruhUkolu.zavada, id: 9, nazev: 'Dveře');
      StavBloku stav(StavUkolu s, int? ted) => stavBloku(
        prace(
          1,
          1,
          480,
          540,
          ukol: ukol,
          prubeh: PrubehUkolu(
            stav: s,
            zahajeno: DateTime(2026, 10, 14, 8, 5),
            dokonceno: DateTime(2026, 10, 14, 9, 22),
          ),
        ),
        ted,
      );
      expect(stav(StavUkolu.hotovo, 700).text, 'hotovo v 9:22');
      expect(stav(StavUkolu.hotovo, 700).zpozdeni, isNull);
      expect(stav(StavUkolu.probiha, 500).zpozdeni, isNull);
      expect(stav(StavUkolu.probiha, 615).zpozdeni!.kratce, '+1 h 15 min');
      expect(stav(StavUkolu.planovano, 512).nezahajeno, isTrue);
      expect(
        stav(StavUkolu.planovano, 512).zpozdeni!.text,
        'nezahájeno · 32 min',
      );
      // Jiný den než dnešek.
      expect(stav(StavUkolu.planovano, null).zpozdeni, isNull);
      expect(stavBloku(prace(1, 1, 480, 540), 900).zpozdeni, isNull);
    });

    test('odpověď služby a hledání bez diakritiky', () {
      final plan = DenniPlan.fromJson({
        'date': '2026-10-14',
        'today': '2026-10-14',
        'branch': {'code': '1', 'label': 'Brno'},
        'branches': [
          {'code': '1', 'label': 'Brno', 'access': 'W'},
        ],
        'canEdit': true,
        'hours': {'from': 480, 'to': 1080, 'step': 30},
        'people': [
          {
            'id': 5,
            'name': 'Novák Petr',
            'short': 'Novák P.',
            'initials': 'NP',
            'workshop': 'priprava',
            'absent': false,
          },
        ],
        'assignments': [
          {
            'id': 3,
            'orderId': 'ZK-1',
            'personId': 5,
            'from': 480,
            'to': 570,
            'note': 'levé dveře',
            'licensePlate': '1AB 2345',
            'model': null,
            'by': 'Mistr',
            'task': {'kind': 'defect', 'id': 9, 'label': 'Dveře'},
            'state': {
              'status': 'in_progress',
              'startedAt': '2026-10-14T08:05:00',
              'finishedAt': null,
            },
          },
        ],
      });
      expect(plan.jeDnes, isTrue);
      expect(plan.lide.single.dilna, Dilna.priprava);
      final p = plan.prace.single;
      expect(p.ukol, (druh: DruhUkolu.zavada, id: 9, nazev: 'Dveře'));
      expect(p.popis, 'Dveře · levé dveře');
      expect(stavBloku(p, 500).text, 'probíhá od 8:05');
      expect(
        popisCloveka(plan.lide.single, plan.prace, plan.hodiny),
        '1 zakázka · volno 8,5 h',
      );

      const zakazky = [
        ZakazkaKPrirazeni(id: 'A', spz: '1AB 2345', zakaznik: 'Dvořák'),
        ZakazkaKPrirazeni(id: 'B', spz: '2BB 1111'),
      ];
      expect(hledejZakazky(zakazky, 'dvorak').single.id, 'A');
      expect(hledejZakazky(zakazky, '1ab2345').single.id, 'A');
      expect(hledejZakazky(zakazky, ''), hasLength(2));
    });
  });

  testWidgets('úzký telefon: patička okna se nerozbije', (tester) async {
    await spust(tester, velikost: const Size(360, 740));
    await naDen(tester);
    await tester.tapAt(bod(tester, 1, 600));
    await tester.pumpAndSettle();
    expect(find.text('Přiřadit zakázku'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('den-ulozit'))).dy,
      greaterThan(tester.getBottomLeft(find.textContaining('Uloží se')).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('telefon: záložka Den, klepnutím přiřadit, upravit a odebrat', (
    tester,
  ) async {
    // 412 bodů: testovací písmo je širší než naše, na 390 by přeteklo.
    await spust(tester, velikost: const Size(412, 915));
    await naDen(tester);
    expect(find.text('Denní plán dílny'), findsOneWidget);
    expect(find.text('St 14. 10. · dnes'), findsOneWidget);
    expect(find.text('KLEMPÍRNA'), findsOneWidget);
    expect(find.text('LAKOVNA'), findsOneWidget);
    // Hodina před „teď“ (9:00) hned vedle jmen.
    final radek = tester.getRect(find.byKey(const Key('den-volno-1')));
    expect(radek.left + radek.width / 10, closeTo(122, 1));

    await tester.tapAt(bod(tester, 1, 600));
    await tester.pumpAndSettle();
    expect(find.text('Přiřadit zakázku'), findsOneWidget);
    await tester.tap(find.byKey(const Key('den-vybrat-ZK-26-0001')));
    await tester.pumpAndSettle();
    // Úkon s 28 AW nastaví 2,5 h.
    await tester.tap(find.byKey(const Key('den-ukol')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Lakovna · ').last);
    await tester.pumpAndSettle();
    expect(find.text('2,5 h'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('den-ulozit')));
    await tester.tap(find.byKey(const Key('den-ulozit')));
    await tester.pumpAndSettle();
    final p = ulozene().single;
    expect((p.clovekId, p.od, p.do_, p.ukol?.id), (1, 600, 750, 7));
    final blok = find.byKey(Key('den-prace-${p.id}'));
    expect(blok, findsOneWidget);

    await tester.tap(blok);
    await tester.pumpAndSettle();
    expect(find.text('Upravit práci'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('den-odebrat')));
    await tester.tap(find.byKey(const Key('den-odebrat')));
    await tester.pumpAndSettle();
    expect(ulozene(), isEmpty);
    expect(blok, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('podržením a přetažením se práce přesune, na obsazené ne', (
    tester,
  ) async {
    await spust(
      tester,
      naDnes: [prace(11, 1, 600, 660), prace(12, 4, 600, 660)],
    );
    await naDen(tester);

    Future<void> tahni(int id, Offset kam) async {
      final g = await tester.startGesture(
        tester.getCenter(find.byKey(Key('den-prace-$id'))),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await g.moveTo(kam);
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle();
    }

    // Lakýrník má v 10:00 práci.
    await tahni(11, bod(tester, 4, 630));
    expect(find.textContaining('má v tu dobu práci'), findsOneWidget);
    expect(ulozene().firstWhere((p) => p.id == 11).clovekId, 1);
    // Nepřítomnému přiřadit nejde.
    await tahni(11, bod(tester, 2, 660));
    expect(ulozene().firstWhere((p) => p.id == 11).clovekId, 1);
    // Volno od 11:00.
    await tahni(11, bod(tester, 4, 660));
    final p = ulozene().firstWhere((p) => p.id == 11);
    expect((p.clovekId, p.od, p.do_), (4, 660, 720));
    expect(tester.takeException(), isNull);
  });

  testWidgets('další den a zpátky na dnešek', (tester) async {
    await spust(tester, naDnes: [prace(11, 1, 600, 660)]);
    await naDen(tester);
    await tester.tap(find.byKey(const Key('den-dal')));
    await tester.pumpAndSettle();
    expect(find.text('Čt 15. 10.'), findsOneWidget);
    expect(find.byKey(const Key('den-prace-11')), findsNothing);
    expect(find.byKey(const Key('den-ted')), findsNothing);
    await tester.tap(find.byKey(const Key('den-dnes')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('den-prace-11')), findsOneWidget);
    expect(find.byKey(const Key('den-ted')), findsOneWidget);
  });

  testWidgets('tablet: úkol ze seznamu zakázek přetáhnout na člověka', (
    tester,
  ) async {
    await spust(tester, velikost: const Size(1280, 800));
    await naDen(tester);
    await tester.tap(find.byKey(const Key('den-ukoly-ZK-26-0001')));
    await tester.pumpAndSettle();
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('den-ukol-ukon-7'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await g.moveTo(bod(tester, 4, 540));
    await tester.pump();
    expect(find.byKey(const Key('den-nahled-tazeni')), findsOneWidget);
    await g.up();
    await tester.pumpAndSettle();
    final p = ulozene().single;
    expect((p.clovekId, p.od, p.do_, p.ukol?.id), (4, 540, 690, 7));
    expect(find.textContaining('→ Černý O. 9:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('na šířku: lišta vlevo, bez seznamu zakázek', (tester) async {
    await spust(
      tester,
      velikost: const Size(844, 390),
      naDnes: [prace(11, 1, 600, 660)],
    );
    await naDen(tester);
    expect(
      tester.getRect(find.byKey(const Key('plan-nav-den'))).right,
      lessThanOrEqualTo(72),
    );
    expect(find.byKey(const Key('den-nabidka')), findsNothing);
    expect(find.byKey(const Key('den-prace-11')), findsOneWidget);
    // Ovládání pod hlavičkou jako na tabletu.
    expect(
      tester.getTopLeft(find.byKey(const Key('den-dnes'))).dy,
      greaterThanOrEqualTo(
        tester.getBottomLeft(find.byKey(const Key('den-hlavicka'))).dy,
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('jen prohlížet: klepnutí do volna nic, blok jen ukáže', (
    tester,
  ) async {
    await spust(tester, naDnes: [prace(11, 1, 600, 660)], smiPlanovat: false);
    await naDen(tester);
    expect(find.byKey(const Key('den-napoveda')), findsNothing);
    await tester.tapAt(bod(tester, 4, 600));
    await tester.pumpAndSettle();
    expect(find.text('Přiřadit zakázku'), findsNothing);
    await tester.tap(find.byKey(const Key('den-prace-11')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('den-nahled')), findsOneWidget);
    expect(find.byKey(const Key('den-odebrat')), findsNothing);
    await tester.tap(find.byKey(const Key('den-otevrit-zakazku')));
    await tester.pumpAndSettle();
    expect(find.text('Denní plán dílny'), findsNothing);
  });

  testWidgets('bez práva záložka Den není; jen s ním není Plán', (
    tester,
  ) async {
    await spust(
      tester,
      prava: const MojePrava(
        role: 'user',
        poradace: {'10026': 'W'},
        planovac: {'1': 'W'},
      ),
    );
    expect(find.byKey(const Key('plan-nav-plan')), findsOneWidget);
    expect(find.byKey(const Key('plan-nav-den')), findsNothing);
  });

  testWidgets('kdo má jen denní plán, začíná na něm', (tester) async {
    await spust(
      tester,
      prava: const MojePrava(
        role: 'user',
        poradace: {'10026': 'W'},
        denniPlan: {'1': 'R'},
      ),
    );
    expect(find.text('Denní plán dílny'), findsOneWidget);
    expect(find.byKey(const Key('plan-nav-plan')), findsNothing);
  });
}
