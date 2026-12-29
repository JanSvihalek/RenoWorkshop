import 'dart:async';
import 'dart:typed_data';

import 'package:renoworkshop/src/features/akce/data/akce_data_source.dart';
import 'package:renoworkshop/src/features/akce/data/kampane_data_source.dart';
import 'package:renoworkshop/src/features/akce/domain/kampan_podle_stari.dart';
import 'package:renoworkshop/src/features/akce/domain/marketingova_akce.dart';
import 'package:renoworkshop/src/features/akce/domain/technicka_kampan.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uctu_data_source.dart';
import 'package:renoworkshop/src/features/ulozenky/data/ulozenky_data_source.dart';
import 'package:renoworkshop/src/features/ulozenky/domain/ulozenka_pneu.dart';
import 'package:renoworkshop/src/features/material/data/material_data_source.dart';
import 'package:renoworkshop/src/features/material/domain/material_zakazky.dart';
import 'package:renoworkshop/src/features/diagnostika/data/diagnostika_data_source.dart';
import 'package:renoworkshop/src/features/diagnostika/domain/diagnostika.dart';
import 'package:renoworkshop/src/features/uzivatele/data/uzivatele_data_source.dart';
import 'package:renoworkshop/src/features/uzivatele/domain/uzivatele.dart';
import 'package:renoworkshop/src/features/zarizeni/data/zarizeni_data_source.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/moje_prava.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/plan_klempirny.dart';
import 'package:renoworkshop/src/features/plan/data/denni_plan_v_pameti.dart';
import 'package:renoworkshop/src/features/plan/data/kapacita_v_pameti.dart';
import 'package:renoworkshop/src/features/plan/data/plan_data_source.dart';
import 'package:renoworkshop/src/features/plan/data/plan_v_pameti.dart';
import 'package:renoworkshop/src/features/plan/domain/denni_plan.dart';
import 'package:renoworkshop/src/features/plan/domain/prehled_planu.dart';
import 'package:renoworkshop/src/features/orders/data/datasources/mock_service_order_data_source.dart'
    show zakazkyKPrirazeniZDto;
import 'package:renoworkshop/src/features/orders/domain/entities/kampan_vozidla.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/obalka_klice.dart';
import 'package:renoworkshop/src/features/orders/data/datasources/service_order_data_source.dart';
import 'package:renoworkshop/src/features/orders/data/dtos/service_order_dto.dart';
import 'package:renoworkshop/src/features/orders/domain/repositories/service_order_repository.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/dilensky_stav.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/zavada.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/branch.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/zpracovatel.dart';
import 'package:renoworkshop/src/features/fotodokumentace/data/fotky_data_source.dart';
import 'package:renoworkshop/src/features/fotodokumentace/domain/entities/dokument.dart';
import 'package:renoworkshop/src/features/fotodokumentace/domain/entities/fotka.dart';
import 'package:renoworkshop/src/features/prijem/data/prijem_data_source.dart';
import 'package:renoworkshop/src/features/prijem/domain/entities/prijem.dart';
import 'package:renoworkshop/src/features/monitoring/data/ukazkovy_monitoring.dart';
import 'package:renoworkshop/src/features/monitoring/domain/logy.dart';
import 'package:renoworkshop/src/features/monitoring/domain/monitoring.dart';
import 'package:renoworkshop/src/features/novinky/novinky.dart';
import 'package:renoworkshop/src/features/reporty/data/ukazkove_reporty.dart';
import 'package:renoworkshop/src/features/reporty/domain/reporty.dart';
import 'package:renoworkshop/src/features/zakaznik/odkaz_zakaznika.dart';
import 'package:renoworkshop/src/features/vozidla/data/vozidla_data_source.dart';
import 'package:renoworkshop/src/features/vozidla/domain/entities/vozidlo.dart';

