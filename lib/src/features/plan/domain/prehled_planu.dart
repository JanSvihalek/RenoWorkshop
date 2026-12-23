import 'dart:math' as math;

import '../../orders/domain/entities/dilensky_stav.dart';
import '../../orders/domain/entities/plan_klempirny.dart';
import '../../orders/domain/entities/service_order.dart';

/// Hustota řádků plánu - minimum výšky řádku a co je v levém sloupci.
/// Názvy jsou hodnoty na účtu (`planner.density`), stejné jako na webu.
enum HustotaPlanu {
  compact('Kompaktní', 'K'),
  standard('Standardní', 'S'),
  detailed('Podrobná', 'P');

  const HustotaPlanu(this.popisek, this.zkratka);

  final String popisek;

  /// Na telefonu se do přepínače vejde jen písmeno.
  final String zkratka;

  static HustotaPlanu? z(Object? hodnota) {
    for (final h in values) {
      if (h.name == hodnota) return h;
    }
    return null;
  }

  /// Na telefonu Kompaktní, jinak Standardní.
  static HustotaPlanu vychozi(double sirkaObrazovky) =>
      sirkaObrazovky < 600 ? compact : standard;
}

/// Podle čeho se řadí uvnitř skupin plánu. Názvy jsou hodnoty na účtu
/// (`planner.sort.key`), stejné jako na webu.
enum KlicRazeni {
  due('Termín dokončení'),
  start('Začátek plánu'),
  paintCode('Kód laku'),
  status('Dílenský stav'),
  plate('SPZ'),
  order('Číslo zakázky');

  const KlicRazeni(this.popisek);

  final String popisek;
}

/// Řazení plánu - klíč a směr.
class RazeniPlanu {
  const RazeniPlanu(this.klic, {this.sestupne = false});

  static const vychozi = RazeniPlanu(KlicRazeni.due);

  final KlicRazeni klic;
  final bool sestupne;

  /// Klepnutí na volbu: jiná začíná vzestupně, stejná otočí směr.
  RazeniPlanu po(KlicRazeni volba) => volba == klic
      ? RazeniPlanu(klic, sestupne: !sestupne)
      : RazeniPlanu(volba);

  Map<String, Object?> doUctu() => {
    'key': klic.name,
    'dir': sestupne ? 'desc' : 'asc',
  };

  /// Z účtu - neznámé = výchozí.
  static RazeniPlanu z(Object? hodnota) {
    if (hodnota case {
      'key': final String k,
      'dir': final String d,
    } when d == 'asc' || d == 'desc') {
      for (final klic in KlicRazeni.values) {
        if (klic.name == k) return RazeniPlanu(klic, sestupne: d == 'desc');
      }
    }
    return vychozi;
  }

  @override
  bool operator ==(Object other) =>
      other is RazeniPlanu && other.klic == klic && other.sestupne == sestupne;

  @override
  int get hashCode => Object.hash(klic, sestupne);
}

/// Pobočka s klempírnou - v plánu se vybírá, čí týden se ukazuje.
class PobockaPlanu {
  const PobockaPlanu({required this.kod, required this.nazev});

  /// Druhá číslice útvaru (`1` = Brno).
  final String kod;
  final String nazev;

  @override
  bool operator ==(Object other) =>
      other is PobockaPlanu && other.kod == kod && other.nazev == nazev;

  @override
  int get hashCode => Object.hash(kod, nazev);
}

/// Řádek plánu: zakázka klempířského útvaru a její úkony na klempírně,
/// pokud už nějaké má.
class PolozkaPlanu {
  const PolozkaPlanu({
    required this.zakazkaId,
    required this.spz,
    required this.model,
    required this.zakaznik,
    this.pobockaKod,
    this.prijato,
    this.aktivni = true,
    this.plan,
    this.barva,
    this.zakazka,
  });

  final String zakazkaId;
  final String spz;
  final String model;
  final String zakaznik;
  final String? pobockaKod;

  /// Kdy vůz přijel - zakázky bez plánu jdou od nejstarší.
  final DateTime? prijato;

  /// Zakázka je v Heliosu ještě rozdělaná.
  final bool aktivni;

  /// `null` = zakázka zatím nemá plán.
  final PlanKlempirny? plan;

  /// Barva vozu z Heliosu - kód laku, když ho plán nemá.
  final BarvaVozu? barva;

  /// Kód laku: ručně zadaný v plánu, jinak z barvy vozu.
  String? get kodLaku => kodLakuZakazky(plan, barva);

  /// Celá zakázka jako v seznamu - filtruje se nad ní stejně a je z ní
  /// poslední dílenský stav (co se s vozem právě děje). Server ji v řádku
  /// plánu posílá celou; `null` jen u staršího API.
  final ServiceOrder? zakazka;

  /// Předpokládaný termín dokončení z Heliosu a jak blízko je.
  TerminDokonceni? terminDokonceni(DateTime dnes) =>
      TerminDokonceni.z(zakazka?.dueAt, dnes, aktivni: aktivni);

  factory PolozkaPlanu.fromJson(
    Map<String, dynamic> json, {
    ServiceOrder? zakazka,
  }) {
    final pobocka = json['branch'];
    final plan = json['plan'];
    return PolozkaPlanu(
      zakazkaId: json['orderId'] as String,
      spz: json['licensePlate'] as String? ?? '',
      model: json['model'] as String? ?? '',
      zakaznik: json['customerName'] as String? ?? '',
      pobockaKod: pobocka is Map<String, dynamic>
          ? pobocka['code'] as String?
          : null,
      prijato: DateTime.tryParse(json['receivedAt'] as String? ?? ''),
      aktivni: json['isActive'] as bool? ?? true,
      plan: plan is Map<String, dynamic> ? PlanKlempirny.fromJson(plan) : null,
      barva: BarvaVozu.zJson(json['vehicleColor']),
      zakazka: zakazka,
    );
  }
}

/// Kapacita dílny za jeden pracovní den.
class KapacitaDne {
  const KapacitaDne({required this.aw, this.lidi = 0, this.rucne = false});

  final int aw;

  /// Přítomných lidí v dílně.
  final int lidi;

  /// Ručně zadaný den, přebil počet lidí.
  final bool rucne;

  double get hodin => aw / awZaHodinu;
}

/// Plán na období: všechny rozdělané zakázky klempířských útvarů (s plánem
/// i bez), zakázky s blokem v období a pobočky klempíren.
class PrehledPlanu {
  const PrehledPlanu({
    required this.pobocky,
    required this.polozky,
    this.kapacity = const {},
  });

  final List<PobockaPlanu> pobocky;
  final List<PolozkaPlanu> polozky;

  /// Kapacita po pobočkách a pracovních dnech. Dílna, která v daný den
  /// chybí, kapacitu nemá.
  final Map<String, Map<DateTime, Map<Dilna, KapacitaDne>>> kapacity;

  /// [zakazka] převede řádek na celou zakázku - umí to datová vrstva
  /// (DTO), doména ne.
  factory PrehledPlanu.fromJson(
    Map<String, dynamic> json, {
    ServiceOrder? Function(Map<String, dynamic> radek)? zakazka,
  }) => PrehledPlanu(
    pobocky: [
      for (final p in json['branches'] as List<dynamic>? ?? const [])
        PobockaPlanu(
          kod: (p as Map<String, dynamic>)['code'] as String,
          nazev: p['label'] as String? ?? '',
        ),
    ],
    polozky: [
      for (final p in json['entries'] as List<dynamic>? ?? const [])
        PolozkaPlanu.fromJson(
          p as Map<String, dynamic>,
          zakazka: zakazka?.call(p),
        ),
    ],
    kapacity: _kapacity(json['capacity']),
  );

  static Map<String, Map<DateTime, Map<Dilna, KapacitaDne>>> _kapacity(
    Object? data,
  ) {
    final vysledek = <String, Map<DateTime, Map<Dilna, KapacitaDne>>>{};
    for (final k in data as List<dynamic>? ?? const []) {
      final radek = k as Map<String, dynamic>;
      final dilna = Dilna.zKodu(radek['workshop'] as String?);
      final pobocka = radek['branch'] as String?;
      final den = DateTime.tryParse(radek['day'] as String? ?? '');
      final aw = (radek['aw'] as num?)?.toInt();
      if (dilna == null || pobocka == null || den == null || aw == null) {
        continue;
      }
      ((vysledek[pobocka] ??= {})[den] ??= {})[dilna] = KapacitaDne(
        aw: aw,
        lidi: (radek['people'] as num?)?.toInt() ?? 0,
        rucne: radek['manual'] == true,
      );
    }
    return vysledek;
  }
}

