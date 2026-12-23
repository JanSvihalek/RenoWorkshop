import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/branch.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/order_filter.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/dilensky_stav.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/service_order.dart';

ServiceOrder order({
  required String id,
  required String stavKod,
  required String stavNazev,
  required Branch branch,
  Department? department,
  String licensePlate = '1AA 1111',
  String customerName = 'Petr Novák',
  String? mechanicName = 'Jan Dvořák',
  DateTime? dueAt,
  DateTime? receivedAt,

  /// Helios termín u každé zakázky nemá; taková se musí umět seřadit taky.
  bool bezTerminu = false,
}) {
  return ServiceOrder(
    id: id,
    licensePlate: licensePlate,
    model: 'BMW 320d',
    customerName: customerName,
    stav: DilenskyStav(kod: stavKod, nazev: stavNazev),
    branch: branch,
    department: department,
    receivedAt: receivedAt ?? DateTime(2026, 8, 20, 8),
    dueAt: bezTerminu ? null : (dueAt ?? DateTime(2026, 8, 26, 15)),
    vin: 'WBATEST0000000001',
    mechanicName: mechanicName,
  );
}

const brno = Branch(code: '1', label: 'Brno');
const cestlice = Branch(code: '2', label: 'Čestlice');
const ceska = Branch(code: '4', label: 'Česká');

