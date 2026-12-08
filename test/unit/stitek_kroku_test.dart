import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/dilensky_stav.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/plan_klempirny.dart';
import 'package:renoworkshop/src/features/plan/domain/prehled_planu.dart';

/// Štítky kroků průběhu opravy - jako na webu (`stitekKroku`).
void main() {
  const demontaz = TypUkonu(kod: 'demontaz', nazev: 'Demontáž', barva: '#888');
  const lakovna = TypUkonu(kod: 'lakovna', nazev: 'Lakovna', barva: '#888');

  /// Demontáž v plánu 2.–4. 12. 2026.
  UkonPlanu ukon({TypUkonu typ = demontaz}) => UkonPlanu(
    id: 1,
    typ: typ,
    od: DateTime(2026, 12, 2),
    do_: DateTime(2026, 12, 4),
  );

  /// Krok osy - podle názvu, jinak první (Demontáž).
  PolozkaOsy krok(
    List<DilenskyStav> historie, {
    bool sPlanem = true,
    String nazev = 'Demontáž',
  }) => osaPrubehu(
    sPlanem ? PlanKlempirny.zUkonu([ukon()]) : null,
    historie,
  ).firstWhere((p) => p.nazev == nazev || p.zaznam?.kod == nazev);

  DilenskyStav stav(
    String kod,
    DateTime zadano, {
    DateTime? dokonceno,
    String? nazev,
  }) => DilenskyStav(
    id: kod,
    kod: kod,
    nazev: nazev ?? kod,
    zadano: zadano,
    dokonceno: dokonceno,
  );

  StitekKroku? stitek(PolozkaOsy p, DateTime dnes, {bool aktivni = true}) =>
      stitekKroku(p, dnes, aktivni: aktivni);

  group('počet dní', () {
    test('kalendářní dny, ne 24 h', () {
      expect(dnuMezi(DateTime(2026, 12, 2, 23, 59), DateTime(2026, 12, 3)), 1);
      expect(dnuMezi(DateTime(2026, 12, 2), DateTime(2026, 12, 2, 23, 59)), 0);
      // Přelom měsíce i roku.
      expect(dnuMezi(DateTime(2026, 11, 30), DateTime(2026, 12, 1)), 1);
      expect(dnuMezi(DateTime(2026, 12, 31), DateTime(2027, 1, 2)), 2);
      // Přechod na zimní čas (25. 10. 2026) den neubere.
      expect(dnuMezi(DateTime(2026, 10, 24), DateTime(2026, 10, 26)), 2);
    });

    test('skloňování', () {
      expect(pocetDni(1), '1 den');
      expect(pocetDni(2), '2 dny');
      expect(pocetDni(4), '4 dny');
      expect(pocetDni(5), '5 dní');
      expect(pocetDni(22), '22 dní');
    });
  });

  group('nezahájeno', () {
    test('v den začátku plánu ještě ne, den po něm červeně', () {
      final p = krok(const []);
      expect(p.stav, StavPolozky.dalsi);
      expect(stitek(p, DateTime(2026, 12, 2, 17)), isNull);
      expect(stitek(p, DateTime(2026, 12, 3, 7)), (
        text: 'nezahájeno · 1 den po plánu',
        uroven: UrovenStitku.cervena,
      ));
      expect(
        stitek(p, DateTime(2026, 12, 8))?.text,
        'nezahájeno · 6 dní po plánu',
      );
    });

    test('u ukončené zakázky nic', () {
      expect(
        stitek(krok(const []), DateTime(2026, 12, 8), aktivni: false),
        isNull,
      );
    });
  });

  group('probíhá', () {
    test('v plánu bez štítku', () {
      final p = krok([stav('demontaz', DateTime(2026, 12, 2, 8))]);
      expect(p.stav, StavPolozky.probiha);
      expect(stitek(p, DateTime(2026, 12, 4, 18)), isNull);
    });

    test('po posledním dni plánu červeně „přes plán“', () {
      final p = krok([stav('demontaz', DateTime(2026, 12, 3, 8))]);
      expect(stitek(p, DateTime(2026, 12, 6)), (
        text: 'přes plán o 2 dny',
        uroven: UrovenStitku.cervena,
      ));
    });

    test('zahájeno pozdě - jantarově, dokud nepřetáhne plán', () {
      final p = krok([stav('demontaz', DateTime(2026, 12, 3, 8))]);
      expect(stitek(p, DateTime(2026, 12, 4)), (
        text: 'začalo o 1 den později',
        uroven: UrovenStitku.jantarova,
      ));
    });

    test('mimo plán „běží N dní“ až od druhého dne', () {
      final p = krok([
        stav('odvoz', DateTime(2026, 12, 1, 8, 59), nazev: 'Odvoz do Nupak'),
      ], nazev: 'Odvoz do Nupak');
      expect(p.mimoPlan, isTrue);
      expect(stitek(p, DateTime(2026, 12, 1, 18)), isNull);
      expect(stitek(p, DateTime(2026, 12, 8)), (
        text: 'běží 7 dní',
        uroven: UrovenStitku.jantarova,
      ));
    });

    test('zakázka bez plánu - stav bez štítku', () {
      final p = krok(
        [stav('odvoz', DateTime(2026, 12, 1))],
        sPlanem: false,
        nazev: 'odvoz',
      );
      expect(p.mimoPlan, isFalse);
      expect(stitek(p, DateTime(2026, 12, 8)), isNull);
    });

    test('u ukončené zakázky nic', () {
      final p = krok([stav('demontaz', DateTime(2026, 12, 3, 8))]);
      expect(stitek(p, DateTime(2026, 12, 8), aktivni: false), isNull);
    });
  });

  group('dokončeno', () {
    test('po plánu jen šedý text, i u ukončené zakázky', () {
      final p = krok([
        stav(
          'demontaz',
          DateTime(2026, 12, 8),
          dokonceno: DateTime(2026, 12, 13, 10),
        ),
      ]);
      expect(p.stav, StavPolozky.hotovo);
      final cekany = (
        text: 'o 9 dní později než plán',
        uroven: UrovenStitku.seda,
      );
      expect(stitek(p, DateTime(2026, 12, 14)), cekany);
      expect(stitek(p, DateTime(2026, 12, 14), aktivni: false), cekany);
    });

    test('v poslední den plánu bez štítku', () {
      final p = krok([
        stav(
          'demontaz',
          DateTime(2026, 12, 2),
          dokonceno: DateTime(2026, 12, 4, 17),
        ),
      ]);
      expect(stitek(p, DateTime(2026, 12, 10)), isNull);
    });

    test('úkon označený hotovo v plánovači bez stavu - bez štítku', () {
      final hotovy = UkonPlanu(
        id: 2,
        typ: lakovna,
        od: DateTime(2026, 12, 2),
        do_: DateTime(2026, 12, 4),
        hotovo: true,
        upraveno: DateTime(2026, 12, 9),
      );
      final p = osaPrubehu(PlanKlempirny.zUkonu([hotovy]), const []).first;
      expect(p.stav, StavPolozky.hotovo);
      expect(stitek(p, DateTime(2026, 12, 10)), isNull);
    });
  });

  group('poslední změna', () {
    ZmenaKroku? zmena(PolozkaOsy p) => posledniZmena(p);

    test('naplánováno, pak upraveno v plánovači', () {
      final u = UkonPlanu(
        id: 1,
        typ: demontaz,
        od: DateTime(2026, 12, 2),
        do_: DateTime(2026, 12, 4),
        zaplanoval: 'Eva',
        zaplanovano: DateTime(2026, 11, 28, 14),
      );
      final p = osaPrubehu(PlanKlempirny.zUkonu([u]), const []).first;
      expect(zmena(p), (
        co: 'naplánováno',
        kdy: DateTime(2026, 11, 28, 14),
        kdo: 'Eva',
      ));
      final upraveny = UkonPlanu(
        id: 1,
        typ: demontaz,
        od: DateTime(2026, 12, 3),
        do_: DateTime(2026, 12, 4),
        zaplanoval: 'Eva',
        zaplanovano: DateTime(2026, 11, 28, 14),
        upravil: 'Jan',
        upraveno: DateTime(2026, 11, 30, 9),
      );
      final q = osaPrubehu(PlanKlempirny.zUkonu([upraveny]), const []).first;
      expect(zmena(q)?.co, 'upraveno');
      expect(zmena(q)?.kdo, 'Jan');
    });

    test('zahájeno, dokončeno, upravený stav', () {
      final bezi = krok([
        DilenskyStav(
          id: 's1',
          kod: 'demontaz',
          nazev: 'Demontáž',
          autor: 'Petr',
          zadano: DateTime(2026, 12, 2, 8, 59),
        ),
      ]);
      expect(zmena(bezi), (
        co: 'zahájeno',
        kdy: DateTime(2026, 12, 2, 8, 59),
        kdo: 'Petr',
      ));
      final hotovo = krok([
        DilenskyStav(
          id: 's1',
          kod: 'demontaz',
          nazev: 'Demontáž',
          autor: 'Petr',
          zadano: DateTime(2026, 12, 2, 8, 59),
          upraveno: DateTime(2026, 12, 2, 9, 30),
          upravil: 'Eva',
          dokonceno: DateTime(2026, 12, 3, 10, 5),
          dokoncil: 'Jan',
        ),
      ]);
      expect(zmena(hotovo)?.co, 'dokončeno');
      expect(zmena(hotovo)?.kdo, 'Jan');
      final upraveny = krok([
        DilenskyStav(
          id: 's1',
          kod: 'demontaz',
          nazev: 'Demontáž',
          autor: 'Petr',
          zadano: DateTime(2026, 12, 2, 8, 59),
          upraveno: DateTime(2026, 12, 2, 9, 30),
          upravil: 'Eva',
        ),
      ]);
      expect(zmena(upraveny)?.co, 'upraveno');
    });

    test('zrušený stav', () {
      final p = osaPrubehu(null, const [], [
        DilenskyStav(
          id: 'x',
          nazev: 'Omyl',
          zadano: DateTime(2026, 12, 1),
          zruseno: DateTime(2026, 12, 1, 9, 30),
          zrusil: 'Eva',
        ),
      ]).first;
      expect(zmena(p), (
        co: 'zrušeno',
        kdy: DateTime(2026, 12, 1, 9, 30),
        kdo: 'Eva',
      ));
    });
  });
}