/// Kód laku, který se v období opakuje - zakázky jde lakovat v jedné
/// várce.
class SpolecnyKod {
  const SpolecnyKod({required this.kod, required this.polozky});

  final String kod;
  final List<PolozkaPlanu> polozky;
}

/// Kódy laku, které mají v období aspoň dvě zakázky s úkonem na lakovně,
/// od nejčastějšího. Velikost písmen ani mezery okolo nehrají roli; zakázky
/// bez plánu nebo bez lakovny v období se nepočítají.
List<SpolecnyKod> spolecneKody(
  List<PolozkaPlanu> polozky,
  DateTime od,
  DateTime do_,
) {
  final podleKodu = <String, List<PolozkaPlanu>>{};
  for (final p in polozky) {
    final lakuje =
        p.plan?.ukony.any((u) => u.typ.jeLakovna && u.prekryva(od, do_)) ??
        false;
    if (!lakuje) continue;
    final kod = p.kodLaku;
    if (kod == null) continue;
    (podleKodu[kod] ??= []).add(p);
  }
  return [
    for (final MapEntry(:key, :value) in podleKodu.entries)
      if (value.length >= 2) SpolecnyKod(kod: key, polozky: value),
  ]..sort((a, b) => b.polozky.length.compareTo(a.polozky.length));
}

/// Pondělí týdne, do kterého den patří.
DateTime pondeli(DateTime den) {
  // Kalendářně, ne přes Duration - při změně času by se posunula hodina.
  return DateTime(den.year, den.month, den.day - (den.weekday - 1));
}

/// Pracovní dny (po-pá) od pondělí [zacatek] na [tydnu] týdnů.
List<DateTime> pracovniDny(DateTime zacatek, int tydnu) => [
  for (var t = 0; t < tydnu; t++)
    for (var d = 0; d < 5; d++)
      DateTime(zacatek.year, zacatek.month, zacatek.day + t * 7 + d),
];

/// Všechny dny (po-ne) od pondělí [zacatek] na [tydnu] týdnů - sloupce osy.
List<DateTime> dnyOsy(DateTime zacatek, int tydnu) => [
  for (var i = 0; i < tydnu * 7; i++)
    DateTime(zacatek.year, zacatek.month, zacatek.day + i),
];

bool jeVikend(DateTime d) =>
    d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;

/// Hodiny na jedno desetinné místo: `12`, `12,5`.
String hodinyText(double h) {
  final zaokrouhleno = (h * 10).round() / 10;
  return (zaokrouhleno == zaokrouhleno.roundToDouble()
          ? zaokrouhleno.toInt().toString()
          : zaokrouhleno.toString())
      .replaceAll('.', ',');
}

/// Vytížení dílen po dnech v hodinách. AW úkonu se dělí rovným dílem na jeho
/// pracovní dny; úkon bez AW nebo dílny se nepočítá. Volá se s řádky celé
/// pobočky, ne po filtru - vytížení dílny na filtru nezávisí.
Map<DateTime, Map<Dilna, double>> vytizeniDilen(List<PolozkaPlanu> polozky) {
  final vysledek = <DateTime, Map<Dilna, double>>{};
  for (final p in polozky) {
    for (final u in p.plan?.ukony ?? const <UkonPlanu>[]) {
      final aw = u.aw;
      final dilna = u.dilna;
      if (aw == null || aw <= 0 || dilna == null) continue;
      final dny = [
        for (var i = 0; i <= u.do_.difference(u.od).inDays; i++)
          if (DateTime(u.od.year, u.od.month, u.od.day + i) case final d
              when !jeVikend(d))
            d,
      ];
      for (final d in dny) {
        final den = vysledek[d] ??= {};
        den[dilna] = (den[dilna] ?? 0) + aw / awZaHodinu / dny.length;
      }
    }
  }
  return vysledek;
}

/// Pásmo vytížení: šedá pod 50 %, modrá do 84 %, oranžová do 100 %, červená
/// přes kapacitu. Jediné místo s hranicemi - používá je ukazatel, detail
/// i legenda.
enum UrovenVytizeni { nizke, ok, plno, pres }

UrovenVytizeni urovenVytizeni(int procent) {
  if (procent > 100) return UrovenVytizeni.pres;
  if (procent >= 85) return UrovenVytizeni.plno;
  return procent >= 50 ? UrovenVytizeni.ok : UrovenVytizeni.nizke;
}

/// Stav vytížení; [procent] `null` = kapacita chybí, nebo je nulová,
/// [uroven] `null` = šedá, není s čím porovnat. Kapacita 0 a nějaká práce je
/// přes kapacitu.
({int? procent, UrovenVytizeni? uroven}) stavVytizeni(
  double hodin,
  double? kapacita,
) {
  if (kapacita == null) return (procent: null, uroven: null);
  if (kapacita <= 0) {
    return (procent: null, uroven: hodin > 0 ? UrovenVytizeni.pres : null);
  }
  final procent = (hodin / kapacita * 100).round();
  return (procent: procent, uroven: urovenVytizeni(procent));
}

/// Vytížení dílny, nebo celého dne.
class RadekVytizeni {
  RadekVytizeni({required this.nazev, required this.hodin, this.kapacita}) {
    final stav = stavVytizeni(hodin, kapacita);
    procent = stav.procent;
    uroven = stav.uroven;
  }

  final String nazev;
  final double hodin;
  final double? kapacita;
  late final int? procent;
  late final UrovenVytizeni? uroven;

  /// `63 %`, bez kapacity `–`.
  String get procentText => procent == null ? '–' : '$procent %';

  /// `30/48 h`, bez kapacity jen `30 h`.
  String get hodinyZKapacity => switch (kapacita) {
    null => '${hodinyText(hodin)} h',
    final k => '${hodinyText(hodin)}/${hodinyText(k)} h',
  };
}

/// Vytížení jednoho dne po dílnách a celkem (součet hodin / součet kapacit).
({List<(Dilna, RadekVytizeni)> dilny, RadekVytizeni celkem}) vytizeniDne(
  Map<Dilna, double>? zatez,
  Map<Dilna, KapacitaDne>? kapacity,
) {
  final dilny = [
    for (final d in Dilna.values)
      (
        d,
        RadekVytizeni(
          nazev: d.nazev,
          hodin: zatez?[d] ?? 0,
          kapacita: kapacity?[d]?.hodin,
        ),
      ),
  ];
  final zadane = [for (final (_, r) in dilny) ?r.kapacita];
  return (
    dilny: dilny,
    celkem: RadekVytizeni(
      nazev: 'Celkem',
      hodin: dilny.fold(0.0, (soucet, d) => soucet + d.$2.hodin),
      kapacita: zadane.isEmpty
          ? null
          : zadane.fold<double>(0, (soucet, k) => soucet + k),
    ),
  );
}

/// Šířka zúženého víkendu.
const sirkaVikendu = 46.0;

/// Víkend (zavřeno) je zúžený v týdnu i ve 14 dnech.
bool jeUzkyDen(DateTime d) => jeVikend(d);

/// Šířky sloupců - stejné pro hlavičku, pozadí řádků i pruhy. Když se dny do
/// [dostupna] nevejdou, osa se posouvá do stran. [minDen] - nejužší
/// pracovní den (telefon: 118, na šířku 132), jinak 120 / 80 ve 14 dnech.
List<double> sirkySloupcu(
  List<DateTime> dny,
  double dostupna, {
  double? minDen,
}) {
  final uzke = dny.where((d) => jeUzkyDen(d)).length;
  final den = math.max(
    minDen ?? (dny.length > 7 ? 80.0 : 120.0),
    (dostupna - uzke * sirkaVikendu) / (dny.length - uzke),
  );
  return [for (final d in dny) jeUzkyDen(d) ? sirkaVikendu : den];
}

