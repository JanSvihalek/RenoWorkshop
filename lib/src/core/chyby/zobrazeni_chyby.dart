/// Formátovaná hláška u chyby ze služby (`error.display`, od 15. 12. 2026).
///
/// Služba vedle obyčejného `message` posílá nadpis, tón (barva z palety),
/// jméno ikony a text s odřádkováním a tučnou částí (`**takhle**`). Starší
/// verze aplikace `display` neznají a ukážou `message`. Vykresluje
/// `HlaskaChyby` (core/widgets/hlaska_chyby.dart).
library;

/// Barva hlášky z palety aplikace. Neznámý tón ze služby = [danger].
enum TonChyby {
  danger,
  warning,
  info;

  static TonChyby zNazvu(Object? nazev) => switch (nazev) {
    'warning' => warning,
    'info' => info,
    _ => danger,
  };
}

class ZobrazeniChyby {
  const ZobrazeniChyby({
    required this.ton,
    required this.text,
    this.ikona,
    this.nadpis,
  });

  final TonChyby ton;

  /// Jméno ikony ze služby (`update`, `warning`, `error`, `info`, `lock`);
  /// neznámé nebo chybějící nahradí ikona podle tónu.
  final String? ikona;

  final String? nadpis;

  /// Odřádkování `\n`, tučně `**takhle**` - viz [castiTextu].
  final String text;

  /// Z JSON služby; bez textu nebo v jiném tvaru `null` - pak se ukáže
  /// obyčejné `message`.
  static ZobrazeniChyby? zJson(Object? json) {
    if (json is! Map) return null;
    final text = json['text'];
    if (text is! String || text.trim().isEmpty) return null;
    final ikona = json['icon'];
    final nadpis = json['title'];
    return ZobrazeniChyby(
      ton: TonChyby.zNazvu(json['tone']),
      text: text,
      ikona: ikona is String && ikona.isNotEmpty ? ikona : null,
      nadpis: nadpis is String && nadpis.trim().isNotEmpty ? nadpis : null,
    );
  }
}

/// Části textu: liché úseky mezi `**` jsou tučně. Neuzavřené `**` se
/// neformátuje - hvězdičky se jen vynechají, ať text zůstane čitelný.
List<({String text, bool tucne})> castiTextu(String text) {
  final useky = text.split('**');
  if (useky.length.isEven) {
    return [(text: text.replaceAll('**', ''), tucne: false)];
  }
  return [
    for (var i = 0; i < useky.length; i++)
      if (useky[i].isNotEmpty) (text: useky[i], tucne: i.isOdd),
  ];
}
