import 'package:shared_preferences/shared_preferences.dart';

import '../domain/entities/nastaveni.dart';

/// Kam se ukládá nastavení aplikace.
///
/// Rozhraní zvlášť od implementace proto, aby šlo v testech použít paměť
/// místo úložiště telefonu.
abstract interface class NastaveniUloziste {
  Nastaveni nacti();

  Future<void> uloz(Nastaveni nastaveni);
}

/// Nastavení v úložišti telefonu.
///
/// Čte se **synchronně** z už načtené instance: téma musí být známé dřív,
/// než se vykreslí první obrazovka, jinak by appka blikla ze světlé do
/// tmavé. Načtení proto proběhne při startu v `main()`.
class SharedPreferencesNastaveni implements NastaveniUloziste {
  const SharedPreferencesNastaveni(this._prefs);

  final SharedPreferences _prefs;

  static const _klicVzhled = 'nastaveni.vzhled';
  static const _klicSpoust = 'nastaveni.spoust';
  // Starší verze měly ve výběru jednu hodnotu pod těmito klíči. Čtou se,
  // dokud nejsou uložené nové seznamy, a při uložení se smažou.
  static const _klicPobocka = 'nastaveni.vychoziPobocka';
  static const _klicStavHelios = 'nastaveni.vychoziStavHelios';
  static const _klicUtvar = 'nastaveni.vychoziUtvar';
  static const _klicPoradac = 'nastaveni.vychoziPoradac';
  static const _klicZodpovida = 'nastaveni.vychoziZodpovida';
  static const _klicZpracovatel = 'nastaveni.vychoziZpracovatel';
  static const _klicZpracovatelJmeno = 'nastaveni.vychoziZpracovatelJmeno';

  static const _klicPobocky = 'nastaveni.vychoziPobocky';
  static const _klicStavyHelios = 'nastaveni.vychoziStavyHelios';
  static const _klicUtvary = 'nastaveni.vychoziUtvary';
  static const _klicPoradace = 'nastaveni.vychoziPoradace';
  static const _klicZodpovedni = 'nastaveni.vychoziZodpovedni';
  static const _klicZpracovatele = 'nastaveni.vychoziZpracovatele';
  static const _klicSkupiny = 'nastaveni.vychoziSkupiny';
  static const _klicJmenaZpracovatelu = 'nastaveni.jmenaZpracovatelu';
  static const _klicPoradiSloupcu = 'nastaveni.poradiSloupcu';
  static const _klicSirkySloupcu = 'nastaveni.sirkySloupcu';
  static const _klicSkryteSloupce = 'nastaveni.skryteSloupce';
  static const _klicSlozkaFotek = 'nastaveni.slozkaFotek';
  static const _klicUkladatDoZarizeni = 'nastaveni.ukladatFotkyDoZarizeni';
  static const _klicZobrazeni = 'nastaveni.zobrazeniZakazek';
  static const _klicSamoRozpoznatSpz = 'nastaveni.samoRozpoznatSpz';
  static const _klicUkazkovaData = 'nastaveni.ukazkovaData';
  static const _klicSkrytUdaje = 'nastaveni.skrytUdaje';
  static const _klicRazeni = 'nastaveni.razeniTabulky';
  static const _klicRozsahZmen = 'nastaveni.rozsahZmen';
  // Dřív `nastaveni.novyDetail` - ukládalo se false i bez volby, takže se
  // od 4. 12. 2026 (nový detail výchozí) nečte; drží se jen volba původního.
  static const _klicStaryNovyDetail = 'nastaveni.novyDetail';
  static const _klicPuvodniDetail = 'nastaveni.puvodniDetail';