/// In-memory zdroj dat pro testy - bez assetů a bez latence.
class FakeServiceOrderDataSource
    with KapacitaVPameti, DenniPlanVPameti, ZarizeniVPameti
    implements
        ServiceOrderDataSource,
        NastaveniUctuDataSource,
        UlozenkyDataSource,
        MaterialDataSource,
        DiagnostikaDataSource,
        VozidlaDataSource,
        FotkyDataSource,
        PrijemDataSource,
        AkceDataSource,
        KampaneDataSource,
        PlanDataSource,
        UzivateleDataSource,
        MonitoringDataSource,
        ReportyDataSource,
        LogyDataSource,
        NovinkyDataSource,
        OdkazZakaznikaDataSource {
  /// [archiv] jsou ukončené zakázky: server je vrátí v hledání a v detailu,
  /// ale v seznamu dílny (`fetchOrders`) nejsou - stejně jako v API.
  FakeServiceOrderDataSource(
    List<ServiceOrderDto> orders, {
    List<ServiceOrderDto> archiv = const [],
    List<KartaVozidla> vozidla = const [],
  }) : _orders = [...orders, ...archiv],
       _archivIds = {for (final dto in archiv) dto.id},
       _vozidla = vozidla;

  final List<ServiceOrderDto> _orders;
  final Set<String> _archivIds;
  final List<KartaVozidla> _vozidla;

  /// Odpověď na dotaz „běží server?" z přihlašovací obrazovky.
  bool serverOdpovida = true;

  @override
  Future<bool> serverBezi() async => serverOdpovida;

  /// Kolikrát se volala synchronizace na vyžádání.
  int pocetSynchronizaci = 0;

  /// Zakázky, které se objeví až po synchronizaci - poradce je v Heliosu
  /// založil před chvílí.
  List<ServiceOrderDto> poSynchronizaci = const [];

  /// Hláška, se kterou synchronizace spadne - třeba minutový limit služby.
  String? chybaSynchronizace;

  /// Diagnostika podle zakázky a soubory protokolů - test si je nastaví.
  Map<String, List<ProtokolDiagnostiky>> diagnostika = {};
  Map<String, List<SouborDiagnostiky>> souboryDiagnostiky = {};

  /// Co appka stáhla - (protokol, soubor).
  final stazeneDiagnostiky = <(String, String)>[];

  @override
  Future<List<ProtokolDiagnostiky>> protokolyZakazky(String orderId) async =>
      diagnostika[orderId] ?? const [];

  @override
  Future<List<SouborDiagnostiky>> souboryProtokolu(
    String orderId,
    String protokolId,
  ) async => souboryDiagnostiky[protokolId] ?? const [];

  @override
  Future<Uint8List> stahniSouborDiagnostiky(
    String orderId,
    String protokolId,
    String souborId,
  ) async {
    stazeneDiagnostiky.add((protokolId, souborId));
    return Uint8List.fromList([37, 80, 68, 70]);
  }

  /// Uloženky pneu podle zakázky - test si je nastaví.
  Map<String, List<UlozenkaPneu>> ulozenky = {};

  @override
  Future<List<UlozenkaPneu>> ulozenkyZakazky(String orderId) async =>
      ulozenky[orderId] ?? const [];

  /// Materiál podle zakázky - test si ho nastaví.
  Map<String, MaterialZakazky> material = {};

  @override
  Future<MaterialZakazky?> materialZakazky(String orderId) async =>
      material[orderId];

  /// Odkazy pro zákazníky podle čísla zakázky - jako služba.
  final odkazyZakazniku = <String, OdkazZakaznika>{};

  @override
  Future<OdkazZakaznika?> nactiOdkazZakaznika(String orderId) async =>
      odkazyZakazniku[orderId];

  @override
  Future<OdkazZakaznika> vytvorOdkazZakaznika(String orderId) async =>
      odkazyZakazniku[orderId] ??= OdkazZakaznika(
        url: 'https://renoworkshopprubeh.web.app/z/AbCdEfGhIjKlMnOpQrStUv',
        vytvoreno: DateTime(2026, 11, 11, 15),
        vytvoril: 'Jan',
      );

  @override
  Future<void> zrusOdkazZakaznika(String orderId) async {
    odkazyZakazniku.remove(orderId);
  }

  /// Novinky do okna „Co je nového" - bez nich se okno neukáže.
  List<Novinka> novinky = const [];

  @override
  Future<List<Novinka>> nactiNovinky() async => novinky;

  /// Nastavení na účtu - jako služba: změna přepíše poslané klíče,
  /// `null` klíč smaže.
  Map<String, Object?> nastaveniUctu = {};

  /// Změny nastavení, které appka poslala na účet.
  final zmenyNastaveniUctu = <Map<String, Object?>>[];

  @override
  Future<Map<String, Object?>> nactiNastaveniUctu() async => {...nastaveniUctu};

  @override
  Future<void> ulozNastaveniUctu(Map<String, Object?> zmena) async {
    zmenyNastaveniUctu.add(zmena);
    final nove = {...nastaveniUctu};
    for (final MapEntry(:key, :value) in zmena.entries) {
      if (value == null) {
        nove.remove(key);
      } else {
        nove[key] = value;
      }
    }
    nastaveniUctu = nove;
  }

  /// Práva přihlášeného - test si je nastaví.
  MojePrava prava = MojePrava.vse;

  /// Poslední úkon poslaný přes [pridejUkonPlanu] - co appka odeslala.
  VstupUkonu? posledniUkon;

  /// Správa uživatelů - pořadače a uživatelé v paměti.
  List<PoradacSpravy> poradaceSpravy = const [
    PoradacSpravy(kod: '10026', nazev: 'BMW BSL', pobockaNazev: 'Brno'),
    PoradacSpravy(kod: '16877', nazev: 'MOT BSL', pobockaNazev: 'Brno'),
    PoradacSpravy(kod: '16015', nazev: 'BMW CLI', pobockaNazev: 'Čestlice'),
  ];
  List<UzivatelSpravy> uzivatele = [];

  /// Co appka naposledy uložila - kontrola v testu.
  final ulozeniUzivatelu = <(String, String, Map<String, String?>)>[];

  /// Plánovač u uložení (`null` = beze změny) - kontrola v testu.
  final ulozeniPlanovace = <Map<String, String?>?>[];
  final ulozeniKapacity = <Set<String>?>[];
  final ulozeniReportu = <Set<String>?>[];
  final ulozeniExportu = <bool?>[];

  /// Dotazy na report Doby stavů (s kódem stavu u rozkliknutí).
  final List<(DotazReportu, String?)> dotazyReportu = [];

  @override
  Future<ReportDobStavu> nactiDobyStavu(
    DotazReportu dotaz, {
    String? stav,
  }) async {
    dotazyReportu.add((dotaz, stav));
    return ukazkovyReport(dotaz, stav: stav);
  }

  /// Kolikrát a za kolik dní se monitoring načetl.
  final List<int> nacteniMonitoringu = [];

  @override
  Future<PrehledMonitoringu> nactiMonitoring(int dni) async {
    nacteniMonitoringu.add(dni);
    return ukazkovyMonitoring(dni, dnes: DateTime(2026, 11, 19));
  }

  @override
  Future<OsaMonitoringu> nactiOsuMonitoringu(String email, int dni) async =>
      ukazkovaOsa(email, dnes: DateTime(2026, 11, 19, 8, 12));

  /// Dotazy na log, jak je appka poslala.
  final List<(DruhLogu, Map<String, String>)> dotazyLogu = [];

  @override
  Future<StrankaLogu> nactiLog(DruhLogu druh, Map<String, String> dotaz) async {
    dotazyLogu.add((druh, dotaz));
    return ukazkovyLog(druh, dotaz, dnes: DateTime(2026, 11, 19, 9));
  }

  @override
  Future<VolbyLogu> nactiVolbyLogu() async => ukazkoveVolbyLogu;

  @override
  Future<PrehledUzivatelu> nactiUzivatele() async => PrehledUzivatelu(
    poradace: poradaceSpravy,
    // Tytéž pobočky, které vrací plán.
    pobockyPlanu: pobockyPlanu,
    uzivatele: [...uzivatele],
  );

  @override
  Future<void> ulozUzivatele(
    String email, {
    required String role,
    required Map<String, String?> prava,
    Map<String, String?>? planovac,
    Set<String>? kapacita,
    Set<String>? reporty,
    bool? exportZakazek,
  }) async {
    ulozeniUzivatelu.add((email, role, prava));
    ulozeniPlanovace.add(planovac);
    ulozeniKapacity.add(kapacita);
    ulozeniReportu.add(reporty);
    ulozeniExportu.add(exportZakazek);
    final novy = UzivatelSpravy(
      email: email,
      role: role,
      kapacita: kapacita ?? const {},
      reporty: reporty ?? const {},
      exportZakazek: exportZakazek ?? false,
      planovac: {
        for (final MapEntry(:key, :value) in (planovac ?? const {}).entries)
          key: ?value,
      },
      prava: {for (final MapEntry(:key, :value) in prava.entries) key: ?value},
    );
    final i = uzivatele.indexWhere((u) => u.email == email);
    if (i == -1) {
      uzivatele.add(novy);
    } else {
      uzivatele[i] = novy;
    }
  }

  @override
  Future<MojePrava> mojePrava() async => prava;

  @override
  Future<void> synchronizuj() async {
    final chyba = chybaSynchronizace;
    if (chyba != null) throw ServiceOrderException(chyba);
    pocetSynchronizaci++;
    _orders.addAll(poSynchronizaci);
    poSynchronizaci = const [];
  }

  /// Zakázky, které appka označila jako viděné (v pořadí volání).
  final videne = <String>[];

  @override
  Future<void> oznacVidenou(String orderId) => oznacVidene([orderId]);

  @override
  Future<void> oznacVidene(List<String> orderIds) async {
    videne.addAll(orderIds);
    for (var i = 0; i < _orders.length; i++) {
      if (orderIds.contains(_orders[i].id)) {
        _orders[i] = _orders[i].copyWith(vymazatZmenu: true);
      }
    }
  }

  /// Příjmy v paměti. [ulozeniPrijmuSelze] simuluje výpadek sítě.
  final PametovyPrijem prijmy = PametovyPrijem();
  bool ulozeniPrijmuSelze = false;
  int pocetZmenPrijmu = 0;

  Future<Prijem> _sPrijmem(Prijem Function() akce) async {
    if (ulozeniPrijmuSelze) {
      throw const ServiceOrderException('Server neodpovídá.');
    }
    try {
      return akce();
    } on StateError catch (chyba) {
      throw ServiceOrderException(chyba.message);
    }
  }

  @override
  Future<Prijem> prijemZakazky(String orderId) async => prijmy.nacti(orderId);

  @override
  Future<Prijem> zmenPolozku(String orderId, String kod, ZmenaPolozky zmena) {
    pocetZmenPrijmu++;
    return _sPrijmem(() => prijmy.zmen(orderId, kod, zmena));
  }

  @override
  Future<Prijem> dokonciPrijem(String orderId) =>
      _sPrijmem(() => prijmy.dokonci(orderId));

  @override
  Future<Prijem> znovuOtevriPrijem(String orderId) =>
      _sPrijmem(() => prijmy.znovuOtevri(orderId));

  /// Fotky v paměti. [nahravaniSelze] simuluje výpadek sítě při nahrávání.
  final Map<String, List<Fotka>> fotky = {};
  final Map<String, Uint8List> bajtyFotek = {};
  bool nahravaniSelze = false;

  /// Složky poboček, které „server" nabízí, a pobočka poslední nahrané fotky.
  List<String> pobocky = const ['Brno', 'Cestlice', 'KCP'];
  String? posledniPobocka;

  @override
  Future<List<String>> slozkyPobocek() async => pobocky;

  @override
  Future<List<Fotka>> fotkyZakazky(String orderId) async =>
      List.of(fotky[orderId] ?? const []);

  @override
  Future<Fotka> nahrajFotku(
    String orderId,
    KategorieFotky kategorie,
    Uint8List jpeg, {
    String? pobocka,
    String? klic,
    void Function(int odeslano)? onPrubeh,
    Future<void>? preruseni,
  }) => _nahraj(
    orderId,
    kategorie,
    jpeg: jpeg,
    velikost: jpeg.length,
    pobocka: pobocka,
    klic: klic,
    onPrubeh: onPrubeh,
    preruseni: preruseni,
  );

  /// Cesty nahraných videí a odkaz, který vrátí [odkazNaVideo].
  final List<String> nahranaVidea = [];
  Uri odkazVidea = Uri.parse('https://sluzba.test/api/videos/podpis');

  @override
  Future<Uri> odkazNaVideo(String id) async => odkazVidea;

  @override
  Future<Fotka> nahrajVideo(
    String orderId,
    KategorieFotky kategorie,
    String cesta, {
    String? pobocka,
    String? klic,
    void Function(int odeslano)? onPrubeh,
    Future<void>? preruseni,
  }) {
    nahranaVidea.add(cesta);
    return _nahraj(
      orderId,
      kategorie,
      velikost: 1000,
      pobocka: pobocka,
      klic: klic,
      onPrubeh: onPrubeh,
      preruseni: preruseni,
    );
  }

  Future<Fotka> _nahraj(
    String orderId,
    KategorieFotky kategorie, {
    Uint8List? jpeg,
    required int velikost,
    String? pobocka,
    String? klic,
    void Function(int odeslano)? onPrubeh,
    Future<void>? preruseni,
  }) async {
    posledniPobocka = pobocka;
    pokusyNahrani++;
    onPrubeh?.call(velikost ~/ 2);
    if (branaNahravani case final brana?) {
      await Future.any([brana(), ?preruseni]);
      if (await _uzHotovo(preruseni)) throw const NahravaniPreruseno();
    }
    if (chybaNahravani case final chyba?) throw chyba;
    if (nahravaniSelze) {
      throw const ServiceOrderException(
        'Server neodpovídá.',
        kod: ServiceOrderException.bezSpojeni,
        docasna: true,
      );
    }
    onPrubeh?.call(velikost);
    final seznam = fotky.putIfAbsent(orderId, () => []);
    // Jako služba: tutéž fotku podruhé neuloží.
    final drivejsi = seznam.where((f) => f.id == _podleKlice[klic]).firstOrNull;
    if (drivejsi != null) return drivejsi;
    final fotka = Fotka(
      id: 'fotka-${bajtyFotek.length + nahranaVidea.length + 1}',
      kategorie: kategorie,
      // Teď, ne pevné datum - fotka místa musí vyjít novější než
      // zápis místa u zakázky.
      nahranoAt: DateTime.now(),
      nahralKdo: 'Jan Dvořák',
      jeVideo: jpeg == null,
      delka: jpeg == null ? const Duration(seconds: 18) : null,
    );
    if (jpeg != null) bajtyFotek[fotka.id] = jpeg;
    seznam.insert(0, fotka);
    if (klic != null) _podleKlice[klic] = fotka.id;
    if (ztratiOdpoved) {
      ztratiOdpoved = false;
      throw const ServiceOrderException(
        'Server neodpovídá.',
        kod: ServiceOrderException.bezSpojeni,
        docasna: true,
      );
    }
    return fotka;
  }

  /// Kolikrát se zkoušela poslat nějaká fotka.
  int pokusyNahrani = 0;

  /// Nahrávání stojí, dokud se neotevře; dá se během něj přerušit.
  Future<void> Function()? branaNahravani;

  /// Jiný důvod než spojení - práva, velikost.
  ServiceOrderException? chybaNahravani;

  /// Fotka se uloží, ale telefon se to nedozví (jen jednou).
  bool ztratiOdpoved = false;
  final Map<String, String> _podleKlice = {};

  static Future<bool> _uzHotovo(Future<void>? f) async =>
      f != null &&
      await Future.any([
        f.then((_) => true),
        Future<void>.value().then((_) => Future.value(false)),
      ]);

  @override
  Future<Uint8List> stahniFotku(String id) async => bajtyFotek[id]!;

  @override
  Future<Uint8List> stahniNahled(String id) async => bajtyFotek[id]!;

  @override
  Future<void> smazFotku(String id) async {
    bajtyFotek.remove(id);
    for (final seznam in fotky.values) {
      seznam.removeWhere((fotka) => fotka.id == id);
    }
  }

  /// Dokumenty v paměti. [nahravaniDokumentuSelze] simuluje odmítnutí
  /// serverem, [pobockaDokumentu] je pobočka posledního nahrání.
  final Map<String, List<Dokument>> dokumenty = {};
  final Map<String, Uint8List> bajtyDokumentu = {};
  String? nahravaniDokumentuSelze;
  String? pobockaDokumentu;

  @override
  Future<List<Dokument>> dokumentyZakazky(String orderId) async =>
      List.of(dokumenty[orderId] ?? const []);

  @override
  Future<Dokument> nahrajDokument(
    String orderId,
    String nazev,
    Uint8List data, {
    String? pobocka,
  }) async {
    final chyba = nahravaniDokumentuSelze;
    if (chyba != null) throw ServiceOrderException(chyba);
    pobockaDokumentu = pobocka;
    final dokument = Dokument(
      id: 'dok-${bajtyDokumentu.length + 1}',
      nazev: nazev,
      velikost: data.length,
      zmenenoAt: DateTime(2026, 9, 21, 12, 30),
      // Server nahrává do složky kategorie Ostatní.
      slozka: 'Ostatni',
    );
    bajtyDokumentu[dokument.id] = data;
    dokumenty.putIfAbsent(orderId, () => []).insert(0, dokument);
    return dokument;
  }

  @override
  Future<Uint8List> stahniDokument(String orderId, String id) async =>
      bajtyDokumentu[id]!;

  /// Id dokumentů, jejichž náhled se stahoval.
  final List<String> nahledyDokumentu = [];

  @override
  Future<Uint8List> stahniNahledDokumentu(
    String orderId,
    String id, {
    bool velky = false,
  }) async {
    nahledyDokumentu.add(velky ? '$id (velký)' : id);
    return bajtyDokumentu[id]!;
  }

  /// Kolikrát se žádalo o protokol.
  int vytvorenychProtokolu = 0;

  /// Hláška, se kterou vytvoření protokolu selže (otevřený soubor...).
  String? protokolSelze;

  @override
  Future<Dokument> vytvorProtokol(String orderId) async {
    final chyba = protokolSelze;
    if (chyba != null) throw ServiceOrderException(chyba);
    vytvorenychProtokolu++;
    final protokol = Dokument(
      id: 'protokol-$orderId',
      nazev: 'Protokol $orderId.pdf',
      velikost: 4,
      zmenenoAt: DateTime(2026, 10, 5, 14, 30),
    );
    bajtyDokumentu[protokol.id] = Uint8List.fromList('%PDF'.codeUnits);
    return protokol;
  }

  /// Dokumenty z EDM Heliosu podle zakázky; bajty v [bajtyDokumentu].
  final Map<String, List<Dokument>> dokumentyHeliosuZakazek = {};

  /// Simuluje nedostupný seznam z Heliosu (nespuštěný skript na serveru).
  String? dokumentyHeliosuSelzou;

  @override
  Future<List<Dokument>> dokumentyHeliosu(String orderId) async {
    final chyba = dokumentyHeliosuSelzou;
    if (chyba != null) throw ServiceOrderException(chyba);
    return List.of(dokumentyHeliosuZakazek[orderId] ?? const []);
  }

  /// Poslední dotaz na vozidla - test pozná, co šlo na server.
  String? posledniHledaniVozidla;

  @override
  Future<List<NalezeneVozidlo>> hledejVozidla(String dotaz) async {
    posledniHledaniVozidla = dotaz;
    String kod(String s) => s.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
    final hledane = kod(dotaz);
    return [
      for (final v in _vozidla)
        if (kod(v.spz).contains(hledane) || kod(v.vin).contains(hledane))
          NalezeneVozidlo(
            id: v.id,
            spz: v.spz,
            vin: v.vin,
            model: v.model,
            majitel: v.majitel?.nazev,
            pocetZakazek: v.zakazky.length,
          ),
    ];
  }

  @override
  Future<KartaVozidla?> kartaVozidla(int id) async {
    for (final v in _vozidla) {
      if (v.id == id) return v;
    }
    return null;
  }

  int _indexOf(String orderId) =>
      _orders.indexWhere((order) => order.id == orderId);

  @override
  Future<List<ServiceOrderDto>> fetchOrders() async {
    pocetNacteni++;
    return _orders.where((dto) => !_archivIds.contains(dto.id)).toList();
  }

  /// Kolikrát se seznam načetl - test obnovy podle toho pozná, že se
  /// sáhlo na zdroj dat a nevrátilo se jen to, co je v paměti.
  int pocetNacteni = 0;

  @override
  Future<List<ServiceOrderDto>> searchOrders(String query) async {
    pocetHledani++;
    final hledane = query.trim().toUpperCase().replaceAll(' ', '');
    return _orders.where((dto) {
      final kde = [
        dto.id,
        dto.licensePlate,
        dto.vin,
        dto.customerName,
      ].join(' ').toUpperCase().replaceAll(' ', '');
      return kde.contains(hledane);
    }).toList();
  }

  /// Kolikrát se hledalo v archivu - testy podle toho poznají, že se
  /// dotaz opravdu poslal na server a nefiltrovalo se jen lokálně.
  int pocetHledani = 0;

  @override
  Future<ServiceOrderDto?> fetchOrder(String orderId) async {
    final index = _indexOf(orderId);
    return index == -1 ? null : _orders[index];
  }

  @override
  Future<ServiceOrderDto?> pridejStav(
    String orderId, {
    String? kod,
    String? nazev,
    String? poznamka,
    String? misto,
    String? zavadaId,
    String? ukonId,
  }) async {
    posledniMisto = misto;
    final index = _indexOf(orderId);
    if (index == -1) return null;

    final popis =
        nazev ??
        [
          ...nabidka,
          ...nabidkaPoradacu.values.expand((s) => s),
        ].firstWhere((s) => s.kod == kod).nazev;
    final zaznam = {
      'id': 'stav-${_orders[index].statusHistory.length + 1}',
      'code': kod,
      'label': popis,
      'note': poznamka,
      'author': 'Jan Dvořák',
      'createdAt': '2026-08-28T10:00:00',
      'defectId': zavadaId,
      'taskId': ukonId,
    };

    return _orders[index] = _orders[index].copyWith(
      status: popis,
      statusCode: kod,
      statusHistory: [zaznam, ..._orders[index].statusHistory],
      bay: misto,
      // Server si k místu zapíše čas zápisu - fotka staršího místa
      // se pak u nového místa neukáže.
      bayAt: misto == null ? null : DateTime.now().toIso8601String(),
    );
  }

  /// Místo, které přišlo s posledním zápisem stavu - `null` znamená
  /// „neměnit".
  String? posledniMisto;

  /// Místa zapsaná samostatně, bez stavu ([zadejMisto]).
  final zadanaMista = <String>[];

  @override
  Future<ServiceOrderDto?> zadejMisto(String orderId, String misto) async {
    zadanaMista.add(misto);
    final index = _indexOf(orderId);
    if (index == -1) return null;
    return _orders[index] = _orders[index].copyWith(
      bay: misto,
      bayAt: DateTime.now().toIso8601String(),
      vymazatMisto: misto.isEmpty,
    );
  }

  /// Nabídka stavů, kterou fake vrací. Stačí pár položek - testy neověřují
  /// číselník, ale to, co se stane po výběru.
  static const nabidka = [
    NabidkaStavu(kod: 'klempirna', nazev: 'Klempířské práce'),
    NabidkaStavu(kod: 'lakovna', nazev: 'Lakovna'),
    NabidkaStavu(kod: 'pripraveno', nazev: 'Připraveno k vyzvednutí'),
  ];

  /// Vlastní seznamy pořadačů (kód pořadače -> stavy); ostatní [nabidka].
  final nabidkaPoradacu = <String?, List<NabidkaStavu>>{};

  @override
  Future<ServiceOrderDto?> ulozPredmetOpravy(
    String orderId,
    String text,
  ) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;
    final orezany = text.trim();
    return _orders[index] = _orders[index].copyWith(
      repairSubject: orezany.isEmpty ? null : orezany,
      vymazatPredmet: orezany.isEmpty,
    );
  }

  /// Zaměstnanci z Heliosu pro výběr zpracovatele.
  List<ZamestnanecKVyberu> zamestnanci = const [
    ZamestnanecKVyberu(
      id: 501,
      jmeno: 'Dvořák Jan',
      email: 'jan.dvorak@renocar.cz',
      utvar: Department(code: '11211', label: 'Auta Servis'),
    ),
    ZamestnanecKVyberu(
      id: 502,
      jmeno: 'Kříž Martin',
      utvar: Department(code: '11211', label: 'Auta Servis'),
    ),
    ZamestnanecKVyberu(
      id: 601,
      jmeno: 'Novotný Pavel',
      utvar: Department(code: '13211', label: 'Moto Servis'),
    ),
  ];

  /// E-mail přihlášeného, podle kterého server páruje „Převzít".
  String? emailPrihlaseneho = 'jan.dvorak@renocar.cz';

  /// S jakým `vsichni` se naposledy žádalo o nabídku.
  bool? posledniNabidkaVsichni;

  @override
  Future<NabidkaZpracovatelu> nabidkaZpracovatelu(
    String orderId, {
    bool vsichni = false,
  }) async {
    posledniNabidkaVsichni = vsichni;
    final index = _indexOf(orderId);
    final kod = index == -1
        ? null
        : _orders[index].department?['code'] as String?;
    final jenUtvar = !vsichni && kod != null;
    return NabidkaZpracovatelu(
      utvarZakazky: kod == null
          ? null
          : Department(code: kod, label: 'Auta Servis'),
      jenUtvar: jenUtvar,
      lide: [
        for (final z in zamestnanci)
          if (!jenUtvar || z.utvar?.code == kod) z,
      ],
    );
  }

  @override
  Future<ServiceOrderDto?> nastavZpracovatele(
    String orderId,
    int? zamestnanecId,
  ) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;
    if (zamestnanecId == null) {
      return _orders[index] = _orders[index].copyWith(
        vymazatZpracovatele: true,
      );
    }
    final kdo = zamestnanci.firstWhere((z) => z.id == zamestnanecId);
    return _orders[index] = _orders[index].copyWith(
      assignee: {
        'id': kdo.id,
        'name': kdo.jmeno,
        'email': kdo.email,
        'since': '2026-10-05T09:30:00',
        'assignedBy': 'Test',
      },
    );
  }

  @override
  Future<ServiceOrderDto?> prevezmiZakazku(String orderId) async {
    final email = emailPrihlaseneho;
    final ja = zamestnanci.where((z) => email != null && z.email == email);
    if (ja.isEmpty) {
      throw ServiceOrderException(
        'K e-mailu $email není v Heliosu žádný zaměstnanec. '
        'Vyberte se ze seznamu.',
      );
    }
    return nastavZpracovatele(orderId, ja.first.id);
  }

  /// Marketingové akce a jestli je přihlášený smí zadávat.
  List<MarketingovaAkce> akce = [];
  bool spravceAkci = false;
  var _dalsiAkce = 1;

  @override
  Future<PrehledAkci> nactiAkce() async => PrehledAkci(
    akce: [...akce]..sort((a, b) => a.od.compareTo(b.od)),
    muzeUpravovat: spravceAkci,
  );

  @override
  Future<MarketingovaAkce> ulozAkci(MarketingovaAkce akce) async {
    if (!spravceAkci) {
      throw const ServiceOrderException(
        'Marketingové akce může zadávat jen jejich správce.',
      );
    }
    final id = akce.id;
    if (id == null) {
      final nova = akce.copyWith(id: 'akce-${_dalsiAkce++}');
      this.akce.add(nova);
      return nova;
    }
    this.akce = [
      for (final a in this.akce)
        if (a.id == id) akce else a,
    ];
    return akce;
  }

  @override
  Future<void> smazAkci(String id) async {
    if (!spravceAkci) {
      throw const ServiceOrderException(
        'Marketingové akce může zadávat jen jejich správce.',
      );
    }
    akce.removeWhere((a) => a.id == id);
  }

  /// Technické kampaně a jejich VINy. Zadávat smí [spravceAkci].
  List<TechnickaKampan> kampane = [];
  Map<String, List<String>> vinyKampani = {};
  var _dalsiKampan = 1;

  @override
  Future<PrehledKampani> nactiKampane() async => PrehledKampani(
    kampane: [
      for (final k in kampane)
        k.copyWith(pocetVozidel: vinyKampani[k.id]?.length ?? 0),
    ],
    muzeUpravovat: spravceAkci,
  );

  @override
  Future<List<String>> nactiVinyKampane(String id) async => [
    ...?vinyKampani[id],
  ];

  @override
  Future<TechnickaKampan> ulozKampan(
    TechnickaKampan kampan,
    List<String> viny,
  ) async {
    if (!spravceAkci) {
      throw const ServiceOrderException(
        'Technické kampaně může zadávat jen správce akcí.',
      );
    }
    final ulozena = kampan.copyWith(
      id: kampan.id ?? 'kampan-${_dalsiKampan++}',
      pocetVozidel: viny.length,
    );
    kampane = [
      for (final k in kampane)
        if (k.id != ulozena.id) k,
      ulozena,
    ];
    vinyKampani[ulozena.id!] = [...viny];
    return ulozena;
  }

  @override
  Future<void> smazKampan(String id) async {
    if (!spravceAkci) {
      throw const ServiceOrderException(
        'Technické kampaně může zadávat jen správce akcí.',
      );
    }
    kampane.removeWhere((k) => k.id == id);
    vinyKampani.remove(id);
  }

  /// Kampaně podle stáří vozu a jestli je přihlášený smí upravovat.
  List<KampanPodleStari> kampaneStari = [];
  bool spravceKampaniStari = false;

  @override
  Future<PrehledKampaniStari> nactiKampaneStari() async => PrehledKampaniStari(
    kampane: [...kampaneStari],
    muzeUpravovat: spravceKampaniStari,
  );

  @override
  Future<KampanPodleStari> ulozKampanStari(KampanPodleStari kampan) async {
    if (!spravceKampaniStari) {
      throw const ServiceOrderException(
        'Kampaně podle stáří vozu může upravovat jen jejich správce.',
      );
    }
    final ulozena = kampan.copyWith(
      id: kampan.id ?? 'stari-${kampaneStari.length + 1}',
    );
    kampaneStari = [
      for (final k in kampaneStari)
        if (k.id != ulozena.id) k,
      ulozena,
    ];
    return ulozena;
  }

  /// Kódy obálek, které „v evidenci nejsou" - server na ně vrátí 404.
  Set<String> neznameObalky = {};

  @override
  Future<ServiceOrderDto?> priradObalku(
    String orderId,
    String kod, {
    bool prepsat = false,
  }) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;
    if (neznameObalky.contains(kod)) {
      throw ServiceOrderException(
        'Obálka $kod v evidenci není.',
        kod: 'unknown_envelope',
      );
    }
    final jina = _orders.indexWhere(
      (o) =>
          o.id != orderId &&
          !_archivIds.contains(o.id) &&
          o.keyEnvelope?['code'] == kod,
    );
    if (jina != -1 && !prepsat) {
      throw ServiceOrderException(
        'Obálka $kod patří zakázce ${_orders[jina].id} '
        '(${_orders[jina].licensePlate}). Přesunout ji k téhle zakázce?',
        kod: 'envelope_in_use',
      );
    }
    if (jina != -1) {
      _orders[jina] = _orders[jina].copyWith(vymazatObalku: true);
    }
    return _orders[index] = _orders[index].copyWith(
      keyEnvelope: {
        'code': kod,
        'branch': kod.substring(1, 4),
        'branchName': pobockyObalek[kod.substring(1, 4)],
        'assignedAt': '2026-10-12T08:15:00',
        'assignedBy': 'Test',
      },
    );
  }

  @override
  Future<ServiceOrderDto?> uvolniObalku(String orderId) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;
    return _orders[index] = _orders[index].copyWith(vymazatObalku: true);
  }

  /// Zakázka tak, jak ji zdroj právě drží - kontrola, co se zapsalo.
  ServiceOrderDto ulozeneDto(String orderId) => _orders[_indexOf(orderId)];

  /// Pobočky klempíren, které vrací plán.
  List<PobockaPlanu> pobockyPlanu = const [
    PobockaPlanu(kod: '1', nazev: 'Brno'),
    PobockaPlanu(kod: '2', nazev: 'Nupaky'),
    PobockaPlanu(kod: '5', nazev: 'Bubeneč'),
  ];

  /// Období, na které se aplikace naposledy ptala.
  (DateTime, DateTime)? obdobiPlanu;

  @override
  Future<ServiceOrderDto?> pridejUkonPlanu(
    String orderId,
    VstupUkonu ukon,
  ) async {
    posledniUkon = ukon;
    final index = _indexOf(orderId);
    if (index == -1) return null;
    // Zakázka mimo plánovač jen s vybraným plánovačem (jako služba).
    if (!_orders[index].canPlanBodyshop && ukon.pobocka == null) {
      throw const ServiceOrderException(
        'Zakázka nemá výchozí plánovač - vyberte, do kterého ji zaplánovat.',
      );
    }
    return _orders[index] = _orders[index].copyWith(
      canPlanBodyshop: true,
      bodyshopPlan: pridejUkonVPameti(
        _orders[index].bodyshopPlan,
        ukon,
        autor: 'Jan Dvořák',
      ),
      // Jiný plánovač - zakázka se do něj přesune (jako služba).
      bodyshopBranch: ukon.pobocka == null
          ? null
          : {'code': ukon.pobocka, 'label': 'Plánovač ${ukon.pobocka}'},
    );
  }

  @override
  Future<ServiceOrderDto?> upravUkonPlanu(
    String orderId,
    int ukonId,
    VstupUkonu ukon,
  ) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;
    return _orders[index] = _orders[index].copyWith(
      bodyshopPlan: upravUkonVPameti(
        _orders[index].bodyshopPlan!,
        ukonId,
        ukon,
      ),
    );
  }

  @override
  Future<ServiceOrderDto?> zrusUkonPlanu(String orderId, int ukonId) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;
    final (:plan, :zruseny) = zrusUkonVPameti(
      _orders[index].bodyshopPlan!,
      ukonId,
      kdy: DateTime(2026, 11, 12, 10),
      kdo: 'Test Technik',
    );
    return _orders[index] = _orders[index].copyWith(
      bodyshopPlan: plan,
      vymazatPlan: plan == null,
      cancelledPlanBlocks: [?zruseny, ..._orders[index].cancelledPlanBlocks],
    );
  }

  /// Dokud se nedokončí, typy úkonů se „načítají" - pomalá síť.
  Completer<void>? cekaniNaTypy;

  /// Selhání načtení typů úkonů.
  bool typySelzou = false;

  @override
  Future<List<TypUkonu>> nactiTypyUkonu() async {
    await cekaniNaTypy?.future;
    if (typySelzou) throw const ServiceOrderException('Server neodpovídá.');
    return typyUkonuVPameti;
  }

  /// Kapacita dílen v plánovači - test si ji nastaví, jinak z lidí v paměti.
  Map<String, Map<DateTime, Map<Dilna, KapacitaDne>>>? kapacityPlanu;

  @override
  Future<PrehledPlanu> nactiPlan(DateTime od, DateTime do_) async {
    obdobiPlanu = (od, do_);
    return PrehledPlanu(
      pobocky: pobockyPlanu,
      kapacity: kapacityPlanu ?? kapacityVPameti(od, do_),
      // Jako server: klempířské zakázky s plánem i bez, a zakázky
      // s blokem v období.
      polozky: [
        for (final o in _orders)
          if (o.canPlanBodyshop ||
              (o.bodyshopPlan != null &&
                  PlanKlempirny.fromJson(o.bodyshopPlan!).prekryva(od, do_)))
            PolozkaPlanu(
              zakazkaId: o.id,
              spz: o.licensePlate,
              model: o.model,
              zakaznik: o.customerName,
              pobockaKod: o.branch?['code'] as String?,
              prijato: o.receivedAt == null
                  ? null
                  : DateTime.tryParse(o.receivedAt!),
              plan: o.bodyshopPlan == null
                  ? null
                  : PlanKlempirny.fromJson(o.bodyshopPlan!),
              barva: BarvaVozu.zJson(o.vehicleColor),
              zakazka: o.toDomain(),
            ),
      ],
    );
  }

  @override
  List<PobockaPlanu> get pobockyDennihoPlanu => pobockyPlanu;

  /// Dnešek denního plánu - stejný jako `dnes` v plan_test.
  @override
  DateTime dnesDennihoPlanu = DateTime(2026, 10, 14);

  @override
  Future<List<ZakazkaKPrirazeni>> zakazkyDennihoPlanu(String pobocka) async =>
      zakazkyKPrirazeniZDto(
        _orders.where((o) => !_archivIds.contains(o.id)),
        pobocka,
      );

  /// Rozdělaná zakázka, které obálka patří - pro kontrolu v testu.
  String? zakazkaSObalkou(String kod) => _orders
      .where((o) => !_archivIds.contains(o.id) && o.keyEnvelope?['code'] == kod)
      .firstOrNull
      ?.id;

  @override
  Future<ServiceOrderDto?> pridejRucniUkon(
    String orderId, {
    required String nazev,
    String? poznamka,
  }) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;
    return _orders[index] = _orders[index].copyWith(
      manualTasks: [
        ..._orders[index].manualTasks,
        RucniUkon(
          id: 'ukon-${_orders[index].manualTasks.length + 1}',
          nazev: nazev,
          poznamka: poznamka,
          pridal: 'Test Technik',
          pridano: DateTime(2026, 11, 8, 8, 50),
        ),
      ],
    );
  }

  @override
  Future<ServiceOrderDto?> smazRucniUkon(String orderId, String ukonId) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;
    return _orders[index] = _orders[index].copyWith(
      manualTasks: [
        for (final ukon in _orders[index].manualTasks)
          if (ukon.id != ukonId) ukon,
      ],
    );
  }

  @override
  Future<ServiceOrderDto?> dokonciStav(String orderId, String zaznamId) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;
    return _orders[index] = _orders[index].copyWith(
      statusHistory: [
        for (final zaznam in _orders[index].statusHistory)
          if (zaznam['id'] == zaznamId)
            {
              ...zaznam,
              'finishedAt': '2026-11-05T10:00:00',
              'finishedBy': 'Test Technik',
            }
          else
            zaznam,
      ],
    );
  }

  @override
  Future<ServiceOrderDto?> zrusStav(String orderId, String zaznamId) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;

    final zaznam = {
      for (final z in _orders[index].statusHistory)
        if (z['id'] == zaznamId) z,
    }.firstOrNull;
    if (zaznam == null) return _orders[index];
    final zbyle = _orders[index].statusHistory
        .where((z) => z['id'] != zaznamId)
        .toList();

    return _orders[index] = _orders[index].copyWith(
      status: zbyle.isEmpty ? null : zbyle.first['label'] as String?,
      statusCode: zbyle.isEmpty ? null : zbyle.first['code'] as String?,
      statusHistory: zbyle,
      cancelledStatuses: [
        {
          ...zaznam,
          'cancelledAt': '2026-11-12T10:00:00',
          'cancelledBy': 'Test Technik',
        },
        ..._orders[index].cancelledStatuses,
      ],
      vymazatStav: zbyle.isEmpty,
    );
  }

  @override
  Future<ServiceOrderDto?> upravStav(
    String orderId,
    String zaznamId, {
    String? kod,
    String? nazev,
    String? poznamka,
  }) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;
    final historie = [
      for (final z in _orders[index].statusHistory)
        if (z['id'] == zaznamId)
          {
            ...z,
            if (kod != null) ...{
              'code': kod,
              'label': nabidka
                  .firstWhere(
                    (s) => s.kod == kod,
                    orElse: () => NabidkaStavu(kod: kod, nazev: kod),
                  )
                  .nazev,
            } else if (nazev != null) ...{
              'code': null,
              'label': nazev,
            },
            if (poznamka != null) 'note': poznamka.isEmpty ? null : poznamka,
            'editedAt': '2026-11-12T10:00:00',
            'editedBy': 'Test Technik',
          }
        else
          z,
    ];
    return _orders[index] = _orders[index].copyWith(
      status: historie.isEmpty ? null : historie.first['label'] as String?,
      statusCode: historie.isEmpty ? null : historie.first['code'] as String?,
      statusHistory: historie,
    );
  }

  @override
  Future<List<NabidkaStavu>> nabidkaStavu({String? poradac}) async =>
      nabidkaPoradacu[poradac] ?? nabidka;

  @override
  Future<ServiceOrderDto?> addNote({
    required String orderId,
    required String text,
    required String author,
    bool zvyraznit = false,
  }) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;
    final note = OrderNoteDto(
      id: 'N-test-${_orders[index].notes.length + 1}',
      text: text,
      author: author,
      createdAt: DateTime(2026, 8, 25, 12).toIso8601String(),
      highlighted: zvyraznit,
    );
    return _orders[index] = _orders[index].copyWith(
      notes: [note, ..._orders[index].notes],
    );
  }

  /// Skupiny, které fake nabízí.
  static const skupiny = [
    SkupinaKVyberu(kod: 'prijem', nazev: 'Příjem'),
    SkupinaKVyberu(kod: 'dilna', nazev: 'Dílna'),
  ];

  @override
  Future<List<SkupinaKVyberu>> nabidkaSkupin() async => skupiny;

  @override
  Future<ServiceOrderDto?> nastavSkupinu(String orderId, String? kod) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;
    final skupina = skupiny.where((s) => s.kod == kod).firstOrNull;
    return _orders[index] = _orders[index].copyWith(
      group: skupina == null
          ? null
          : {
              'code': skupina.kod,
              'label': skupina.nazev,
              'since': '2026-11-24T10:00:00',
              'assignedBy': 'Test Technik',
            },
      vymazatSkupinu: skupina == null,
    );
  }

  @override
  Future<ServiceOrderDto?> zvyrazniPoznamku({
    required String orderId,
    required String noteId,
    required bool zvyraznit,
  }) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;
    return _orders[index] = _orders[index].copyWith(
      notes: [
        for (final n in _orders[index].notes)
          n.id == noteId ? n.copyWith(highlighted: zvyraznit) : n,
      ],
    );
  }

  @override
  Future<ServiceOrderDto?> setWorkItemDone({
    required String orderId,
    required String workItemId,
    required bool isDone,
  }) async {
    final index = _indexOf(orderId);
    if (index == -1) return null;
    return _orders[index] = _orders[index].copyWith(
      workItems: _orders[index].workItems
          .map(
            (item) =>
                item.id == workItemId ? item.copyWith(isDone: isDone) : item,
          )
          .toList(),
    );
  }
}

