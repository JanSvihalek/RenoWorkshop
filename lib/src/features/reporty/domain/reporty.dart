/// Reporty pro vedoucí (`GET /reports/status-durations`) - stejné jako
/// stránka Reporty na webu. Vidí je admin a ten, komu admin povolil
/// Reporty u pořadače.
///
/// Doby stavů: jak dlouho trvá dílenský stav (např. Odvoz do Čestlic) -
/// od zahájení do zahájení dalšího stavu na zakázce, bez dalšího do
/// Dokončit. Kalendářní čas včetně nocí a víkendů; počítá služba.
library;

/// Co se ptá: období `od`–`do` (dny včetně) a případně jeden pořadač.
class DotazReportu {
  const DotazReportu({required this.od, required this.do_, this.poradac});

  /// Posledních [dni] dní do [dnes] včetně.
  factory DotazReportu.poslednich(int dni, {String? poradac, DateTime? dnes}) {
    final d = dnes ?? DateTime.now();
    final konec = DateTime(d.year, d.month, d.day);
    return DotazReportu(
      od: DateTime(konec.year, konec.month, konec.day - (dni - 1)),
      do_: konec,
      poradac: poradac,
    );
  }

  final DateTime od;
  final DateTime do_;

  /// Kód pořadače; `null` = všechny, ke kterým report smí.
  final String? poradac;

  DotazReportu copyWith({
    DateTime? od,
    DateTime? do_,
    String? Function()? poradac,
  }) => DotazReportu(
    od: od ?? this.od,
    do_: do_ ?? this.do_,
    poradac: poradac == null ? this.poradac : poradac(),
  );

  /// Která rychlá volba období to je ([obdobiReportu]); `null` = vlastní.
  int? rychlaVolba({DateTime? dnes}) {
    for (final o in obdobiReportu) {
      final p = DotazReportu.poslednich(o.dni, dnes: dnes);
      if (p.od == od && p.do_ == do_) return o.dni;
    }
    return null;
  }

  /// Parametry do adresy služby; [stav] = kód stavu pro rozkliknutí.
  Map<String, String> parametry({String? stav}) => {
    'from': denProApi(od),
    'to': denProApi(do_),
    'folder': ?poradac,
    'status': ?stav,
  };

  @override
  bool operator ==(Object other) =>
      other is DotazReportu &&
      other.od == od &&
      other.do_ == do_ &&
      other.poradac == poradac;

  @override
  int get hashCode => Object.hash(od, do_, poradac);
}

/// Rychlé volby období - stejné jako na webu.
const obdobiReportu = [
  (dni: 30, popisek: '30 dní'),
  (dni: 90, popisek: '3 měsíce'),
  (dni: 365, popisek: 'Rok'),
];

/// `2026-12-03`
String denProApi(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Doba čitelně: „45 min", „3 h 20 min", „2 d 4 h" - dny kalendářní.
String formatDoby(int? minut) {
  if (minut == null) return '–';
  final m = minut < 0 ? 0 : minut;
  if (m < 60) return '$m min';
  final hodin = m ~/ 60;
  if (hodin < 24) {
    final zbytek = m % 60;
    return zbytek == 0 ? '$hodin h' : '$hodin h $zbytek min';
  }
  final dni = hodin ~/ 24;
  final h = hodin % 24;
  return h == 0 ? '$dni d' : '$dni d $h h';
}

/// Řádek reportu - jeden dílenský stav. Doby v minutách.
class DobaStavu {
  const DobaStavu({
    required this.kod,
    required this.nazev,
    required this.pocet,
    this.probiha = 0,
    this.prumer,
    this.median,
    this.min,
    this.max,
  });

  final String kod;
  final String nazev;

  /// Skončené výskyty - z nich průměr, medián, nejkratší a nejdelší.
  final int pocet;

  /// Výskyty, které pořád běží.
  final int probiha;
  final int? prumer;
  final int? median;
  final int? min;
  final int? max;

  factory DobaStavu.fromJson(Map<String, dynamic> json) => DobaStavu(
    kod: json['code'] as String,
    nazev: json['label'] as String? ?? json['code'] as String,
    pocet: (json['count'] as num?)?.toInt() ?? 0,
    probiha: (json['running'] as num?)?.toInt() ?? 0,
    prumer: (json['avgMinutes'] as num?)?.toInt(),
    median: (json['medianMinutes'] as num?)?.toInt(),
    min: (json['minMinutes'] as num?)?.toInt(),
    max: (json['maxMinutes'] as num?)?.toInt(),
  );
}

/// Čím výskyt stavu skončil.
enum KonecStavu { dalsiStav, dokonceno, probiha }

/// Jeden výskyt stavu na zakázce - rozkliknutý řádek reportu.
class VyskytStavu {
  const VyskytStavu({
    required this.zakazka,
    required this.zahajeno,
    this.spz,
    this.model,
    this.skonceno,
    this.konec = KonecStavu.probiha,
    this.dalsi,
    this.minut,
  });

  final String zakazka;
  final String? spz;
  final String? model;
  final DateTime zahajeno;
  final DateTime? skonceno;
  final KonecStavu konec;

  /// Název stavu, který přišel po něm.
  final String? dalsi;
  final int? minut;

  factory VyskytStavu.fromJson(Map<String, dynamic> json) => VyskytStavu(
    zakazka: json['orderId'] as String,
    spz: json['plate'] as String?,
    model: json['model'] as String?,
    zahajeno: DateTime.parse(json['startedAt'] as String),
    skonceno: DateTime.tryParse(json['endedAt'] as String? ?? ''),
    konec: switch (json['endedBy']) {
      'next' => KonecStavu.dalsiStav,
      'done' => KonecStavu.dokonceno,
      _ => KonecStavu.probiha,
    },
    dalsi: json['nextLabel'] as String?,
    minut: (json['minutes'] as num?)?.toInt(),
  );
}

class ReportDobStavu {
  const ReportDobStavu({
    required this.od,
    required this.do_,
    required this.stavy,
    this.poradace = const [],
    this.vyskyty = const [],
  });

  final DateTime od;
  final DateTime do_;

  /// Pořadače, jejichž reporty smí vidět: (kód, název).
  final List<({String kod, String nazev})> poradace;
  final List<DobaStavu> stavy;

  /// Jen při dotazu na jeden stav.
  final List<VyskytStavu> vyskyty;

  /// Nejdelší průměr - k němu se měří pruhy.
  int get maxPrumer =>
      stavy.fold(0, (m, s) => (s.prumer ?? 0) > m ? s.prumer! : m);

  factory ReportDobStavu.fromJson(Map<String, dynamic> json) => ReportDobStavu(
    od: DateTime.parse(json['from'] as String),
    do_: DateTime.parse(json['to'] as String),
    poradace: [
      for (final p in json['folders'] as List<dynamic>? ?? const [])
        if (p case {'code': final String kod})
          (kod: kod, nazev: p['label'] as String? ?? kod),
    ],
    stavy: [
      for (final s in json['statuses'] as List<dynamic>? ?? const [])
        DobaStavu.fromJson(s as Map<String, dynamic>),
    ],
    vyskyty: [
      for (final v in json['cases'] as List<dynamic>? ?? const [])
        VyskytStavu.fromJson(v as Map<String, dynamic>),
    ],
  );
}

/// Reporty obsluhuje tatáž služba jako zakázky.
abstract interface class ReportyDataSource {
  /// Doby stavů; s [stav] navíc jednotlivé výskyty toho stavu.
  Future<ReportDobStavu> nactiDobyStavu(DotazReportu dotaz, {String? stav});
}