  @override
  Nastaveni nacti() {
    return Nastaveni(
      vzhled: RezimVzhledu.zNazvu(_prefs.getString(_klicVzhled)),
      spoust: UmisteniSpouste.zNazvu(_prefs.getString(_klicSpoust)),
      vychoziPobocky: _seznam(_klicPobocky, _klicPobocka),
      vychoziStavyHelios: _seznam(_klicStavyHelios, _klicStavHelios),
      vychoziUtvary: _seznam(_klicUtvary, _klicUtvar),
      vychoziPoradace: _seznam(_klicPoradace, _klicPoradac),
      vychoziZodpovedni: _seznam(_klicZodpovedni, _klicZodpovida),
      vychoziZpracovatele: _zpracovatele(),
      vychoziSkupiny: _prefs.getStringList(_klicSkupiny) ?? const [],
      jmenaZpracovatelu: _jmenaZpracovatelu(),
      sloupce: NastaveniSloupcu(
        poradi: _prefs.getStringList(_klicPoradiSloupcu) ?? const [],
        skryte: _prefs.getStringList(_klicSkryteSloupce) ?? const [],
        sirky: _sirkySloupcu(),
      ),
      slozkaFotek: _prazdneJakoNull(_prefs.getString(_klicSlozkaFotek)),
      ukladatFotkyDoZarizeni: _prefs.getBool(_klicUkladatDoZarizeni) ?? false,
      samoRozpoznatSpz: _prefs.getBool(_klicSamoRozpoznatSpz) ?? false,
      rozsahZmen: RozsahZmen.z(_prefs.getString(_klicRozsahZmen)),
      novyDetail: !(_prefs.getBool(_klicPuvodniDetail) ?? false),
      zobrazeniZakazek: ZobrazeniZakazek.zNazvu(
        _prefs.getString(_klicZobrazeni),
      ),
      skrytUdaje: _prefs.getBool(_klicSkrytUdaje) ?? false,
      ukazkovaData: _prefs.getBool(_klicUkazkovaData) ?? false,
      razeniTabulky: _razeni(),
    );
  }

  /// „spz|asc" / „spz|desc", jinak bez řazení.
  RazeniTabulky? _razeni() {
    final [klic, smer] = switch (_prefs.getString(_klicRazeni)?.split('|')) {
      [final k, final s] when k.isNotEmpty => [k, s],
      _ => ['', ''],
    };
    return klic.isEmpty ? null : RazeniTabulky(klic, sestupne: smer == 'desc');
  }

  @override
  Future<void> uloz(Nastaveni nastaveni) async {
    await _prefs.setString(_klicVzhled, nastaveni.vzhled.name);
    await _prefs.setString(_klicSpoust, nastaveni.spoust.name);
    for (final stary in [
      _klicPobocka,
      _klicStavHelios,
      _klicUtvar,
      _klicPoradac,
      _klicZodpovida,
      _klicZpracovatel,
      _klicZpracovatelJmeno,
    ]) {
      await _prefs.remove(stary);
    }
    await _prefs.setStringList(_klicPobocky, nastaveni.vychoziPobocky);
    await _prefs.setStringList(_klicStavyHelios, nastaveni.vychoziStavyHelios);
    await _prefs.setStringList(_klicUtvary, nastaveni.vychoziUtvary);
    await _prefs.setStringList(_klicPoradace, nastaveni.vychoziPoradace);
    await _prefs.setStringList(_klicZodpovedni, nastaveni.vychoziZodpovedni);
    await _prefs.setStringList(_klicSkupiny, nastaveni.vychoziSkupiny);
    await _prefs.setStringList(_klicZpracovatele, [
      for (final id in nastaveni.vychoziZpracovatele) '$id',
    ]);
    await _prefs.setStringList(_klicJmenaZpracovatelu, [
      for (final MapEntry(:key, :value) in nastaveni.jmenaZpracovatelu.entries)
        '$key|$value',
    ]);
    await _prefs.setStringList(_klicPoradiSloupcu, nastaveni.sloupce.poradi);
    await _prefs.setStringList(_klicSkryteSloupce, nastaveni.sloupce.skryte);
    await _prefs.setStringList(_klicSirkySloupcu, [
      for (final MapEntry(:key, :value) in nastaveni.sloupce.sirky.entries)
        '$key|$value',
    ]);
    await _ulozNeboSmaz(_klicSlozkaFotek, nastaveni.slozkaFotek);
    await _prefs.setBool(
      _klicUkladatDoZarizeni,
      nastaveni.ukladatFotkyDoZarizeni,
    );
    await _prefs.setString(_klicZobrazeni, nastaveni.zobrazeniZakazek.name);
    await _prefs.setString(_klicRozsahZmen, nastaveni.rozsahZmen.naUctu);
    await _prefs.setBool(_klicPuvodniDetail, !nastaveni.novyDetail);
    await _prefs.remove(_klicStaryNovyDetail);
    await _prefs.setBool(_klicSamoRozpoznatSpz, nastaveni.samoRozpoznatSpz);
    await _prefs.setBool(_klicSkrytUdaje, nastaveni.skrytUdaje);
    await _prefs.setBool(_klicUkazkovaData, nastaveni.ukazkovaData);
    final razeni = nastaveni.razeniTabulky;
    await _ulozNeboSmaz(
      _klicRazeni,
      razeni == null
          ? null
          : '${razeni.klic}|${razeni.sestupne ? 'desc' : 'asc'}',
    );
  }

