import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/core/utils/stari_vozu.dart';
import 'package:renoworkshop/src/core/widgets/workshop_bottom_nav.dart';
import 'package:renoworkshop/src/features/akce/presentation/akce_providers.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/orders/data/dtos/service_order_dto.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/dilensky_stav.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/moje_prava.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/plan_klempirny.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/plan/domain/kapacita.dart';
import 'package:renoworkshop/src/features/plan/domain/prehled_planu.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';
import 'package:renoworkshop/src/features/settings/presentation/screens/settings_screen.dart';

import '../helpers/fake_service_order_data_source.dart';

/// Plán klempírny a lakovny: zaplánování z detailu zakázky a plánovač
/// (přepínač aplikací) s časovou osou po pracovních dnech, průběhem na
/// dílně a filtry jako u seznamu zakázek.
void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  // Středa - týden je 12.-16. 10. 2026.
  final dnes = DateTime(2026, 10, 14);
  late FakeServiceOrderDataSource zdroj;

  Map<String, dynamic> ukon(
    int id,
    String od,
    String do_, {
    String typ = 'lakovna',
    String stav = 'naplanovano',
  }) => {
    'id': id,
    'type': {'code': typ, 'label': typ.toUpperCase(), 'color': '#BE123C'},
    'from': od,
    'to': do_,
    'note': '',
    'status': stav,
    'plannedBy': 'Jan Dvořák',
  };

  Map<String, dynamic> plan(
    String od,
    String do_, {
    String? kod,
    String stav = 'naplanovano',
    List<Map<String, dynamic>>? ukony,
  }) => {
    'from': od,
    'to': do_,
    'paintCode': kod,
    'note': '',
    'status': stav,
    'plannedBy': 'Jan Dvořák',
    'blocks': ukony ?? [ukon(1, od, do_, stav: stav)],
  };

  Future<void> spust(
    WidgetTester tester, {
    required List<ServiceOrderDto> zakazky,
    Size velikost = const Size(1280, 1000),
    MojePrava? prava,
  }) async {
    tester.view.physicalSize = velikost;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    zdroj = FakeServiceOrderDataSource(zakazky);
    if (prava != null) zdroj.prava = prava;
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
          // Teď: dnes v 10:00 (čára teď a konec šraf).
          tedProvider.overrideWithValue(
            DateTime(dnes.year, dnes.month, dnes.day, 10),
          ),
        ],
        child: const RenoWorkshopApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();
  }

  /// Plánovač se otevírá přepínačem aplikací - položka Aplikace v liště.
  Future<void> otevriPlanovac(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('nav-aplikace')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('aplikace-plan')));
    await tester.pumpAndSettle();
  }

  group('doména plánu', () {
    test('pruhy: prodloužení po plánu posune další úkon o linku níž', () {
      final dny = [for (var d = 12; d <= 16; d++) DateTime(2026, 10, d)];
      const typ = TypUkonu(kod: 'x', nazev: 'X', barva: '#000');
      final a = UkonPlanu(
        id: 1,
        typ: typ,
        od: DateTime(2026, 10, 12),
        do_: DateTime(2026, 10, 13),
      );
      final b = UkonPlanu(
        id: 2,
        typ: typ,
        od: DateTime(2026, 10, 14),
        do_: DateTime(2026, 10, 16),
      );
      expect(pruhyVOse([a, b], dny).linek, 1);

      // Časová osa zakázky: den před prvním úkonem až dva dny po
      // posledním (rozdělaná - i s dneškem), počty podle stavu.
      final osa = osaZakazky(
        PolozkaPlanu(
          zakazkaId: 'Z1',
          spz: '',
          model: '',
          zakaznik: '',
          plan: PlanKlempirny.zUkonu([b, a]),
        ),
        DateTime(2026, 10, 14, 10),
      )!;
      expect(osa.od, DateTime(2026, 10, 11));
      expect(osa.do_, DateTime(2026, 10, 19));
      expect(osa.dny, hasLength(8));
      expect(osa.terminNaOse, isFalse);
      expect([for (final r in osa.radky) r.ukon.id], [1, 2]);
      expect(osa.konecPlanu, DateTime(2026, 10, 16));
      expect(osa.rezerva, isNull);
      expect(osa.pocty, (hotovo: 0, bezi: 0, ceka: 2));
      expect(osa.podil(DateTime(2026, 10, 15, 12)), closeTo(4.5 / 8, 1e-9));
      expect(denMesicRok(DateTime(2027, 12, 30), dnes), '30. 12. 2027');
      expect(denMesicRok(DateTime(2026, 12, 30), dnes), '30. 12.');

      // Mřížka podle šířky dne: 14 dní od pondělí 2. 11.
      final dva = [for (var i = 0; i < 14; i++) DateTime(2026, 11, 2 + i)];
      final siroka = mrizkaOsy(dva, 420);
      expect(siroka.posuvna, isFalse);
      expect(siroka.popisky, hasLength(14));
      expect(siroka.popisky.first, (i: 0, text: 'Po 2.', denni: true));
      expect(siroka.linky, hasLength(13));
      expect(
        [
          for (final l in siroka.linky)
            if (l.silna) l.i,
        ],
        [7],
      );
      expect(siroka.vikendy, isTrue);
      final stredni = mrizkaOsy(dva, 140);
      expect(stredni.popisky, [
        (i: 0, text: '2. 11.', denni: false),
        (i: 7, text: '9. 11.', denni: false),
      ]);
      expect(stredni.linky, hasLength(13));
      // Rok na 430 px: drží 6 px a posouvá se, jen týdenní linky, popisky
      // po dvou týdnech aspoň 56 px od sebe.
      final rok = [for (var i = 0; i < 365; i++) DateTime(2026, 11, 2 + i)];
      final uzka = mrizkaOsy(rok, 430);
      expect(uzka.posuvna, isTrue);
      expect(uzka.pxDen, 6);
      expect(uzka.vikendy, isFalse);
      expect(uzka.linky.every((l) => l.silna), isTrue);
      expect([for (final p in uzka.popisky.take(2)) p.i], [0, 14]);
      for (var k = 1; k < uzka.popisky.length; k++) {
        expect(
          (uzka.popisky[k].i - uzka.popisky[k - 1].i) * uzka.pxDen,
          greaterThanOrEqualTo(56),
        );
      }
      expect(textRezervy(0), 'bez rezervy');
      expect(textRezervy(2), 'rezerva 2 dny');
      expect(textRezervy(-5), '5 dní po termínu');
      final s = pruhyVOse(
        [a, b],
        dny,
        konec: (u) => u.id == 1 ? DateTime(2026, 10, 14) : u.do_,
      );
      expect(s.linek, 2);
      expect(s.pruhy.first.posledni, 2);
    });

    test('pondělí a pracovní dny', () {
      expect(pondeli(dnes), DateTime(2026, 10, 12));
      expect(pondeli(DateTime(2026, 10, 18)), DateTime(2026, 10, 12));
      final dny = pracovniDny(DateTime(2026, 10, 12), 2);
      expect(dny, hasLength(10));
      expect(dny[4], DateTime(2026, 10, 16));
      expect(dny[5], DateTime(2026, 10, 19));
    });

    test('společné kódy laku - aspoň dvě zakázky, bez ohledu na velikost', () {
      PolozkaPlanu p(String id, String? kod, {String od = '2026-10-12'}) =>
          PolozkaPlanu.fromJson({
            'orderId': id,
            'licensePlate': id,
            'plan': plan(od, od, kod: kod),
          });
      final kody = spolecneKody(
        [
          p('A', '416'),
          p('B', 'c4p'),
          p('C', '416'),
          p('D', 'C4P '),
          p('E', '416'),
          p('F', 'A96'),
          p('G', null),
          // Mimo období se nepočítá.
          p('H', 'A96', od: '2026-11-02'),
          PolozkaPlanu.fromJson({'orderId': 'I', 'plan': null}),
        ],
        DateTime(2026, 10, 12),
        DateTime(2026, 10, 16),
      );
      expect(kody.map((k) => (k.kod, k.polozky.length)), [
        ('416', 3),
        ('C4P', 2),
      ]);
    });

    test('kód laku: ručně z plánu, jinak barva vozu z Heliosu', () {
      PolozkaPlanu p(String id, String? kod, Object? barva) =>
          PolozkaPlanu.fromJson({
            'orderId': id,
            'licensePlate': id,
            'plan': plan('2026-10-12', '2026-10-12', kod: kod),
            'vehicleColor': barva,
          });
      const barva = {'code': '475', 'name': 'Black Sapphire'};
      expect(p('A', ' c4p ', barva).kodLaku, 'C4P');
      expect(p('B', null, barva).kodLaku, '475');
      expect(p('C', null, {'code': ' ', 'name': 'Bílá'}).kodLaku, isNull);
      expect(p('D', null, null).barva, isNull);
      expect(p('E', null, barva).barva!.popis, '475 · Black Sapphire');

      final kody = spolecneKody(
        [p('F', null, barva), p('G', null, barva), p('H', '300', barva)],
        DateTime(2026, 10, 12),
        DateTime(2026, 10, 16),
      );
      expect(kody.map((k) => (k.kod, k.polozky.length)), [('475', 2)]);
    });

    test('společné kódy jen ze zakázek s lakovnou v období', () {
      PolozkaPlanu p(String id, String typ) => PolozkaPlanu.fromJson({
        'orderId': id,
        'licensePlate': id,
        'plan': plan(
          '2026-10-12',
          '2026-10-12',
          kod: '416',
          ukony: [ukon(1, '2026-10-12', '2026-10-12', typ: typ)],
        ),
      });
      final kody = spolecneKody(
        [p('A', 'lakovna'), p('B', 'puvodni'), p('C', 'demontaz')],
        DateTime(2026, 10, 12),
        DateTime(2026, 10, 16),
      );
      expect(kody.single.polozky.map((p) => p.zakazkaId), ['A', 'B']);

      expect(
        spolecneKody(
          [p('C', 'demontaz'), p('D', 'montaz')],
          DateTime(2026, 10, 12),
          DateTime(2026, 10, 16),
        ),
        isEmpty,
      );
    });

    test('úkony bez překryvu v jedné lince, při překryvu pod sebou', () {
      final dny = pracovniDny(DateTime(2026, 10, 12), 1);
      UkonPlanu u(int id, String od, String do_) =>
          UkonPlanu.fromJson(ukon(id, od, do_));
      Map<int, int> linky(List<UkonPlanu> ukony) => {
        for (final p in pruhyVOse(ukony, dny).pruhy) p.ukon.id: p.linka,
      };

      expect(pruhyVOse(const [], dny).linek, 0);
      // Navazují - jedna linka.
      expect(
        linky([
          u(1, '2026-10-12', '2026-10-13'),
          u(2, '2026-10-14', '2026-10-15'),
        ]),
        {1: 0, 2: 0},
      );
      // Stejný den - pod sebou, třetí se vrátí do uvolněné linky.
      final prekryv = [
        u(3, '2026-10-15', '2026-10-16'),
        u(1, '2026-10-12', '2026-10-14'),
        u(2, '2026-10-14', '2026-10-14'),
      ];
      expect(linky(prekryv), {1: 0, 2: 1, 3: 0});
      expect(pruhyVOse(prekryv, dny).linek, 2);
      // Jen přes víkend - na ose není.
      expect(pruhyVOse([u(4, '2026-10-17', '2026-10-18')], dny).pruhy, isEmpty);
    });

    test('nový úkon: další typ v pořadí a pracovní den po konci plánu', () {
      const typy = [
        TypUkonu(kod: 'demontaz', nazev: 'Demontáž', barva: ''),
        TypUkonu(kod: 'lakovna', nazev: 'Lakovna', barva: ''),
      ];
      PlanKlempirny s(String typ, String do_) => PlanKlempirny.fromJson(
        plan('2026-10-12', do_, ukony: [ukon(1, '2026-10-12', do_, typ: typ)]),
      );
      expect(vychoziTypUkonu(typy, null)?.kod, 'demontaz');
      expect(vychoziTypUkonu(const [], null), isNull);
      expect(
        vychoziTypUkonu(typy, s('demontaz', '2026-10-13'))?.kod,
        'lakovna',
      );
      // Poslední v číselníku, nebo vyřazený - zase od začátku.
      expect(
        vychoziTypUkonu(typy, s('lakovna', '2026-10-13'))?.kod,
        'demontaz',
      );
      expect(
        vychoziTypUkonu(typy, s('puvodni', '2026-10-13'))?.kod,
        'demontaz',
      );

      expect(navazujiciDen(s('lakovna', '2026-10-13')), DateTime(2026, 10, 14));
      // Z pátku přes víkend na pondělí.
      expect(navazujiciDen(s('lakovna', '2026-10-16')), DateTime(2026, 10, 19));
    });

    group('vytížení dílen', () {
      PolozkaPlanu radek(List<UkonPlanu> ukony) => PolozkaPlanu(
        zakazkaId: 'Z',
        spz: '',
        model: '',
        zakaznik: '',
        plan: PlanKlempirny(
          od: ukony.first.od,
          do_: ukony.last.do_,
          ukony: ukony,
        ),
      );
      UkonPlanu u(String od, String do_, int? aw, [Dilna? dilna]) => UkonPlanu(
        id: 1,
        typ: const TypUkonu(kod: 'x', nazev: 'X', barva: '#000000'),
        od: DateTime.parse(od),
        do_: DateTime.parse(do_),
        aw: aw,
        dilna: dilna ?? Dilna.klempirna,
      );

      test('osa má i víkend', () {
        final osa = dnyOsy(DateTime(2026, 11, 2), 1);
        expect(osa, hasLength(7));
        expect(jeVikend(osa[4]), isFalse);
        expect(jeVikend(osa[5]), isTrue);
      });

      test('AW se dělí rovným dílem na pracovní dny, víkend se nepočítá', () {
        // Pátek až pondělí: dva pracovní dny, 96 AW = 8 h.
        final v = vytizeniDilen([
          radek([u('2026-11-06', '2026-11-09', 96)]),
        ]);
        expect(v[DateTime(2026, 11, 6)]?[Dilna.klempirna], 4);
        expect(v[DateTime(2026, 11, 7)], isNull);
        expect(v[DateTime(2026, 11, 9)]?[Dilna.klempirna], 4);
      });

      test('úkon bez AW se nepočítá, dílny se nesčítají', () {
        final v = vytizeniDilen([
          radek([
            u('2026-11-04', '2026-11-04', null),
            u('2026-11-04', '2026-11-04', 24),
            u('2026-11-04', '2026-11-04', 12, Dilna.lakovna),
          ]),
        ]);
        expect(v[DateTime(2026, 11, 4)], {
          Dilna.klempirna: 2,
          Dilna.lakovna: 1,
        });
      });

      test('barva vytížení, výchozí dílna a hodiny', () {
        expect(urovenVytizeni(49), UrovenVytizeni.nizke);
        expect(urovenVytizeni(50), UrovenVytizeni.ok);
        expect(urovenVytizeni(84), UrovenVytizeni.ok);
        expect(urovenVytizeni(85), UrovenVytizeni.plno);
        expect(urovenVytizeni(100), UrovenVytizeni.plno);
        expect(urovenVytizeni(101), UrovenVytizeni.pres);
        expect(Dilna.vychoziProTyp('demontaz'), Dilna.klempirna);
        expect(Dilna.vychoziProTyp('priprava_lak'), Dilna.priprava);
        expect(Dilna.vychoziProTyp('lakovna'), Dilna.lakovna);
        expect(hodinyText(12.5), '12,5');
        expect(hodinyText(12), '12');
      });

      test('stav pruhu: prošlý nehotový zůstává plánovaný', () {
        final b = u('2026-11-02', '2026-11-03', 12);
        final p = radek([b]);
        expect(stavPruhu(p, b), StavPruhu.planovano);
        expect(StavPruhu.values, hasLength(3));
      });

      test('nezahájený: až první den minul, i po konci, ukončená ne', () {
        final od = DateTime(2026, 11, 2);
        // V první den úkonu (i večer) ještě ne, od dalšího dne ano.
        expect(
          jeNezahajeny(od, DateTime(2026, 11, 2, 22), aktivni: true),
          isFalse,
        );
        expect(jeNezahajeny(od, DateTime(2026, 11, 1), aktivni: true), isFalse);
        expect(
          jeNezahajeny(od, DateTime(2026, 11, 3, 6), aktivni: true),
          isTrue,
        );
        expect(jeNezahajeny(od, DateTime(2026, 11, 20), aktivni: true), isTrue);
        expect(
          jeNezahajeny(od, DateTime(2026, 11, 20), aktivni: false),
          isFalse,
        );
      });
    });

    group('osa průběhu', () {
      DilenskyStav stav(
        String id,
        String? kod,
        String nazev,
        String zadano, {
        String? dokonceno,
        String? dokoncil,
      }) => DilenskyStav(
        id: id,
        kod: kod,
        nazev: nazev,
        autor: 'Jan',
        zadano: DateTime.parse(zadano),
        dokonceno: dokonceno == null ? null : DateTime.parse(dokonceno),
        dokoncil: dokoncil,
      );
      UkonPlanu u(int id, String kod, String nazev, String od, String do_) =>
          UkonPlanu(
            id: id,
            typ: TypUkonu(kod: kod, nazev: nazev, barva: '#000000'),
            od: DateTime.parse(od),
            do_: DateTime.parse(do_),
          );
      PlanKlempirny planZ(List<UkonPlanu> ukony) =>
          PlanKlempirny(od: ukony.first.od, do_: ukony.last.do_, ukony: ukony);
      final plny = planZ([
        u(1, 'demontaz', 'Demontáž', '2026-11-02', '2026-11-03'),
        u(2, 'klempirna', 'Klempířské práce', '2026-11-04', '2026-11-05'),
        u(3, 'priprava', 'Příprava na lak', '2026-11-05', '2026-11-09'),
        u(4, 'lakovna', 'Lakovna', '2026-11-10', '2026-11-11'),
      ]);
      final historie = [
        stav('s3', 'klempirna', 'Klempířské práce', '2026-11-04T15:17:00'),
        stav('s2', null, 'Čeká na schválení', '2026-11-03T12:00:00'),
        stav('s1', 'demontaz', 'Demontáž', '2026-11-02T08:00:00'),
      ];

      test(
        'body osy: přijato, kroky podle začátku, mezera (bez Dokončení)',
        () {
          final (:body, :modraDo) = bodyOsy(
            osaPrubehu(plny, historie),
            prijato: DateTime(2026, 11, 1, 9),
            dokonceni: DateTime(2026, 11, 20),
            sPlanem: true,
          );
          expect(body.map((b) => b.druh).toList(), [
            DruhBodu.prijato,
            DruhBodu.krok,
            DruhBodu.krok,
            DruhBodu.krok,
            DruhBodu.krok,
            DruhBodu.krok,
            DruhBodu.zaplanovat,
          ]);
          expect(body.where((b) => b.krok != null).map((b) => b.krok!.nazev), [
            'Demontáž',
            'Čeká na schválení',
            'Klempířské práce',
            'Příprava na lak',
            'Lakovna',
          ]);
          // Modrá do probíhajících klempířských prací.
          expect(body[modraDo].krok?.nazev, 'Klempířské práce');
          // Mezera od dne po konci plánu (11. 11.) do termínu.
          expect(body[6].od, DateTime(2026, 11, 12));
          expect(body[6].do_, DateTime(2026, 11, 20));

          // Plán až do termínu - bez mezery; bez plánovače nikdy.
          expect(
            bodyOsy(
              osaPrubehu(plny, historie),
              dokonceni: DateTime(2026, 11, 11),
              sPlanem: true,
            ).body.any((b) => b.druh == DruhBodu.zaplanovat),
            isFalse,
          );
          final bezPlanovace = bodyOsy(
            osaPrubehu(null, historie),
            prijato: DateTime(2026, 11, 1),
          );
          expect(
            bezPlanovace.body.any((b) => b.druh == DruhBodu.zaplanovat),
            isFalse,
          );
          // Bez plánu s plánovačem - mezera bez dat.
          final bezPlanu = bodyOsy(osaPrubehu(null, const []), sPlanem: true);
          expect(bezPlanu.body.single.druh, DruhBodu.zaplanovat);
          expect(bezPlanu.body.single.od, isNull);
          expect(bezPlanu.modraDo, -1);
          // Nic neběží - modrá do posledního hotového, bez kroků do přijetí.
          expect(bodyOsy(const [], prijato: DateTime(2026, 11, 1)).modraDo, 0);
        },
      );

      test('karta kroku: běží, na řadě s posledním dokončeným, nic', () {
        // Klempířské práce běží - na řadě se neukazuje.
        expect(switch (kartaKroku(osaPrubehu(plny, historie))) {
          KrokBezi(:final krok) => krok.nazev,
          _ => null,
        }, 'Klempířské práce');
        // Dokončené klempířské práce - na řadě příprava, poslední dokončený.
        final dokoncene = [
          stav(
            's3',
            'klempirna',
            'Klempířské práce',
            '2026-11-04T15:17:00',
            dokonceno: '2026-11-05T10:05:00',
            dokoncil: 'Eva',
          ),
          ...historie.skip(1),
        ];
        final naRade = kartaKroku(osaPrubehu(plny, dokoncene));
        expect(naRade, isA<KrokNaRade>());
        naRade as KrokNaRade;
        expect(naRade.dalsi.nazev, 'Příprava na lak');
        expect(naRade.dokonceny?.nazev, 'Klempířské práce');
        // Bez plánu a bez stavů - nic, bez dokončeného.
        final nic = kartaKroku(osaPrubehu(null, const []));
        expect(nic, isA<NicNaRade>());
        expect((nic as NicNaRade).dokonceny, isNull);
        // Bez plánu, stav dokončený - nic dalšího, ale s dokončeným.
        final bezPlanu = kartaKroku(
          osaPrubehu(null, dokoncene.take(1).toList()),
        );
        expect((bezPlanu as NicNaRade).dokonceny?.nazev, 'Klempířské práce');
      });

      test('zrušený stav i úkon jsou mezi hotovými, nic nezahajují', () {
        final zrusenyUkon = UkonPlanu(
          id: 9,
          typ: const TypUkonu(kod: 'montaz', nazev: 'Montáž', barva: '#000'),
          od: DateTime(2026, 11, 12),
          do_: DateTime(2026, 11, 12),
          zruseno: DateTime(2026, 11, 3, 10),
          zrusil: 'Petr',
        );
        final zrusenyStav = DilenskyStav(
          id: 's0',
          kod: 'lakovna',
          nazev: 'Lakovna',
          zadano: DateTime(2026, 11, 2, 9),
          zruseno: DateTime(2026, 11, 2, 9, 5),
        );
        final osa = osaPrubehu(plny, historie, [zrusenyStav], [zrusenyUkon]);
        final zrusene = osa.where((p) => p.stav == StavPolozky.zruseno);
        expect(zrusene.map((p) => p.nazev), containsAll(['Montáž', 'Lakovna']));
        expect(zrusene.firstWhere((p) => p.nazev == 'Montáž').kdo, 'Petr');
        // Zrušený úkon nemá vazbu na plán, takže ho nejde otevřít ani zahájit.
        expect(zrusene.every((p) => p.ukon == null), isTrue);
        // Další na řadě zůstává z platného plánu.
        expect(
          osa.firstWhere((p) => p.stav == StavPolozky.dalsi).nazev,
          'Příprava na lak',
        );
      });

      test('bublina úkonu: kdo naplánoval a kdo naposledy změnil', () {
        UkonPlanu ukon({String? zaplanoval, String? upravil}) => UkonPlanu(
          id: 1,
          typ: const TypUkonu(
            kod: 'lakovna',
            nazev: 'Lakovna',
            barva: '#000000',
          ),
          od: DateTime(2026, 11, 12),
          do_: DateTime(2026, 11, 16),
          zaplanoval: zaplanoval,
          upravil: upravil,
        );
        expect(
          bublinaUkonu(
            ukon(zaplanoval: 'Slípek Václav', upravil: 'Lang Jaroslav'),
          ),
          'Vytvořil/Naplánoval: Slípek Václav\nPoslední změna: Lang Jaroslav',
        );
        // Neupravený úkon změnil naposledy ten, kdo ho založil.
        expect(
          bublinaUkonu(ukon(zaplanoval: 'Slípek Václav')),
          'Vytvořil/Naplánoval: Slípek Václav\nPoslední změna: Slípek Václav',
        );
        expect(bublinaUkonu(ukon()), isNull);
      });

      test('nahoře co čeká, pak co probíhá, dole hotové', () {
        expect(
          osaPrubehu(plny, historie).map((p) => (p.nazev, p.stav)).toList(),
          [
            ('Lakovna', StavPolozky.ceka),
            ('Příprava na lak', StavPolozky.dalsi),
            ('Klempířské práce', StavPolozky.probiha),
            ('Čeká na schválení', StavPolozky.hotovo),
            ('Demontáž', StavPolozky.hotovo),
          ],
        );
      });

      test('stav bez úkonu je mimo plán, konec je začátek dalšího stavu', () {
        final mimo = osaPrubehu(
          plny,
          historie,
        ).firstWhere((p) => p.nazev == 'Čeká na schválení');
        expect(mimo.mimoPlan, isTrue);
        expect(mimo.do_, DateTime(2026, 11, 4, 15, 17));
      });

      test('Dokončit uzavře krok, i když další ještě nezačal', () {
        final osa = osaPrubehu(plny, [
          stav(
            's3',
            'klempirna',
            'Klempířské práce',
            '2026-11-04T15:17:00',
            dokonceno: '2026-11-05T10:00:00',
            dokoncil: 'Petr',
          ),
        ]);
        final krok = osa.firstWhere((p) => p.nazev == 'Klempířské práce');
        expect(krok.stav, StavPolozky.hotovo);
        expect(krok.kdo, 'Petr');
        expect(krok.kdy, DateTime(2026, 11, 5, 10));
        expect(osa.any((p) => p.stav == StavPolozky.probiha), isFalse);
      });

      test('stav bez kódu se k úkonu pozná podle názvu', () {
        final osa = osaPrubehu(
          planZ([u(1, 'geometrie', 'Geometrie', '2026-11-02', '2026-11-03')]),
          [stav('s', null, 'Geometrie', '2026-11-02T08:00:00')],
        );
        expect(osa, hasLength(1));
        expect(osa.single.stav, StavPolozky.probiha);
      });

      test('bez plánu nic není mimo plán a probíhající nemá konec', () {
        final osa = osaPrubehu(null, historie);
        expect(osa.every((p) => !p.mimoPlan), isTrue);
        expect(osa.first.stav, StavPolozky.probiha);
        expect(osa.first.do_, isNull);
      });

      test('návrat ke kroku: k úkonu patří poslední záznam', () {
        final osa = osaPrubehu(
          planZ([u(1, 'lakovna', 'Lakovna', '2026-11-02', '2026-11-03')]),
          [
            stav('s3', 'lakovna', 'Lakovna', '2026-11-05T08:00:00'),
            stav('s2', 'montaz', 'Montáž', '2026-11-04T08:00:00'),
            stav('s1', 'lakovna', 'Lakovna', '2026-11-03T08:00:00'),
          ],
        );
        expect(osa.where((p) => p.nazev == 'Lakovna'), hasLength(2));
        expect(osa.firstWhere((p) => p.zaznam?.id == 's1').mimoPlan, isFalse);
        expect(osa.firstWhere((p) => p.ukon != null).zaznam?.id, 's3');
      });
    });

    test('kolik času uplynulo od příjmu', () {
      final dnes = DateTime(2026, 11, 4, 12);
      expect(predKolika(DateTime(2026, 11, 4, 8), dnes), 'dnes');
      expect(predKolika(DateTime(2026, 11, 3, 23), dnes), 'včera');
      expect(predKolika(DateTime(2026, 11, 1), dnes), 'před 3 dny');
      expect(predKolika(DateTime(2026, 9, 20), dnes), 'před měsícem');
      expect(predKolika(DateTime(2026, 6, 1), dnes), 'před 5 měsíci');
      expect(predKolika(DateTime(2025, 10, 1), dnes), 'před rokem');
      expect(predKolika(DateTime(2024, 11, 11), dnes), 'před 2 lety');
      expect(predKolika(DateTime(2026, 11, 5), dnes), '');
    });

    test('kolik zbývá do termínu', () {
      final dnes = DateTime(2026, 11, 4, 12);
      expect(zbyvaDo(DateTime(2026, 11, 4, 18), dnes), 'dnes');
      expect(zbyvaDo(DateTime(2026, 11, 5), dnes), 'zítra');
      expect(zbyvaDo(DateTime(2026, 11, 7), dnes), 'zbývají 3 dny');
      expect(zbyvaDo(DateTime(2026, 11, 9), dnes), 'zbývá 5 dní');
      expect(zbyvaDo(DateTime(2026, 11, 3), dnes), '');
    });

    test('souhrn plánu přes úkony a mezera mezi nimi', () {
      final p = PlanKlempirny.zUkonu([
        UkonPlanu.fromJson(ukon(2, '2026-10-26', '2026-10-27', stav: 'hotovo')),
        UkonPlanu.fromJson(ukon(1, '2026-10-05', '2026-10-06', stav: 'hotovo')),
      ]);
      expect(p.od, DateTime(2026, 10, 5));
      expect(p.do_, DateTime(2026, 10, 27));
      expect(p.hotovo, isTrue);
      expect(p.ukony.map((u) => u.id), [1, 2]);
      // V týdnu mezi úkony zakázka v plánu nic nemá.
      expect(
        p.prekryva(DateTime(2026, 10, 12), DateTime(2026, 10, 16)),
        isFalse,
      );
      expect(p.prekryva(DateTime(2026, 10, 5), DateTime(2026, 10, 9)), isTrue);
    });

    test('řádky: v období od začátku, jindy, bez plánu od nejstarší', () {
      PolozkaPlanu p(String id, {String? od, String? prijato}) =>
          PolozkaPlanu.fromJson({
            'orderId': id,
            'receivedAt': prijato,
            'plan': od == null ? null : plan(od, od),
          });
      final r = rozdelPolozky(
        [
          p('bez-novy', prijato: '2026-10-10T08:00:00'),
          p('pozdeji', od: '2026-10-15'),
          p('jindy', od: '2026-11-02'),
          p('drive', od: '2026-10-12'),
          p('bez-stary', prijato: '2026-09-01T08:00:00'),
        ],
        DateTime(2026, 10, 12),
        DateTime(2026, 10, 16),
      );
      expect(r.vObdobi.map((p) => p.zakazkaId), ['drive', 'pozdeji']);
      expect(r.jindy.map((p) => p.zakazkaId), ['jindy']);
      expect(r.bezPlanu.map((p) => p.zakazkaId), ['bez-stary', 'bez-novy']);
    });

    group('řazení', () {
      PolozkaPlanu p(
        String id, {
        String? termin,
        String? od,
        String spz = 'SPZ',
        String? stav,
        String? stavKod,
        String? kod,
      }) => PolozkaPlanu.fromJson(
        {
          'orderId': id,
          'licensePlate': spz,
          'plan': od == null ? null : plan(od, od, kod: kod ?? '416'),
        },
        // Bez zakázky = bez termínu a bez stavu.
        zakazka: termin == null && stav == null
            ? null
            : buildOrderDto(
                id: id,
                dueAt: termin ?? '2026-12-31T00:00:00',
                status: stav ?? '',
                statusCode: stavKod,
              ).toDomain(),
      );
      List<String> ids(List<PolozkaPlanu> r) => [
        for (final x in r) x.zakazkaId,
      ];

      test('termín, bez termínu na konec v obou směrech', () {
        final radky = [
          p('bez'),
          p('b', termin: '2026-10-20T15:00:00'),
          p('a', termin: '2026-10-14T08:00:00'),
        ];
        expect(ids(seradPolozky(radky, RazeniPlanu.vychozi)), [
          'a',
          'b',
          'bez',
        ]);
        expect(
          ids(
            seradPolozky(
              radky,
              const RazeniPlanu(KlicRazeni.due, sestupne: true),
            ),
          ),
          ['b', 'a', 'bez'],
        );
      });

      test('začátek plánu, bez plánu na konec', () {
        final radky = [
          p('bez'),
          p('pozde', od: '2026-10-16'),
          p('brzy', od: '2026-10-12'),
        ];
        const zacatek = RazeniPlanu(KlicRazeni.start);
        expect(ids(seradPolozky(radky, zacatek)), ['brzy', 'pozde', 'bez']);
        expect(ids(seradPolozky(radky, zacatek.po(KlicRazeni.start))), [
          'pozde',
          'brzy',
          'bez',
        ]);
      });

      test('dílenský stav podle číselníku, SPZ, číslo zakázky, kód laku', () {
        const ciselnik = [
          NabidkaStavu(kod: 'demontaz', nazev: 'Demontáž'),
          NabidkaStavu(kod: 'lakovna', nazev: 'Lakovna'),
          NabidkaStavu(kod: 'montaz', nazev: 'Montáž'),
        ];
        final radky = [
          p('Z3', stav: 'Montáž', stavKod: 'montaz'),
          p('Z1'),
          // Starý záznam bez kódu se pozná podle názvu.
          p('Z2', stav: 'lakovna'),
          p('Z4', stav: 'Demontáž', stavKod: 'demontaz'),
        ];
        const stav = RazeniPlanu(KlicRazeni.status);
        expect(ids(seradPolozky(radky, stav, poradiStavu: ciselnik)), [
          'Z4',
          'Z2',
          'Z3',
          'Z1',
        ]);
        expect(
          ids(
            seradPolozky(
              radky,
              stav.po(KlicRazeni.status),
              poradiStavu: ciselnik,
            ),
          ),
          ['Z3', 'Z2', 'Z4', 'Z1'],
        );
        // Číslo zakázky přirozeně (Z10 za Z9), prázdná SPZ na konec.
        final cisla = [p('Z10', spz: ''), p('Z9', spz: '1AB')];
        expect(ids(seradPolozky(cisla, const RazeniPlanu(KlicRazeni.order))), [
          'Z9',
          'Z10',
        ]);
        expect(
          ids(
            seradPolozky(
              cisla,
              const RazeniPlanu(KlicRazeni.plate, sestupne: true),
            ),
          ),
          ['Z9', 'Z10'],
        );
        final kody = [
          p('bez'),
          p('b', od: '2026-10-12', kod: 'P0C4E'),
          p('a', od: '2026-10-12', kod: 'A96'),
        ];
        expect(
          ids(seradPolozky(kody, const RazeniPlanu(KlicRazeni.paintCode))),
          ['a', 'b', 'bez'],
        );
      });

      test('skupiny zůstávají, řadí se uvnitř nich', () {
        final r = rozdelPolozky(
          [
            p('bez-pozde', termin: '2026-10-30T00:00:00'),
            p('bez-brzy', termin: '2026-10-13T00:00:00'),
            p('plan-pozde', od: '2026-10-12', termin: '2026-11-30T00:00:00'),
            p('plan-brzy', od: '2026-10-15', termin: '2026-10-20T00:00:00'),
          ],
          DateTime(2026, 10, 12),
          DateTime(2026, 10, 16),
        );
        expect(ids(r.vObdobi), ['plan-brzy', 'plan-pozde']);
        expect(ids(r.bezPlanu), ['bez-brzy', 'bez-pozde']);
      });
    });

    test('výška řádku podle hustoty a počtu souběžných úkonů', () {
      // Bez úkonu i s jedním platí minimum hustoty.
      expect(rozvrhRadku(HustotaPlanu.compact, 0).vyska, 36);
      expect(rozvrhRadku(HustotaPlanu.compact, 1), (
        vyska: 36.0,
        odsazeni: 7.0,
        pruh: 22.0,
        krok: 26.0,
      ));
      expect(rozvrhRadku(HustotaPlanu.standard, 1), (
        vyska: 72.0,
        odsazeni: 23.0,
        pruh: 26.0,
        krok: 30.0,
      ));
      expect(rozvrhRadku(HustotaPlanu.detailed, 1), (
        vyska: 102.0,
        odsazeni: 8.0,
        pruh: 30.0,
        krok: 34.0,
      ));
      // Souběžné úkony pod sebou řádek zvětší; v Kompaktní a Standardní
      // uprostřed.
      expect(rozvrhRadku(HustotaPlanu.compact, 2).vyska, 62);
      expect(rozvrhRadku(HustotaPlanu.compact, 2).odsazeni, 7);
      expect(rozvrhRadku(HustotaPlanu.standard, 2).vyska, 86);
      expect(rozvrhRadku(HustotaPlanu.standard, 2).odsazeni, 15);
      expect(rozvrhRadku(HustotaPlanu.standard, 3).vyska, 116);
      // Podrobná: pruhy nahoře, pod nimi pás pro přidání.
      expect(rozvrhRadku(HustotaPlanu.detailed, 3).vyska, 136);
      expect(rozvrhRadku(HustotaPlanu.detailed, 3).odsazeni, 8);
    });
  });

  testWidgets('úkon, který měl začít a nezačal, je nezahájený', (tester) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          statusCode: null,
          status: '',
          bodyshopPlan: plan(
            '2026-10-12',
            '2026-10-16',
            ukony: [
              ukon(1, '2026-10-12', '2026-10-12'),
              ukon(2, '2026-10-16', '2026-10-16', typ: 'montaz'),
            ],
          ),
        ),
      ],
    );
    await otevriPlanovac(tester);
    // Pondělí minulo bez zahájení, pátek je teprve na řadě.
    expect(find.byKey(const Key('plan-nezahajeno-1')), findsOneWidget);
    expect(find.byKey(const Key('plan-nezahajeno-2')), findsNothing);

    // Stejný štítek v průběhu opravy v detailu - jen u pondělního úkonu.
    await tester.tap(find.byKey(const Key('plan-zakazka-ZK-26-0001')));
    await tester.pumpAndSettle();
    expect(find.text('PRŮBĚH OPRAVY'), findsOneWidget);
    expect(find.byKey(const Key('osa-nezahajen')), findsOneWidget);
  });

  testWidgets('skutečnost proti plánu: čas mimo plán šrafovaně, štítky', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          // Lakovna běží od srpna, plán skončil v úterý 13. 10.
          statusCode: 'lakovna',
          status: 'LAKOVNA',
          bodyshopPlan: plan(
            '2026-10-12',
            '2026-10-16',
            ukony: [
              ukon(1, '2026-10-12', '2026-10-13'),
              ukon(2, '2026-10-13', '2026-10-16', typ: 'montaz'),
            ],
          ),
        ),
      ],
    );
    await otevriPlanovac(tester);
    final montaz = tester.getRect(
      find.byKey(const Key('plan-pruh-ZK-26-0001-2')),
    );
    // Montáž úterý až pátek (4 dny, mezera 4 px z každé strany).
    final den = (montaz.width + 8) / 4;
    const doTed = 10 / 24;
    // Lakovna běží od srpna (dřív než plán) a přes plán: pruh od kraje
    // osy (useknutý, rovně) až do teď (10:00), šrafa od konce plánu
    // s ryskou na hranici, do 1 dne šedý čip.
    expect(find.byKey(const Key('plan-pres-plan-1')), findsOneWidget);
    expect(find.text('přes plán +10 h'), findsOneWidget);
    final lakovna = tester.getRect(
      find.byKey(const Key('plan-pruh-ZK-26-0001-1')),
    );
    expect(lakovna.width, closeTo(den * (2 + doTed) + 1, 2));
    expect(find.byKey(const Key('plan-sraf-1-mimo-0')), findsOneWidget);
    expect(find.byKey(const Key('plan-sraf-1-mimo-1')), findsNothing);
    expect(find.byKey(const Key('plan-hranice-1-0')), findsOneWidget);
    // Montáž měla začít v úterý: v plánu bez šrafy, do 1 dne jantarově.
    expect(find.byKey(const Key('plan-nezahajeno-2')), findsOneWidget);
    expect(find.text('nezahájeno · 1 den po plánu'), findsOneWidget);
    expect(find.byKey(const Key('plan-sraf-2-mimo-0')), findsNothing);
    // Čára teď v hlavičce i v řádku.
    expect(find.byKey(const Key('plan-ted')), findsOneWidget);
    final ted = tester.getRect(find.byKey(const Key('plan-ted-ZK-26-0001')));
    expect(ted.center.dx, closeTo(lakovna.right, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('hotový úkon: zelený, čas navíc šedým štítkem', (tester) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          statusCode: 'montaz',
          status: 'MONTÁŽ',
          bodyshopPlan: plan(
            '2026-10-12',
            '2026-10-16',
            ukony: [
              ukon(1, '2026-10-12', '2026-10-13', typ: 'demontaz'),
              ukon(2, '2026-10-14', '2026-10-16', typ: 'montaz'),
            ],
          ),
        ).copyWith(
          statusHistory: [
            {
              'id': 's2',
              'code': 'montaz',
              'label': 'MONTÁŽ',
              'author': 'Jan',
              'createdAt': '2026-10-14T04:00:00',
              'taskId': '2',
            },
            // Demontáž: začala v úterý, hotová ve středu ve 4:00.
            {
              'id': 's1',
              'code': 'demontaz',
              'label': 'DEMONTÁŽ',
              'author': 'Jan',
              'createdAt': '2026-10-13T08:00:00',
              'finishedAt': '2026-10-14T04:00:00',
              'taskId': '1',
            },
          ],
        ),
      ],
    );
    await otevriPlanovac(tester);
    // Začala o den později (šedě před startem) a skončila 4 h po plánu -
    // pruh do dokončení, šrafa od konce plánu, ryska na začátku práce
    // i na konci plánu, šedý čip.
    expect(find.byKey(const Key('plan-cip-1')), findsOneWidget);
    expect(find.text('+4 h'), findsOneWidget);
    expect(find.byKey(const Key('plan-sraf-1-pred-0')), findsOneWidget);
    expect(find.byKey(const Key('plan-sraf-1-mimo-1')), findsOneWidget);
    expect(find.byKey(const Key('plan-hranice-1-0')), findsOneWidget);
    expect(find.byKey(const Key('plan-hranice-1-1')), findsOneWidget);
    // Bez červených a jantarových štítků - je to historie.
    expect(find.byKey(const Key('plan-pozde-1')), findsNothing);
    expect(find.byKey(const Key('plan-nezahajeno-1')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('časová osa zakázky: ikona v řádku, v Kompaktní podržení', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          statusCode: null,
          status: '',
          bodyshopPlan: plan(
            '2026-10-12',
            '2026-11-04',
            ukony: [
              ukon(1, '2026-10-12', '2026-10-13', typ: 'demontaz'),
              // Za tři týdny - v týdnu plánovače není, na ose ano.
              ukon(2, '2026-11-03', '2026-11-04', typ: 'lakovna'),
            ],
          ),
        ),
      ],
    );
    await otevriPlanovac(tester);
    // Standardní: ikona vidět, otevře panel se všemi úkony.
    await tester.tap(find.byKey(const Key('plan-osa-ZK-26-0001')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('osa-zakazky')), findsOneWidget);
    expect(find.byKey(const Key('osa-zakazky-radek-1')), findsOneWidget);
    expect(find.byKey(const Key('osa-zakazky-radek-2')), findsOneWidget);
    expect(find.byKey(const Key('osa-zakazky-pocty')), findsOneWidget);
    expect(find.text('2 čeká'), findsOneWidget);
    // Demontáž nezačala (po plánu) - štítek i na ose.
    expect(find.byKey(const Key('osa-zakazky-cip-1')), findsOneWidget);
    // Termín (26. 8.) daleko před úkony osu neroztáhne - jen v souhrnu.
    expect(find.byKey(const Key('osa-zakazky-termin-mimo')), findsNothing);
    expect(find.text('St 26. 8.'), findsOneWidget);
    expect(find.byKey(const Key('osa-zakazky-posun')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('osa-zakazky-zavrit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('osa-zakazky')), findsNothing);

    // Kompaktní bez myši (tablet): ikona zůstává, osu otevře i podržení
    // buňky. S myší je jen pod ní.
    await tester.tap(find.text('Kompaktní'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-osa-ZK-26-0001')), findsOneWidget);
    final mys = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mys.addPointer(location: Offset.zero);
    addTearDown(mys.removePointer);
    await tester.tap(find.text('Standardní'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kompaktní'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-osa-ZK-26-0001')), findsNothing);
    await mys.removePointer();
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(const Key('plan-zakazka-ZK-26-0001')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('osa-zakazky')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('časová osa zakázky přes rok se posouvá a stojí na teď', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          dueAt: '2027-03-01T15:00:00',
          bodyshopPlan: plan(
            '2026-01-05',
            '2027-02-26',
            ukony: [
              ukon(1, '2026-01-05', '2026-01-06', typ: 'demontaz'),
              ukon(2, '2027-02-25', '2027-02-26', typ: 'lakovna'),
            ],
          ),
        ),
      ],
    );
    await otevriPlanovac(tester);
    await tester.tap(find.byKey(const Key('plan-osa-ZK-26-0001')));
    await tester.pumpAndSettle();
    final posun = find.byKey(const Key('osa-zakazky-posun'));
    expect(posun, findsOneWidget);
    // Teď (14. 10. 2026) je daleko od začátku osy - posunuto k němu.
    final pozice = tester
        .widget<SingleChildScrollView>(posun)
        .controller!
        .position;
    expect(pozice.pixels, greaterThan(1000));
    expect(pozice.pixels, lessThan(pozice.maxScrollExtent));
    // Termín v jiném roce s rokem, na ose (do 14 dní od úkonů).
    expect(find.text('Po 1. 3. 2027'), findsOneWidget);
    expect(find.text('termín 1. 3. 2027'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('časová osa zakázky na telefonu přes celou obrazovku', (
    tester,
  ) async {
    await spust(
      tester,
      velikost: const Size(400, 860),
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          bodyshopPlan: plan('2026-10-12', '2026-10-14', kod: '416'),
        ),
      ],
    );
    await otevriPlanovac(tester);
    await tester.pumpAndSettle();
    final bunka = find.byKey(const Key('plan-zakazka-ZK-26-0001'));
    await tester.ensureVisible(bunka);
    await tester.pumpAndSettle();
    // Na SPZ - štítek termínu má na podržení svou bublinu.
    await tester.longPressAt(
      tester.getTopLeft(bunka) + Offset(30, tester.getSize(bunka).height / 2),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const Key('osa-zakazky'))).width,
      closeTo(400, 1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('hustota řádků a řazení v hlavičce Zakázka', (tester) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          id: 'ZK-1',
          licensePlate: '9ZZ 0001',
          utvar: '11215',
          canPlanBodyshop: true,
          dueAt: '2026-10-30T15:00:00',
        ),
        buildOrderDto(
          id: 'ZK-2',
          licensePlate: '1AA 0002',
          utvar: '11215',
          canPlanBodyshop: true,
          dueAt: '2026-10-14T15:00:00',
        ),
      ],
    );
    await otevriPlanovac(tester);
    double y(String id) =>
        tester.getTopLeft(find.byKey(Key('plan-radek-$id'))).dy;

    // Souhrn: tři skupiny dávají dohromady počet zakázek.
    expect(
      find.text('2 zakázky · v tomto týdnu 0 · jindy 0 · bez plánu 2'),
      findsOneWidget,
    );
    // Výchozí: Standardní, podle termínu dokončení.
    expect(tester.getSize(find.byKey(const Key('plan-radek-ZK-1'))).height, 72);
    expect(find.text('Termín dokončení ↑'), findsOneWidget);
    expect(y('ZK-2'), lessThan(y('ZK-1')));

    // Kompaktní: řádek 36 px, termín zkráceně.
    await tester.tap(find.text('Kompaktní'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('plan-radek-ZK-1'))).height, 36);
    expect(find.text('30. 10.'), findsOneWidget);

    // SPZ vzestupně, druhé klepnutí otočí směr.
    await tester.tap(find.byKey(const Key('plan-razeni')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan-razeni-plate')));
    await tester.pumpAndSettle();
    expect(find.text('SPZ ↑'), findsOneWidget);
    expect(y('ZK-2'), lessThan(y('ZK-1')));
    await tester.tap(find.byKey(const Key('plan-razeni')));
    await tester.pumpAndSettle();
    expect(find.text('↑ vzestupně'), findsOneWidget);
    await tester.tap(find.byKey(const Key('plan-razeni-plate')));
    await tester.pumpAndSettle();
    expect(find.text('SPZ ↓'), findsOneWidget);
    expect(y('ZK-1'), lessThan(y('ZK-2')));
  });

  testWidgets('klempířskou zakázku jde z detailu zaplánovat', (tester) async {
    await spust(
      tester,
      zakazky: [buildOrderDto(utvar: '11215', canPlanBodyshop: true)],
    );
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('osa-prubehu')), findsOneWidget);
    await tester.tap(find.byKey(const Key('plan-pridat-ukon')));
    await tester.pumpAndSettle();

    final ulozit = find.byKey(const Key('plan-ulozit'));
    bool lze() => tester.widget<FilledButton>(ulozit).onPressed != null;
    expect(lze(), isFalse, reason: 'bez dnů se neuloží');

    await tester.tap(find.byKey(const Key('plan-obdobi')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('14').first);
    await tester.pump();
    await tester.tap(find.text('16').first);
    await tester.pump();
    await tester.tap(find.text('Použít'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('plan-kod-laku')), 'c4p');
    await tester.pump();
    expect(lze(), isFalse, reason: 'bez AW se neuloží');
    await tester.enterText(find.byKey(const Key('plan-aw')), '4');
    await tester.pump();
    expect(find.text('48 AW = 4 h práce'), findsOneWidget);
    expect(lze(), isTrue);

    // Přepnutí jednotky zadanou délku převede, nepřečte ji jinak.
    TextField pole() => tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('plan-aw')),
        matching: find.byType(TextField),
        matchRoot: true,
      ),
    );
    await tester.tap(find.text('AW').last);
    await tester.pumpAndSettle();
    expect(pole().controller!.text, '48');
    expect(find.text('48 AW = 4 h práce'), findsOneWidget);
    await tester.tap(find.text('Hodiny'));
    await tester.pumpAndSettle();
    expect(pole().controller!.text, '4');

    await tester.tap(ulozit);
    await tester.pumpAndSettle();

    final ulozeny = zdroj.ulozeneDto('ZK-26-0001').bodyshopPlan!;
    expect(ulozeny['from'], '2026-10-14');
    expect(ulozeny['to'], '2026-10-16');
    expect(ulozeny['paintCode'], 'C4P');
    expect(ulozeny['status'], 'naplanovano');
    expect(find.text('LAKOVNA  14.–16. 10.', findRichText: true), findsNothing);
    expect(find.text('14.–16. 10. 2026'), findsOneWidget);
    // Úkon z plánovače má nenápadný štítek Plánovač.
    expect(find.byKey(const Key('stitek-planovac')), findsOneWidget);
    // Zaplánování stav nezapíše - úkon čeká na Zahájit.
    expect(find.byKey(const Key('plan-zahajit-1')), findsOneWidget);
    expect(
      zdroj.ulozeneDto('ZK-26-0001').statusCode,
      'klempirna',
      reason: 'dílenský stav zůstal, jaký byl',
    );
  });

  testWidgets('zakázka jiného útvaru kartu klempírny nemá', (tester) async {
    await spust(tester, zakazky: [buildOrderDto(utvar: '11211')]);
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-pridat-ukon')), findsNothing);
  });

  testWidgets('záložka Plán ukáže týden pobočky a společné kódy', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          bodyshopPlan: plan('2026-10-12', '2026-10-14', kod: '416'),
        ),
        buildOrderDto(
          id: 'ZK-26-0002',
          licensePlate: '2BB 2222',
          utvar: '11215',
          canPlanBodyshop: true,
          // Přes víkend do dalšího týdne - pruh je useknutý v pátek.
          bodyshopPlan: plan('2026-10-15', '2026-10-20', kod: '416'),
        ),
        buildOrderDto(
          id: 'ZK-26-0003',
          licensePlate: '3CC 3333',
          utvar: '12215',
          canPlanBodyshop: true,
          bodyshopPlan: plan('2026-10-13', '2026-10-13', kod: 'C4P'),
        ),
      ],
    );
    await otevriPlanovac(tester);
    await tester.pumpAndSettle();

    expect(zdroj.obdobiPlanu, (DateTime(2026, 10, 12), DateTime(2026, 10, 18)));
    expect(find.text('12. 10. – 18. 10. 2026'), findsOneWidget);
    expect(find.textContaining('St 14. 10.'), findsOneWidget);
    // Brno: dvě zakázky, obě s kódem 416.
    expect(find.byKey(const Key('plan-radek-ZK-26-0001')), findsOneWidget);
    expect(find.byKey(const Key('plan-radek-ZK-26-0002')), findsOneWidget);
    expect(find.byKey(const Key('plan-radek-ZK-26-0003')), findsNothing);
    expect(find.byKey(const Key('plan-kod-416')), findsOneWidget);

    // Pruh první zakázky zabírá po-st, tedy tři dny.
    final den = tester
        .getSize(find.byKey(const Key('plan-pruh-ZK-26-0001-1')))
        .width;
    final druhy = tester
        .getSize(find.byKey(const Key('plan-pruh-ZK-26-0002-1')))
        .width;
    // Čt-ne: dva pracovní dny a úzký víkend (2 × 46 px) - víkend je na ose.
    expect(
      druhy + 8,
      closeTo((den + 8) / 3 * 2 + 2 * sirkaVikendu, 0.5),
      reason: 'čt-ne proti po-st, víkend je na ose',
    );

    await tester.tap(find.byKey(const Key('plan-pobocka-2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-radek-ZK-26-0003')), findsOneWidget);
    expect(find.byKey(const Key('plan-radek-ZK-26-0001')), findsNothing);
    expect(find.byKey(const Key('plan-spolecne-kody')), findsNothing);
  });

  test('termín dokončení: 3 dny před oranžově, po termínu červeně', () {
    final dnes = DateTime(2026, 11, 12, 14, 30);
    TerminDokonceni? t(DateTime? kdy, {bool aktivni = true}) =>
        TerminDokonceni.z(kdy, dnes, aktivni: aktivni);
    expect(t(null), isNull);
    expect(t(DateTime(2026, 11, 16, 16))!.stav, StavTerminu.vPoradku);
    expect(t(DateTime(2026, 11, 15, 16))!.stav, StavTerminu.blizi);
    expect(t(DateTime(2026, 11, 12, 8))!.zbyva, 0);
    expect(t(DateTime(2026, 11, 12, 8))!.stav, StavTerminu.blizi);
    expect(t(DateTime(2026, 11, 11, 16))!.stav, StavTerminu.poTerminu);
    expect(
      t(DateTime(2026, 11, 11), aktivni: false)!.stav,
      StavTerminu.vPoradku,
    );
    // Přes změnu času (25. 10.) pořád celé dny.
    expect(
      TerminDokonceni.z(DateTime(2026, 10, 27), DateTime(2026, 10, 24))!.zbyva,
      3,
    );
  });

  testWidgets('řádek plánu ukáže termín dokončení a zbarví blížící se', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          dueAt: '2026-10-16T15:00:00',
        ),
        buildOrderDto(
          id: 'ZK-26-0002',
          licensePlate: '2BB 2222',
          utvar: '11215',
          canPlanBodyshop: true,
          dueAt: '2026-10-13T15:00:00',
        ),
        buildOrderDto(
          id: 'ZK-26-0003',
          licensePlate: '3CC 3333',
          utvar: '11215',
          canPlanBodyshop: true,
          dueAt: '2026-10-30T15:00:00',
        ),
      ],
    );
    await otevriPlanovac(tester);
    await tester.pumpAndSettle();

    Text text(String id) => tester.widget<Text>(
      find.descendant(
        of: find.byKey(Key('plan-termin-$id')),
        matching: find.byType(Text),
      ),
    );
    expect(text('ZK-26-0001').data, 'Dokončení 16. 10. · za 2 dny');
    expect(text('ZK-26-0001').style?.color, const Color(0xFFB8740A));
    expect(text('ZK-26-0002').data, 'Po termínu · 13. 10.');
    expect(text('ZK-26-0002').style?.fontWeight, FontWeight.w600);
    expect(text('ZK-26-0003').data, 'Dokončení 30. 10.');
    expect(text('ZK-26-0003').style?.fontWeight, isNot(FontWeight.w600));
    expect(tester.takeException(), isNull);
  });

  testWidgets('posun na další týden a 14 dní', (tester) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          bodyshopPlan: plan('2026-10-12', '2026-10-14'),
        ),
      ],
    );
    await otevriPlanovac(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('plan-dal')));
    await tester.pumpAndSettle();
    expect(find.text('19. 10. – 25. 10. 2026'), findsOneWidget);
    // Blok je minulý týden - zakázka zůstane, jen s textem, kdy plán je.
    expect(find.byKey(const Key('plan-jindy-ZK-26-0001')), findsOneWidget);

    await tester.tap(find.byKey(const Key('plan-dnes')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('14 dní'));
    await tester.pumpAndSettle();
    expect(find.text('12. 10. – 25. 10. 2026'), findsOneWidget);
    expect(zdroj.obdobiPlanu, (DateTime(2026, 10, 12), DateTime(2026, 10, 25)));
    expect(find.byKey(const Key('plan-radek-ZK-26-0001')), findsOneWidget);
  });

  testWidgets(
    'pruh v plánu otevře úpravu - bez přepínače Hotovo, zrušení zmizí',
    (tester) async {
      await spust(
        tester,
        zakazky: [
          buildOrderDto(
            utvar: '11215',
            canPlanBodyshop: true,
            bodyshopPlan: plan('2026-10-12', '2026-10-14', kod: '416'),
          ),
        ],
      );
      await otevriPlanovac(tester);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('plan-pruh-ZK-26-0001-1')));
      await tester.pumpAndSettle();
      // Hotovo jen tlačítkem Dokončit jako v průběhu - přepínač není.
      expect(find.byKey(const Key('plan-hotovo')), findsNothing);
      expect(find.byType(SwitchListTile), findsNothing);
      // Tlačítka jsou dole pohromadě: Zrušit úkon i Zahájit nad patičkou.
      final ulozit = tester.getTopLeft(find.byKey(const Key('plan-ulozit'))).dy;
      expect(
        tester.getTopLeft(find.byKey(const Key('plan-zrusit'))).dy,
        greaterThan(
          tester.getTopLeft(find.byKey(const Key('plan-poznamka'))).dy,
        ),
      );
      expect(
        tester.getTopLeft(find.byKey(const Key('plan-okno-zahajit'))).dy,
        lessThan(ulozit),
      );
      await tester.enterText(find.byKey(const Key('plan-aw')), '4');
      await tester.pump();
      await tester.tap(find.byKey(const Key('plan-ulozit')));
      await tester.pumpAndSettle();
      // Uložení stav úkonu nemění.
      expect(
        zdroj.ulozeneDto('ZK-26-0001').bodyshopPlan!['status'],
        'naplanovano',
      );

      await tester.tap(find.byKey(const Key('plan-pruh-ZK-26-0001-1')));
      await tester.pumpAndSettle();
      // Úkon se nemaže, zruší se - nejdřív se zeptá, Ponechat nic nezmění.
      await tester.tap(find.byKey(const Key('plan-zrusit')));
      await tester.pumpAndSettle();
      expect(find.text('Opravdu zrušit úkon?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('plan-zrusit-ne')));
      await tester.pumpAndSettle();
      expect(zdroj.ulozeneDto('ZK-26-0001').bodyshopPlan, isNotNull);
      await tester.tap(find.byKey(const Key('plan-zrusit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-zrusit-potvrdit')));
      await tester.pumpAndSettle();
      final po = zdroj.ulozeneDto('ZK-26-0001');
      expect(po.bodyshopPlan, isNull);
      expect(
        po.cancelledPlanBlocks.single,
        containsPair('cancelledBy', 'Test Technik'),
      );
      // Zakázka v plánu zůstane - jen bez bloku.
      expect(find.text('BEZ PLÁNU · 1'), findsOneWidget);
    },
  );

  testWidgets('u jednoho vozu jde naplánovat víc úkonů s různými typy', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          bodyshopPlan: plan('2026-10-12', '2026-10-13', kod: '416'),
        ),
      ],
    );
    await otevriPlanovac(tester);
    await tester.pumpAndSettle();
    final radek = find.byKey(const Key('plan-radek-ZK-26-0001'));
    final vyskaPred = tester.getSize(radek).height;

    // Klepnutí na den pod pruhem přidá úkon, nepřepíše první.
    final den13 = find.byKey(const Key('plan-den-ZK-26-0001-13'));
    await tester.tapAt(tester.getRect(den13).bottomCenter.translate(0, -5));
    await tester.pumpAndSettle();
    expect(find.text('Přidat úkon'), findsOneWidget);
    expect(find.text('13. 10. – 13. 10. 2026'), findsOneWidget);
    await tester.tap(find.byKey(const Key('plan-typ')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Montáž').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('plan-aw')), '4');
    await tester.pump();
    await tester.tap(find.byKey(const Key('plan-ulozit')));
    await tester.pumpAndSettle();

    final ulozeny = zdroj.ulozeneDto('ZK-26-0001').bodyshopPlan!;
    expect(ulozeny['blocks'], hasLength(2));
    expect(ulozeny['paintCode'], '416');
    expect((ulozeny['blocks'] as List).last['type']['code'], 'montaz');
    expect(find.byKey(const Key('plan-pruh-ZK-26-0001-1')), findsOneWidget);
    expect(find.byKey(const Key('plan-pruh-ZK-26-0001-2')), findsOneWidget);

    // Oba 13. 10. - jedou pod sebou (Standardní hustota: krok 30 px).
    final prvni = tester.getTopLeft(
      find.byKey(const Key('plan-pruh-ZK-26-0001-1')),
    );
    final druhy = tester.getTopLeft(
      find.byKey(const Key('plan-pruh-ZK-26-0001-2')),
    );
    expect(druhy.dy, prvni.dy + 30);
    expect(tester.getSize(radek).height, greaterThanOrEqualTo(vyskaPred));

    // Úprava změní jen ten úkon, zrušení druhého nechá první.
    await tester.tap(find.byKey(const Key('plan-pruh-ZK-26-0001-2')));
    await tester.pumpAndSettle();
    expect(find.text('Upravit úkon'), findsOneWidget);
    await tester.tap(find.byKey(const Key('plan-zrusit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Zrušení nejde vrátit'), findsOneWidget);
    expect(find.textContaining('poslední úkon'), findsNothing);
    await tester.tap(find.byKey(const Key('plan-zrusit-potvrdit')));
    await tester.pumpAndSettle();
    expect(
      zdroj.ulozeneDto('ZK-26-0001').bodyshopPlan!['blocks'],
      hasLength(1),
    );
    expect(find.byKey(const Key('plan-pruh-ZK-26-0001-2')), findsNothing);
    expect(find.byKey(const Key('plan-pruh-ZK-26-0001-1')), findsOneWidget);
  });

  testWidgets('průběh opravy: teď, probíhá, zahájení a sbalená historie', (
    tester,
  ) async {
    await spust(
      tester,
      velikost: const Size(1280, 1400),
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          // Aktuální stav je Klempířské práce.
          bodyshopPlan: plan(
            '2026-10-12',
            '2026-10-16',
            ukony: [
              ukon(
                1,
                '2026-10-12',
                '2026-10-13',
                typ: 'demontaz',
                stav: 'hotovo',
              ),
              ukon(2, '2026-10-13', '2026-10-14', typ: 'klempirna'),
              ukon(3, '2026-10-15', '2026-10-16', typ: 'lakovna'),
            ],
          ),
        ),
      ],
    );
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();

    expect(find.text('PRŮBĚH OPRAVY'), findsOneWidget);
    expect(find.text('POSTUP ZAKÁZKY'), findsNothing);
    expect(find.text('TEĎ'), findsNothing);
    expect(find.byKey(const Key('osa-probiha')), findsOneWidget);
    expect(find.textContaining('Dokončeno'), findsOneWidget);
    expect(find.text('Další na řadě'), findsOneWidget);
    // Lakovna začíná až zítra - ještě není nezahájená.
    expect(find.byKey(const Key('osa-nezahajen')), findsNothing);
    // Probíhající ani hotový se znovu zahájit nedá, další na řadě ano.
    expect(find.byKey(const Key('plan-zahajit-1')), findsNothing);
    expect(find.byKey(const Key('plan-zahajit-2')), findsNothing);
    final zahajit = find.byKey(const Key('plan-zahajit-3'));
    expect(zahajit, findsOneWidget);
    expect(find.byKey(const Key('dokoncit-stav')), findsOneWidget);

    // Stav je předvybraný podle úkonu, zápis jde stejnou cestou jako jindy.
    await tester.ensureVisible(zahajit);
    await tester.tap(zahajit);
    await tester.pumpAndSettle();
    expect(find.text('Zahájit: LAKOVNA'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Zahájit'));
    await tester.pumpAndSettle();
    expect(zdroj.ulozeneDto('ZK-26-0001').statusCode, 'lakovna');

    // Teď probíhá lakovna, předchozí krok tím skončil.
    expect(find.byKey(const Key('plan-zahajit-3')), findsNothing);
    expect(find.byKey(const Key('plan-zahajit-2')), findsNothing);
    expect(find.textContaining('Dokončeno'), findsNWidgets(2));

    // Dokončit krok uzavře a další se sám nezahájí.
    final dokoncit = find.byKey(const Key('dokoncit-stav'));
    await tester.ensureVisible(dokoncit);
    await tester.pumpAndSettle();
    await tester.tap(dokoncit);
    await tester.pumpAndSettle();
    expect(dokoncit, findsNothing);
    expect(find.byKey(const Key('osa-probiha')), findsNothing);
    expect(zdroj.ulozeneDto('ZK-26-0001').statusCode, 'lakovna');
    expect(find.textContaining('· dokončeno'), findsOneWidget);
  });

  testWidgets('hlavička dne: vytížení z AW a kapacity, víkend zavřeno', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          bodyshopPlan: plan(
            '2026-10-12',
            '2026-10-12',
            ukony: [
              {
                ...ukon(1, '2026-10-12', '2026-10-12'),
                'aw': 24,
                'workshop': 'klempirna',
              },
            ],
          ),
        ),
      ],
      // Celé hodiny jsou v hlavičce jen v širokém sloupci.
      velikost: const Size(1600, 1000),
    );
    zdroj.kapacityPlanu = {
      '1': {
        DateTime(2026, 10, 12): {
          Dilna.klempirna: const KapacitaDne(aw: 192, lidi: 2),
        },
      },
    };
    await otevriPlanovac(tester);

    // V hlavičce jen ukazatel: názvy dílen až v detailu, písmena u proužků.
    expect(find.byKey(const Key('plan-detail-vytizeni')), findsNothing);
    expect(find.text('Klempírna'), findsNothing);
    expect(find.text('K'), findsNWidgets(5));
    expect(
      tester.widget<Text>(find.byKey(const Key('plan-mini-12'))).data,
      '13 %',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('plan-mini-hodiny-12'))).data,
      '2/16 h',
    );
    // Víkend ukazatel nemá.
    expect(find.byKey(const Key('plan-mini-17')), findsNothing);

    await tester.tap(find.byKey(const Key('plan-hlavicka-12')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('plan-vytizeni-klempirna')),
        matching: find.text('2 h · 13 %'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('plan-vytizeni-celkem')),
        matching: find.text('2/16 h · 13 %'),
      ),
      findsOneWidget,
    );
    // Bez kapacity pomlčka.
    expect(
      find.descendant(
        of: find.byKey(const Key('plan-vytizeni-lakovna')),
        matching: find.text('0 h · –'),
      ),
      findsOneWidget,
    );

    // Klepnutí mimo detail jen zavře, úkon se tím nezakládá.
    await tester.tapAt(const Offset(5, 500));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-detail-vytizeni')), findsNothing);
    expect(find.byKey(const Key('plan-pridat-ukon')), findsNothing);

    expect(find.byKey(const Key('plan-legenda-vytizeni')), findsOneWidget);
    expect(find.byKey(const Key('plan-legenda')), findsOneWidget);
  });

  group('kapacita dílen', () {
    const karosar = ClovekKapacity(
      id: 1,
      jmeno: 'Karosář Jedna',
      tarify: ['Karosář'],
      dilnaPodleTarifu: Dilna.klempirna,
    );
    const lakyrnik = ClovekKapacity(
      id: 2,
      jmeno: 'Lakýrník Dva',
      tarify: ['Lakýrník'],
      dilnaPodleTarifu: Dilna.lakovna,
    );

    Future<void> otevriKapacitu(WidgetTester tester) async {
      await otevriPlanovac(tester);
      await tester.tap(find.byKey(const Key('plan-kapacita')));
      await tester.pumpAndSettle();
    }

    test('počet lidí krát 90 AW, nepřítomnost a ruční den', () {
      final po = DateTime(2026, 11, 9);
      final ut = DateTime(2026, 11, 10);
      final kapacity = kapacityObdobi(
        [
          karosar.copyWith(
            nepritomnosti: [NepritomnostCloveka(id: 1, od: po, do_: po)],
          ),
          lakyrnik,
        ],
        [RucniDenKapacity(den: ut, dilna: Dilna.priprava, aw: 45)],
        po,
        DateTime(2026, 11, 14),
      );
      expect(kapacity[po]![Dilna.klempirna]!.aw, 0);
      expect(kapacity[ut]![Dilna.klempirna]!.aw, 90);
      expect(kapacity[po]![Dilna.lakovna]!.hodin, 7.5);
      // Ruční den má přednost, jinak dílna bez lidí kapacitu nemá.
      expect(kapacity[po]![Dilna.priprava], isNull);
      expect(kapacity[ut]![Dilna.priprava]!.rucne, isTrue);
      // Víkend se nepočítá.
      expect(kapacity[DateTime(2026, 11, 14)], isNull);
    });

    test('kapacita dílny je součet lidí, nepřítomný se nepočítá', () {
      final po = DateTime(2026, 11, 9);
      final ut = DateTime(2026, 11, 10);
      final kapacity = kapacityObdobi(
        [
          karosar,
          karosar.copyWith(awDen: 48),
          karosar.copyWith(
            awDen: 60,
            nepritomnosti: [NepritomnostCloveka(id: 1, od: po, do_: po)],
          ),
        ],
        const [],
        po,
        ut,
      );
      expect(kapacity[po]![Dilna.klempirna]!.aw, 90 + 48);
      expect(kapacity[po]![Dilna.klempirna]!.lidi, 2);
      expect(kapacity[ut]![Dilna.klempirna]!.aw, 90 + 48 + 60);
    });

    test('kapacita člověka ze serveru, bez hodnoty výchozí', () {
      expect(ClovekKapacity.fromJson(const {'id': 1, 'dailyAw': 48}).awDen, 48);
      expect(ClovekKapacity.fromJson(const {'id': 1}).awDen, awClovekDen);
    });

    test('text do pole: uložení beze změny AW nezmění, ať je jakékoli', () {
      expect(hodnotaKapacity(90, JednotkaKapacity.hodiny), '7,5');
      expect(hodnotaKapacity(48, JednotkaKapacity.hodiny), '4');
      expect(hodnotaKapacity(27, JednotkaKapacity.hodiny), '2,25');
      expect(hodnotaKapacity(27, JednotkaKapacity.aw), '27');
      for (var aw = 1; aw <= 9999; aw++) {
        final text = hodnotaKapacity(aw, JednotkaKapacity.hodiny);
        expect(prevedNaAw(text, JednotkaKapacity.hodiny), aw);
      }
    });

    test('zadaná kapacita člověka: prázdné výchozí, nula a přes 24 h ne', () {
      expect(kapacitaClovekaNaAw('4', JednotkaKapacity.hodiny), 48);
      expect(kapacitaClovekaNaAw('48', JednotkaKapacity.aw), 48);
      expect(kapacitaClovekaNaAw('  ', JednotkaKapacity.hodiny), awClovekDen);
      expect(kapacitaClovekaNaAw('24', JednotkaKapacity.hodiny), awClovekMax);
      expect(kapacitaClovekaNaAw('24,5', JednotkaKapacity.hodiny), isNull);
      expect(kapacitaClovekaNaAw('0', JednotkaKapacity.aw), isNull);
    });

    test('přeřazený člověk se počítá jinde, vyřazený nikde', () {
      expect(
        lakyrnik.copyWith(prirazeno: () => 'priprava').dilna,
        Dilna.priprava,
      );
      expect(lakyrnik.copyWith(prirazeno: () => zarazeniMimo).dilna, isNull);
      expect(lakyrnik.dilna, Dilna.lakovna);
    });

    test('zadaná kapacita na AW', () {
      expect(prevedNaAw('7,5', JednotkaKapacity.hodiny), 90);
      expect(prevedNaAw('180', JednotkaKapacity.aw), 180);
      expect(prevedNaAw('', JednotkaKapacity.aw), isNull);
      expect(prevedNaAw('-1', JednotkaKapacity.aw), isNull);
      expect(prevedNaAw('10000', JednotkaKapacity.aw), isNull);
    });

    test('práva: jen s právem u pobočky, admin všude', () {
      final prava = MojePrava.fromJson({
        'role': 'user',
        'folders': const [],
        'planner': [
          {'code': '1', 'access': 'R', 'capacity': true},
          {'code': '2', 'access': 'W', 'capacity': false},
        ],
      });
      expect(prava.smiKapacitu('1'), isTrue);
      expect(prava.smiKapacitu('2'), isFalse);
      expect(MojePrava.vse.smiKapacitu('2'), isTrue);
    });

    test('kapacita v přehledu plánu ze služby', () {
      final prehled = PrehledPlanu.fromJson({
        'capacity': [
          {
            'branch': '1',
            'day': '2026-11-09',
            'workshop': 'lakovna',
            'aw': 90,
            'people': 1,
            'manual': false,
          },
        ],
      });
      final k = prehled.kapacity['1']![DateTime(2026, 11, 9)]![Dilna.lakovna]!;
      expect(k.hodin, 7.5);
      expect(k.lidi, 1);
    });

    test('vytížení dne: celkem je součet hodin ku součtu kapacit', () {
      final v = vytizeniDne(
        {Dilna.klempirna: 12, Dilna.priprava: 3, Dilna.lakovna: 15},
        {
          Dilna.klempirna: const KapacitaDne(aw: 192),
          Dilna.lakovna: const KapacitaDne(aw: 192),
        },
      );
      expect([for (final (_, r) in v.dilny) r.procent], [75, null, 94]);
      expect(
        [for (final (_, r) in v.dilny) r.uroven],
        [UrovenVytizeni.ok, null, UrovenVytizeni.plno],
      );
      // Práce v dílně bez kapacity se do celku počítá: 30 h z 32 h.
      expect(v.celkem.procent, 94);
      expect(v.celkem.hodinyZKapacity, '30/32 h');

      final bez = vytizeniDne(null, null);
      expect(bez.celkem.procentText, '–');
      expect(bez.celkem.hodinyZKapacity, '0 h');
      // Nulová kapacita: bez práce šedá, s prací přes kapacitu.
      expect(stavVytizeni(0, 0).uroven, isNull);
      expect(stavVytizeni(3, 0).uroven, UrovenVytizeni.pres);
      expect(stavVytizeni(3, 0).procent, isNull);
    });

    test('šířky sloupců: víkend úzký v týdnu i ve 14 dnech', () {
      final tyden = dnyOsy(DateTime(2026, 11, 2), 1);
      final dva = dnyOsy(DateTime(2026, 11, 2), 2);
      // 1400 - 2 × 46 = 1308 na pět pracovních dnů.
      expect(sirkySloupcu(tyden, 1400).sublist(0, 5).toSet(), {261.6});
      expect(sirkySloupcu(tyden, 1400).sublist(5), [
        sirkaVikendu,
        sirkaVikendu,
      ]);
      expect(sirkySloupcu(tyden, 390).sublist(0, 5).toSet(), {120.0});
      final sirky = sirkySloupcu(dva, 1184);
      expect(sirky[0], 100);
      expect(sirky[5], sirkaVikendu);
      expect(sirky[6], sirkaVikendu);
      expect(sirky[12], sirkaVikendu);
      expect(sirky.fold<double>(0, (a, b) => a + b), 1184);
      expect(sirkySloupcu(dva, 400)[0], 80);
    });

    testWidgets('14 dní: bez písmen a hodin, víkend úzký, pruhy sedí', (
      tester,
    ) async {
      await spust(
        tester,
        zakazky: [
          buildOrderDto(
            utvar: '11215',
            canPlanBodyshop: true,
            bodyshopPlan: plan('2026-10-16', '2026-10-19'),
          ),
        ],
        velikost: const Size(1600, 1000),
      );
      await otevriPlanovac(tester);
      await tester.tap(find.text('14 dní'));
      await tester.pumpAndSettle();

      expect(find.text('K'), findsNothing);
      expect(find.byKey(const Key('plan-mini-hodiny-12')), findsNothing);
      expect(find.byKey(const Key('plan-mini-12')), findsOneWidget);
      expect(find.byKey(const Key('plan-mini-17')), findsNothing);
      final vikend = tester.getSize(find.byKey(const Key('plan-hlavicka-17')));
      expect(vikend.width, sirkaVikendu);
      final den = tester.getSize(find.byKey(const Key('plan-hlavicka-12')));
      expect(den.width, greaterThan(sirkaVikendu));
      expect(find.text('17.'), findsOneWidget);

      // Hlavička i řádek jedou po stejných sloupcích, i přes úzký víkend.
      for (final d in [12, 17, 19, 25]) {
        expect(
          tester.getTopLeft(find.byKey(Key('plan-hlavicka-$d'))).dx,
          moreOrLessEquals(
            tester
                .getTopLeft(
                  find
                      .ancestor(
                        of: find.byKey(Key('plan-den-ZK-26-0001-$d')),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .dx,
          ),
        );
      }
      // Pruh pátek až pondělí začíná v pátek a končí v pondělí.
      final pruh = find.byKey(const Key('plan-pruh-ZK-26-0001-1'));
      expect(
        tester.getTopLeft(pruh).dx,
        moreOrLessEquals(
          tester.getTopLeft(find.byKey(const Key('plan-hlavicka-16'))).dx + 4,
        ),
      );
      expect(
        tester.getTopRight(pruh).dx,
        moreOrLessEquals(
          tester.getTopRight(find.byKey(const Key('plan-hlavicka-19'))).dx - 4,
        ),
      );
    });

    testWidgets('na telefonu zůstane detail na obrazovce', (tester) async {
      await spust(
        tester,
        zakazky: [buildOrderDto(utvar: '11215', canPlanBodyshop: true)],
        velikost: const Size(390, 844),
      );
      await otevriPlanovac(tester);
      await tester.tap(find.byKey(const Key('plan-hlavicka-14')));
      await tester.pumpAndSettle();
      final detail = find.byKey(const Key('plan-detail-vytizeni'));
      expect(detail, findsOneWidget);
      expect(tester.getTopRight(detail).dx, lessThanOrEqualTo(390));
      expect(tester.getTopLeft(detail).dx, greaterThanOrEqualTo(0));
    });

    testWidgets('segment má barvu pásma, nula s prací je červená', (
      tester,
    ) async {
      await spust(
        tester,
        zakazky: [
          buildOrderDto(
            utvar: '11215',
            canPlanBodyshop: true,
            bodyshopPlan: plan(
              '2026-10-12',
              '2026-10-12',
              ukony: [
                {
                  ...ukon(1, '2026-10-12', '2026-10-12'),
                  'aw': 90,
                  'workshop': 'lakovna',
                },
              ],
            ),
          ),
        ],
      );
      zdroj.kapacityPlanu = {
        '1': {
          DateTime(2026, 10, 12): {
            Dilna.lakovna: const KapacitaDne(aw: 0),
            Dilna.klempirna: const KapacitaDne(aw: 90),
          },
        },
      };
      await otevriPlanovac(tester);
      Color? barva(String kod) =>
          (tester
                      .widget<Container>(
                        find.byKey(Key('plan-segment-12-$kod')),
                      )
                      .decoration!
                  as BoxDecoration)
              .color;
      expect(barva('lakovna'), const Color(0xFFC62828));
      // Kapacita bez práce je zelená, šedá zůstává jen dílna bez kapacity.
      expect(barva('klempirna'), const Color(0xFF2E9E5B));
      expect(barva('priprava'), const Color(0xFFC9D6DE));
    });

    testWidgets('všichni chybí, bez práce: pomlčka místo procent', (
      tester,
    ) async {
      await spust(
        tester,
        zakazky: [buildOrderDto(utvar: '11215', canPlanBodyshop: true)],
        velikost: const Size(1600, 1000),
      );
      zdroj.kapacityPlanu = {
        '1': {
          DateTime(2026, 10, 12): {Dilna.klempirna: const KapacitaDne(aw: 0)},
        },
      };
      await otevriPlanovac(tester);
      expect(
        tester.widget<Text>(find.byKey(const Key('plan-mini-12'))).data,
        '–',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('plan-mini-hodiny-12'))).data,
        '0/0 h',
      );
    });

    testWidgets('bez práva Kapacita tlačítko není', (tester) async {
      await spust(
        tester,
        zakazky: [buildOrderDto(utvar: '11215', canPlanBodyshop: true)],
        prava: const MojePrava(
          role: 'user',
          poradace: {'10026': 'W'},
          planovac: {'1': 'W'},
        ),
      );
      await otevriPlanovac(tester);
      expect(find.byKey(const Key('plan-kapacita')), findsNothing);
    });

    testWidgets('mistr přeřadí člověka a kapacita plánu se přepočítá', (
      tester,
    ) async {
      await spust(
        tester,
        zakazky: [buildOrderDto(utvar: '11215', canPlanBodyshop: true)],
      );
      zdroj.lideKapacity['1'] = [karosar, lakyrnik];
      await otevriKapacitu(tester);

      expect(find.text('Lakýrník Dva'), findsOneWidget);
      await tester.tap(find.byKey(const Key('kapacita-zarazeni-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mechanická').last);
      await tester.pumpAndSettle();

      expect(zdroj.lideKapacity['1']![1].prirazeno, 'priprava');
      final plan = await zdroj.nactiPlan(
        DateTime(2026, 10, 12),
        DateTime(2026, 10, 12),
      );
      final den = plan.kapacity['1']![DateTime(2026, 10, 12)]!;
      expect(den[Dilna.priprava]!.aw, 90);
      expect(den[Dilna.lakovna], isNull);

      // Zpět na tarif = žádná výjimka.
      await tester.tap(find.byKey(const Key('kapacita-zarazeni-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lakovna').last);
      await tester.pumpAndSettle();
      expect(zdroj.lideKapacity['1']![1].prirazeno, isNull);
    });

    testWidgets('mistr zadá kapacitu člověka v hodinách i AW a vrátí výchozí', (
      tester,
    ) async {
      await spust(
        tester,
        zakazky: [buildOrderDto(utvar: '11215', canPlanBodyshop: true)],
      );
      zdroj.lideKapacity['1'] = [karosar];
      await otevriKapacitu(tester);
      expect(find.text('7,5 h · 90 AW'), findsOneWidget);

      final stitek = find.byKey(const Key('kapacita-clovek-1'));
      final pole = find.byKey(const Key('kapacita-clovek-hodnota'));
      final ulozit = find.byKey(const Key('kapacita-clovek-ulozit'));

      await tester.tap(stitek);
      await tester.pumpAndSettle();
      await tester.enterText(pole, '0');
      await tester.pump();
      expect(tester.widget<FilledButton>(ulozit).onPressed, isNull);
      await tester.enterText(pole, '4');
      await tester.pump();
      await tester.tap(ulozit);
      await tester.pumpAndSettle();
      expect(zdroj.lideKapacity['1']![0].awDen, 48);
      expect(find.text('4 h · 48 AW'), findsOneWidget);

      await tester.tap(find.text('AW').first);
      await tester.pumpAndSettle();
      expect(find.text('48 AW · 4 h'), findsOneWidget);
      await tester.tap(stitek);
      await tester.pumpAndSettle();
      await tester.enterText(pole, '60');
      await tester.pump();
      await tester.tap(ulozit);
      await tester.pumpAndSettle();
      expect(zdroj.lideKapacity['1']![0].awDen, 60);

      await tester.tap(stitek);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('kapacita-clovek-vychozi')));
      await tester.pumpAndSettle();
      expect(zdroj.lideKapacity['1']![0].awDen, awClovekDen);
    });

    testWidgets('mistr zadá a smaže nepřítomnost', (tester) async {
      await spust(
        tester,
        zakazky: [buildOrderDto(utvar: '11215', canPlanBodyshop: true)],
      );
      zdroj.lideKapacity['1'] = [karosar];
      await otevriKapacitu(tester);

      await tester.tap(find.byKey(const Key('kapacita-pridat-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Použít'));
      await tester.pumpAndSettle();

      final nepritomnosti = zdroj.lideKapacity['1']![0].nepritomnosti;
      expect(nepritomnosti, hasLength(1));
      final stitek = find.byKey(
        Key('kapacita-nepritomnost-${nepritomnosti[0].id}'),
      );
      expect(stitek, findsOneWidget);

      await tester.tap(find.byTooltip('Smazat nepřítomnost'));
      await tester.pumpAndSettle();
      expect(zdroj.lideKapacity['1']![0].nepritomnosti, isEmpty);
      expect(stitek, findsNothing);
    });

    testWidgets('ruční den v hodinách i návrat podle lidí', (tester) async {
      await spust(
        tester,
        zakazky: [buildOrderDto(utvar: '11215', canPlanBodyshop: true)],
      );
      await otevriKapacitu(tester);

      final ulozit = find.byKey(const Key('kapacita-ulozit-den'));
      expect(tester.widget<FilledButton>(ulozit).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('kapacita-hodnota')), '7,5');
      await tester.pump();
      await tester.tap(ulozit);
      await tester.pumpAndSettle();

      final dny = zdroj.rucniDnyKapacity['1']!;
      expect(dny.single.aw, 90);
      expect(dny.single.dilna, Dilna.klempirna);

      await tester.tap(find.text('Podle lidí'));
      await tester.pumpAndSettle();
      expect(zdroj.rucniDnyKapacity['1'], isEmpty);
    });
  });

  testWidgets('úkon bez AW v plánu upozorní', (tester) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          bodyshopPlan: plan('2026-10-12', '2026-10-13'),
        ),
      ],
    );
    await otevriPlanovac(tester);

    expect(find.text('doplnit AW'), findsOneWidget);
  });

  testWidgets('bez plánu: jen stavy a řádek, že plán není', (tester) async {
    await spust(
      tester,
      velikost: const Size(1280, 1400),
      zakazky: [buildOrderDto(utvar: '11215', canPlanBodyshop: true)],
    );
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();

    expect(find.text('jen stavy'), findsOneWidget);
    expect(find.text('Zakázka nemá plán'), findsOneWidget);
    expect(find.byKey(const Key('plan-pridat-ukon')), findsOneWidget);
  });

  testWidgets('hlavička: stavy, zařazení, přidání stavu a Převzít zakázku', (
    tester,
  ) async {
    await spust(tester, zakazky: [buildOrderDto(utvar: '11211')]);
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();

    expect(find.text('Dílna: Klempířské práce'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('hlavicka-zarazeni')),
        matching: find.textContaining('11211', findRichText: true),
      ),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byKey(const Key('pridat-stav')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pridat-stav')));
    await tester.pumpAndSettle();
    expect(find.text('Přidat stav'), findsWidgets);
    await tester.tap(find.text('Zrušit').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('prevzit-hlavicka')), findsOneWidget);
  });

  // Rozhoduje šířka detailu, ne okna - vedle seznamu je detail užší.
  for (final sirka in const [1600.0, 1180.0, 820.0, 390.0]) {
    testWidgets('hlavička na šířce $sirka: údaje v mřížce, nic nepřeteče', (
      tester,
    ) async {
      await spust(
        tester,
        velikost: Size(sirka, 900),
        zakazky: [buildOrderDto(utvar: '11211')],
      );
      await tester.tap(find.text('1AA 1111'));
      await tester.pumpAndSettle();
      final pruh = find.byKey(const Key('hlavicka-udaje'));
      expect(pruh, findsOneWidget);
      final detail = tester.getSize(pruh).width;
      final sloupcu = detail >= 1250
          ? 7
          : detail >= 560
          ? 4
          : 2;
      expect(
        find.descendant(of: pruh, matching: find.byType(IntrinsicHeight)),
        findsNWidgets((7 / sloupcu).ceil()),
      );
      // VIN se vždy vejde celé.
      final vin = find.text('WBATEST0000000001');
      expect(vin, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('hlavička: kdo zakázku zpracovává, Převzít už nevidí', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11211',
          assignee: {
            'id': 501,
            'name': 'Dvořák Jan',
            // Velikost písmen nehraje roli.
            'email': 'Jan.Dvorak@renocar.cz',
          },
        ),
      ],
    );
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pridat-stav')), findsOneWidget);
    expect(find.byKey(const Key('prevzit-hlavicka')), findsNothing);
  });

  testWidgets('zakázka mimo klempírnu má dál jen postup stavů', (tester) async {
    await spust(tester, zakazky: [buildOrderDto(utvar: '11211')]);
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();
    expect(find.text('POSTUP ZAKÁZKY'), findsOneWidget);
    expect(find.text('PRŮBĚH OPRAVY'), findsNothing);
    expect(find.byKey(const Key('plan-pridat-ukon')), findsNothing);
    expect(find.text('Zakázka nemá plán'), findsNothing);
  });

  testWidgets('pomalé načtení typů: výchozí typ se ukáže, až přijdou', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [buildOrderDto(utvar: '11215', canPlanBodyshop: true)],
    );
    zdroj.cekaniNaTypy = Completer<void>();
    await otevriPlanovac(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan-den-ZK-26-0001-14')));
    await tester.pumpAndSettle();

    bool lze() =>
        tester
            .widget<FilledButton>(find.byKey(const Key('plan-ulozit')))
            .onPressed !=
        null;
    expect(find.byKey(const Key('plan-typ-nacita')), findsOneWidget);
    expect(lze(), isFalse, reason: 'bez typu se neuloží');

    zdroj.cekaniNaTypy!.complete();
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('plan-typ')),
        matching: find.text('Demontáž'),
      ),
      findsOneWidget,
    );
    expect(lze(), isFalse, reason: 'bez AW se neuloží');
    await tester.enterText(find.byKey(const Key('plan-aw')), '1');
    await tester.pump();
    expect(lze(), isTrue);
  });

  testWidgets('typy se nenačetly: okno to řekne a jde to zkusit znovu', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [buildOrderDto(utvar: '11215', canPlanBodyshop: true)],
    );
    zdroj.typySelzou = true;
    await otevriPlanovac(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan-den-ZK-26-0001-14')));
    await tester.pumpAndSettle();
    expect(find.text('Typy úkonů se nepodařilo načíst.'), findsOneWidget);

    zdroj.typySelzou = false;
    await tester.tap(find.byKey(const Key('plan-typy-znovu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-typ')), findsOneWidget);
  });

  testWidgets('v kartě zakázky je seznam úkonů a jde přidat další', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          bodyshopPlan: plan(
            '2026-10-12',
            '2026-10-16',
            ukony: [
              ukon(
                1,
                '2026-10-12',
                '2026-10-13',
                typ: 'demontaz',
                stav: 'hotovo',
              ),
              ukon(2, '2026-10-14', '2026-10-16'),
            ],
          ),
        ),
      ],
    );
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();

    expect(find.text('12.–13. 10.'), findsOneWidget);
    expect(find.textContaining('Dokončeno'), findsOneWidget);
    expect(find.byKey(const Key('plan-zahajit-2')), findsOneWidget);
    expect(find.text('14.–16. 10.'), findsOneWidget);

    // Nový úkon navazuje na konec plánu - z pátku na pondělí.
    await tester.tap(find.byKey(const Key('plan-pridat-ukon')));
    await tester.pumpAndSettle();
    expect(find.text('19. 10. – 19. 10. 2026'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('plan-aw')), '4');
    await tester.pump();
    await tester.tap(find.byKey(const Key('plan-ulozit')));
    await tester.pumpAndSettle();
    expect(
      zdroj.ulozeneDto('ZK-26-0001').bodyshopPlan!['blocks'],
      hasLength(3),
    );

    // Klepnutí na úkon ho otevře k úpravě.
    await tester.ensureVisible(find.byKey(const Key('plan-ukon-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan-ukon-1')));
    await tester.pumpAndSettle();
    expect(find.text('Upravit úkon'), findsOneWidget);
    Navigator.of(tester.element(find.text('Upravit úkon'))).pop();
    await tester.pumpAndSettle();

    // Nabídka ⋯ u kroku z plánovače otevře stejný formulář, ne úpravu stavu.
    await tester.ensureVisible(find.byKey(const Key('osa-menu-ukon-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('osa-menu-ukon-2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('osa-upravit')), findsNothing);
    await tester.tap(find.byKey(const Key('osa-upravit-ukon')));
    await tester.pumpAndSettle();
    expect(find.text('Upravit úkon'), findsOneWidget);
  });

  testWidgets('v plánu jsou i zakázky bez plánu - klepnutí na den zaplánuje', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(utvar: '11215', canPlanBodyshop: true),
        buildOrderDto(
          id: 'ZK-26-0002',
          licensePlate: '2BB 2222',
          utvar: '11215',
          canPlanBodyshop: true,
          bodyshopPlan: plan('2026-11-02', '2026-11-04'),
        ),
        // Servis, ne klempírna - v plánu není.
        buildOrderDto(id: 'ZK-26-0003', utvar: '11211'),
      ],
    );
    await otevriPlanovac(tester);
    await tester.pumpAndSettle();

    expect(find.text('BEZ PLÁNU · 1'), findsOneWidget);
    expect(find.text('NAPLÁNOVANÉ JINDY · 1'), findsOneWidget);
    expect(find.byKey(const Key('plan-jindy-ZK-26-0002')), findsOneWidget);
    expect(find.byKey(const Key('plan-radek-ZK-26-0003')), findsNothing);

    // Klepnutí na středu - nový plán má středu předvyplněnou.
    await tester.tap(find.byKey(const Key('plan-den-ZK-26-0001-14')));
    await tester.pumpAndSettle();
    expect(find.text('14. 10. – 14. 10. 2026'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('plan-aw')), '4');
    await tester.pump();
    await tester.tap(find.byKey(const Key('plan-ulozit')));
    await tester.pumpAndSettle();

    expect(zdroj.ulozeneDto('ZK-26-0001').bodyshopPlan!['from'], '2026-10-14');
    expect(find.byKey(const Key('plan-pruh-ZK-26-0001-1')), findsOneWidget);
    expect(find.text('BEZ PLÁNU · 1'), findsNothing);
  });

  testWidgets('klepnutí na zakázku v plánu otevře její detail', (tester) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          bodyshopPlan: plan('2026-10-12', '2026-10-14', kod: '416'),
        ),
      ],
    );
    await otevriPlanovac(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan-zakazka-ZK-26-0001')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('osa-prubehu')), findsOneWidget);
    expect(find.byKey(const Key('plan-zahajit-1')), findsOneWidget);
  });

  testWidgets('na telefonu se osa posouvá do stran', (tester) async {
    await spust(
      tester,
      velikost: const Size(400, 860),
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          bodyshopPlan: plan('2026-10-12', '2026-10-14', kod: '416'),
        ),
      ],
    );
    await otevriPlanovac(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-osa-posun')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('telefon', () {
    List<ServiceOrderDto> zakazky() => [
      buildOrderDto(
        utvar: '11215',
        canPlanBodyshop: true,
        dueAt: '2026-10-15T15:00:00',
        bodyshopPlan: plan('2026-10-12', '2026-10-14', kod: '416'),
      ),
    ];

    testWidgets('na výšku: záložky dole, dnešek vedle zakázek, ovládání '
        'a legenda v Zobrazení', (tester) async {
      await spust(tester, velikost: const Size(390, 844), zakazky: zakazky());
      await otevriPlanovac(tester);

      // Lišta dole jako u zakázek - Nastavení a přepínač aplikací v ní.
      for (final klic in [
        'plan-nav-plan',
        'plan-nav-den',
        'plan-nastaveni',
        'nav-aplikace',
      ]) {
        final polozka = tester.getRect(find.byKey(Key(klic)));
        expect(polozka.top, greaterThan(770), reason: klic);
      }
      // Reporty se vedou ze zakázek, v plánovači odkaz nemají.
      expect(find.text('Reporty'), findsNothing);
      expect(find.byKey(const Key('plan-legenda-dole')), findsNothing);

      // Dnes (14.) hned za sloupcem zakázek, i po odsunutí a Dnes.
      double dnesek() =>
          tester.getTopLeft(find.byKey(const Key('plan-hlavicka-14'))).dx;
      expect(dnesek(), closeTo(168, 1));
      await tester.drag(
        find.byKey(const Key('plan-osa-posun')),
        const Offset(120, 0),
      );
      await tester.pumpAndSettle();
      expect(dnesek(), greaterThan(200));
      await tester.tap(find.byKey(const Key('plan-dnes')));
      await tester.pumpAndSettle();
      expect(dnesek(), closeTo(168, 1));

      // Název úkonu, který začal dřív, zůstává vidět u kraje.
      final pruh = find.byKey(const Key('plan-pruh-ZK-26-0001-1'));
      expect(tester.getTopLeft(pruh).dx, lessThan(100));
      expect(tester.getSize(pruh).height, 32);
      expect(
        tester
            .getTopLeft(
              find.descendant(of: pruh, matching: find.text('LAKOVNA')),
            )
            .dx,
        greaterThan(168),
      );

      expect(find.byKey(const Key('plan-hustota')), findsNothing);
      await tester.tap(find.byKey(const Key('plan-zobrazeni')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-legenda')), findsOneWidget);
      await tester.tap(find.text('14 dní'));
      await tester.tap(find.text('Podrobná'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-zobrazeni-hotovo')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-hlavicka-23')), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const Key('plan-radek-ZK-26-0001'))).height,
        102,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('na výšku: hledání a Filtry v hlavičce, výběry v listu', (
      tester,
    ) async {
      await spust(tester, velikost: const Size(390, 844), zakazky: zakazky());
      await otevriPlanovac(tester);
      expect(find.byKey(const Key('plan-hledani')), findsOneWidget);
      expect(find.byKey(const Key('plan-filtr-kod')), findsNothing);
      expect(find.byKey(const Key('plan-filtry-pocet')), findsNothing);

      await tester.tap(find.byKey(const Key('plan-filtry')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-filtry-list')), findsOneWidget);
      await tester.tap(find.byKey(const Key('plan-filtr-stav-planu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(StavPlanuFiltr.values.first.label).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('vyber-vice-pouzit')));
      await tester.pumpAndSettle();
      // Výběr se v listu hned ukáže, odznak na Filtrech počítá výběry.
      expect(find.byKey(const Key('plan-zrusit-filtry')), findsOneWidget);
      await tester.tap(find.byKey(const Key('plan-filtry-hotovo')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-filtry-list')), findsNothing);
      expect(find.byKey(const Key('plan-filtry-pocet')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('na výšku: osa zakázky ve spodním listu, řádek zvýrazněný', (
      tester,
    ) async {
      await spust(tester, velikost: const Size(390, 844), zakazky: zakazky());
      await otevriPlanovac(tester);
      await tester.tap(find.byKey(const Key('plan-zobrazeni')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Standardní'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-zobrazeni-hotovo')));
      await tester.pumpAndSettle();
      final ikona = find.byKey(const Key('plan-osa-ZK-26-0001'));
      await tester.ensureVisible(ikona);
      await tester.pumpAndSettle();
      await tester.tap(ikona);
      await tester.pumpAndSettle();
      final list = find.byKey(const Key('osa-zakazky'));
      expect(tester.getSize(list).width, closeTo(390, 1));
      expect(tester.getTopLeft(list).dy, closeTo(52, 1));
      expect(
        tester.widget<Text>(find.byKey(const Key('osa-zakazky-pocty'))).data,
        contains('osa '),
      );
      final radek = tester.widget<Container>(
        find.byKey(const Key('plan-radek-ZK-26-0001')),
      );
      expect(
        (radek.decoration! as BoxDecoration).color,
        const Color(0xFFEEF5FE),
      );
      await tester.tap(find.byKey(const Key('osa-zakazky-zavrit')));
      await tester.pumpAndSettle();
      expect(list, findsNothing);
      expect(
        (tester
                    .widget<Container>(
                      find.byKey(const Key('plan-radek-ZK-26-0001')),
                    )
                    .decoration!
                as BoxDecoration)
            .color,
        isNull,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('na šířku: poskládané jako na tabletu, legenda pod '
        'tlačítkem, osa v panelu vpravo', (tester) async {
      await spust(tester, velikost: const Size(844, 390), zakazky: zakazky());
      await otevriPlanovac(tester);
      Rect kde(String klic) => tester.getRect(find.byKey(Key(klic)));

      // Lišta vlevo jako u zakázek, Nastavení v ní a ne v hlavičce.
      for (final klic in [
        'plan-nav-plan',
        'plan-nav-den',
        'plan-nastaveni',
        'nav-aplikace',
      ]) {
        expect(kde(klic).right, lessThanOrEqualTo(72), reason: klic);
        expect(kde(klic).bottom, lessThanOrEqualTo(390), reason: klic);
      }
      // Hledání v hlavičce, pod ní filtry, pod nimi ovládání v jednom řádku.
      final zpet = kde('plan-zpet-do-zakazek');
      expect(zpet.left, greaterThanOrEqualTo(72));
      expect(kde('plan-hledani').center.dy, closeTo(zpet.center.dy, 1));
      expect(kde('plan-hledani').width, greaterThan(180));
      final filtr = kde('plan-filtr-stav');
      expect(filtr.top, greaterThan(kde('plan-hledani').bottom));
      expect(kde('plan-dnes').top, greaterThan(filtr.bottom));
      for (final klic in ['plan-rozsah', 'plan-hustota']) {
        expect(kde(klic).center.dy, closeTo(kde('plan-dnes').center.dy, 1));
      }
      // Na mřížku se záhlavím zbyde aspoň 250 px, dnešek hned u zakázek.
      expect(390 - kde('plan-hlavicka-14').top, greaterThan(250));
      expect(find.byKey(const Key('plan-legenda-dole')), findsNothing);
      expect(kde('plan-radek-ZK-26-0001').height, lessThan(50));

      await tester.ensureVisible(find.byKey(const Key('plan-legenda-otevrit')));
      await tester.tap(find.byKey(const Key('plan-legenda-otevrit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-legenda')), findsOneWidget);
      await tester.tapAt(const Offset(400, 5));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-legenda')), findsNothing);

      await tester.tap(find.byKey(const Key('plan-osa-ZK-26-0001')));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const Key('osa-zakazky'))).width,
        closeTo(548, 1),
      );
      expect(find.byKey(const Key('osa-zakazky-souhrn')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('na šířku s klávesnicí zbyde hledání a výsledky', (
      tester,
    ) async {
      await spust(tester, velikost: const Size(844, 360), zakazky: zakazky());
      await otevriPlanovac(tester);
      await tester.tap(find.byKey(const Key('plan-hledani')));
      tester.view.viewInsets = const FakeViewPadding(bottom: 190);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-ovladani')), findsNothing);
      await tester.enterText(find.byKey(const Key('plan-hledani')), 'nic');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-radek-ZK-26-0001')), findsNothing);
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-ovladani')), findsOneWidget);
      expect(find.text('nic'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Zahájit a Dokončit ve formuláři úkonu', () {
    final prubeh = find.byKey(const Key('plan-okno-prubeh'));
    final zahajit = find.byKey(const Key('plan-okno-zahajit'));
    final dokoncit = find.byKey(const Key('plan-okno-dokoncit'));
    Finder pruh(int id) => find.byKey(Key('plan-pruh-ZK-26-0001-$id'));
    Finder stav(String text) =>
        find.descendant(of: prubeh, matching: find.text(text));
    ServiceOrderDto zakazka() => buildOrderDto(
      utvar: '11215',
      canPlanBodyshop: true,
      // Aktuální stav je Klempířské práce.
      bodyshopPlan: plan(
        '2026-10-12',
        '2026-10-16',
        ukony: [
          ukon(1, '2026-10-12', '2026-10-13', typ: 'klempirna'),
          ukon(2, '2026-10-14', '2026-10-14', typ: 'montaz'),
          ukon(3, '2026-10-15', '2026-10-16', typ: 'lakovna'),
        ],
      ),
    );

    testWidgets('zahájí a dokončí konkrétní úkon, řádek tlačítka nemá', (
      tester,
    ) async {
      await spust(tester, zakazky: [zakazka()]);
      await otevriPlanovac(tester);
      expect(zahajit, findsNothing);
      expect(dokoncit, findsNothing);

      // I úkon, který není na řadě, jde zahájit: stavy se přeskakují.
      await tester.tap(pruh(3));
      await tester.pumpAndSettle();
      expect(stav('Čeká'), findsOneWidget);
      expect(dokoncit, findsNothing);
      await tester.tap(zahajit);
      await tester.pumpAndSettle();
      expect(find.text('Zahájit: LAKOVNA'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Zahájit'));
      await tester.pumpAndSettle();
      expect(zdroj.ulozeneDto('ZK-26-0001').statusCode, 'lakovna');

      await tester.tap(pruh(3));
      await tester.pumpAndSettle();
      expect(stav('Probíhá'), findsOneWidget);
      expect(zahajit, findsNothing);
      await tester.tap(dokoncit);
      await tester.pumpAndSettle();
      expect(prubeh, findsNothing, reason: 'okno se zavřelo');
      expect(zdroj.ulozeneDto('ZK-26-0001').statusCode, 'lakovna');

      await tester.tap(pruh(3));
      await tester.pumpAndSettle();
      expect(stav('Dokončeno'), findsOneWidget);
      expect(zahajit, findsNothing);
      expect(dokoncit, findsNothing);
    });

    testWidgets('nový úkon průběh nemá', (tester) async {
      await spust(tester, zakazky: [zakazka()]);
      await otevriPlanovac(tester);
      // Pod pruhem - uprostřed dne je pruh úkonu.
      final den12 = find.byKey(const Key('plan-den-ZK-26-0001-12'));
      await tester.tapAt(tester.getRect(den12).bottomCenter.translate(0, -5));
      await tester.pumpAndSettle();
      expect(find.text('Přidat úkon'), findsOneWidget);
      expect(prubeh, findsNothing);
    });
  });

  testWidgets('plánovač: průběh na dílně u zakázky, klepnutím nový stav', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          status: 'Lakovna',
          statusCode: 'lakovna',
          vehicleColor: {'code': '475', 'name': 'Black Sapphire'},
        ),
      ],
    );
    await otevriPlanovac(tester);
    // U vozu kód barvy z Heliosu.
    expect(
      find.descendant(
        of: find.byKey(const Key('plan-barva-ZK-26-0001')),
        matching: find.text('KÓD 475', findRichText: true),
      ),
      findsOneWidget,
    );
    final stav = find.byKey(const Key('plan-stav-ZK-26-0001'));
    expect(stav, findsOneWidget);
    // VIN a kdo zodpovídá jen v Podrobné hustotě.
    expect(find.byKey(const Key('plan-vuz-ZK-26-0001')), findsNothing);
    await tester.tap(find.text('Podrobná'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const Key('plan-radek-ZK-26-0001'))).height,
      102,
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('plan-vuz-ZK-26-0001'))).data,
      allOf(contains('VIN '), contains('Zodpovídá: Jan Dvořák')),
    );
    expect(
      find.descendant(of: stav, matching: find.text('Lakovna')),
      findsOneWidget,
    );

    await tester.tap(stav);
    await tester.pumpAndSettle();
    expect(find.text('Přidat stav'), findsWidgets);
  });

  testWidgets('plánovač: filtry jako u seznamu a stav plánu', (tester) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          bodyshopPlan: plan('2026-10-13', '2026-10-14', kod: '416'),
        ),
        buildOrderDto(
          id: 'ZK-26-0002',
          licensePlate: '2BB 2222',
          utvar: '11215',
          canPlanBodyshop: true,
        ),
      ],
    );
    await otevriPlanovac(tester);
    expect(find.byKey(const Key('plan-radek-ZK-26-0002')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('plan-hledani')), '1AA');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-radek-ZK-26-0002')), findsNothing);
    expect(find.textContaining('1 z 2 zakázek · '), findsOneWidget);

    // Je na konci vodorovně posouvané řady filtrů.
    await tester.ensureVisible(find.byKey(const Key('plan-zrusit-filtry')));
    await tester.tap(find.byKey(const Key('plan-zrusit-filtry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-radek-ZK-26-0002')), findsOneWidget);
  });

  group('tablet: rozložení jako seznam zakázek a web', () {
    List<ServiceOrderDto> hodne() => [
      for (var i = 1; i <= 25; i++)
        buildOrderDto(
          id: 'ZK-26-${'$i'.padLeft(4, '0')}',
          utvar: '11215',
          canPlanBodyshop: true,
          bodyshopPlan: plan('2026-10-13', '2026-10-14'),
        ),
    ];

    testWidgets('lišta vlevo, hlavička v řádku, ovládání, legenda dole', (
      tester,
    ) async {
      await spust(tester, zakazky: hodne());
      await otevriPlanovac(tester);

      // Hlavička jako u zakázek: 56 px, hledání v řádku s nadpisem.
      final hlavicka = tester.getRect(
        find.byKey(const Key('plan-hlavicka-tabletu')),
      );
      expect(hlavicka.height, 56);
      expect(hlavicka.left, 92);
      expect(
        hlavicka.contains(
          tester.getCenter(find.byKey(const Key('plan-hledani'))),
        ),
        isTrue,
      );
      expect(find.text('Vytížení K · M · L · celkem'), findsOneWidget);
      // Iniciály otevřou nabídku účtu, klepnutí mimo ji zavře.
      await tester.tap(find.byKey(const Key('menu-uzivatele')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('nabidka-uctu')), findsOneWidget);
      await tester.tapAt(const Offset(400, 500));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('nabidka-uctu')), findsNothing);

      // Mřížka od kraje ke kraji, pod ní legenda až dolů.
      final mrizka = tester.getRect(find.byKey(const Key('plan-mrizka')));
      final legenda = tester.getRect(
        find.byKey(const Key('plan-legenda-dole')),
      );
      expect((mrizka.left, mrizka.right), (92, 1280));
      expect(mrizka.bottom, legenda.top);
      expect(legenda.bottom, 1000);
      expect(
        find.text(
          'Klepnutím na den zobrazíte vytížení · klepnutím do mřížky '
          'přidáte úkon',
        ),
        findsOneWidget,
      );

      // Aplikace v liště: jsme v plánu, Zakázky vedou zpátky na seznam.
      await tester.tap(find.byKey(const Key('nav-aplikace')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('aplikace-plan')),
          matching: find.text('Jste zde'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('aplikace-zakazky')));
      await tester.pumpAndSettle();
      expect(find.text('Zakázky na dílně'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('mřížka se posouvá uvnitř: záhlaví a zakázky zůstávají', (
      tester,
    ) async {
      await spust(tester, zakazky: hodne(), velikost: const Size(1024, 768));
      await otevriPlanovac(tester);
      await tester.tap(find.text('14 dní'));
      await tester.pumpAndSettle();
      final den = find.byKey(const Key('plan-hlavicka-19'));
      final bunka = find.byKey(const Key('plan-zakazka-ZK-26-0002'));
      final prvni = tester.getRect(den);
      final vlevo = tester.getTopLeft(bunka).dx;

      // Do strany: dny jedou, sloupec se zakázkou stojí.
      await tester.drag(
        find.byKey(const Key('plan-mrizka')),
        const Offset(-150, 0),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(den).left, lessThan(prvni.left - 50));
      expect(tester.getTopLeft(bunka).dx, vlevo);

      // Dolů: řádky jedou, záhlaví dnů stojí.
      final radek = tester.getTopLeft(bunka).dy;
      await tester.drag(
        find.byKey(const Key('plan-mrizka')),
        const Offset(0, -60),
      );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(bunka).dy, lessThan(radek - 20));
      expect(tester.getRect(den).top, prvni.top);

      // Klepnutí v posunuté mřížce trefí správný den i zakázku pod ní.
      await tester.tap(find.byKey(const Key('plan-den-ZK-26-0004-20')));
      await tester.pumpAndSettle();
      expect(find.textContaining('20. 10.'), findsWidgets);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-zakazka-ZK-26-0004')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-hlavicka-tabletu')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('jen prohlížet: nápověda bez přidávání, Kapacita není', (
      tester,
    ) async {
      await spust(
        tester,
        zakazky: hodne(),
        prava: const MojePrava(
          role: 'user',
          poradace: {'10026': 'W'},
          planovac: {'1': 'R'},
        ),
      );
      await otevriPlanovac(tester);
      expect(find.text('Klepnutím na den zobrazíte vytížení'), findsOneWidget);
      expect(find.byKey(const Key('plan-kapacita')), findsNothing);
      expect(find.byKey(const Key('plan-nastaveni')), findsOneWidget);
    });

    testWidgets('na výšku: lišta dole jako u zakázek', (tester) async {
      await spust(tester, zakazky: hodne(), velikost: const Size(744, 1133));
      await otevriPlanovac(tester);
      final lista = tester.getRect(find.byType(RamSpodniNavigace));
      expect(lista.bottom, 1133);
      for (final klic in ['plan-nastaveni', 'nav-aplikace']) {
        expect(
          lista.contains(tester.getCenter(find.byKey(Key(klic)))),
          isTrue,
          reason: klic,
        );
      }
      expect(find.byKey(const Key('plan-hledani')), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const Key('plan-legenda-dole'))).bottom,
        lista.top,
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('plánovač: admin přejde do Adminu přepínačem', (tester) async {
    await spust(tester, zakazky: [buildOrderDto()]);
    await otevriPlanovac(tester);
    expect(find.text('Admin'), findsNothing);
    await tester.tap(find.byKey(const Key('nav-aplikace')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('aplikace-admin')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('uzivatel-novy-email')), findsOneWidget);
  });

  testWidgets('plánovač: z lišty se jde do nastavení', (tester) async {
    await spust(tester, zakazky: [buildOrderDto()]);
    await otevriPlanovac(tester);
    await tester.tap(find.byKey(const Key('plan-nastaveni')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Plán klempírny a lakovny'), findsNothing);
  });

  testWidgets('plánovač: šipka zpět vrátí do zakázek', (tester) async {
    await spust(tester, zakazky: [buildOrderDto()]);
    await otevriPlanovac(tester);
    expect(find.text('Plán klempírny a lakovny'), findsOneWidget);
    await tester.tap(find.byKey(const Key('plan-zpet-do-zakazek')));
    await tester.pumpAndSettle();
    expect(find.text('Plán klempírny a lakovny'), findsNothing);
    expect(find.text('Zakázky na dílně'), findsOneWidget);
  });

  testWidgets('telefon: Aplikace v liště dole, plánovač bez prohlížeče', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [buildOrderDto()],
      velikost: const Size(400, 860),
    );
    final aplikace = find.byKey(const Key('nav-aplikace'));
    expect(tester.getRect(aplikace).top, greaterThan(780));
    await tester.tap(aplikace);
    await tester.pumpAndSettle();
    expect(find.text('APLIKACE RENOWORKSHOP'), findsOneWidget);
    expect(find.text('Jste zde'), findsOneWidget);
    await tester.tap(find.byKey(const Key('aplikace-plan')));
    await tester.pumpAndSettle();
    expect(find.text('Plán klempírny a lakovny'), findsOneWidget);
  });

  testWidgets('naplánovaná zakázka: termín v seznamu, karta s plánovačem', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(
          utvar: '11215',
          canPlanBodyshop: true,
          bodyshopPlan: plan('2026-10-14', '2026-10-16'),
          vehicleColor: {'code': '475', 'name': 'Black Sapphire'},
        ),
        buildOrderDto(
          id: 'ZK-26-0002',
          licensePlate: '2BB 2222',
          utvar: '11215',
          canPlanBodyshop: true,
          bodyshopPlan: plan('2026-10-15', '2026-10-16'),
        ),
      ],
    );
    // Na kartě plánované dokončení, celé období v tooltipu.
    expect(
      find.descendant(
        of: find.byKey(const Key('karta-plan')),
        matching: find.text('16. 10.'),
      ),
      findsWidgets,
    );
    expect(find.byTooltip('Klempírna 14. 10. – 16. 10. 2026'), findsWidgets);
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('prubeh-doplnek')),
        matching: find.text('KÓD 475', findRichText: true),
      ),
      findsOneWidget,
    );
    final otevrit = find.byKey(const Key('otevrit-planovac'));
    await tester.ensureVisible(otevrit);
    await tester.pumpAndSettle();
    await tester.tap(otevrit);
    await tester.pumpAndSettle();
    expect(find.text('Plán klempírny a lakovny'), findsOneWidget);

    // Z detailu: číslo zakázky v hledání (SPZ by našla i další zakázky
    // vozu), jen tahle zakázka, v týdnu jejího plánu.
    final hledani = tester.widget<TextField>(
      find.byKey(const Key('plan-hledani')),
    );
    expect(hledani.controller!.text, 'ZK-26-0001');
    expect(find.byKey(const Key('plan-radek-ZK-26-0001')), findsOneWidget);
    expect(find.byKey(const Key('plan-radek-ZK-26-0002')), findsNothing);

    // Smazáním hledání je zpět celý plán.
    await tester.enterText(find.byKey(const Key('plan-hledani')), '');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-radek-ZK-26-0002')), findsOneWidget);
  });
}
