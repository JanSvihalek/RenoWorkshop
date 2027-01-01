import '../../../akce/data/akce_data_source.dart';
import '../../../akce/data/kampane_data_source.dart';
import '../../../akce/domain/kampan_podle_stari.dart';
import '../../../akce/domain/marketingova_akce.dart';
import '../../../akce/domain/technicka_kampan.dart';
import '../../../plan/data/denni_plan_v_pameti.dart';
import '../../../plan/data/kapacita_v_pameti.dart';
import '../../../plan/data/plan_data_source.dart';
import '../../../plan/data/plan_v_pameti.dart';
import '../../../plan/domain/denni_plan.dart';
import '../../../plan/domain/kapacita.dart';
import '../../../plan/domain/prehled_planu.dart';
import '../../domain/entities/moje_prava.dart';
import '../../domain/entities/plan_klempirny.dart';
import '../../domain/entities/kampan_vozidla.dart';
import '../../domain/entities/obalka_klice.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'dart:typed_data';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import '../../../fotodokumentace/data/fotky_data_source.dart';
import '../../../fotodokumentace/domain/entities/dokument.dart';
import '../../../fotodokumentace/domain/entities/fotka.dart';
import '../../../fotodokumentace/data/popis_mp4.dart';
import '../../../prijem/data/prijem_data_source.dart';
import '../../../prijem/domain/entities/prijem.dart';
import '../../domain/repositories/service_order_repository.dart';
import '../../../vozidla/data/vozidla_data_source.dart';
import '../../../vozidla/domain/entities/vozidlo.dart';
import '../../../ulozenky/data/ulozenky_data_source.dart';
import '../../../ulozenky/domain/ulozenka_pneu.dart';
import '../../../material/data/material_data_source.dart';
import '../../../material/domain/material_zakazky.dart';
import '../../../uzivatele/data/uzivatele_data_source.dart';
import '../../../uzivatele/domain/uzivatele.dart';
import '../../../zarizeni/data/zarizeni_data_source.dart';
import '../../domain/entities/dilensky_stav.dart';
import '../../domain/entities/zpracovatel.dart';
import '../../domain/entities/branch.dart';
import '../../domain/entities/zavada.dart';
import '../../../monitoring/data/ukazkovy_monitoring.dart';
import '../../../monitoring/domain/logy.dart';
import '../../../monitoring/domain/monitoring.dart';
import '../../../reporty/data/ukazkove_reporty.dart';
import '../../../reporty/domain/reporty.dart';
import '../dtos/service_order_dto.dart';
import 'service_order_data_source.dart';

