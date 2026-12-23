import 'dart:math' as math;

import '../../orders/domain/entities/plan_klempirny.dart';
import 'prehled_planu.dart';

/// Denní plán dílny: kdo na čem v daný den pracuje. Mistr přiřazuje zakázky
/// (nebo jejich úkoly) lidem dílen na půlhodiny pracovní doby. Stejná
/// pravidla jako web (`denni-plan/logika.ts`) a TV na dílně.
///
/// Časy jsou minuty od půlnoci (480 = 8:00), jako v API.

/// Část dne od-do v minutách.
typedef Usek = ({int od, int do_});

/// Pracovní doba a krok plánování.
class HodinyDne {
  const HodinyDne({this.od = 480, this.do_ = 1080, this.krok = 30});

  final int od;
  final int do_;
  final int krok;

  int get delka => do_ - od;

  /// Začátky políček: 8:00, 8:30 … 17:30.
  List<int> get policka => [for (var m = od; m < do_; m += krok) m];

  /// Celé hodiny do záhlaví: 8:00, 9:00 … 17:00.
  List<int> get celeHodiny => [
    for (var m = (od / 60).ceil() * 60; m < do_; m += 60) m,
  ];

  factory HodinyDne.fromJson(Map<String, dynamic> json) => HodinyDne(
    od: json['from'] as int,
    do_: json['to'] as int,
    krok: json['step'] as int,
  );
}

/// Člověk z dílny pobočky - řádek denního plánu.
class ClovekDne {
  const ClovekDne({
    required this.id,
    this.jmeno,
    required this.kratce,
    required this.inicialy,
    required this.dilna,
    this.nepritomen = false,
  });

  final int id;
  final String? jmeno;

  /// „Novák P.“
  final String kratce;
  final String inicialy;
  final Dilna dilna;
  final bool nepritomen;

  factory ClovekDne.fromJson(Map<String, dynamic> json) => ClovekDne(
    id: json['id'] as int,
    jmeno: json['name'] as String?,
    kratce: json['short'] as String? ?? '?',
    inicialy: json['initials'] as String? ?? '?',
    dilna: Dilna.zKodu(json['workshop'] as String?) ?? Dilna.klempirna,
    nepritomen: json['absent'] == true,
  );
}

enum StavUkolu {
  planovano,
  probiha,
  hotovo;

  static StavUkolu zKodu(Object? kod) => switch (kod) {
    'in_progress' => probiha,
    'done' => hotovo,
    _ => planovano,
  };
}

/// Skutečný průběh úkolu ze Zahájit/Dokončit.
class PrubehUkolu {
  const PrubehUkolu({required this.stav, this.zahajeno, this.dokonceno});

  final StavUkolu stav;
  final DateTime? zahajeno;
  final DateTime? dokonceno;

  factory PrubehUkolu.fromJson(Map<String, dynamic> json) => PrubehUkolu(
    stav: StavUkolu.zKodu(json['status']),
    zahajeno: DateTime.tryParse(json['startedAt'] as String? ?? ''),
    dokonceno: DateTime.tryParse(json['finishedAt'] as String? ?? ''),
  );
}

enum DruhUkolu {
  /// Úkon plánovače klempírny.
  ukon('Úkon plánovače'),

  /// Závada z Heliosu.
  zavada('Závada');

  const DruhUkolu(this.popisek);

  final String popisek;
}

typedef UkolPrace = ({DruhUkolu druh, int id, String nazev});

/// Zakázka přiřazená člověku na část dne - blok v plánu.
class PraceDne {
  const PraceDne({
    required this.id,
    required this.zakazkaId,
    required this.clovekId,
    required this.od,
    required this.do_,
    this.poznamka = '',
    this.spz,
    this.model,
    this.kdo,
    this.ukol,
    this.prubeh,
  });

  final int id;
  final String zakazkaId;
  final int clovekId;
  final int od;
  final int do_;
  final String poznamka;
  final String? spz;
  final String? model;

  /// Kdo práci naplánoval.
  final String? kdo;

  /// `null` = celá zakázka.
  final UkolPrace? ukol;

  /// Jen u úkolu - celá zakázka nemá čím se zahájit.
  final PrubehUkolu? prubeh;

  Usek get usek => (od: od, do_: do_);

  String get oznaceni => spz == null || spz!.isEmpty ? 'Bez SPZ' : spz!;

  /// Úkol a poznámka mistra do bloku.
  String get popis =>
      [?ukol?.nazev, if (poznamka.isNotEmpty) poznamka].join(' · ');