enum StavPruhu { planovano, probiha, hotovo }

/// Barva pruhu: stejně jako osa v detailu - jen Plánováno, Probíhá, Hotovo.
/// Po termínu se úkon nebarví (Jan 12. 11. 2026); po termínu je jen
/// zakázka podle termínu dokončení ([TerminDokonceni]). Nezahájený úkon
/// má jen štítek ([jeNezahajeny]).
StavPruhu stavPruhu(PolozkaPlanu polozka, UkonPlanu ukon) {
  final osa = osaPrubehu(
    polozka.plan,
    polozka.zakazka?.historieStavu ?? const [],
  );
  final stav = osa.where((p) => p.ukon?.id == ukon.id).firstOrNull?.stav;
  if (ukon.hotovo || stav == StavPolozky.hotovo) return StavPruhu.hotovo;
  if (stav == StavPolozky.probiha) return StavPruhu.probiha;
  return StavPruhu.planovano;
}

/// Nezahájený úkon plánu (připomínka kolegů 30. 11. 2026): pořád čeká,
/// a přitom jeho první den už minul - v den začátku ještě ne, až od dalšího.
/// Štítek NEZAHÁJEN na pruhu v plánovači i v průběhu opravy v detailu.
/// Platí i po konci úkonu; u ukončené zakázky ne. Volající ručí, že úkon
/// nezačal (pruh Plánováno, v ose Čeká / Další na řadě). Stejně jako na webu.
bool jeNezahajeny(DateTime od, DateTime dnes, {required bool aktivni}) =>
    aktivni &&
    DateTime(
      od.year,
      od.month,
      od.day,
    ).isBefore(DateTime(dnes.year, dnes.month, dnes.day));

/// Jak naléhavý je štítek kroku: červená = řešit teď, jantarová = varování,
/// šedá = historie (jen text, ne štítek).
enum UrovenStitku { cervena, jantarova, seda }

typedef StitekKroku = ({String text, UrovenStitku uroven});

/// Rozdíl kalendářních dnů (ne 24h intervalů) - kolik dní je [do_] po [od].
/// Přes UTC, ať přechod na letní čas neubere hodinu.
int dnuMezi(DateTime od, DateTime do_) => DateTime.utc(
  do_.year,
  do_.month,
  do_.day,
).difference(DateTime.utc(od.year, od.month, od.day)).inDays;

/// „1 den“, „2 dny“, „5 dní“.
String pocetDni(int n) =>
    '$n ${n == 1
        ? 'den'
        : n >= 2 && n <= 4
        ? 'dny'
        : 'dní'}';

/// Štítek kroku průběhu v novém detailu (návrh Claude Design 8. 12. 2026):
/// co nezačalo nebo je po plánu. Platí první pravidlo, které sedí:
///
/// - čeká a první den plánu minul → červené „nezahájeno · N dní po plánu“
/// - probíhá po posledním dni plánu → červené „přes plán o N dní“
/// - probíhá, zahájeno po prvním dni plánu → jantarové „začalo o N dní později“
/// - probíhá mimo plán aspoň den → šedé „běží N dní“ (informace, ne
///   varování - bez plánu nevíme, jestli je to dlouho; Jan 8. 12. 2026)
/// - dokončeno po posledním dni plánu → šedé „o N dní později než plán“
///
/// Počítá se proti aktuálnímu plánu, kalendářní dny včetně víkendů. Zpoždění
/// po vyřešení nezmizí, jen přejde do jantarové / šedé. U ukončené zakázky
/// jen šedá historie. Stejně jako na webu (`stitekKroku` v plan/logika.ts).
StitekKroku? stitekKroku(PolozkaOsy p, DateTime dnes, {required bool aktivni}) {
  final ukon = p.ukon;
  switch (p.stav) {
    case StavPolozky.ceka || StavPolozky.dalsi:
      if (!aktivni || ukon == null) return null;
      final n = dnuMezi(ukon.od, dnes);
      return n > 0
          ? (
              text: 'nezahájeno · ${pocetDni(n)} po plánu',
              uroven: UrovenStitku.cervena,
            )
          : null;
    case StavPolozky.probiha:
      if (!aktivni) return null;
      if (ukon != null) {
        final pres = dnuMezi(ukon.do_, dnes);
        if (pres > 0) {
          return (
            text: 'přes plán o ${pocetDni(pres)}',
            uroven: UrovenStitku.cervena,
          );
        }
        final pozde = p.kdy == null ? 0 : dnuMezi(ukon.od, p.kdy!);
        return pozde > 0
            ? (
                text: 'začalo o ${pocetDni(pozde)} později',
                uroven: UrovenStitku.jantarova,
              )
            : null;
      }
      if (!p.mimoPlan || p.kdy == null) return null;
      final bezi = dnuMezi(p.kdy!, dnes);
      return bezi > 0
          ? (text: 'běží ${pocetDni(bezi)}', uroven: UrovenStitku.seda)
          : null;
    case StavPolozky.hotovo:
      // Jen skutečně dokončený stav - hotový úkon bez stavu nemá kdy.
      if (ukon == null || p.zaznam == null || p.kdy == null) return null;
      final n = dnuMezi(ukon.do_, p.kdy!);
      return n > 0
          ? (
              text: 'o ${pocetDni(n)} později než plán',
              uroven: UrovenStitku.seda,
            )
          : null;
    case StavPolozky.zruseno:
      return null;
  }
}

typedef ZmenaKroku = ({String co, DateTime kdy, String? kdo});

/// Poslední změna kroku - co, kdy a kdo (jako řádek pod krokem v původním
/// průběhu): naplánováno / upraveno (úkon plánu), zahájeno / dokončeno /
/// upraveno (stav), zrušeno. Krok skládá úkon a stav, platí novější
/// událost. Hotový úkon bez stavu (Hotovo v plánovači) je „dokončeno“.
/// Stejně jako na webu (`posledniZmena` v plan/logika.ts).
ZmenaKroku? posledniZmena(PolozkaOsy p) {
  if (p.stav == StavPolozky.zruseno) {
    return p.kdy == null ? null : (co: 'zrušeno', kdy: p.kdy!, kdo: p.kdo);
  }
  final u = p.ukon;
  final z = p.zaznam;
  final hotovyUkon = u != null && z == null && p.stav == StavPolozky.hotovo;
  final udalosti = <(String, DateTime?, String?)>[
    if (u != null) ('naplánováno', u.zaplanovano, u.zaplanoval),
    if (u != null)
      (hotovyUkon ? 'dokončeno' : 'upraveno', u.upraveno, u.upravil),
    if (z != null) ('zahájeno', z.zadano, z.autor),
    // Konec tlačítkem Dokončit, nebo začátkem dalšího stavu (osaPrubehu).
    if (z != null && p.stav == StavPolozky.hotovo) ('dokončeno', p.kdy, p.kdo),
    if (z != null) ('upraveno', z.upraveno, z.upravil),
  ];
  ZmenaKroku? posledni;
  for (final (co, kdy, kdo) in udalosti) {
    // Při shodě času vyhraje pozdější v seznamu (zahájeno po naplánování).
    if (kdy != null && (posledni == null || !kdy.isBefore(posledni.kdy))) {
      posledni = (co: co, kdy: kdy, kdo: kdo);
    }
  }
  return posledni;
}

/// Úkon v plánovači proti skutečnosti (Jan 15. 12. 2026, podle návrhu): čas
/// mimo plán má pruh jemně šrafovaný v barvě stavu (nikdy červeně) - probíhá /
/// nezahájeno přes plán od konce plánu do teď, hotovo se zpožděním od konce
/// plánu do dokončení, začalo dřív od začátku práce do začátku plánu. Úsek před
/// pozdním začátkem (od začátku plánu do zahájení) šedě. Kde šrafa uvnitř pruhu
/// začíná nebo končí, je ryska. Štítek: červeně jen nad 1 den (přes plán,
/// nezahájeno), do 1 dne přes plán šedě, nezahájeno jantarově; začalo později a
/// hotovo se zpožděním šedě (i u ukončené zakázky - historie). Do vytížení se
/// čas mimo plán nepočítá. Stejně jako na webu (`skutecnostUkonu` v
/// plan/logika.ts).
class SkutecnostUkonu {
  const SkutecnostUkonu({
    required this.zacatek,
    required this.konec,
    this.srafy = const [],
    this.hranice = const [],
    this.stitek,
    this.cip,
  });