  Future<void> _ulozNeboSmaz(String klic, String? hodnota) {
    // Prázdný řetězec by se při čtení tvářil jako vybraná pobočka.
    return hodnota == null || hodnota.isEmpty
        ? _prefs.remove(klic)
        : _prefs.setString(klic, hodnota);
  }

  /// Seznam z nového klíče, jinak jedna hodnota ze staré verze.
  List<String> _seznam(String klic, String staryKlic) {
    final seznam = _prefs.getStringList(klic);
    if (seznam != null) return seznam;
    final stara = _prazdneJakoNull(_prefs.getString(staryKlic));
    return stara == null ? const [] : [stara];
  }

  List<int> _zpracovatele() {
    final seznam = _prefs.getStringList(_klicZpracovatele);
    if (seznam != null) return [...seznam.map(int.tryParse).nonNulls];
    final stary = _prefs.getInt(_klicZpracovatel);
    return stary == null ? const [] : [stary];
  }

  Map<int, String> _jmenaZpracovatelu() {
    final seznam = _prefs.getStringList(_klicJmenaZpracovatelu);
    if (seznam == null) {
      final id = _prefs.getInt(_klicZpracovatel);
      final jmeno = _prazdneJakoNull(_prefs.getString(_klicZpracovatelJmeno));
      return id == null || jmeno == null ? const {} : {id: jmeno};
    }
    return {
      for (final radek in seznam)
        if (radek.indexOf('|') case final i when i > 0)
          ?int.tryParse(radek.substring(0, i)): radek.substring(i + 1),
    };
  }

  /// „model|240" → {model: 240}; pokažené řádky se přeskočí.
  Map<String, int> _sirkySloupcu() => {
    for (final radek
        in _prefs.getStringList(_klicSirkySloupcu) ?? const <String>[])
      if (radek.lastIndexOf('|') case final i when i > 0)
        if (int.tryParse(radek.substring(i + 1)) case final sirka?)
          radek.substring(0, i): NastaveniSloupcu.upravSirku(sirka),
  };

  static String? _prazdneJakoNull(String? hodnota) =>
      hodnota == null || hodnota.isEmpty ? null : hodnota;
}

/// Nastavení jen v paměti - pro testy a pro případ, že by úložiště
/// telefonu nešlo otevřít. Appka pak funguje, jen si nic nezapamatuje.
class PametoveNastaveni implements NastaveniUloziste {
  PametoveNastaveni([this._nastaveni = const Nastaveni()]);

  Nastaveni _nastaveni;

  @override
  Nastaveni nacti() => _nastaveni;

  @override
  Future<void> uloz(Nastaveni nastaveni) async => _nastaveni = nastaveni;
}