  factory PraceDne.fromJson(Map<String, dynamic> json) => PraceDne(
    id: json['id'] as int,
    zakazkaId: json['orderId'] as String,
    clovekId: json['personId'] as int,
    od: json['from'] as int,
    do_: json['to'] as int,
    poznamka: json['note'] as String? ?? '',
    spz: json['licensePlate'] as String?,
    model: json['model'] as String?,
    kdo: json['by'] as String?,
    ukol: switch (json['task']) {
      {'kind': final kind, 'id': final int id, 'label': final String nazev} => (
        druh: kind == 'planner' ? DruhUkolu.ukon : DruhUkolu.zavada,
        id: id,
        nazev: nazev,
      ),
      _ => null,
    },
    prubeh: switch (json['state']) {
      final Map<String, dynamic> stav => PrubehUkolu.fromJson(stav),
      _ => null,
    },
  );
}

/// `GET /day-plan` - jeden den jedné pobočky.
class DenniPlan {
  const DenniPlan({
    required this.den,
    required this.dnes,
    required this.pobocka,
    this.hodiny = const HodinyDne(),
    this.lide = const [],
    this.prace = const [],
    this.pobocky = const [],
    this.smiPlanovat = false,
  });

  final DateTime den;

  /// Dnešek podle služby.
  final DateTime dnes;
  final PobockaPlanu pobocka;
  final HodinyDne hodiny;

  /// V pořadí dílen (klempírna, mechanická, lakovna).
  final List<ClovekDne> lide;
  final List<PraceDne> prace;

  /// Pobočky, jejichž denní plán přihlášený vidí.
  final List<PobockaPlanu> pobocky;
  final bool smiPlanovat;

  bool get jeDnes => den == dnes;

  /// Práce jednoho člověka podle začátku.
  List<PraceDne> praceCloveka(int id) => [
    for (final p in prace)
      if (p.clovekId == id) p,
  ]..sort((a, b) => a.od.compareTo(b.od));

  /// Lidé po dílnách v pořadí ze služby.
  List<(Dilna, List<ClovekDne>)> get poDilnach {
    final skupiny = <(Dilna, List<ClovekDne>)>[];
    for (final c in lide) {
      if (skupiny.lastOrNull case (
        final dilna,
        final lide,
      ) when dilna == c.dilna) {
        lide.add(c);
      } else {
        skupiny.add((c.dilna, [c]));
      }
    }
    return skupiny;
  }

  factory DenniPlan.fromJson(Map<String, dynamic> json) {
    PobockaPlanu pobocka(Map<String, dynamic> p) => PobockaPlanu(
      kod: p['code'] as String,
      nazev: p['label'] as String? ?? '',
    );
    return DenniPlan(
      den: DateTime.parse(json['date'] as String),
      dnes: DateTime.parse(json['today'] as String),
      pobocka: pobocka(json['branch'] as Map<String, dynamic>),
      hodiny: HodinyDne.fromJson(json['hours'] as Map<String, dynamic>),
      lide: [
        for (final c in json['people'] as List<dynamic>? ?? const [])
          ClovekDne.fromJson(c as Map<String, dynamic>),
      ],
      prace: [
        for (final p in json['assignments'] as List<dynamic>? ?? const [])
          PraceDne.fromJson(p as Map<String, dynamic>),
      ],
      pobocky: [
        for (final p in json['branches'] as List<dynamic>? ?? const [])
          pobocka(p as Map<String, dynamic>),
      ],
      smiPlanovat: json['canEdit'] == true,
    );
  }
}

/// Úkol zakázky, který jde přiřadit místo celé zakázky.
class UkolKPrirazeni {
  const UkolKPrirazeni({
    required this.druh,
    required this.id,
    required this.nazev,
    this.stav = StavUkolu.planovano,
    this.dilna,
    this.aw,
    this.od,
    this.do_,
  });

  final DruhUkolu druh;
  final int id;
  final String nazev;
  final StavUkolu stav;

  /// Jen u úkonu plánovače: dílna, délka v AW a dny v plánovači.
  final Dilna? dilna;
  final int? aw;
  final DateTime? od;
  final DateTime? do_;

  /// Je úkon v plánovači na jiný den? U závady vždy ne.
  bool jindyNez(DateTime den) =>
      od != null && do_ != null && (den.isBefore(od!) || den.isAfter(do_!));