/// Fáze 1: zakázky z lokálního JSONu, mutace jen v paměti.
///
/// Simuluje latenci sítě, aby UI muselo počítat s loading stavem stejně
/// jako u reálného API.
class MockServiceOrderDataSource
    with KapacitaVPameti, DenniPlanVPameti, ZarizeniVPameti
    implements
        ServiceOrderDataSource,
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
        UlozenkyDataSource,
        MaterialDataSource {
  MockServiceOrderDataSource({
    AssetBundle? bundle,
    this.assetPath = 'assets/mock/service_orders.json',
    this.latency = const Duration(milliseconds: 320),
  }) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  final String assetPath;

  /// Umělé zpoždění "sítě". V testech se nastavuje na [Duration.zero].
  final Duration latency;

  /// První načtení seznamu trvá déle jako u skutečné služby - ať je
  /// i s ukázkovými daty vidět kostra seznamu.
  bool _prvniNacteni = true;

  /// In-memory stav dílny. Přežije navigaci, ne restart appky.
  List<ServiceOrderDto>? _cache;

  Future<List<ServiceOrderDto>> _ensureLoaded() async {
    final cached = _cache;
    if (cached != null) return cached;

    final raw = await _bundle.loadString(assetPath);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final orders = (decoded['orders'] as List<dynamic>)
        .map((item) => ServiceOrderDto.fromJson(item as Map<String, dynamic>))
        .toList();
    _cache = orders;
    _promitniKampane();
    _zalozPlany(orders);
    _ukazkoveZmeny(orders);
    return orders;
  }

  /// Pár zakázek s novou změnou od kolegy - ať je štítek v ukázkových
  /// datech vidět. Otevřením zmizí, jako u ostré služby.
  void _ukazkoveZmeny(List<ServiceOrderDto> orders) {
    final ted = DateTime.now();
    String cas(int minut) => ted
        .subtract(Duration(minutes: minut))
        .toIso8601String()
        .substring(0, 19);
    final ukazky = [
      {
        'kind': 'status',
        'label': 'Lakovna',
        'by': 'Eva Malá',
        'at': cas(12),
        'count': 1,
      },
      {
        'kind': 'note',
        'label': 'Zákazník volal, vyzvedne až v pátek',
        'by': 'Petr Kučera',
        'at': cas(45),
        'count': 2,
      },
      {
        'kind': 'finished',
        'label': 'Demontáž',
        'by': 'Jan Dvořák',
        'at': cas(130),
        'count': 1,
      },
    ];
    for (var i = 0; i < ukazky.length && i * 4 + 1 < orders.length; i++) {
      orders[i * 4 + 1] = orders[i * 4 + 1].copyWith(unseenChange: ukazky[i]);
    }
  }

  @override
  Future<void> oznacVidenou(String orderId) => oznacVidene([orderId]);

  @override
  Future<void> oznacVidene(List<String> orderIds) async {
    final orders = await _ensureLoaded();
    for (var i = 0; i < orders.length; i++) {
      if (orderIds.contains(orders[i].id)) {
        orders[i] = orders[i].copyWith(vymazatZmenu: true);
      }
    }
  }

  /// Klempířské útvary končí v ukázkových datech na 215 (11215, 12215…).
  static bool _klempirna(ServiceOrderDto o) =>
      (o.department?['code'] as String? ?? '').endsWith('215');

  /// Klempířské zakázky jde plánovat a dvě jsou rovnou v plánu tohoto
  /// týdne - ať záložka Plán není prázdná.
  void _zalozPlany(List<ServiceOrderDto> orders) {
    final po = pondeli(DateTime.now());
    var n = 0;
    for (var i = 0; i < orders.length; i++) {
      if (!_klempirna(orders[i])) continue;
      final od = po.add(Duration(days: n * 2));
      final lakovna = typyUkonuVPameti.firstWhere((t) => t.kod == 'lakovna');
      orders[i] = orders[i].copyWith(
        canPlanBodyshop: true,
        bodyshopPlan: n < 2
            ? PlanKlempirny.zUkonu([
                // První vůz má dva úkony přes sebe, ať je vidět i ten případ.
                if (n == 0)
                  UkonPlanu(
                    id: 2,
                    typ: typyUkonuVPameti.first,
                    od: od,
                    do_: od,
                    zaplanoval: 'Dílna',
                  ),
                UkonPlanu(
                  id: 1,
                  typ: lakovna,
                  od: od,
                  do_: od.add(const Duration(days: 2)),
                  zaplanoval: 'Dílna',
                ),
              ], kodLaku: n == 0 ? '416' : 'C4P').toJson()
            : null,
      );
      n++;
    }
  }

  @override
  Future<ServiceOrderDto?> pridejUkonPlanu(
    String orderId,
    VstupUkonu ukon,
  ) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;
    if (!orders[index].canPlanBodyshop && ukon.pobocka == null) {
      throw const ServiceOrderException(
        'Zakázka nemá výchozí plánovač - vyberte, do kterého ji zaplánovat.',
      );
    }
    return orders[index] = orders[index].copyWith(
      canPlanBodyshop: true,
      bodyshopPlan: pridejUkonVPameti(
        orders[index].bodyshopPlan,
        ukon,
        autor: 'Dílna',
      ),
    );
  }

  @override
  Future<ServiceOrderDto?> upravUkonPlanu(
    String orderId,
    int ukonId,
    VstupUkonu ukon,
  ) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;
    return orders[index] = orders[index].copyWith(
      bodyshopPlan: upravUkonVPameti(orders[index].bodyshopPlan!, ukonId, ukon),
    );
  }

  @override
  Future<ServiceOrderDto?> zrusUkonPlanu(String orderId, int ukonId) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;
    final (:plan, :zruseny) = zrusUkonVPameti(
      orders[index].bodyshopPlan!,
      ukonId,
      kdy: DateTime.now(),
      kdo: 'Ukázkový technik',
    );
    return orders[index] = orders[index].copyWith(
      bodyshopPlan: plan,
      vymazatPlan: plan == null,
      cancelledPlanBlocks: [?zruseny, ...orders[index].cancelledPlanBlocks],
    );
  }

  @override
  Future<List<TypUkonu>> nactiTypyUkonu() async => typyUkonuVPameti;

  @override
  Future<PrehledPlanu> nactiPlan(DateTime od, DateTime do_) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    return PrehledPlanu(
      pobocky: pobockyDennihoPlanu,
      polozky: _polozkyPlanu(orders, od, do_),
      kapacity: kapacityVPameti(od, do_),
    );
  }

  @override
  List<PobockaPlanu> get pobockyDennihoPlanu => const [
    PobockaPlanu(kod: '1', nazev: 'Brno'),
    PobockaPlanu(kod: '2', nazev: 'Nupaky'),
    PobockaPlanu(kod: '5', nazev: 'Bubeneč'),
  ];

  @override
  DateTime get dnesDennihoPlanu {
    final ted = DateTime.now();
    return DateTime(ted.year, ted.month, ted.day);
  }

  @override
  Future<List<ZakazkaKPrirazeni>> zakazkyDennihoPlanu(String pobocka) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    return zakazkyKPrirazeniZDto(orders, pobocka);
  }

  /// Ukázkoví lidé klempírny v Brně a Nupakách.
  @override
  Map<String, List<ClovekKapacity>> get vychoziLideKapacity => const {
    '1': [
      ClovekKapacity(
        id: 1,
        jmeno: 'Dvořák Pavel',
        tarify: ['Karosář'],
        dilnaPodleTarifu: Dilna.klempirna,
      ),
      ClovekKapacity(
        id: 2,
        jmeno: 'Novotný Tomáš',
        tarify: ['Karosář'],
        dilnaPodleTarifu: Dilna.klempirna,
      ),
      ClovekKapacity(
        id: 3,
        jmeno: 'Svoboda Marek',
        tarify: ['Mechanik'],
        dilnaPodleTarifu: Dilna.priprava,
      ),
      ClovekKapacity(
        id: 4,
        jmeno: 'Černý Ondřej',
        tarify: ['Lakýrník'],
        dilnaPodleTarifu: Dilna.lakovna,
        awDen: 48,
      ),
    ],
    '2': [
      ClovekKapacity(
        id: 5,
        jmeno: 'Král Josef',
        tarify: ['Karosář'],
        dilnaPodleTarifu: Dilna.klempirna,
      ),
      ClovekKapacity(
        id: 6,
        jmeno: 'Veselý Jan',
        tarify: ['Lakýrník'],
        dilnaPodleTarifu: Dilna.lakovna,
      ),
    ],
  };

  Future<void> _simulateLatency() async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
  }

  int _indexOf(List<ServiceOrderDto> orders, String orderId) =>
      orders.indexWhere((order) => order.id == orderId);

  @override
  Future<List<ServiceOrderDto>> fetchOrders() async {
    final orders = await _ensureLoaded();
    if (_prvniNacteni) {
      _prvniNacteni = false;
      if (latency > Duration.zero) await Future<void>.delayed(latency * 4);
    }
    await _simulateLatency();
    return List.unmodifiable(orders);
  }

  @override
  Future<ServiceOrderDto?> fetchOrder(String orderId) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    return index == -1 ? null : orders[index];
  }

  @override
  Future<List<ServiceOrderDto>> searchOrders(String query) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();

    final hledane = query.trim().toUpperCase().replaceAll(' ', '');
    if (hledane.isEmpty) return const [];

    // Mock nemá archiv uzavřených zakázek, hledá se tedy v tom, co je.
    // Proti API je rozdíl jen v rozsahu dat, ne v chování.
    return orders.where((dto) {
      final prohledavane = [
        dto.id,
        dto.licensePlate,
        dto.vin,
        dto.customerName,
      ].join(' ').toUpperCase().replaceAll(' ', '');
      return prohledavane.contains(hledane);
    }).toList();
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
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;

    final popis =
        nazev ??
        _nabidka
            .firstWhere(
              (stav) => stav.kod == kod,
              orElse: () => NabidkaStavu(kod: kod ?? '', nazev: kod ?? ''),
            )
            .nazev;

    // Nejnovější záznam patří na začátek - stejně jako je vrací server.
    final zaznam = {
      'id': 'stav-${DateTime.now().microsecondsSinceEpoch}',
      'code': kod,
      'label': popis,
      'note': poznamka,
      'author': 'Jan Dvořák',
      'createdAt': DateTime.now().toIso8601String(),
      'defectId': zavadaId,
      'taskId': ukonId,
    };

    final updated = orders[index].copyWith(
      status: popis,
      statusCode: kod,
      statusHistory: [zaznam, ...orders[index].statusHistory],
    );
    orders[index] = updated;
    return updated;
  }

  @override
  Future<ServiceOrderDto?> zadejMisto(String orderId, String misto) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;

    final updated = orders[index].copyWith(
      bay: misto,
      bayAt: DateTime.now().toIso8601String(),
      vymazatMisto: misto.isEmpty,
    );
    orders[index] = updated;
    return updated;
  }

  /// Nabídka odpovídá výchozímu číselníku na serveru, ať ukázková data
  /// vypadají jako ostrá.
  static const _nabidka = [
    NabidkaStavu(kod: 'prijato', nazev: 'Přijato'),
    NabidkaStavu(kod: 'prohlidka', nazev: 'Prohlídka a nafocení'),
    NabidkaStavu(kod: 'rozpocet', nazev: 'Rozpočet'),
    NabidkaStavu(kod: 'ceka_pojistovna', nazev: 'Čeká na pojišťovnu'),
    NabidkaStavu(kod: 'objednano', nazev: 'Díly objednány'),
    NabidkaStavu(kod: 'ceka_dily', nazev: 'Čeká na díly'),
    NabidkaStavu(kod: 'demontaz', nazev: 'Demontáž'),
    NabidkaStavu(kod: 'klempirna', nazev: 'Klempířské práce'),
    NabidkaStavu(kod: 'priprava_lak', nazev: 'Příprava na lak'),
    NabidkaStavu(kod: 'lakovna', nazev: 'Lakovna'),
    NabidkaStavu(kod: 'montaz', nazev: 'Montáž'),
    NabidkaStavu(kod: 'kontrola', nazev: 'Kontrola'),
    NabidkaStavu(kod: 'pripraveno', nazev: 'Připraveno k vyzvednutí'),
    NabidkaStavu(kod: 'vyzvednuto', nazev: 'Vyzvednuto'),
  ];

  @override
  Future<ServiceOrderDto?> ulozPredmetOpravy(
    String orderId,
    String text,
  ) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;

    final orezany = text.trim();
    return orders[index] = orders[index].copyWith(
      repairSubject: orezany.isEmpty ? null : orezany,
      vymazatPredmet: orezany.isEmpty,
    );
  }

  /// Ukázkoví zaměstnanci. Útvary odpovídají ukázkovým zakázkám, ať jde
  /// vyzkoušet nabídka jen z útvaru zakázky.
  static const _zamestnanci = <(int, String, String?)>[
    (501, 'Dvořák Jan', '11211'),
    (502, 'Kříž Martin', '11211'),
    (503, 'Válková Petra', '12211'),
    (504, 'Horáková Martina', '12211'),
    (505, 'Novotný Pavel', '12214'),
    (506, 'Svoboda Tomáš', '14211'),
    (507, 'Černý Lukáš', '13211'),
    (508, 'Procházka David', '11221'),
  ];

  /// Za koho se v ukázce převezme zakázka - přihlášeného mock nezná.
  static const _ja = (500, 'Ukázkový technik', null);

  @override
  Future<NabidkaZpracovatelu> nabidkaZpracovatelu(
    String orderId, {
    bool vsichni = false,
  }) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    final utvar = index == -1 ? null : orders[index].department;
    final kod = utvar?['code'] as String?;
    final jenUtvar =
        !vsichni && kod != null && _zamestnanci.any((z) => z.$3 == kod);

    return NabidkaZpracovatelu(
      utvarZakazky: utvar == null ? null : Department.fromJson(utvar),
      jenUtvar: jenUtvar,
      lide: [
        for (final (id, jmeno, utvarKod) in [_ja, ..._zamestnanci])
          if (!jenUtvar || utvarKod == kod)
            ZamestnanecKVyberu(
              id: id,
              jmeno: jmeno,
              kod: '$id',
              utvar: utvarKod == null
                  ? null
                  : Department(code: utvarKod, label: utvarKod),
            ),
      ]..sort((a, b) => a.jmeno.compareTo(b.jmeno)),
    );
  }

  @override
  Future<ServiceOrderDto?> nastavZpracovatele(
    String orderId,
    int? zamestnanecId,
  ) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;
    if (zamestnanecId == null) {
      return orders[index] = orders[index].copyWith(vymazatZpracovatele: true);
    }
    final kdo = [_ja, ..._zamestnanci].firstWhere(
      (z) => z.$1 == zamestnanecId,
      orElse: () => throw const ServiceOrderException(
        'Takový zaměstnanec v ukázkových datech není.',
      ),
    );
    return orders[index] = orders[index].copyWith(
      assignee: {
        'id': kdo.$1,
        'name': kdo.$2,
        'since': DateTime.now().toIso8601String().substring(0, 19),
        'assignedBy': 'Ukázkový technik',
      },
    );
  }

  @override
  Future<ServiceOrderDto?> prevezmiZakazku(String orderId) =>
      nastavZpracovatele(orderId, _ja.$1);

  /// Ukázkové akce kolem dneška - jedna běží, jedna brzy končí, jedna
  /// teprve začne. V ukázkových datech smí akce zadávat každý.
  late final List<MarketingovaAkce> _akce = () {
    final ted = DateTime.now();
    final dnes = DateTime(ted.year, ted.month, ted.day);
    return [
      MarketingovaAkce(
        id: 'ukazka-1',
        nazev: 'Zimní prohlídka -20 % na práci',
        text:
            'Kontrola vozu před zimou: baterie, stěrače, kapaliny, pneumatiky. '
            'Na práci sleva 20 %, platí pro všechny značky.',
        od: dnes.subtract(const Duration(days: 12)),
        do_: dnes.add(const Duration(days: 40)),
        zadalKdo: 'Marketing',
      ),
      MarketingovaAkce(
        id: 'ukazka-2',
        nazev: 'Stěrače zdarma k servisu',
        text: 'K servisní prohlídce sada předních stěračů zdarma.',
        od: dnes.subtract(const Duration(days: 20)),
        do_: dnes.add(const Duration(days: 4)),
        zadalKdo: 'Marketing',
      ),
      MarketingovaAkce(
        id: 'ukazka-3',
        nazev: 'Přezutí pneumatik s uskladněním',
        text: 'Přezutí a uskladnění kol za zvýhodněnou cenu.',
        od: dnes.add(const Duration(days: 9)),
        do_: dnes.add(const Duration(days: 55)),
        zadalKdo: 'Marketing',
      ),
    ];
  }();

  @override
  Future<PrehledAkci> nactiAkce() async {
    await _simulateLatency();
    final ted = DateTime.now();
    final dnes = DateTime(ted.year, ted.month, ted.day);
    return PrehledAkci(
      akce: [
        for (final a in _akce)
          if (!a.do_.isBefore(dnes)) a,
      ]..sort((a, b) => a.od.compareTo(b.od)),
      muzeUpravovat: true,
    );
  }

  @override
  Future<MarketingovaAkce> ulozAkci(MarketingovaAkce akce) async {
    await _simulateLatency();
    final id = akce.id;
    if (id == null) {
      final nova = akce.copyWith(id: 'ukazka-${_akce.length + 1}');
      _akce.add(nova);
      return nova;
    }
    final i = _akce.indexWhere((a) => a.id == id);
    if (i == -1) throw const ServiceOrderException('Akce nebyla nalezena.');
    return _akce[i] = akce;
  }

  @override
  Future<void> smazAkci(String id) async {
    await _simulateLatency();
    _akce.removeWhere((a) => a.id == id);
  }

  /// Ukázkové technické kampaně - týkají se prvních vozů z ukázkových
  /// zakázek (jednou celým VINem, jednou krátkým).
  final List<TechnickaKampan> _kampane = [
    const TechnickaKampan(
      id: 'ukazka-k1',
      kod: '0061960500',
      nazev: 'Kontrola upevnění airbagu spolujezdce',
      text:
          'Zkontrolovat a případně dotáhnout šrouby modulu airbagu '
          'spolujezdce. Doba práce 0,4 h.',
      zadalKdo: 'Servis',
    ),
    const TechnickaKampan(
      id: 'ukazka-k2',
      kod: '0032760300',
      nazev: 'Aktualizace softwaru řídicí jednotky motoru',
      text: 'Programování přes ISTA, doba práce 0,8 h.',
      zadalKdo: 'Servis',
    ),
  ];
  final Map<String, List<String>> _vinyKampani = {
    'ukazka-k1': ['WBAJN51070G980042', 'G973737', 'WBA00000000000017'],
    'ukazka-k2': ['WBAJN51070G980042'],
  };

  /// FitServis+ - v ukázkových datech ho smí upravovat každý.
  final List<KampanPodleStari> _kampaneStari = [
    const KampanPodleStari(
      id: 'fitservis-plus',
      nazev: 'FitServis+',
      text: 'Kampaň BMW pro vozy starší 48 měsíců.',
      odMesicu: 48,
    ),
  ];

  /// Ukázkové zakázky registraci nemají - dostanou smyšlenou, každá
  /// o rok starší, ať jsou vidět vozy v kampani i mimo ni.
  static String _registrace(int i) {
    final ted = DateTime.now();
    final d = DateTime(ted.year - 1 - i % 8, ted.month, 1);
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-01';
  }

  /// Kampaně k zakázkám podle VINu a stáří - totéž dělá server.
  void _promitniKampane() {
    final orders = _cache;
    if (orders == null) return;
    final ted = DateTime.now();
    // Číslo vozu jako v _vozidlaZeZakazek: pořadí podle SPZ od jedné.
    final spzVozu = {for (final o in orders) o.licensePlate}.toList()..sort();
    for (var i = 0; i < orders.length; i++) {
      final vin = orders[i].vin.toUpperCase();
      final registrace = DateTime.parse(_registrace(i));
      final stari =
          (ted.year - registrace.year) * 12 + ted.month - registrace.month;
      orders[i] = orders[i].copyWith(
        firstRegisteredAt: _registrace(i),
        vehicleId: spzVozu.indexOf(orders[i].licensePlate) + 1,
        // Ukázkový kontakt - jen u každé druhé, jako v Heliosu.
        handoverContact: i.isEven
            ? {
                'id': i + 1,
                'name': orders[i].customerName,
                'phone': '+420 600 000 ${(100 + i) % 1000}',
                'email': 'kontakt$i@example.cz',
              }
            : null,
        // Ukázková přání - u každé třetí zakázky nevyplněná, jako v Heliosu.
        customerWishes: i % 3 == 2
            ? null
            : {
                'wash': i.isEven,
                'washProgram': i.isEven ? 'P${i % 6 + 1}' : null,
                'returnParts': i % 3 == 0,
                'operatingFluids': i.isOdd,
              },
        vehicleColor: _barvy[i % _barvy.length],
        ageCampaigns: [
          for (final k in _kampaneStari)
            if (k.aktivni &&
                stari >= k.odMesicu &&
                (k.doMesicu == null || stari < k.doMesicu!))
              KampanVozidla(id: k.id!, nazev: k.nazev, text: k.text),
        ],
        technicalCampaigns: [
          for (final k in _kampane)
            if (vin.length == 17 &&
                (_vinyKampani[k.id] ?? const []).any(
                  (v) => v == vin || v == vin.substring(10),
                ))
              KampanVozidla(
                id: k.id!,
                kod: k.kod,
                nazev: k.nazev,
                text: k.text,
              ),
        ],
      );
    }
  }

  @override
  Future<PrehledKampani> nactiKampane() async {
    await _simulateLatency();
    return PrehledKampani(
      kampane: [
        for (final k in _kampane)
          k.copyWith(pocetVozidel: _vinyKampani[k.id]?.length ?? 0),
      ],
      muzeUpravovat: true,
    );
  }

  @override
  Future<List<String>> nactiVinyKampane(String id) async {
    await _simulateLatency();
    return [...?_vinyKampani[id]];
  }

  @override
  Future<TechnickaKampan> ulozKampan(
    TechnickaKampan kampan,
    List<String> viny,
  ) async {
    await _simulateLatency();
    final ulozena = kampan.copyWith(
      id: kampan.id ?? 'ukazka-k${_kampane.length + 1}',
      pocetVozidel: viny.length,
    );
    final i = _kampane.indexWhere((k) => k.id == ulozena.id);
    if (i == -1) {
      _kampane.add(ulozena);
    } else {
      _kampane[i] = ulozena;
    }
    _vinyKampani[ulozena.id!] = [...viny];
    _promitniKampane();
    return ulozena;
  }

  @override
  Future<void> smazKampan(String id) async {
    await _simulateLatency();
    _kampane.removeWhere((k) => k.id == id);
    _vinyKampani.remove(id);
    _promitniKampane();
  }

  @override
  Future<PrehledKampaniStari> nactiKampaneStari() async {
    await _simulateLatency();
    return PrehledKampaniStari(
      kampane: [..._kampaneStari],
      muzeUpravovat: true,
    );
  }

  @override
  Future<KampanPodleStari> ulozKampanStari(KampanPodleStari kampan) async {
    await _simulateLatency();
    final ulozena = kampan.copyWith(
      id: kampan.id ?? 'ukazka-s${_kampaneStari.length + 1}',
    );
    final i = _kampaneStari.indexWhere((k) => k.id == ulozena.id);
    if (i == -1) {
      _kampaneStari.add(ulozena);
    } else {
      _kampaneStari[i] = ulozena;
    }
    _promitniKampane();
    return ulozena;
  }

  @override
  Future<ServiceOrderDto?> priradObalku(
    String orderId,
    String kod, {
    bool prepsat = false,
  }) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;
    final jina = orders.indexWhere(
      (o) => o.id != orderId && o.keyEnvelope?['code'] == kod,
    );
    if (jina != -1 && !prepsat) {
      throw ServiceOrderException(
        'Obálka $kod patří zakázce ${orders[jina].id} '
        '(${orders[jina].licensePlate}). Přesunout ji k téhle zakázce?',
        kod: 'envelope_in_use',
      );
    }
    if (jina != -1) orders[jina] = orders[jina].copyWith(vymazatObalku: true);
    return orders[index] = orders[index].copyWith(
      keyEnvelope: {
        'code': kod,
        'branch': kod.substring(1, 4),
        'branchName': pobockyObalek[kod.substring(1, 4)],
        'assignedAt': DateTime.now().toIso8601String().substring(0, 19),
        'assignedBy': 'Ukázkový technik',
      },
    );
  }

  @override
  Future<ServiceOrderDto?> uvolniObalku(String orderId) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;
    return orders[index] = orders[index].copyWith(vymazatObalku: true);
  }

  @override
  Future<ServiceOrderDto?> pridejRucniUkon(
    String orderId, {
    required String nazev,
    String? poznamka,
  }) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;
    return orders[index] = orders[index].copyWith(
      manualTasks: [
        ...orders[index].manualTasks,
        RucniUkon(
          id: 'ukon-${DateTime.now().microsecondsSinceEpoch}',
          nazev: nazev,
          poznamka: poznamka,
          pridal: 'Jan Dvořák',
          pridano: DateTime.now(),
        ),
      ],
    );
  }

  @override
  Future<ServiceOrderDto?> smazRucniUkon(String orderId, String ukonId) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;
    return orders[index] = orders[index].copyWith(
      manualTasks: [
        for (final ukon in orders[index].manualTasks)
          if (ukon.id != ukonId) ukon,
      ],
    );
  }

  @override
  Future<ServiceOrderDto?> dokonciStav(String orderId, String zaznamId) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;

    final updated = orders[index].copyWith(
      statusHistory: [
        for (final zaznam in orders[index].statusHistory)
          if (zaznam['id'] == zaznamId)
            {
              ...zaznam,
              'finishedAt': DateTime.now().toIso8601String(),
              'finishedBy': 'Ukázkový technik',
            }
          else
            zaznam,
      ],
    );
    orders[index] = updated;
    return updated;
  }

  @override
  Future<ServiceOrderDto?> zrusStav(String orderId, String zaznamId) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;

    final zaznam = {
      for (final z in orders[index].statusHistory)
        if (z['id'] == zaznamId) z,
    }.firstOrNull;
    if (zaznam == null) return orders[index];
    final zbyle = orders[index].statusHistory
        .where((z) => z['id'] != zaznamId)
        .toList();

    return orders[index] = orders[index].copyWith(
      status: zbyle.isEmpty ? null : zbyle.first['label'] as String?,
      statusCode: zbyle.isEmpty ? null : zbyle.first['code'] as String?,
      statusHistory: zbyle,
      cancelledStatuses: [
        {
          ...zaznam,
          'cancelledAt': DateTime.now().toIso8601String(),
          'cancelledBy': 'Ukázkový technik',
        },
        ...orders[index].cancelledStatuses,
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
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;
    final historie = [
      for (final z in orders[index].statusHistory)
        if (z['id'] == zaznamId)
          {
            ...z,
            if (kod != null) ...{
              'code': kod,
              'label': _nabidka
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
            'editedAt': DateTime.now().toIso8601String(),
            'editedBy': 'Ukázkový technik',
          }
        else
          z,
    ];
    return orders[index] = orders[index].copyWith(
      status: historie.isEmpty ? null : historie.first['label'] as String?,
      statusCode: historie.isEmpty ? null : historie.first['code'] as String?,
      statusHistory: historie,
    );
  }

  @override
  Future<List<NabidkaStavu>> nabidkaStavu({String? poradac}) async {
    // Ukázková data mají jen výchozí stavy - pořadače s vlastním
    // seznamem tu nejsou.
    await _simulateLatency();
    return _nabidka;
  }

  @override
  Future<ServiceOrderDto?> addNote({
    required String orderId,
    required String text,
    required String author,
    bool zvyraznit = false,
  }) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;

    final note = OrderNoteDto(
      id: 'N-${DateTime.now().microsecondsSinceEpoch}',
      text: text,
      author: author,
      createdAt: DateTime.now().toIso8601String(),
      highlighted: zvyraznit,
    );
    final updated = orders[index].copyWith(
      notes: [note, ...orders[index].notes],
    );
    orders[index] = updated;
    return updated;
  }

  static const _skupiny = [
    SkupinaKVyberu(kod: 'prijem', nazev: 'Příjem'),
    SkupinaKVyberu(kod: 'dilna', nazev: 'Dílna'),
  ];

  @override
  Future<List<SkupinaKVyberu>> nabidkaSkupin() async {
    await _simulateLatency();
    return _skupiny;
  }

  @override
  Future<ServiceOrderDto?> nastavSkupinu(String orderId, String? kod) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;
    final skupina = _skupiny.where((s) => s.kod == kod).firstOrNull;
    final updated = orders[index].copyWith(
      group: skupina == null
          ? null
          : {
              'code': skupina.kod,
              'label': skupina.nazev,
              'since': DateTime.now().toIso8601String().substring(0, 19),
              'assignedBy': null,
            },
      vymazatSkupinu: skupina == null,
    );
    orders[index] = updated;
    return updated;
  }

  @override
  Future<ServiceOrderDto?> zvyrazniPoznamku({
    required String orderId,
    required String noteId,
    required bool zvyraznit,
  }) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;
    final updated = orders[index].copyWith(
      notes: [
        for (final n in orders[index].notes)
          n.id == noteId ? n.copyWith(highlighted: zvyraznit) : n,
      ],
    );
    orders[index] = updated;
    return updated;
  }

  @override
  Future<ServiceOrderDto?> setWorkItemDone({
    required String orderId,
    required String workItemId,
    required bool isDone,
  }) async {
    final orders = await _ensureLoaded();
    await _simulateLatency();
    final index = _indexOf(orders, orderId);
    if (index == -1) return null;

    final updated = orders[index].copyWith(
      workItems: orders[index].workItems
          .map(
            (item) =>
                item.id == workItemId ? item.copyWith(isDone: isDone) : item,
          )
          .toList(),
    );
    orders[index] = updated;
    return updated;
  }

  /// Mock nemá zrcadlo vozidel - vozidla skládá ze zakázek podle SPZ.
  /// Pořadí je stálé (podle SPZ), ať má vůz mezi voláními stejné `id`.
  Future<List<List<ServiceOrderDto>>> _vozidlaZeZakazek() async {
    final orders = await _ensureLoaded();
    final podleSpz = <String, List<ServiceOrderDto>>{};
    for (final dto in orders) {
      podleSpz.putIfAbsent(dto.licensePlate, () => []).add(dto);
    }
    final spz = podleSpz.keys.toList()..sort();
    return [for (final s in spz) podleSpz[s]!];
  }

  @override
  Future<List<NalezeneVozidlo>> hledejVozidla(String dotaz) async {
    final vozidla = await _vozidlaZeZakazek();
    await _simulateLatency();

    String kod(String s) => s.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
    final hledane = kod(dotaz);
    if (hledane.length < 3) return const [];

    return [
      for (var i = 0; i < vozidla.length; i++)
        if (kod(vozidla[i].first.licensePlate).contains(hledane) ||
            kod(vozidla[i].first.vin).contains(hledane))
          NalezeneVozidlo(
            id: i + 1,
            spz: vozidla[i].first.licensePlate,
            vin: vozidla[i].first.vin,
            model: vozidla[i].first.model,
            majitel: vozidla[i].first.customerName,
            pocetZakazek: vozidla[i].length,
          ),
    ];
  }

  @override
  Future<KartaVozidla?> kartaVozidla(int id) async {
    final vozidla = await _vozidlaZeZakazek();
    await _simulateLatency();
    if (id < 1 || id > vozidla.length) return null;

    final zakazky = vozidla[id - 1];
    final prvni = zakazky.first;
    return KartaVozidla(
      id: id,
      spz: prvni.licensePlate,
      vin: prvni.vin,
      model: prvni.model,
      majitel: MajitelVozidla(nazev: prvni.customerName),
      zakazky: [for (final dto in zakazky) dto.toDomain()],
    );
  }

  @override
  Future<bool> serverBezi() async => true;

  @override
  Future<void> synchronizuj() => _simulateLatency();

  /// Ukázková uloženka - zimní sada ve skladu, u každého vozu stejná.
  @override
  Future<List<UlozenkaPneu>> ulozenkyZakazky(String orderId) async {
    await _simulateLatency();
    return [
      UlozenkaPneu(
        id: 1,
        cislo: 'UBSL006451',
        stav: 'Uložen',
        zimni: true,
        pocet: 4,
        ulozeno: DateTime(2026, 4, 2),
        umisteni: 'Regál B2',
        kola: [
          for (final (pozice, mm) in [
            ('LP', 6.0),
            ('PP', 6.0),
            ('LZ', 4.5),
            ('PZ', 3.5),
          ])
            KoloUlozenky(
              pozice: pozice,
              vyrobce: 'GOODYEAR',
              vzorek: 'UltraGrip Performance 3',
              rozmer: '255/45 R20',
              dezen: mm,
              dot: '2625',
              indexRychlosti: 'V',
              indexNosnosti: 105,
            ),
        ],
      ),
    ];
  }

  /// Ukázkový materiál - u každé zakázky stejný, z každé skupiny něco.
  @override
  Future<MaterialZakazky?> materialZakazky(String orderId) async {
    await _simulateLatency();
    final ted = DateTime.now();
    return MaterialZakazky(
      pozadano: 8,
      nevyrizeno: 1,
      objednano: 2,
      vRezervaci: 3,
      vydano: 2,
      cekaOd: ted.subtract(const Duration(days: 2)),
      objednanoUDodavatele: 5,
      dodanoOdDodavatele: 3,
      dodanoPosledni: ted.subtract(const Duration(days: 1)),
      aktualizovano: ted.subtract(const Duration(minutes: 3)),
    );
  }

  /// Ukázková data - bez omezení.
  @override
  Future<MojePrava> mojePrava() async => MojePrava.vse;

  /// Ukázkoví uživatelé - jen v paměti.
  final List<UzivatelSpravy> _uzivatele = [
    const UzivatelSpravy(
      email: 'dilna@renocar.cz',
      jmeno: 'Dílna',
      role: 'admin',
    ),
    const UzivatelSpravy(
      email: 'jan.dvorak@renocar.cz',
      jmeno: 'Jan Dvořák',
      planovac: {'1': 'W', '2': 'R'},
      prava: {'10026': 'W', '16877': 'W', '16015': 'R'},
    ),
    const UzivatelSpravy(
      email: 'petr.kucera@renocar.cz',
      jmeno: 'Petr Kučera',
      prava: {'10026': 'W'},
    ),
  ];

  static const _pobockyPlanu = [
    PobockaPlanu(kod: '1', nazev: 'Brno'),
    PobockaPlanu(kod: '2', nazev: 'Nupaky'),
    PobockaPlanu(kod: '5', nazev: 'Bubeneč'),
  ];

  static const _poradace = [
    PoradacSpravy(kod: '10026', nazev: 'BMW BSL', pobockaNazev: 'Brno'),
    PoradacSpravy(kod: '16877', nazev: 'MOT BSL', pobockaNazev: 'Brno'),
    PoradacSpravy(kod: '16015', nazev: 'BMW CLI', pobockaNazev: 'Čestlice'),
    PoradacSpravy(kod: '16879', nazev: 'BMW CSK', pobockaNazev: 'Česká'),
    PoradacSpravy(kod: '17362', nazev: 'MOT CSK', pobockaNazev: 'Česká'),
    PoradacSpravy(kod: '17350', nazev: 'BMW PBU', pobockaNazev: 'Bubeneč'),
  ];

  @override
  Future<PrehledMonitoringu> nactiMonitoring(int dni) async {
    await _simulateLatency();
    return ukazkovyMonitoring(dni);
  }

  @override
  Future<OsaMonitoringu> nactiOsuMonitoringu(String email, int dni) async {
    await _simulateLatency();
    return ukazkovaOsa(email);
  }

  @override
  Future<ReportDobStavu> nactiDobyStavu(
    DotazReportu dotaz, {
    String? stav,
  }) async {
    await _simulateLatency();
    return ukazkovyReport(dotaz, stav: stav);
  }

  @override
  Future<StrankaLogu> nactiLog(DruhLogu druh, Map<String, String> dotaz) async {
    await _simulateLatency();
    return ukazkovyLog(druh, dotaz);
  }

  @override
  Future<VolbyLogu> nactiVolbyLogu() async => ukazkoveVolbyLogu;

  @override
  Future<PrehledUzivatelu> nactiUzivatele() async {
    await _simulateLatency();
    return PrehledUzivatelu(
      poradace: _poradace,
      pobockyPlanu: _pobockyPlanu,
      uzivatele: [..._uzivatele],
    );
  }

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
    await _simulateLatency();
    final i = _uzivatele.indexWhere((u) => u.email == email);
    final novy = UzivatelSpravy(
      email: email,
      role: role,
      kapacita: kapacita ?? (i == -1 ? const {} : _uzivatele[i].kapacita),
      // Jako služba: reporty jen u pořadače s přístupem.
      reporty: {
        for (final p in reporty ?? (i == -1 ? const {} : _uzivatele[i].reporty))
          if (prava[p] != null) p,
      },
      exportZakazek: exportZakazek ?? (i != -1 && _uzivatele[i].exportZakazek),
      planovac: planovac == null
          ? (i == -1 ? const {} : _uzivatele[i].planovac)
          : {
              for (final MapEntry(:key, :value) in planovac.entries)
                key: ?value,
            },
      prava: {for (final MapEntry(:key, :value) in prava.entries) key: ?value},
    );
    if (i == -1) {
      _uzivatele.add(novy);
    } else {
      _uzivatele[i] = UzivatelSpravy(
        email: email,
        jmeno: _uzivatele[i].jmeno,
        prihlasen: _uzivatele[i].prihlasen,
        role: role,
        planovac: novy.planovac,
        kapacita: novy.kapacita,
        reporty: novy.reporty,
        exportZakazek: novy.exportZakazek,
        prava: novy.prava,
      );
    }
  }

  /// Příjmy jen v paměti, se stejnými pravidly jako server.
  final PametovyPrijem _prijmy = PametovyPrijem();

  Future<Prijem> _sPrijmem(Prijem Function() akce) async {
    await _simulateLatency();
    try {
      return akce();
    } on StateError catch (chyba) {
      throw ServiceOrderException(chyba.message);
    }
  }

  @override
  Future<Prijem> prijemZakazky(String orderId) =>
      _sPrijmem(() => _prijmy.nacti(orderId));

  @override
  Future<Prijem> zmenPolozku(String orderId, String kod, ZmenaPolozky zmena) =>
      _sPrijmem(() => _prijmy.zmen(orderId, kod, zmena));

  @override
  Future<Prijem> dokonciPrijem(String orderId) =>
      _sPrijmem(() => _prijmy.dokonci(orderId));

  @override
  Future<Prijem> znovuOtevriPrijem(String orderId) =>
      _sPrijmem(() => _prijmy.znovuOtevri(orderId));

  /// Fotky jen v paměti - bez serveru se ukládají, dokud appka běží.
  final Map<String, List<Fotka>> _fotky = {};
  final Map<String, Uint8List> _bajtyFotek = {};

  @override
  Future<List<Fotka>> fotkyZakazky(String orderId) async {
    await _simulateLatency();
    return List.of(_fotky[orderId] ?? const []);
  }

  @override
  Future<Fotka> nahrajFotku(
    String orderId,
    KategorieFotky kategorie,
    Uint8List jpeg, {
    String? pobocka,
    String? klic,
    void Function(int odeslano)? onPrubeh,
    Future<void>? preruseni,
  }) async {
    await _jakoNahravani(jpeg.length, onPrubeh, preruseni);
    final fotka = Fotka(
      id: 'mock-${DateTime.now().microsecondsSinceEpoch}',
      kategorie: kategorie,
      nahranoAt: DateTime.now(),
      nahralKdo: 'Mock',
    );
    _bajtyFotek[fotka.id] = jpeg;
    _fotky.putIfAbsent(orderId, () => []).insert(0, fotka);
    return fotka;
  }

  /// Nic se nikam neposílá, jen se ukáže stejný průběh jako naostro.
  Future<void> _jakoNahravani(
    int velikost,
    void Function(int odeslano)? onPrubeh,
    Future<void>? preruseni,
  ) async {
    var zastaveno = false;
    unawaited(preruseni?.then((_) => zastaveno = true));
    for (final cast in const [0.3, 0.7, 1.0]) {
      await _simulateLatency();
      if (zastaveno) throw const NahravaniPreruseno();
      onPrubeh?.call((velikost * cast).round());
    }
  }

  /// Videa zůstávají v dočasné složce telefonu, uklidí se při dalším
  /// spuštění aplikace.
  final Map<String, String> _videa = {};

  @override
  Future<Fotka> nahrajVideo(
    String orderId,
    KategorieFotky kategorie,
    String cesta, {
    String? pobocka,
    String? klic,
    void Function(int odeslano)? onPrubeh,
    Future<void>? preruseni,
  }) async {
    await _jakoNahravani(await File(cesta).length(), onPrubeh, preruseni);
    final video = Fotka(
      id: 'mock-${DateTime.now().microsecondsSinceEpoch}',
      kategorie: kategorie,
      nahranoAt: DateTime.now(),
      nahralKdo: 'Mock',
      jeVideo: true,
      delka: (await prectiVideo(cesta))?.delka,
    );
    // Appka po „nahrání" svůj soubor smaže.
    final kopie = cesta.replaceFirst(RegExp(r'\.mp4$'), '-ukazka.mp4');
    await File(cesta).copy(kopie);
    _videa[video.id] = kopie;
    _fotky.putIfAbsent(orderId, () => []).insert(0, video);
    return video;
  }

  @override
  Future<Uri> odkazNaVideo(String id) async => Uri.file(_videa[id]!);

  @override
  Future<List<String>> slozkyPobocek() async {
    await _simulateLatency();
    return const ['Brno', 'Bubenec', 'Ceska', 'Cestlice', 'KCP'];
  }

  @override
  Future<Uint8List> stahniFotku(String id) async {
    final bajty = _bajtyFotek[id];
    if (bajty == null) {
      throw StateError('Fotka $id v mocku není.');
    }
    return bajty;
  }

  /// Ukázková data náhledy nezmenšují - fotky v mocku jsou malé.
  @override
  Future<Uint8List> stahniNahled(String id) => stahniFotku(id);

  @override
  Future<void> smazFotku(String id) async {
    _bajtyFotek.remove(id);
    if (_videa.remove(id) case final cesta?) await File(cesta).delete();
    for (final seznam in _fotky.values) {
      seznam.removeWhere((fotka) => fotka.id == id);
    }
  }

  /// Dokumenty jen v paměti, stejně jako fotky.
  final Map<String, List<Dokument>> _dokumenty = {};
  final Map<String, Uint8List> _bajtyDokumentu = {};

  @override
  Future<List<Dokument>> dokumentyZakazky(String orderId) async {
    await _simulateLatency();
    return List.of(_dokumenty[orderId] ?? const []);
  }

  /// Každá ukázková zakázka má v Heliosu jeden zakázkový list - ať je
  /// karta Dokumenty Helios vidět i bez firemní sítě.
  @override
  Future<List<Dokument>> dokumentyHeliosu(String orderId) async {
    await _simulateLatency();
    final orders = await _ensureLoaded();
    final index = _indexOf(orders, orderId);
    if (index < 0) return const [];
    final prijato = orders[index].receivedAt;
    return [
      Dokument(
        id: _ukazkovyZakazkovyList,
        nazev: 'Zakázkový list $orderId.pdf',
        velikost: null,
        zmenenoAt: prijato == null ? null : DateTime.tryParse(prijato),
        zHeliosu: true,
      ),
    ];
  }

  static const _ukazkovyZakazkovyList = 'helios-ukazka';

  /// Ukázkový protokol - stejné ukázkové PDF jako zakázkový list.
  static const _ukazkovyProtokol = 'protokol-ukazka';

  @override
  Future<Dokument> vytvorProtokol(String orderId) async {
    await _simulateLatency();
    return Dokument(
      id: _ukazkovyProtokol,
      nazev: 'Protokol $orderId.pdf',
      velikost: null,
      zmenenoAt: DateTime.now(),
    );
  }

  @override
  Future<Dokument> nahrajDokument(
    String orderId,
    String nazev,
    Uint8List data, {
    String? pobocka,
  }) async {
    await _simulateLatency();
    final dokument = Dokument(
      id: 'mock-dok-${DateTime.now().microsecondsSinceEpoch}',
      nazev: nazev,
      velikost: data.length,
      zmenenoAt: DateTime.now(),
    );
    _bajtyDokumentu[dokument.id] = data;
    _dokumenty.putIfAbsent(orderId, () => []).insert(0, dokument);
    return dokument;
  }

  @override
  Future<Uint8List> stahniDokument(String orderId, String id) async {
    if (id == _ukazkovyZakazkovyList || id == _ukazkovyProtokol) {
      final data = await _bundle.load('assets/mock/zakazkovy_list_ukazka.pdf');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    }
    final bajty = _bajtyDokumentu[id];
    if (bajty == null) throw StateError('Dokument $id v mocku není.');
    return bajty;
  }

  @override
  Future<Uint8List> stahniNahledDokumentu(
    String orderId,
    String id, {
    bool velky = false,
  }) => stahniDokument(orderId, id);
}