  /// Začátek pruhu - půlnoc prvního dne plánu, u dřívějšího začátku práce
  /// kdy začala.
  final DateTime zacatek;

  /// Konec pruhu (bez něj): půlnoc po posledním dni plánu, u úkonu, který
  /// po plánu běží nebo nezačal, teď, u hotového se zpožděním kdy skončil.
  final DateTime konec;

  /// Šrafované úseky.
  final List<SrafaUkonu> srafy;

  /// Kde šrafa uvnitř pruhu začíná nebo končí (přechod plánu
  /// a skutečnosti) - ryska.
  final List<DateTime> hranice;

  /// Štítek jako v průběhu opravy ([stitekKroku]) - do bubliny.
  final StitekKroku? stitek;

  /// Čip na pruhu.
  final StitekKroku? cip;

  /// První den, do kterého pruh zasahuje - pro linky.
  DateTime get prvniDen => DateTime(zacatek.year, zacatek.month, zacatek.day);

  /// Poslední den, do kterého pruh zasahuje - pro linky.
  DateTime get posledniDen {
    final k = konec.subtract(const Duration(microseconds: 1));
    return DateTime(k.year, k.month, k.day);
  }
}

/// Šrafovaný úsek pruhu: [predStartem] šedě (před pozdním začátkem), jinak
/// čas mimo plán v barvě stavu.
typedef SrafaUkonu = ({DateTime od, DateTime do_, bool predStartem});

/// Kolik navíc: do dne v hodinách („+5 h“), pak ve dnech („+2 dny“).
String casNavic(Duration d) {
  final hodin = (d.inMinutes / 60).ceil();
  if (hodin < 24) return '+${hodin < 1 ? 1 : hodin} h';
  return '+${pocetDni(d.inHours ~/ 24)}';
}

SkutecnostUkonu skutecnostUkonu(
  PolozkaPlanu polozka,
  UkonPlanu ukon,
  DateTime ted,
) {
  final zacatekPlanu = DateTime(ukon.od.year, ukon.od.month, ukon.od.day);
  final konecPlanu = DateTime(ukon.do_.year, ukon.do_.month, ukon.do_.day + 1);
  final krok = osaPrubehu(
    polozka.plan,
    polozka.zakazka?.historieStavu ?? const [],
  ).where((p) => p.ukon?.id == ukon.id).firstOrNull;
  final stitek = krok == null
      ? null
      : stitekKroku(krok, ted, aktivni: polozka.aktivni);
  SkutecnostUkonu vysledek(
    StitekKroku? cip, {
    DateTime? zacatek,
    DateTime? konec,
    List<SrafaUkonu> srafy = const [],
  }) {
    final z = zacatek ?? zacatekPlanu;
    final k = konec ?? konecPlanu;
    final platne = [
      for (final s in srafy)
        if (s.do_.isAfter(s.od)) s,
    ];
    // Okraje šraf uvnitř pruhu, každý jednou.
    final okraje = {
      for (final s in platne) ...[s.od, s.do_],
    }.where((t) => t.isAfter(z) && t.isBefore(k)).toList()..sort();
    return SkutecnostUkonu(
      zacatek: z,
      konec: k,
      srafy: platne,
      hranice: okraje,
      stitek: stitek,
      cip: cip,
    );
  }

  if (krok == null) return vysledek(null);
  // O kolik dní později než plán úkon začal (0 = včas).
  int pozde(DateTime? kdy) => kdy == null ? 0 : dnuMezi(zacatekPlanu, kdy);
  // Úseky podle začátku práce: dřív než plán (mimo plán), nebo pozdě
  // (šedě před startem). Na den - začátek v den plánu je včas.
  ({DateTime zacatek, List<SrafaUkonu> srafy}) podleStartu(DateTime? start) {
    if (start != null && start.isBefore(zacatekPlanu)) {
      return (
        zacatek: start,
        srafy: [(od: start, do_: zacatekPlanu, predStartem: false)],
      );
    }
    if (pozde(start) > 0) {
      return (
        zacatek: zacatekPlanu,
        srafy: [(od: zacatekPlanu, do_: start!, predStartem: true)],
      );
    }
    return (zacatek: zacatekPlanu, srafy: const []);
  }

  // Od konce plánu (nebo od začátku práce, začala-li až po něm) do [do_].
  SrafaUkonu poPlanu(DateTime? start, DateTime do_) => (
    od: start != null && start.isAfter(konecPlanu) ? start : konecPlanu,
    do_: do_,
    predStartem: false,
  );

  // Hotový úkon - šedě i u ukončené zakázky, je to historie.
  if (krok.stav == StavPolozky.hotovo) {
    final kdy = krok.kdy;
    if (krok.zaznam == null || kdy == null) return vysledek(null);
    final start = krok.zaznam?.zadano;
    final (:zacatek, :srafy) = podleStartu(start);
    if (kdy.isAfter(konecPlanu)) {
      return vysledek(
        (text: casNavic(kdy.difference(konecPlanu)), uroven: UrovenStitku.seda),
        zacatek: zacatek,
        konec: kdy,
        srafy: [...srafy, poPlanu(start, kdy)],
      );
    }
    final n = pozde(start);
    return vysledek(
      n > 0
          ? (text: 'začalo o ${pocetDni(n)} později', uroven: UrovenStitku.seda)
          : null,
      zacatek: zacatek,
      srafy: srafy,
    );
  }
  if (!polozka.aktivni || ukon.hotovo) return vysledek(null);

  switch (krok.stav) {
    case StavPolozky.probiha:
      final start = krok.kdy;
      final (:zacatek, :srafy) = podleStartu(start);
      if (ted.isAfter(konecPlanu)) {
        final navic = ted.difference(konecPlanu);
        return vysledek(
          (
            text: 'přes plán ${casNavic(navic)}',
            uroven: navic > const Duration(days: 1)
                ? UrovenStitku.cervena
                : UrovenStitku.seda,
          ),
          zacatek: zacatek,
          konec: ted,
          srafy: [...srafy, poPlanu(start, ted)],
        );
      }
      final n = pozde(start);
      return vysledek(
        n > 0
            ? (
                text: 'začalo o ${pocetDni(n)} později',
                uroven: UrovenStitku.seda,
              )
            : null,
        zacatek: zacatek,
        srafy: srafy,
      );
    case StavPolozky.ceka || StavPolozky.dalsi:
      // V den začátku ještě ne, až od dalšího (jako štítek v detailu).
      if (!jeNezahajeny(ukon.od, ted, aktivni: true)) return vysledek(null);
      final n = dnuMezi(zacatekPlanu, ted);
      final presah = ted.isAfter(konecPlanu);
      return vysledek(
        (
          text: 'nezahájeno · ${pocetDni(n)} po plánu',
          uroven: n > 1 ? UrovenStitku.cervena : UrovenStitku.jantarova,
        ),
        konec: presah ? ted : konecPlanu,
        srafy: [if (presah) poPlanu(null, ted)],
      );
    default:
      return vysledek(null);
  }
}

/// Úkon na ose: které zobrazené dny zabírá a v které lince pod sebou jede.
class PruhUkonu {
  const PruhUkonu({
    required this.ukon,
    required this.prvni,
    required this.posledni,
    required this.linka,
  });

  final UkonPlanu ukon;

  /// Indexy do zobrazených dnů.
  final int prvni;
  final int posledni;
  final int linka;
}