  @override
  bool operator ==(Object other) =>
      other is UkolKPrirazeni && other.druh == druh && other.id == id;

  @override
  int get hashCode => Object.hash(druh, id);

  factory UkolKPrirazeni.ukonZJson(Map<String, dynamic> json) => UkolKPrirazeni(
    druh: DruhUkolu.ukon,
    id: json['id'] as int,
    nazev: json['label'] as String? ?? 'Úkon plánovače',
    stav: StavUkolu.zKodu(json['status']),
    dilna: Dilna.zKodu(json['workshop'] as String?),
    aw: (json['aw'] as num?)?.toInt(),
    od: DateTime.tryParse(json['from'] as String? ?? ''),
    do_: DateTime.tryParse(json['to'] as String? ?? ''),
  );

  factory UkolKPrirazeni.zavadaZJson(Map<String, dynamic> json) =>
      UkolKPrirazeni(
        druh: DruhUkolu.zavada,
        id: json['id'] as int,
        nazev: json['label'] as String? ?? 'Závada',
        stav: StavUkolu.zKodu(json['status']),
      );
}

/// `GET /day-plan/orders` - zakázka plánovače, kterou jde přiřadit.
class ZakazkaKPrirazeni {
  const ZakazkaKPrirazeni({
    required this.id,
    this.spz,
    this.model,
    this.zakaznik,
    this.termin,
    this.ukoly = const [],
  });

  final String id;
  final String? spz;
  final String? model;
  final String? zakaznik;
  final DateTime? termin;

  /// Úkony plánovače, za nimi závady.
  final List<UkolKPrirazeni> ukoly;

  String get oznaceni => spz == null || spz!.isEmpty ? 'Bez SPZ' : spz!;

  /// Úkony plánované na [den] napřed, jinak pořadí ze služby.
  List<UkolKPrirazeni> ukolyProDen(DateTime den) => [
    for (final u in ukoly)
      if (u.druh == DruhUkolu.ukon && !u.jindyNez(den)) u,
    for (final u in ukoly)
      if (u.druh == DruhUkolu.ukon && u.jindyNez(den)) u,
    for (final u in ukoly)
      if (u.druh == DruhUkolu.zavada) u,
  ];

  factory ZakazkaKPrirazeni.fromJson(Map<String, dynamic> json) =>
      ZakazkaKPrirazeni(
        id: json['orderId'] as String,
        spz: json['licensePlate'] as String?,
        model: json['model'] as String?,
        zakaznik: json['customer'] as String?,
        termin: DateTime.tryParse(json['dueDate'] as String? ?? ''),
        ukoly: [
          for (final u in json['plannerTasks'] as List<dynamic>? ?? const [])
            UkolKPrirazeni.ukonZJson(u as Map<String, dynamic>),
          for (final z in json['defects'] as List<dynamic>? ?? const [])
            UkolKPrirazeni.zavadaZJson(z as Map<String, dynamic>),
        ],
      );
}

/// Kdo, kdy a poznámka - společné pro nové přiřazení i úpravu.
class VstupPrace {
  const VstupPrace({
    required this.clovekId,
    required this.od,
    required this.do_,
    this.poznamka = '',
  });

  final int clovekId;
  final int od;
  final int do_;
  final String poznamka;

  Map<String, Object?> toJson() => {
    'personId': clovekId,
    'from': casText(od),
    'to': casText(do_),
    'note': poznamka,
  };
}

/// 480 -> „8:00“
String casText(int minuty) =>
    '${minuty ~/ 60}:${(minuty % 60).toString().padLeft(2, '0')}';

