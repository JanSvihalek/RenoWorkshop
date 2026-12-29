import 'package:flutter/material.dart';

/// Kategorie fotodokumentace zakázky.
///
/// Klíč se posílá na server a určuje podsložku ve sdílené složce
/// (`Foto-doc\<pobočka>\<zakázka>\<kategorie>`). Pořadí je pořadí karet
/// na obrazovce - odpovídá tomu, jak se vůz při příjmu obchází.
enum KategorieFotky {
  exterier('exterier', 'Exteriér (dokola vozu)', Icons.directions_car_rounded),
  poskozeni('poskozeni', 'Zjištěná poškození', Icons.car_crash_rounded),
  kola('kola', 'Disky a kola', Icons.tire_repair_rounded),
  stk('stk', 'Nálepka STK', Icons.event_available_rounded),
  interier('interier', 'Interiér vozu', Icons.airline_seat_recline_normal),
  tachometr('tachometr', 'Tachometr a přístrojová deska', Icons.speed_rounded),
  vin('vin', 'VIN kód', Icons.pin_rounded),
  // Všechny doklady v jedné sekci: OP, ŘP, technický průkaz, plná moc,
  // devinkulace, záznam o nehodě, protokol policie. Sekce pro každý doklad
  // by příjem zbytečně natáhla.
  doklady(
    'doklady',
    'Doklady (OP, ŘP, TP, plná moc, nehoda)',
    Icons.badge_outlined,
  ),
  // Kde vůz stojí - fotí se u zápisu dílenského stavu, ať se na velkém
  // parkovišti pozná, kde přesně je.
  umisteni('umisteni', 'Umístění vozu', Icons.place_outlined),
  // Ikona složky: kromě fotek sem patří PDF a všechno ze složky zakázky,
  // co neleží v ostatních kategoriích.
  ostatni('ostatni', 'Ostatní dokumentace', Icons.folder_rounded);

  const KategorieFotky(this.klic, this.nazev, this.ikona);

  /// Klíč pro API.
  final String klic;
  final String nazev;
  final IconData ikona;

  /// Název bez upřesnění v závorce - do souhrnu v detailu zakázky.
  String get kratkyNazev => nazev.split(' (').first;

  static KategorieFotky? zKlice(String? klic) {
    for (final kategorie in values) {
      if (kategorie.klic == klic) return kategorie;
    }
    return null;
  }
}

/// „1 fotka", „3 fotky", „5 fotek".
String pocetFotek(int pocet) => switch (pocet) {
  1 => '1 fotka',
  >= 2 && <= 4 => '$pocet fotky',
  _ => '$pocet fotek',
};

/// „1 video", „3 videa", „5 videí".
String pocetVidei(int pocet) => switch (pocet) {
  1 => '1 video',
  >= 2 && <= 4 => '$pocet videa',
  _ => '$pocet videí',
};

/// „5 fotek a 1 video", „2 videa", „3 fotky". Na webu `pocetFotekAVidei`
/// v zakazky/video.tsx.
String pocetFotekAVidei(int fotek, int videi) => [
  if (fotek > 0 || videi == 0) pocetFotek(fotek),
  if (videi > 0) pocetVidei(videi),
].join(' a ');

/// Kolik místa snímky zaberou: „asi 15 MB". Schválně zhruba - před
/// zmenšením fotky se přesná velikost neví.
String pribliznaVelikost(int bajtu) {
  final mb = bajtu / (1024 * 1024);
  if (mb >= 9.5) return 'asi ${mb.round()} MB';
  final desetiny = (mb * 10).round().clamp(1, 95);
  return 'asi ${desetiny ~/ 10},${desetiny % 10} MB'.replaceFirst(',0 ', ' ');
}

/// Fotka nebo video nahrané k zakázce.
@immutable
class Fotka {
  const Fotka({
    required this.id,
    required this.kategorie,
    required this.nahranoAt,
    this.nahralKdo,
    this.jeVideo = false,
    this.delka,
  });

  final String id;
  final KategorieFotky kategorie;
  final DateTime nahranoAt;
  final String? nahralKdo;

  /// Video nemá náhled a přehrává se odkazem, ne stažením.
  final bool jeVideo;

  /// Délka videa; `null`, když ji služba nezjistila.
  final Duration? delka;

  /// Z odpovědi API. Neznámá kategorie (novější server) spadne do Ostatní,
  /// ať fotka nezmizí.
  factory Fotka.fromJson(Map<String, dynamic> json) => Fotka(
    id: json['id'] as String,
    kategorie:
        KategorieFotky.zKlice(json['category'] as String?) ??
        KategorieFotky.ostatni,
    nahranoAt:
        DateTime.tryParse(json['uploadedAt'] as String? ?? '') ??
        DateTime.now(),
    nahralKdo: json['uploadedBy'] as String?,
    jeVideo: json['type'] == 'video',
    delka: switch (json['duration']) {
      final num vterin => Duration(seconds: vterin.round()),
      _ => null,
    },
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Fotka && other.id == id);

  @override
  int get hashCode => id.hashCode;
}

extension PocetNahranych on Iterable<Fotka> {
  /// „5 fotek a 1 video".
  String get popisPoctu {
    final videi = where((f) => f.jeVideo).length;
    return pocetFotekAVidei(length - videi, videi);
  }
}