/// Pruhy úkonů v zobrazených dnech: bez překryvu jedou v jedné lince, při
/// překryvu jde další o linku níž. [zacatek] a [konec] = první a poslední
/// den úkonu včetně šrafovaného času mimo plán ([SkutecnostUkonu]);
/// prodloužení, které narazí na další úkon, ho tak odsune o linku níž.
({List<PruhUkonu> pruhy, int linek}) pruhyVOse(
  List<UkonPlanu> ukony,
  List<DateTime> dny, {
  DateTime Function(UkonPlanu u)? zacatek,
  DateTime Function(UkonPlanu u)? konec,
}) {
  final viditelne = [
    for (final u in ukony)
      if (dny.indexWhere((d) => !d.isBefore(zacatek?.call(u) ?? u.od))
          case final prvni when prvni != -1)
        if (dny.lastIndexWhere((d) => !d.isAfter(konec?.call(u) ?? u.do_))
            case final posledni when posledni >= prvni)
          (ukon: u, prvni: prvni, posledni: posledni),
  ]..sort((a, b) => a.prvni.compareTo(b.prvni));
  final konce = <int>[];
  final pruhy = <PruhUkonu>[];
  for (final v in viditelne) {
    var linka = konce.indexWhere((konec) => konec < v.prvni);
    if (linka == -1) {
      linka = konce.length;
      konce.add(v.posledni);
    } else {
      konce[linka] = v.posledni;
    }
    pruhy.add(
      PruhUkonu(
        ukon: v.ukon,
        prvni: v.prvni,
        posledni: v.posledni,
        linka: linka,
      ),
    );
  }
  return (pruhy: pruhy, linek: konce.length);
}

/// Co s položkou osy průběhu je.
enum StavPolozky { probiha, hotovo, dalsi, ceka, zruseno }

/// Řádek osy průběhu: úkon z plánu, nebo stav, který v plánu není.
class PolozkaOsy {
  PolozkaOsy({
    required this.nazev,
    required this.stav,
    required this.od,
    this.do_,
    this.mimoPlan = false,
    this.kdy,
    this.kdo,
    this.poznamka,
    this.ukon,
    this.zaznam,
  });

  final String nazev;
  StavPolozky stav;

  /// Stav u zakázky s plánem, který v plánu není.
  final bool mimoPlan;

  /// Kdy to začalo nebo má začít.
  final DateTime od;

  /// Kdy to skončilo nebo má skončit; `null` = probíhající stav bez plánu.
  final DateTime? do_;

  /// Dokončeno nebo zahájeno: kdy a kdo.
  final DateTime? kdy;
  final String? kdo;
  final String? poznamka;
  final UkonPlanu? ukon;
  final DilenskyStav? zaznam;
}

bool _patriKUkonu(DilenskyStav z, UkonPlanu u) =>
    z.kod == u.typ.kod || z.nazev == u.typ.nazev;

/// Bublina úkonu plánu v průběhu: kdo ho v plánovači založil a kdo ho
/// naposledy změnil. Neupravený úkon změnil naposledy ten, kdo ho založil.
/// Dokončení v průběhu je jiná věc - to je záznam stavu, ne úkon plánu.
String? bublinaUkonu(UkonPlanu u) {
  final posledni = u.upravil ?? u.zaplanoval;
  final radky = [
    if (u.zaplanoval != null) 'Vytvořil/Naplánoval: ${u.zaplanoval}',
    if (posledni != null) 'Poslední změna: $posledni',
  ];
  return radky.isEmpty ? null : radky.join('\n');
}

/// Plán a historie stavů v jedné ose. Typy úkonů mají stejné kódy jako stavy,
/// stav mimo číselník se pozná podle názvu. Co se ještě nedělá je nahoře, pak
/// co probíhá, pod tím co je hotové, vždy nejnovější první.
///
/// Krok končí tlačítkem Dokončit, jinak začátkem dalšího stavu. Jen se
/// zobrazuje: stavy se vracejí i přeskakují a plán by se přepisoval špatně.
///
/// Zrušené stavy ([zrusene]) se jen ukážou mezi hotovými - nic nezahajují
/// ani nekončí.
List<PolozkaOsy> osaPrubehu(
  PlanKlempirny? plan,
  List<DilenskyStav> historie, [
  List<DilenskyStav> zrusene = const [],
  List<UkonPlanu> zruseneUkony = const [],
]) {
  // Historie je od nejnovějšího: konec záznamu je začátek toho nad ním.
  ({DateTime? kdy, String? kdo}) konec(int i) {
    final z = historie[i];
    if (z.dokonceno != null) return (kdy: z.dokonceno, kdo: z.dokoncil);
    if (i == 0) return (kdy: null, kdo: null);
    return (kdy: historie[i - 1].zadano, kdo: historie[i - 1].autor);
  }

  final pouzite = <int>{};
  final polozky = <PolozkaOsy>[];

  for (final u in plan?.ukony ?? const <UkonPlanu>[]) {
    // Vrátili se k němu vícekrát: k úkonu patří poslední záznam.
    final i = historie.indexWhere((z) => _patriKUkonu(z, u));
    if (i >= 0) pouzite.add(i);
    final z = i >= 0 ? historie[i] : null;
    final konecZaznamu = i >= 0 ? konec(i) : null;
    final hotovo = konecZaznamu?.kdy != null || (z == null && u.hotovo);
    polozky.add(
      PolozkaOsy(
        nazev: u.typ.nazev,
        stav: z != null && !hotovo
            ? StavPolozky.probiha
            : hotovo
            ? StavPolozky.hotovo
            : StavPolozky.ceka,
        od: u.od,
        do_: u.do_,
        kdy: z != null ? konecZaznamu?.kdy ?? z.zadano : u.upraveno,
        kdo: z != null
            ? konecZaznamu?.kdy != null
                  ? konecZaznamu?.kdo
                  : z.autor
            : u.upravil,
        poznamka: switch ([
          if (u.poznamka.trim().isNotEmpty) u.poznamka.trim(),
          ?z?.poznamka,
        ].join(' · ')) {
          '' => null,
          final text => text,
        },
        ukon: u,
        zaznam: z,
      ),
    );
  }

  for (final (i, z) in historie.indexed) {
    if (pouzite.contains(i)) continue;
    final k = konec(i);
    // Opakovaný stav úkonu v plánu je, jen se k němu vrátili.
    final vPlanu = plan?.ukony.any((u) => _patriKUkonu(z, u)) ?? false;
    polozky.add(
      PolozkaOsy(
        nazev: z.nazev,
        stav: k.kdy != null ? StavPolozky.hotovo : StavPolozky.probiha,
        // Závada z Heliosu do plánu nepatří, ale není to práce navíc.
        mimoPlan:
            plan != null && !vPlanu && z.zavadaId == null && z.ukonId == null,
        od: z.zadano ?? DateTime(0),
        do_: k.kdy,
        kdy: k.kdy ?? z.zadano,
        kdo: k.kdy != null ? k.kdo : z.autor,
        poznamka: z.poznamka,
        zaznam: z,
      ),
    );
  }

  for (final z in zrusene) {
    polozky.add(
      PolozkaOsy(
        nazev: z.nazev,
        stav: StavPolozky.zruseno,
        od: z.zadano ?? DateTime(0),
        kdy: z.zruseno,
        kdo: z.zrusil,
        poznamka: z.poznamka,
        zaznam: z,
      ),
    );
  }

  // Zrušené úkony plánu stejně jako zrušené stavy - bez akcí.
  for (final u in zruseneUkony) {
    polozky.add(
      PolozkaOsy(
        nazev: u.typ.nazev,
        stav: StavPolozky.zruseno,
        od: u.od,
        do_: u.do_,
        kdy: u.zruseno,
        kdo: u.zrusil,
        poznamka: u.poznamka.trim().isEmpty ? null : u.poznamka.trim(),
      ),
    );
  }

  PolozkaOsy? dalsi;
  for (final p in polozky) {
    if (p.stav == StavPolozky.ceka &&
        (dalsi == null || p.od.isBefore(dalsi.od))) {
      dalsi = p;
    }
  }
  dalsi?.stav = StavPolozky.dalsi;

  int poradi(StavPolozky s) => switch (s) {
    StavPolozky.ceka || StavPolozky.dalsi => 0,
    StavPolozky.probiha => 1,
    // Zrušené mezi hotovými podle toho, kdy byly zadané.
    StavPolozky.hotovo || StavPolozky.zruseno => 2,
  };
  polozky.sort((a, b) {
    final rozdil = poradi(a.stav) - poradi(b.stav);
    return rozdil != 0 ? rozdil : b.od.compareTo(a.od);
  });
  return polozky;
}