/// Testovací zakázka s rozumnými výchozími hodnotami.
ServiceOrderDto buildOrderDto({
  String id = 'ZK-26-0001',
  String licensePlate = '1AA 1111',
  String model = 'BMW 320d',
  String customerName = 'Petr Novák',
  String? customerIco,
  String status = 'Klempířské práce',
  String? statusCode = 'klempirna',
  String? heliosStatus = 'Zpracováváno',
  String utvar = '11211',
  String receivedAt = '2026-08-20T08:00:00',
  String dueAt = '2026-08-26T15:00:00',
  String? mechanicName = 'Jan Dvořák',
  List<WorkItemDto> workItems = const [],
  List<OrderNoteDto> notes = const [],
  List<Zavada> defects = const [],
  Map<String, dynamic>? insurer,
  Map<String, dynamic>? assignee,
  String? insuranceClaimNumber,
  Map<String, dynamic>? folder,
  Map<String, dynamic>? keyEnvelope,
  String? keyEnvelopeBranch,
  List<KampanVozidla> technicalCampaigns = const [],
  String? firstRegisteredAt,
  List<KampanVozidla> ageCampaigns = const [],
  Map<String, dynamic>? bodyshopPlan,
  bool canPlanBodyshop = false,
  Map<String, dynamic>? vehicleColor,
  int? vehicleId,
  bool isActive = true,
  Map<String, dynamic>? handoverContact,
  Map<String, dynamic>? customerWishes,
  List<RucniUkon> manualTasks = const [],
  Map<String, dynamic>? unseenChange,
}) {
  return ServiceOrderDto(
    id: id,
    unseenChange: unseenChange,
    vehicleId: vehicleId,
    isActive: isActive,
    handoverContact: handoverContact,
    customerWishes: customerWishes,
    manualTasks: manualTasks,
    licensePlate: licensePlate,
    model: model,
    customerName: customerName,
    customerIco: customerIco,
    status: status,
    statusCode: statusCode,
    heliosStatus: heliosStatus,
    statusHistory: [
      {
        'id': 'stav-1',
        'code': statusCode,
        'label': status,
        'author': 'Jan Dvořák',
        'createdAt': '2026-08-20T09:00:00',
      },
    ],
    branch: {'code': utvar[1], 'label': _pobocka(utvar)},
    department: {'code': utvar, 'label': 'Útvar $utvar'},
    receivedAt: receivedAt,
    dueAt: dueAt,
    vin: 'WBATEST0000000001',
    mechanicName: mechanicName,
    serviceAdvisorName: 'Martina Horáková',
    bay: 'Stání 1',
    notes: notes,
    workItems: workItems,
    defects: defects,
    insurer: insurer,
    assignee: assignee,
    keyEnvelope: keyEnvelope,
    keyEnvelopeBranch: keyEnvelopeBranch,
    technicalCampaigns: technicalCampaigns,
    firstRegisteredAt: firstRegisteredAt,
    ageCampaigns: ageCampaigns,
    bodyshopPlan: bodyshopPlan,
    canPlanBodyshop: canPlanBodyshop,
    vehicleColor: vehicleColor,
    insuranceClaimNumber: insuranceClaimNumber,
    folder: folder,
  );
}

/// Název pobočky podle druhé číslice útvaru - stejné pravidlo, jaké
/// v provozu uplatňuje API.
String _pobocka(String utvar) =>
    const {
      '1': 'Brno',
      '2': 'Čestlice',
      '3': 'Kongresové Centrum',
      '4': 'Česká',
      '5': 'Bubeneč',
    }[utvar[1]] ??
    'Neurčeno';