/// Řádky plánu ze zakázek v paměti - totéž skládá server.
List<PolozkaPlanu> _polozkyPlanu(
  List<ServiceOrderDto> orders,
  DateTime od,
  DateTime do_,
) {
  return [
    for (final o in orders)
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
          zakazka: o.toDomain(),
        ),
  ];
}

/// Nabídka denního plánu z rozdělaných zakázek - i pro testovací zdroj.
List<ZakazkaKPrirazeni> zakazkyKPrirazeniZDto(
  Iterable<ServiceOrderDto> orders,
  String pobocka,
) => [
  for (final o in orders)
    if (o.canPlanBodyshop && o.branch?['code'] == pobocka)
      zakazkaKPrirazeni(
        id: o.id,
        spz: o.licensePlate,
        model: o.model,
        zakaznik: o.customerName,
        termin: DateTime.tryParse(o.dueAt ?? ''),
        plan: o.bodyshopPlan == null
            ? null
            : PlanKlempirny.fromJson(o.bodyshopPlan!),
        zavady: [
          for (final z in o.toDomain().zavady)
            if (int.tryParse(z.id) case final id?)
              (id: id, nazev: z.nazevKroku),
        ],
      ),
];

/// Ukázkové barvy BMW a MINI - kód laku z číselníku Heliosu.
const _barvy = <Map<String, dynamic>>[
  {'code': '475', 'name': 'Black Sapphire metalíza'},
  {'code': '300', 'name': 'Alpinweiss III'},
  {'code': 'C4P', 'name': 'Brooklyn Grey metalíza'},
  {'code': '416', 'name': 'Carbon Black metalíza'},
];