/// Výchozí typ nového úkonu: po posledním naplánovaném jde další v pořadí
/// číselníku (Demontáž → Klempířské práce → ...), jinak první.
TypUkonu? vychoziTypUkonu(List<TypUkonu> typy, PlanKlempirny? plan) {
  if (typy.isEmpty) return null;
  final posledni = plan == null || plan.ukony.isEmpty
      ? null
      : plan.ukony.last.typ.kod;
  final i = typy.indexWhere((t) => t.kod == posledni);
  return i + 1 < typy.length ? typy[i + 1] : typy.first;
}

/// První pracovní den po konci plánu - kam nejspíš patří další úkon.
DateTime navazujiciDen(PlanKlempirny plan) {
  var d = DateTime(plan.do_.year, plan.do_.month, plan.do_.day + 1);
  while (d.weekday > 5) {
    d = DateTime(d.year, d.month, d.day + 1);
  }
  return d;
}

/// Porovnání textů s čísly přirozeně (Z9 před Z10), bez velikosti písmen.
int _prirozene(String a, String b) {
  final cast = RegExp(r'\d+|\D+');
  final x = cast.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
  final y = cast.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var i = 0; i < math.min(x.length, y.length); i++) {
    final cx = int.tryParse(x[i]);
    final cy = int.tryParse(y[i]);
    final c = cx != null && cy != null
        ? cx.compareTo(cy)
        : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  return x.length.compareTo(y.length);
}

/// Řazení řádků uvnitř skupiny plánu. Prázdná hodnota (bez termínu, bez
/// plánu, bez kódu laku, bez stavu, bez SPZ) jde v obou směrech na konec.
/// Dílenský stav podle pořadí v číselníku [poradiStavu], neznámý jako bez
/// stavu. Při shodě dřívější pořadí: začátek plánu, nejdéle čekající, číslo
/// zakázky. Stejné jako na webu (seradRadky).
List<PolozkaPlanu> seradPolozky(
  List<PolozkaPlanu> polozky,
  RazeniPlanu razeni, {
  List<NabidkaStavu> poradiStavu = const [],
}) {
  final podleKodu = {for (final (i, s) in poradiStavu.indexed) s.kod: i};
  final podleNazvu = {
    for (final (i, s) in poradiStavu.indexed) s.nazev.toLowerCase(): i,
  };
  Object? hodnota(PolozkaPlanu p) => switch (razeni.klic) {
    // Jen den - čas termínu z Heliosu pořadí nemění, jako na webu.
    KlicRazeni.due => switch (p.zakazka?.dueAt) {
      final d? => DateTime(d.year, d.month, d.day),
      null => null,
    },
    KlicRazeni.start => p.plan?.od,
    KlicRazeni.paintCode => p.kodLaku,
    KlicRazeni.status => switch (p.zakazka?.stav) {
      null => null,
      final s =>
        (s.kod == null ? null : podleKodu[s.kod]) ??
            podleNazvu[s.nazev.toLowerCase()],
    },
    KlicRazeni.plate => p.spz.trim().isEmpty ? null : p.spz.trim(),
    KlicRazeni.order => p.zakazkaId,
  };
  int porovnej(Object a, Object b) => a is String && b is String
      ? _prirozene(a, b)
      : (a as Comparable<Object>).compareTo(b);
  // Prázdné na konec, jinak podle hodnoty.
  int sPrazdnymNaKonci(Object? a, Object? b) => a != null && b != null
      ? porovnej(a, b)
      : a != null
      ? -1
      : b != null
      ? 1
      : 0;
  final smer = razeni.sestupne ? -1 : 1;
  final sHodnotou = [for (final p in polozky) (p: p, h: hodnota(p))];
  sHodnotou.sort((a, b) {
    final ha = a.h;
    final hb = b.h;
    if (ha != null && hb != null) {
      final c = porovnej(ha, hb) * smer;
      if (c != 0) return c;
    } else if (ha != null || hb != null) {
      return ha == null ? 1 : -1;
    }
    final c = sPrazdnymNaKonci(a.p.plan?.od, b.p.plan?.od);
    if (c != 0) return c;
    final d = sPrazdnymNaKonci(a.p.prijato, b.p.prijato);
    if (d != 0) return d;
    return _prirozene(a.p.zakazkaId, b.p.zakazkaId);
  });
  return [for (final x in sHodnotou) x.p];
}

/// Řádky plánu rozdělené pro osu: s blokem v období, s plánem jindy a bez
/// plánu. Uvnitř skupin podle [razeni] ([seradPolozky]).
({
  List<PolozkaPlanu> vObdobi,
  List<PolozkaPlanu> jindy,
  List<PolozkaPlanu> bezPlanu,
})
rozdelPolozky(
  List<PolozkaPlanu> polozky,
  DateTime od,
  DateTime do_, {
  RazeniPlanu razeni = RazeniPlanu.vychozi,
  List<NabidkaStavu> poradiStavu = const [],
  DateTime? dnes,
}) {
  // Úkon mimo plán (běží / nezačal po plánu, začal dřív, skončil později)
  // zasahuje šrafovaně i do jiných dnů než plán. [dnes] = teď (s hodinou).
  bool prodlouzenDo(PolozkaPlanu p, PlanKlempirny plan) =>
      dnes != null &&
      plan.ukony.any((u) {
        final s = skutecnostUkonu(p, u, dnes);
        return !s.prvniDen.isAfter(do_) && !s.posledniDen.isBefore(od);
      });
  final vObdobi = <PolozkaPlanu>[];
  final jindy = <PolozkaPlanu>[];
  final bezPlanu = <PolozkaPlanu>[];
  for (final p in polozky) {
    final plan = p.plan;
    if (plan == null) {
      bezPlanu.add(p);
    } else if (plan.prekryva(od, do_) || prodlouzenDo(p, plan)) {
      vObdobi.add(p);
    } else {
      jindy.add(p);
    }
  }
  List<PolozkaPlanu> serad(List<PolozkaPlanu> p) =>
      seradPolozky(p, razeni, poradiStavu: poradiStavu);
  return (
    vObdobi: serad(vObdobi),
    jindy: serad(jindy),
    bezPlanu: serad(bezPlanu),
  );
}

/// Filtr plánu nad rámec filtru zakázek: kód laku a stav plánu.
enum StavPlanuFiltr {
  naplanovano('Naplánováno'),
  hotovo('Hotovo'),
  bez('Bez plánu');

  const StavPlanuFiltr(this.label);

  final String label;

  bool sedi(PlanKlempirny? plan) => switch (this) {
    naplanovano => plan != null && !plan.hotovo,
    hotovo => plan != null && plan.hotovo,
    bez => plan == null,
  };
}

/// Kolik dní před termínem dokončení se řádek plánu zbarví oranžově.
const dnyPredTerminem = 3;

enum StavTerminu { vPoradku, blizi, poTerminu }

/// Předpokládaný termín dokončení zakázky v plánu: oranžově
/// [dnyPredTerminem] dny před termínem (i v den termínu), červeně až den
/// po něm. Kalendářní dny. Ukončená zakázka se nezvýrazňuje.
class TerminDokonceni {
  const TerminDokonceni({
    required this.termin,
    required this.stav,
    required this.zbyva,
  });

  final DateTime termin;
  final StavTerminu stav;

  /// Kolik dní do termínu zbývá; záporné = po termínu.
  final int zbyva;

  static TerminDokonceni? z(
    DateTime? termin,
    DateTime dnes, {
    bool aktivni = true,
  }) {
    if (termin == null) return null;
    // UTC kvůli změně času - den o hodinu kratší by se jinak nepočítal.
    final den = DateTime.utc(termin.year, termin.month, termin.day);
    final ted = DateTime.utc(dnes.year, dnes.month, dnes.day);
    final zbyva = den.difference(ted).inDays;
    final stav = !aktivni
        ? StavTerminu.vPoradku
        : zbyva < 0
        ? StavTerminu.poTerminu
        : zbyva <= dnyPredTerminem
        ? StavTerminu.blizi
        : StavTerminu.vPoradku;
    return TerminDokonceni(termin: termin, stav: stav, zbyva: zbyva);
  }
}