void main() {
  final orders = [
    order(
      id: 'A',
      stavKod: 'klempirna',
      stavNazev: 'Klempířské práce',
      branch: brno,
      dueAt: DateTime(2026, 8, 28),
    ),
    order(
      id: 'B',
      stavKod: 'vyzvednuto',
      stavNazev: 'Vyzvednuto',
      branch: cestlice,
      licensePlate: '2BB 2222',
      dueAt: DateTime(2026, 8, 22),
    ),
    order(
      id: 'C',
      stavKod: 'klempirna',
      stavNazev: 'Klempířské práce',
      branch: cestlice,
      customerName: 'Lucie Marková',
      mechanicName: 'Petra Válková',
      dueAt: DateTime(2026, 8, 24),
    ),
  ];

  group('OrderFilter', () {
    test('bez filtrů vrátí vše seřazené podle termínu', () {
      final result = const OrderFilter(sort: OrderSort.dueDate).apply(orders);

      expect(result.map((o) => o.id), ['B', 'C', 'A']);
    });

    test('filtry se skládají (pobočka AND stav)', () {
      const filter = OrderFilter(
        branchCodes: {'2'},
        statusCodes: {'klempirna'},
      );

      expect(filter.apply(orders).map((o) => o.id), ['C']);
    });

    test('víc hodnot ve výběru: zakázka sedí na kteroukoli z nich', () {
      const pobocky = OrderFilter(
        branchCodes: {'1', '2'},
        sort: OrderSort.dueDate,
      );
      expect(pobocky.apply(orders).map((o) => o.id), ['B', 'C', 'A']);

      const stavy = OrderFilter(statusCodes: {'vyzvednuto', 'klempirna'});
      expect(stavy.apply(orders), hasLength(3));
      expect(stavy.activeCount, 1);
    });

    test('„má stav“ a „bez stavu“, i u stavu bez kódu', () {
      ServiceOrder zakazka(String id, {DilenskyStav? stav, String? kdo}) =>
          ServiceOrder(
            id: id,
            licensePlate: '1AA 1111',
            model: 'BMW 320d',
            customerName: 'Petr Novák',
            stav: stav,
            vin: 'WBATEST0000000001',
            mechanicName: kdo,
          );
      final vse = [
        zakazka(
          'S',
          stav: const DilenskyStav(kod: 'lakovna', nazev: 'Lakovna'),
        ),
        // Zapsaný volným textem - nemá kód, ale stav to je.
        zakazka(
          'V',
          stav: const DilenskyStav(nazev: 'Čeká na klíč'),
          kdo: 'Jan Dvořák',
        ),
        zakazka('N'),
      ];
      Set<String> ids(OrderFilter f) => {for (final z in f.apply(vse)) z.id};

      expect(ids(const OrderFilter(statusCodes: {OrderFilter.cokoli})), {
        'S',
        'V',
      });
      expect(ids(const OrderFilter(statusCodes: {OrderFilter.bez})), {'N'});
      expect(ids(const OrderFilter(statusCodes: {'lakovna'})), {'S'});
      expect(
        ids(const OrderFilter(statusCodes: {'lakovna', OrderFilter.bez})),
        {'S', 'N'},
      );
      expect(ids(const OrderFilter(mechanicNames: {OrderFilter.cokoli})), {
        'V',
      });
      expect(ids(const OrderFilter(mechanicNames: {OrderFilter.bez})), {
        'S',
        'N',
      });
    });

    test('pořadí hodnot ve výběru nerozhoduje o rovnosti', () {
      expect(
        const OrderFilter(departmentCodes: {'11215', '12215'}) ==
            const OrderFilter(departmentCodes: {'12215', '11215'}),
        isTrue,
      );
    });

    test('hledá napříč SPZ, zákazníkem a číslem zakázky', () {
      expect(
        const OrderFilter(query: 'marková').apply(orders).map((o) => o.id),
        ['C'],
      );
      expect(const OrderFilter(query: '2bb').apply(orders).map((o) => o.id), [
        'B',
      ]);
    });

    test('filtr mechanika vybere jen jeho zakázky', () {
      const filter = OrderFilter(mechanicNames: {'Petra Válková'});

      expect(filter.apply(orders).map((o) => o.id), ['C']);
    });

    test('řazení podle čísla zakázky jde od nejnovější', () {
      const filter = OrderFilter(sort: OrderSort.orderNumber);

      expect(filter.apply(orders).map((o) => o.id), ['C', 'B', 'A']);
    });

    test('stav z Heliosu a dílenský stav se filtrují zvlášť', () {
      final filter = const OrderFilter(heliosStavy: {'K fakturaci'});
      expect(filter.isActive, isTrue);
      expect(filter.copyWith(heliosStavy: {}).heliosStavy, isEmpty);
    });

    test('filtry lišící se jen typem nebo stavem Heliosu nejsou stejné', () {
      // Na rovnosti stojí „Zrušit filtry": shodný s výchozím se shodí úplně.
      expect(
        const OrderFilter(typZakazkyKody: {'801'}) == const OrderFilter(),
        isFalse,
      );
      expect(
        const OrderFilter(heliosStavy: {'Zpracováváno'}) == const OrderFilter(),
        isFalse,
      );
    });

    test('filtr pořadače je aktivní a jde zrušit', () {
      const filter = OrderFilter(poradacKody: {'10026'});
      expect(filter.isActive, isTrue);
      expect(filter == const OrderFilter(), isFalse);
      expect(filter.copyWith(poradacKody: {}).poradacKody, isEmpty);
    });

    test('activeCount počítá jen skutečně aktivní filtry', () {
      expect(const OrderFilter().activeCount, 0);
      expect(const OrderFilter(query: '   ').activeCount, 0);
      expect(const OrderFilter(branchCodes: {'1'}, query: 'x').activeCount, 2);
    });

    test('prázdný výsledek je prázdný seznam, ne chyba', () {
      const filter = OrderFilter(branchCodes: {'4'});

      expect(filter.apply(orders), isEmpty);
    });
  });

  group('ServiceOrder', () {
    test('isOverdue se řídí termínem, ne stavem', () {
      final now = DateTime(2026, 8, 25, 10);

      expect(
        order(
          id: 'X',
          stavKod: 'klempirna',
          stavNazev: 'Klempířské práce',
          branch: brno,
          dueAt: DateTime(2026, 8, 24),
        ).isOverdue(now: now),
        isTrue,
      );
      // Dřív se hotová zakázka za opožděnou nepovažovala. Stav je nově
      // volný text z číselníku, takže z něj „hotovo" nejde poznat -
      // a vyřízená zakázka ze seznamu stejně zmizí, až ji uzavře Helios.
      expect(
        order(
          id: 'Y',
          stavKod: 'pripraveno',
          stavNazev: 'Připraveno k vyzvednutí',
          branch: brno,
          dueAt: DateTime(2026, 8, 24),
        ).isOverdue(now: now),
        isTrue,
      );
      expect(
        order(
          id: 'Z',
          stavKod: 'pripraveno',
          stavNazev: 'Připraveno k vyzvednutí',
          branch: brno,
          bezTerminu: true,
        ).isOverdue(now: now),
        isFalse,
      );
    });

    test('iniciály mechanika, nepřiřazená zakázka má otazník', () {
      expect(
        order(
          id: 'X',
          stavKod: 'prijato',
          stavNazev: 'Přijato',
          branch: brno,
        ).mechanicInitials,
        'JD',
      );
      expect(
        order(
          id: 'Y',
          stavKod: 'prijato',
          stavNazev: 'Přijato',
          branch: brno,
          mechanicName: null,
        ).mechanicInitials,
        '?',
      );
    });
  });

  group('řazení se zakázkami bez termínu', () {
    test('zakázky bez termínu jdou na konec', () {
      final zakazky = <ServiceOrder>[
        order(
          id: 'BEZ-TERMINU',
          stavKod: 'prijato',
          stavNazev: 'Přijato',
          branch: brno,
          bezTerminu: true,
        ),
        order(
          id: 'POZDEJI',
          stavKod: 'prijato',
          stavNazev: 'Přijato',
          branch: brno,
          dueAt: DateTime(2026, 8, 28),
        ),
        order(
          id: 'DRIV',
          stavKod: 'prijato',
          stavNazev: 'Přijato',
          branch: brno,
          dueAt: DateTime(2026, 8, 22),
        ),
      ];

      final serazene = const OrderFilter(
        sort: OrderSort.dueDate,
      ).apply(zakazky).map((z) => z.id);

      // Chybějící termín neznamená „nejdřív" - rozdělaná práce se známým
      // termínem má být vidět dřív.
      expect(serazene, ['DRIV', 'POZDEJI', 'BEZ-TERMINU']);
    });
  });

  test('výchozí řazení dává nejnovější zakázky nahoru', () {
    // Na klempírně se pracuje na tom, co přijelo naposled; zakázka stará
    // měsíce se nemá tlačit před dnešní příjem.
    final zakazky = <ServiceOrder>[
      order(
        id: 'STARA',
        stavKod: 'klempirna',
        stavNazev: 'Klempířské práce',
        branch: brno,
        receivedAt: DateTime(2026, 5, 4),
      ),
      order(
        id: 'NEJNOVEJSI',
        stavKod: 'klempirna',
        stavNazev: 'Klempířské práce',
        branch: brno,
        receivedAt: DateTime(2026, 8, 30),
      ),
      order(
        id: 'PROSTREDNI',
        stavKod: 'klempirna',
        stavNazev: 'Klempířské práce',
        branch: brno,
        receivedAt: DateTime(2026, 7, 15),
      ),
    ];

    final serazene = const OrderFilter().apply(zakazky).map((z) => z.id);

    expect(serazene, ['NEJNOVEJSI', 'PROSTREDNI', 'STARA']);
  });
}