/// „32 min“, „1 h 15 min“, „2 h“
String delkaText(int minuty) {
  final h = minuty ~/ 60;
  final m = minuty % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

/// Kam blok položit od [od]: délka zůstane, na konci dne se posune dřív.
Usek polozeni(int od, int delka, HodinyDne hodiny) {
  final d = delka.clamp(hodiny.krok, hodiny.delka);
  final zacatek = od.clamp(hodiny.od, hodiny.do_ - d);
  return (od: zacatek, do_: zacatek + d);
}

/// Práce, se kterou by se [nove] překrývalo. Služba to hlídá taky.
PraceDne? prekryva(List<PraceDne> prace, Usek nove, {int? ignorovat}) => prace
    .where((p) => p.id != ignorovat && p.od < nove.do_ && nove.od < p.do_)
    .firstOrNull;

/// Délka nového bloku: úkon plánovače podle AW (1 AW = 5 min) nahoru na
/// celý krok, jinak hodina.
int vychoziDelka(UkolKPrirazeni? ukol, HodinyDne hodiny) {
  final aw = ukol?.aw;
  if (aw == null || aw <= 0) return 60;
  final minut = (aw * 5 / hodiny.krok).ceil() * hodiny.krok;
  return minut.clamp(hodiny.krok, hodiny.delka);
}

/// Pod jménem: „nepřítomen“, „volno 10 h“, „3 zakázky · volno 2 h“.
String popisCloveka(ClovekDne clovek, List<PraceDne> prace, HodinyDne hodiny) {
  if (clovek.nepritomen) return 'nepřítomen';
  final obsazeno = prace.fold(
    0,
    (soucet, p) =>
        soucet +
        math.max(0, math.min(p.do_, hodiny.do_) - math.max(p.od, hodiny.od)),
  );
  final volno = math.max(0, hodiny.delka - obsazeno);
  final zakazek = {for (final p in prace) p.zakazkaId}.length;
  return [
    if (zakazek > 0)
      switch (zakazek) {
        1 => '1 zakázka',
        < 5 => '$zakazek zakázky',
        _ => '$zakazek zakázek',
      },
    if (volno > 0 || zakazek == 0) 'volno ${hodinyText(volno / 60)} h',
  ].join(' · ');
}

/// Jak blok vypadá: barva podle stavu úkolu a případné zpoždění.
class StavBloku {
  const StavBloku({required this.stav, this.text, this.zpozdeni});

  final StavUkolu stav;

  /// „hotovo v 10:22“, „probíhá od 9:35“
  final String? text;

  /// Práce běží přes plánovaný konec, nebo ještě nezačala.
  final ({String text, String kratce})? zpozdeni;

  /// Měla začít a nezačala - šrafa od začátku bloku do teď.
  bool get nezahajeno => stav == StavUkolu.planovano && zpozdeni != null;
}

/// Stav bloku podle Zahájit/Dokončit. [ted] = minuty od půlnoci, jen když
/// je zobrazený dnešek - zpoždění se jindy nepočítá.
StavBloku stavBloku(PraceDne p, int? ted) {
  String v(DateTime d) => casText(d.hour * 60 + d.minute);
  final prubeh = p.prubeh;
  if (prubeh == null) return const StavBloku(stav: StavUkolu.planovano);
  switch (prubeh.stav) {
    case StavUkolu.hotovo:
      return StavBloku(
        stav: StavUkolu.hotovo,
        text: switch (prubeh.dokonceno) {
          final d? => 'hotovo v ${v(d)}',
          null => 'hotovo',
        },
      );
    case StavUkolu.probiha:
      final pres = ted == null ? 0 : ted - p.do_;
      return StavBloku(
        stav: StavUkolu.probiha,
        text: switch (prubeh.zahajeno) {
          final d? => 'probíhá od ${v(d)}',
          null => 'probíhá',
        },
        zpozdeni: pres > 0
            ? (
                text: 'přes plán +${delkaText(pres)}',
                kratce: '+${delkaText(pres)}',
              )
            : null,
      );
    case StavUkolu.planovano:
      final pozde = ted == null ? 0 : ted - p.od;
      return StavBloku(
        stav: StavUkolu.planovano,
        zpozdeni: pozde > 0
            ? (text: 'nezahájeno · ${delkaText(pozde)}', kratce: 'nezahájeno')
            : null,
      );
  }
}

const _diakritika = 'áäčďéěëíňóöřšťúůüýž';
const _bezDiakritiky = 'aacdeeeinoorstuuuyz';

String _proHledani(String text) => String.fromCharCodes(
  text.toLowerCase().runes.where((r) => r != 0x20).map((r) {
    final i = _diakritika.indexOf(String.fromCharCode(r));
    return i < 0 ? r : _bezDiakritiky.codeUnitAt(i);
  }),
);

/// Zakázky podle SPZ, čísla, modelu a zákazníka - bez ohledu na diakritiku,
/// velikost písmen a mezery.
List<ZakazkaKPrirazeni> hledejZakazky(
  List<ZakazkaKPrirazeni> zakazky,
  String hledani,
) {
  final dotaz = _proHledani(hledani);
  if (dotaz.isEmpty) return zakazky;
  return [
    for (final z in zakazky)
      if (_proHledani(
        [z.id, ?z.spz, ?z.model, ?z.zakaznik].join('|'),
      ).contains(dotaz))
        z,
  ];
}