/// Termín do kompaktního řádku: jen den a měsíc, po termínu s vykřičníkem.
String kratkyTermin(TerminDokonceni t) {
  final kdy = '${t.termin.day}. ${t.termin.month}.';
  return t.stav == StavTerminu.poTerminu ? '! $kdy' : kdy;
}

/// Rozměry řádku podle hustoty (px): nejmenší výška, výška pruhu, krok mezi
/// linkami pod sebou, místo nad první a pod poslední linkou. Stejné jako
/// na webu (web/src/plan/logika.ts).
typedef RozmeryHustoty = ({
  double minimum,
  double pruh,
  double krok,
  double nad,
  double pod,
});

const Map<HustotaPlanu, RozmeryHustoty> rozmeryHustoty = {
  HustotaPlanu.compact: (minimum: 36, pruh: 22, krok: 26, nad: 7, pod: 3),
  HustotaPlanu.standard: (minimum: 72, pruh: 26, krok: 30, nad: 8, pod: 18),
  // Podrobná = dřívější vzhled: pruhy nahoře, pod nimi pás pro přidání.
  HustotaPlanu.detailed: (minimum: 102, pruh: 30, krok: 34, nad: 8, pod: 26),
};

/// Telefon na výšku: pruhy 32 px, ať se do nich trefí prst.
const Map<HustotaPlanu, RozmeryHustoty> rozmeryTelefonu = {
  HustotaPlanu.compact: (minimum: 46, pruh: 32, krok: 36, nad: 7, pod: 3),
  HustotaPlanu.standard: (minimum: 80, pruh: 32, krok: 36, nad: 8, pod: 18),
  HustotaPlanu.detailed: (minimum: 102, pruh: 32, krok: 36, nad: 8, pod: 26),
};

/// Výška řádku a odsazení první linky pruhů. Hustota dává jen minimum -
/// překrývající se úkony jedou pod sebou a řádek se zvětší. V Kompaktní
/// a Standardní jsou pruhy svisle uprostřed, v Podrobné nahoře.
({double vyska, double odsazeni, double pruh, double krok}) rozvrhRadku(
  HustotaPlanu hustota,
  int linek, {
  bool telefon = false,
}) {
  final r = (telefon ? rozmeryTelefonu : rozmeryHustoty)[hustota]!;
  final vyska = math.max(r.minimum, r.nad + linek * r.krok + r.pod);
  final obsah = linek * r.krok - (r.krok - r.pruh);
  final odsazeni = hustota == HustotaPlanu.detailed || linek == 0
      ? r.nad
      : math.max(r.nad, ((vyska - obsah) / 2).roundToDouble());
  return (vyska: vyska, odsazeni: odsazeni, pruh: r.pruh, krok: r.krok);
}

/// Co ukázat v kartě probíhajícího kroku nového detailu (návrh 1. 12. 2026):
/// nejdůležitější je, co se právě děje. Krok „na řadě“ se ukáže, až když
/// nic neběží. Stejně jako na webu (`kartaKroku` v plan/logika.ts).
sealed class KartaKroku {
  const KartaKroku();
}

/// Krok běží - název, od kdy, kdo a Dokončit.
final class KrokBezi extends KartaKroku {
  const KrokBezi(this.krok);
  final PolozkaOsy krok;
}

/// Nic neběží, další krok je naplánovaný - Zahájit. [dokonceny] = poslední
/// dokončený krok („Demontáž dokončena v 10:05“).
final class KrokNaRade extends KartaKroku {
  const KrokNaRade(this.dalsi, {this.dokonceny});
  final PolozkaOsy dalsi;
  final PolozkaOsy? dokonceny;
}

/// Nic neběží a nic dalšího není naplánované - Zaplánovat / Přidat stav.
final class NicNaRade extends KartaKroku {
  const NicNaRade({this.dokonceny});
  final PolozkaOsy? dokonceny;
}

KartaKroku kartaKroku(List<PolozkaOsy> osa) {
  final bezi = osa.where((p) => p.stav == StavPolozky.probiha).firstOrNull;
  if (bezi != null) return KrokBezi(bezi);
  final hotove =
      osa.where((p) => p.stav == StavPolozky.hotovo && p.kdy != null).toList()
        ..sort((a, b) => b.kdy!.compareTo(a.kdy!));
  final dokonceny = hotove.firstOrNull;
  final dalsi =
      osa.where((p) => p.stav == StavPolozky.dalsi).firstOrNull ??
      (osa.where((p) => p.stav == StavPolozky.ceka).toList()
            ..sort((a, b) => a.od.compareTo(b.od)))
          .firstOrNull;
  return dalsi == null
      ? NicNaRade(dokonceny: dokonceny)
      : KrokNaRade(dalsi, dokonceny: dokonceny);
}

/// Bod časové osy průběhu v novém detailu (návrh 1. 12. 2026).
enum DruhBodu {
  /// Vůz přijat (datum příjmu) - začátek osy.
  prijato,

  /// Skutečný krok - úkon plánu nebo dílenský stav.
  krok,

  /// Nezaplánovaný úsek před termínem dokončení - odkaz Zaplánovat.
  zaplanovat,
}

class BodOsy {
  const BodOsy(this.druh, {this.krok, this.od, this.do_});

  final DruhBodu druh;

  /// Jen u [DruhBodu.krok].
  final PolozkaOsy? krok;
  final DateTime? od;
  final DateTime? do_;
}

/// Body časové osy od nejstaršího: Přijato → kroky podle začátku →
/// nezaplánovaný úsek do termínu (bod Dokončení na konci Jan 1. 12. 2026
/// zrušil, termín je v záhlaví karty). [modraDo] = index bodu, po
/// který je spojnice modrá (probíhající krok, jinak poslední hotový, jinak
/// Přijato; -1 = nic). Stejně jako na webu (`bodyOsy` v plan/logika.ts).
///
/// Nezaplánovaný úsek jen u zakázky s plánovačem ([sPlanem]): od dne po
/// konci posledního úkonu do termínu, bez plánu bez dat.
({List<BodOsy> body, int modraDo}) bodyOsy(
  List<PolozkaOsy> osa, {
  DateTime? prijato,
  DateTime? dokonceni,
  bool sPlanem = false,
}) {
  DateTime den(DateTime d) => DateTime(d.year, d.month, d.day);
  final kroky = [...osa]..sort((a, b) => a.od.compareTo(b.od));
  final konecPlanu = kroky
      .where((p) => p.ukon != null && p.stav != StavPolozky.zruseno)
      .map((p) => p.do_)
      .nonNulls
      .fold<DateTime?>(
        null,
        (max, d) => max == null || d.isAfter(max) ? d : max,
      );
  final mezera = !sPlanem
      ? null
      : konecPlanu == null
      ? const BodOsy(DruhBodu.zaplanovat)
      : dokonceni != null && den(konecPlanu).isBefore(den(dokonceni))
      ? BodOsy(
          DruhBodu.zaplanovat,
          od: den(konecPlanu).add(const Duration(days: 1)),
          do_: den(dokonceni),
        )
      : null;
  final body = [
    if (prijato != null) BodOsy(DruhBodu.prijato, od: prijato),
    for (final k in kroky) BodOsy(DruhBodu.krok, krok: k, od: k.od, do_: k.do_),
    ?mezera,
  ];
  int posledni(bool Function(BodOsy b) test) {
    for (var i = body.length - 1; i >= 0; i--) {
      if (test(body[i])) return i;
    }
    return -1;
  }

  var modraDo = posledni((b) => b.krok?.stav == StavPolozky.probiha);
  if (modraDo < 0) {
    modraDo = posledni((b) => b.krok?.stav == StavPolozky.hotovo);
  }
  if (modraDo < 0) {
    modraDo = posledni((b) => b.druh == DruhBodu.prijato);
  }
  return (body: body, modraDo: modraDo);
}

/// Úkon na časové ose zakázky.
typedef RadekOsyZakazky = ({
  UkonPlanu ukon,
  StavPruhu stav,
  SkutecnostUkonu skutecnost,
});

