import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/features/akce/presentation/akce_providers.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/order_filter.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/plan/domain/prehled_planu.dart';
import 'package:renoworkshop/src/features/plan/presentation/plan_providers.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/domain/nastaveni_uctu.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

import '../helpers/fake_service_order_data_source.dart';

/// Nastavení na účtu: výchozí filtr, pohled plánovače, složka fotek
/// a úvodní záložka jsou stejné na webu i v telefonu.
void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  group('převod', () {
    test('filtr zakázek tam a zpět, já = me', () {
      const n = Nastaveni(
        vychoziUtvary: ['11215'],
        vychoziPoradace: ['10026'],
        vychoziZpracovatele: [OrderFilter.ja],
      );
      final ucet = filtrZakazekDoUctu(n, null);
      expect(ucet, {
        'department': '11215',
        'folder': '10026',
        'assignee': 'me',
      });
      final zpet = filtrZakazekZUctu(const Nastaveni(), ucet);
      expect(zpet.vychoziUtvary, ['11215']);
      expect(zpet.vychoziZpracovatele, [OrderFilter.ja]);
    });

    test('víc hodnot jako seznam, jedna jako text pro starší verze', () {
      const n = Nastaveni(
        vychoziUtvary: ['11215', '12215'],
        vychoziZpracovatele: [OrderFilter.ja, 42],
      );
      final ucet = filtrZakazekDoUctu(n, null);
      expect(ucet, {
        'department': ['11215', '12215'],
        'assignee': ['me', '42'],
      });
      final zpet = filtrZakazekZUctu(const Nastaveni(), ucet);
      expect(zpet.vychoziUtvary, ['11215', '12215']);
      expect(zpet.vychoziZpracovatele, [OrderFilter.ja, 42]);
      expect(zpet.jmenaZpracovatelu[42], 'č. 42');
    });

    test('skupina tam a zpět, bez skupiny = none jako web', () {
      const n = Nastaveni(vychoziSkupiny: ['dilna', OrderFilter.bezSkupiny]);
      final ucet = filtrZakazekDoUctu(n, null);
      expect(ucet, {
        'group': ['dilna', 'none'],
      });
      final zpet = filtrZakazekZUctu(const Nastaveni(), ucet);
      expect(zpet.vychoziSkupiny, ['dilna', OrderFilter.bezSkupiny]);
      expect(zpet.pocetVychozichFiltru, 1);
    });

    test('„má cokoli“ tam a zpět, na účtu hvězdička jako web', () {
      const n = Nastaveni(
        vychoziZodpovedni: [OrderFilter.cokoli],
        vychoziSkupiny: [OrderFilter.cokoli],
        vychoziZpracovatele: [OrderFilter.nekdo],
      );
      final naUctu = filtrZakazekDoUctu(n, null);
      expect(naUctu, {'responsible': '*', 'group': '*', 'assignee': '*'});
      final zpet = filtrZakazekZUctu(const Nastaveni(), naUctu);
      expect(zpet.vychoziZodpovedni, [OrderFilter.cokoli]);
      expect(zpet.vychoziSkupiny, [OrderFilter.cokoli]);
      expect(zpet.vychoziZpracovatele, [OrderFilter.nekdo]);
      expect(zpet.jmenaZpracovatelu, {OrderFilter.nekdo: 'Někdo'});
    });

    test('rozsah změn: na účet jen jiný než výchozí, z účtu zpět', () {
      Map<String, Object?> casti(RozsahZmen r, [Map<String, Object?>? z]) =>
          castiAplikace(Nastaveni(rozsahZmen: r), const PohledPlanu(), z ?? {});
      expect(casti(RozsahZmen.vsechny).containsKey('changes'), isFalse);
      expect(casti(RozsahZmen.moje)['changes'], 'mine');
      // Když už na účtu je, posílá se i výchozí - jinak by nešlo zpět.
      expect(casti(RozsahZmen.vsechny, {'changes': 'off'})['changes'], 'all');
      expect(
        nastaveniZUctu(const Nastaveni(), {'changes': 'filter'}).rozsahZmen,
        RozsahZmen.filtr,
      );
      expect(
        nastaveniZUctu(const Nastaveni(), {'changes': 'nesmysl'}).rozsahZmen,
        RozsahZmen.vsechny,
      );
      expect(RozsahZmen.moje.vListe, 'jen vaše zakázky');
      expect(RozsahZmen.vsechny.vListe, isNull);
    });

    test('sloupce tabulky tam a zpět', () {
      const sloupce = NastaveniSloupcu(
        poradi: ['spz', 'prijato'],
        skryte: ['vin'],
      );
      final ucet = castiAplikace(
        const Nastaveni(sloupce: sloupce),
        const PohledPlanu(),
        const {},
      );
      expect(ucet['ordersTable'], {
        'columns': ['spz', 'prijato'],
        'hidden': ['vin'],
        'appWidths': <String, int>{},
      });
      expect(nastaveniZUctu(const Nastaveni(), ucet).sloupce, sloupce);
    });

    test('šířky appky tam a zpět, šířky webu zůstanou, společné ne', () {
      const sloupce = NastaveniSloupcu(sirky: {'model': 240});
      final ucet = castiAplikace(
        const Nastaveni(sloupce: sloupce),
        const PohledPlanu(),
        const {
          'ordersTable': {
            'columns': ['spz'],
            'hidden': <String>[],
            'webWidths': {'model': 260},
            'widths': {'spz': 90},
          },
        },
      );
      expect(ucet['ordersTable'], {
        'columns': <String>[],
        'hidden': <String>[],
        'webWidths': {'model': 260},
        'appWidths': {'model': 240},
      });
      expect(nastaveniZUctu(const Nastaveni(), ucet).sloupce, sloupce);

      // Z účtu jen šířky appky, jen čísla v rozsahu.
      final zUctu = nastaveniZUctu(const Nastaveni(), {
        'ordersTable': {
          'columns': <String>[],
          'hidden': <String>[],
          'webWidths': {'zakazka': 300},
          'widths': {'spz': 90},
          'appWidths': {'model': 260.4, 'vin': 9999, 'spz': 'x'},
        },
      });
      expect(zUctu.sloupce.sirky, {'model': 260, 'vin': 500});
    });

    test('klíče z webu zůstanou, jméno zpracovatele s id', () {
      const n = Nastaveni(
        vychoziZpracovatele: [42],
        jmenaZpracovatelu: {42: 'Petr Kučera'},
      );
      expect(
        filtrZakazekDoUctu(n, {'workshopStatus': 'Lakovna', 'folder': '1'}),
        {
          'workshopStatus': 'Lakovna',
          'assignee': '42',
          'assigneeName': 'Petr Kučera',
        },
      );
      // Z webu bez jména - aspoň číslo.
      expect(
        filtrZakazekZUctu(const Nastaveni(), {
          'assignee': '7',
        }).jmenaZpracovatelu[7],
        'č. 7',
      );
    });

    test('pohled plánovače tam a zpět', () {
      const pohled = PohledPlanu(
        pobocka: '2',
        tydnu: 2,
        filtr: OrderFilter(poradacKody: {'10026'}, query: 'x5'),
        kodLaku: {'475'},
        stavPlanu: {StavPlanuFiltr.bez},
      );
      final ucet = pohledDoUctu(pohled, null);
      expect(ucet, {
        'branch': '2',
        'weeks': 2,
        'filter': {'folder': '10026', 'paintCode': '475', 'planStatus': 'bez'},
      });
      final zpet = pohledZUctu(ucet, const OrderFilter(query: 'x5'));
      expect(zpet.filtr.poradacKody, {'10026'});
      expect(zpet.filtr.query, 'x5');
      expect(zpet.stavPlanu, {StavPlanuFiltr.bez});
      expect(zpet.tydnu, 2);
      expect(zpet.hustota, isNull);
      expect(zpet.razeni, RazeniPlanu.vychozi);
    });

    test('pohled plánovače: hustota a řazení, cizí klíče zůstanou', () {
      const pohled = PohledPlanu(
        hustota: HustotaPlanu.compact,
        razeni: RazeniPlanu(KlicRazeni.plate, sestupne: true),
      );
      final ucet = pohledDoUctu(pohled, {'novy': 1});
      expect(ucet['novy'], 1);
      expect(ucet['density'], 'compact');
      expect(ucet['sort'], {'key': 'plate', 'dir': 'desc'});
      final zpet = pohledZUctu(ucet, const OrderFilter());
      expect(zpet.hustota, HustotaPlanu.compact);
      expect(zpet.razeni, const RazeniPlanu(KlicRazeni.plate, sestupne: true));
      // Neznámé hodnoty = výchozí.
      final spatne = pohledZUctu({
        'density': 'velka',
        'sort': {'key': 'vin', 'dir': 'asc'},
      }, const OrderFilter());
      expect(spatne.hustota, isNull);
      expect(spatne.razeni, RazeniPlanu.vychozi);
      // Výchozí řazení se neposílá, dokud na účtu žádné není.
      expect(
        pohledDoUctu(const PohledPlanu(), null).containsKey('sort'),
        isFalse,
      );
    });

    test('posílají se jen změněné klíče', () {
      expect(
        zmenyNastaveni(
          {'planner': 1, 'photoFolder': 'BSL'},
          {'planner': 2, 'photoFolder': 'BSL'},
        ),
        {'planner': 2},
      );
    });
  });

  group('napojení', () {
    late FakeServiceOrderDataSource zdroj;
    late ProviderContainer container;

    Future<void> spust(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nastaveniUlozisteProvider.overrideWithValue(
              PametoveNastaveni(const Nastaveni(vychoziUtvary: ['11211'])),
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
      container = ProviderScope.containerOf(
        tester.element(find.byType(RenoWorkshopApp)),
      );
    }

    setUp(() => zdroj = FakeServiceOrderDataSource(const []));

    testWidgets('po přihlášení převezme nastavení z účtu', (tester) async {
      zdroj.nastaveniUctu = {
        'ordersFilter': {'folder': '10026', 'workshopStatus': 'Lakovna'},
        'planner': {
          'branch': '5',
          'weeks': 2,
          'filter': {'paintCode': '475'},
        },
        'photoFolder': 'BSL',
      };
      await spust(tester);

      final n = container.read(nastaveniProvider);
      expect(n.vychoziPoradace, ['10026']);
      // Útvar z telefonu přepsal účet - na účtu žádný není.
      expect(n.vychoziUtvary, isEmpty);
      expect(n.slozkaFotek, 'BSL');
      expect(container.read(orderFilterProvider).poradacKody, {'10026'});
      expect(container.read(planPobockaProvider), '5');
      expect(container.read(planTydnuProvider), 2);
      expect(container.read(planKodLakuProvider), {'475'});

      // Změna v telefonu jde na účet - jen ten klíč, dílenský stav z webu
      // zůstane.
      container.read(planTydnuProvider.notifier).state = 1;
      await tester.pump(const Duration(seconds: 1));
      expect(zdroj.zmenyNastaveniUctu.last.keys, ['planner']);
      expect(
        (zdroj.nastaveniUctu['ordersFilter']! as Map)['workshopStatus'],
        'Lakovna',
      );
    });

    testWidgets('prázdný účet dostane nastavení z telefonu', (tester) async {
      await spust(tester);
      expect(zdroj.zmenyNastaveniUctu, hasLength(1));
      expect(zdroj.nastaveniUctu['ordersFilter'], {'department': '11211'});
    });
  });
}