/// Časová osa zakázky v panelu plánovače (návrh 15. 12. 2026): všechny
/// úkony zakázky na jedné ose od dne před prvním úkonem (nebo dneškem) do
/// dvou dnů po posledním (nebo dnešku - jen u rozdělané zakázky). Termín
/// dokončení osu prodlouží jen, je-li nejvýš 14 dní od úkonů; vzdálený
/// (často překlep) je jen štítkem na kraji záhlaví, ať se dny nesesypou.
/// Pruhy jako v plánovači ([skutecnostUkonu]), dny stejně široké. Souhrn:
/// termín dokončení, konec plánu s rezervou proti termínu a počty úkonů.
/// Stejně jako na webu (`osaZakazky` v plan/logika.ts).
class OsaZakazky {
  const OsaZakazky({
    required this.od,
    required this.do_,
    required this.termin,
    required this.terminNaOse,
    required this.konecPlanu,
    required this.pocty,
    required this.radky,
  });

  /// Půlnoc prvního dne osy.
  final DateTime od;

  /// Půlnoc po posledním dni osy.
  final DateTime do_;
  final DateTime? termin;

  /// Termín je na ose; jinak jen štítek na kraji záhlaví.
  final bool terminNaOse;

  /// Poslední den plánu (konec posledního úkonu).
  final DateTime konecPlanu;
  final ({int hotovo, int bezi, int ceka}) pocty;
  final List<RadekOsyZakazky> radky;

  /// Dny osy - mřížka, víkendy a popisky v záhlaví.
  List<DateTime> get dny => [
    for (var d = od; d.isBefore(do_); d = DateTime(d.year, d.month, d.day + 1))
      d,
  ];

  /// Dny od konce plánu do termínu; záporné = plán končí po termínu.
  int? get rezerva => termin == null ? null : dnuMezi(konecPlanu, termin!);

  /// Poloha okamžiku na ose (0-1).
  double podil(DateTime t) =>
      (t.difference(od).inMinutes / do_.difference(od).inMinutes).clamp(
        0.0,
        1.0,
      );
}

OsaZakazky? osaZakazky(PolozkaPlanu polozka, DateTime ted) {
  final plan = polozka.plan;
  if (plan == null || plan.ukony.isEmpty) return null;
  final ukony = [...plan.ukony]
    ..sort(
      (a, b) => a.od.compareTo(b.od) != 0
          ? a.od.compareTo(b.od)
          : a.do_.compareTo(b.do_) != 0
          ? a.do_.compareTo(b.do_)
          : a.id.compareTo(b.id),
    );
  final radky = [
    for (final u in ukony)
      (
        ukon: u,
        stav: stavPruhu(polozka, u),
        skutecnost: skutecnostUkonu(polozka, u, ted),
      ),
  ];
  DateTime denZ(DateTime t) => DateTime(t.year, t.month, t.day);
  DateTime posun(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
  DateTime min(DateTime a, DateTime b) => b.isBefore(a) ? b : a;
  DateTime max(DateTime a, DateTime b) => b.isAfter(a) ? b : a;
  final termin = switch (polozka.zakazka?.dueAt) {
    final t? => denZ(t),
    null => null,
  };
  final konecPlanu = denZ(ukony.map((u) => u.do_).reduce(max));
  // Úkony včetně skutečnosti (začal dřív, běží přes plán).
  final prvniUkon = radky
      .map((r) => r.skutecnost.prvniDen)
      .fold(denZ(ukony.first.od), min);
  final posledniUkon = radky
      .map((r) => r.skutecnost.posledniDen)
      .fold(konecPlanu, max);
  final terminNaOse =
      termin != null &&
      !termin.isAfter(posun(posledniUkon, _terminNaOseDni)) &&
      !termin.isBefore(posun(prvniUkon, -_terminNaOseDni));
  var prvni = prvniUkon;
  var posledni = posledniUkon;
  if (polozka.aktivni) {
    prvni = min(prvni, denZ(ted));
    posledni = max(posledni, denZ(ted));
  }
  if (terminNaOse) {
    prvni = min(prvni, termin);
    posledni = max(posledni, termin);
  }
  return OsaZakazky(
    od: posun(prvni, -1),
    do_: posun(posledni, 3),
    termin: termin,
    terminNaOse: terminNaOse,
    konecPlanu: konecPlanu,
    pocty: (
      hotovo: radky.where((r) => r.stav == StavPruhu.hotovo).length,
      bezi: radky.where((r) => r.stav == StavPruhu.probiha).length,
      ceka: radky.where((r) => r.stav == StavPruhu.planovano).length,
    ),
    radky: radky,
  );
}

/// Termín dál od úkonů osu zakázky neprodlouží.
const _terminNaOseDni = 14;

/// Mřížka a popisky osy zakázky podle šířky dne (návrh 15. 12. 2026):
/// od 28 px popisek a linka každý den, od 8 px popisek jen u pondělí
/// (denní linky slabé, týdenní výraznější), pod 8 px jen týdenní linky
/// a popisky po týdnu, dvou týdnech nebo měsících aspoň 56 px od sebe,
/// bez víkendů. Den nikdy užší než 6 px - pak se osa posouvá do stran.
/// Stejně jako na webu (`mrizkaOsy` v plan/logika.ts).
typedef MrizkaOsy = ({
  /// Šířka dne v px.
  double pxDen,

  /// Osa je širší než místo - posouvá se do stran.
  bool posuvna,

  /// Index dne v [OsaZakazky.dny]; `denni` = dvouřádkový popisek dne.
  List<({int i, String text, bool denni})> popisky,

  /// Linky na začátku dne; silná = týdenní (pondělí).
  List<({int i, bool silna})> linky,
  bool vikendy,
});

const minPxDne = 6.0;
const _odstupPopisku = 56.0;
const _zkratkyDnu = ['Po', 'Út', 'St', 'Čt', 'Pá', 'So', 'Ne'];

MrizkaOsy mrizkaOsy(List<DateTime> dny, double sirka) {
  final vypocet = dny.isEmpty ? 0.0 : sirka / dny.length;
  final posuvna = vypocet < minPxDne;
  final pxDen = posuvna ? minPxDne : vypocet;
  bool jePondeli(DateTime d) => d.weekday == DateTime.monday;
  String denMesic(DateTime d) => '${d.day}. ${d.month}.';
  final linky = [
    for (final (i, d) in dny.indexed)
      if (i > 0 && (pxDen >= 8 || jePondeli(d))) (i: i, silna: jePondeli(d)),
  ];
  final popisky = <({int i, String text, bool denni})>[];
  if (pxDen >= 28) {
    for (final (i, d) in dny.indexed) {
      popisky.add((
        i: i,
        text: '${_zkratkyDnu[d.weekday - 1]} ${d.day}.',
        denni: true,
      ));
    }
  } else if (pxDen * 7 >= _odstupPopisku) {
    for (final (i, d) in dny.indexed) {
      if (jePondeli(d)) popisky.add((i: i, text: denMesic(d), denni: false));
    }
  } else if (pxDen * 14 >= _odstupPopisku) {
    var lichy = false;
    for (final (i, d) in dny.indexed) {
      if (!jePondeli(d)) continue;
      if (!lichy) popisky.add((i: i, text: denMesic(d), denni: false));
      lichy = !lichy;
    }
  } else {
    var posledni = -1 << 30;
    for (final (i, d) in dny.indexed) {
      if (d.day != 1 || (i - posledni) * pxDen < _odstupPopisku) continue;
      popisky.add((i: i, text: denMesic(d), denni: false));
      posledni = i;
    }
  }
  return (
    pxDen: pxDen,
    posuvna: posuvna,
    popisky: popisky,
    linky: linky,
    vikendy: pxDen >= 8,
  );
}

/// „30. 12.“, v jiném roce než teď „30. 12. 2027“.
String denMesicRok(DateTime d, DateTime ted) => d.year == ted.year
    ? '${d.day}. ${d.month}.'
    : '${d.day}. ${d.month}. ${d.year}';

/// „bez rezervy“, „rezerva 2 dny“, „3 dny po termínu“.
String textRezervy(int rezerva) => rezerva == 0
    ? 'bez rezervy'
    : rezerva > 0
    ? 'rezerva ${pocetDni(rezerva)}'
    : '${pocetDni(-rezerva)} po termínu';
