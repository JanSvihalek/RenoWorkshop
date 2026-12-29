import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../../core/log/log_udalosti.dart';
import '../../domain/repositories/service_order_repository.dart';
import '../../domain/entities/dilensky_stav.dart';
import '../../domain/entities/moje_prava.dart';
import '../../domain/entities/plan_klempirny.dart';
import '../../domain/entities/zpracovatel.dart';
import '../../../akce/data/akce_data_source.dart';
import '../../../akce/data/kampane_data_source.dart';
import '../../../akce/domain/kampan_podle_stari.dart';
import '../../../akce/domain/marketingova_akce.dart';
import '../../../akce/domain/technicka_kampan.dart';
import '../../../plan/data/denni_plan_data_source.dart';
import '../../../plan/data/plan_data_source.dart';
import '../../../plan/domain/denni_plan.dart';
import '../../../plan/domain/kapacita.dart';
import '../../../plan/domain/prehled_planu.dart';
import '../../../fotodokumentace/data/fotky_data_source.dart';
import '../../../fotodokumentace/domain/entities/dokument.dart';
import '../../../fotodokumentace/domain/entities/fotka.dart';
import '../../../prijem/data/prijem_data_source.dart';
import '../../../prijem/domain/entities/prijem.dart';
import '../../../vozidla/data/vozidla_data_source.dart';
import '../../../vozidla/domain/entities/vozidlo.dart';
import '../../../settings/data/nastaveni_uctu_data_source.dart';
import '../../../ulozenky/data/ulozenky_data_source.dart';
import '../../../ulozenky/domain/ulozenka_pneu.dart';
import '../../../material/data/material_data_source.dart';
import '../../../material/domain/material_zakazky.dart';
import '../../../diagnostika/data/diagnostika_data_source.dart';
import '../../../diagnostika/domain/diagnostika.dart';
import '../../../monitoring/domain/logy.dart';
import '../../../monitoring/domain/monitoring.dart';
import '../../../reporty/domain/reporty.dart';
import '../../../novinky/novinky.dart';
import '../../../zakaznik/odkaz_zakaznika.dart';
import '../../../pruvodce/data/pruvodce_data_source.dart';
import '../../../uzivatele/data/uzivatele_data_source.dart';
import '../../../uzivatele/domain/uzivatele.dart';
import '../../../zarizeni/data/zarizeni_data_source.dart';
import '../../../zarizeni/domain/zarizeni.dart';
import '../dtos/service_order_dto.dart';
import 'service_order_data_source.dart';
import '../../../../core/chyby/zobrazeni_chyby.dart';

/// Zdroj dat nad REST API RenoWorkshopu (služba na RENDCAPP).
///
/// API stojí mezi appkou a Heliosem: samo si drží projekci zakázek
/// z DMS a k tomu dílenský stav, který v Heliosu není. Appka tedy nikdy
/// nemluví s databází DMS přímo.
///
/// Autorizace: Firebase ID token v hlavičce `Authorization`. Token dodává
/// [tokenProvider], aby datová vrstva nezávisela na Firebase a šla testovat.
class RestServiceOrderDataSource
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
        DenniPlanDataSource,
        UzivateleDataSource,
        ZarizeniDataSource,
        MonitoringDataSource,
        ReportyDataSource,
        LogyDataSource,
        NovinkyDataSource,
        OdkazZakaznikaDataSource,
        PruvodceDataSource,
        OdesilaniUdalosti {
  RestServiceOrderDataSource({
    required Uri baseUrl,
    required Future<String?> Function() tokenProvider,
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
    void Function(String nazev, String detail)? onChyba,
    void Function(String zprava)? onPrihlaseniVyprselo,
    String? Function()? verze,
    ({String klic, String popis})? Function()? zarizeni,
  }) : _baseUrl = baseUrl,
       _tokenProvider = tokenProvider,
       _client = client ?? http.Client(),
       _onChyba = onChyba,
       _onPrihlaseniVyprselo = onPrihlaseniVyprselo,
       _verze = verze,
       _zarizeni = zarizeni;

  final Uri _baseUrl;
  final Future<String?> Function() _tokenProvider;
  final http.Client _client;

  /// Výpadek sítě nebo chyba serveru - pro log událostí. Ve službě se
  /// nepovedený požadavek zapíše sám, ale ten, který k ní nedošel, ne.
  final void Function(String nazev, String detail)? _onChyba;

  /// Přihlášení je starší, než služba dovoluje (`login_expired`).
  final void Function(String zprava)? _onPrihlaseniVyprselo;

  /// Verze aplikace do logů služby - načítá se až po startu, proto funkce.
  final String? Function()? _verze;

  /// Klíč a popis zařízení (core/zarizeni) - služba podle něj zařízení
  /// pozná a zablokované nepustí.
  final ({String klic, String popis})? Function()? _zarizeni;

  /// Chyby při odesílání logu se nehlásí do logu - jinak by bez sítě
  /// každý pokus přidal další záznam.
  void _hlas(String nazev, String path, String detail) {
    if (path == 'events') return;
    _onChyba?.call(nazev, '${path.split('?').first}: $detail');
  }

  @override
  Future<void> odesliUdalosti(
    List<Map<String, Object?>> udalosti, {
    required String zarizeni,
    String? verze,
  }) async {
    await _send(
      'POST',
      'events',
      body: {'device': zarizeni, 'appVersion': verze, 'events': udalosti},
    );
  }

  /// Dílenská wi-fi bývá vrtkavá - radši chybu než nekonečné čekání.
  final Duration timeout;

  @override
  Future<List<ServiceOrderDto>> fetchOrders() async {
    final data = await _send('GET', 'orders');
    if (data is! List) {
      throw const ServiceOrderException('Server vrátil neočekávaná data.');
    }
    return data
        .map((item) => ServiceOrderDto.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<ServiceOrderDto?> fetchOrder(String orderId) async {
    final data = await _send('GET', 'orders/${Uri.encodeComponent(orderId)}');
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<List<ServiceOrderDto>> searchOrders(String query) async {
    final data = await _send(
      'GET',
      'orders/search?q=${Uri.encodeQueryComponent(query)}',
    );
    if (data is! List) {
      throw const ServiceOrderException('Server vrátil neočekávaná data.');
    }
    return data
        .map((item) => ServiceOrderDto.fromJson(item as Map<String, dynamic>))
        .toList();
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
    final data = await _send(
      'POST',
      'orders/${Uri.encodeComponent(orderId)}/stavy',
      body: {
        'code': ?kod,
        'label': ?nazev,
        'note': ?poznamka,
        'bay': ?misto,
        'defectId': ?zavadaId,
        'taskId': ?ukonId,
      },
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> zadejMisto(String orderId, String misto) async {
    final data = await _send(
      'PUT',
      'orders/${Uri.encodeComponent(orderId)}/bay',
      body: {'bay': misto},
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> ulozPredmetOpravy(
    String orderId,
    String text,
  ) async {
    final data = await _send(
      'PUT',
      'orders/${Uri.encodeComponent(orderId)}/repair-subject',
      body: {'text': text},
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<NabidkaZpracovatelu> nabidkaZpracovatelu(
    String orderId, {
    bool vsichni = false,
  }) async {
    final data = await _send(
      'GET',
      'orders/${Uri.encodeComponent(orderId)}/assignees'
          '${vsichni ? '?all=1' : ''}',
    );
    if (data == null) throw ServiceOrderNotFoundException(orderId);
    return NabidkaZpracovatelu.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> nastavZpracovatele(
    String orderId,
    int? zamestnanecId,
  ) async {
    final data = await _send(
      'PUT',
      'orders/${Uri.encodeComponent(orderId)}/assignee',
      body: {'employeeId': zamestnanecId},
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> prevezmiZakazku(String orderId) async {
    final data = await _send(
      'PUT',
      'orders/${Uri.encodeComponent(orderId)}/assignee/me',
      body: const <String, Object?>{},
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<PrehledAkci> nactiAkce() async {
    final data = await _send('GET', 'campaigns');
    if (data == null) return const PrehledAkci(akce: [], muzeUpravovat: false);
    return PrehledAkci.fromJson(_asMap(data));
  }

  @override
  Future<MarketingovaAkce> ulozAkci(MarketingovaAkce akce) async {
    final id = akce.id;
    final data = await _send(
      id == null ? 'POST' : 'PUT',
      id == null ? 'campaigns' : 'campaigns/${Uri.encodeComponent(id)}',
      body: akce.toJson(),
    );
    if (data == null) {
      throw const ServiceOrderException('Server akci nevrátil.');
    }
    return MarketingovaAkce.fromJson(_asMap(data));
  }

  @override
  Future<void> smazAkci(String id) async {
    await _send('DELETE', 'campaigns/${Uri.encodeComponent(id)}');
  }

  @override
  Future<ServiceOrderDto?> pridejUkonPlanu(
    String orderId,
    VstupUkonu ukon,
  ) async {
    final data = await _send(
      'POST',
      'orders/${Uri.encodeComponent(orderId)}/bodyshop-plan/blocks',
      body: ukon.toJson(),
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> upravUkonPlanu(
    String orderId,
    int ukonId,
    VstupUkonu ukon,
  ) async {
    final data = await _send(
      'PUT',
      'orders/${Uri.encodeComponent(orderId)}/bodyshop-plan/blocks/$ukonId',
      body: ukon.toJson(),
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> zrusUkonPlanu(String orderId, int ukonId) async {
    final data = await _send(
      'POST',
      'orders/${Uri.encodeComponent(orderId)}'
          '/bodyshop-plan/blocks/$ukonId/zruseni',
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<List<TypUkonu>> nactiTypyUkonu() async {
    final data = await _send('GET', 'bodyshop-plan/types');
    return [
      for (final t in data as List<dynamic>? ?? const [])
        TypUkonu.fromJson(_asMap(t)),
    ];
  }

  @override
  Future<PrehledPlanu> nactiPlan(DateTime od, DateTime do_) async {
    final data = await _send(
      'GET',
      'bodyshop-plan?from=${_den(od)}&to=${_den(do_)}',
    );
    if (data == null) throw const ServiceOrderException('Plán se nenačetl.');
    return PrehledPlanu.fromJson(
      _asMap(data),
      // Řádek plánu je celá zakázka jako v /orders a k ní plán.
      zakazka: (radek) => radek.containsKey('id')
          ? ServiceOrderDto.fromJson(radek).toDomain()
          : null,
    );
  }

  @override
  Future<PrehledKapacity> nactiKapacitu(String pobocka) async {
    final data = await _send(
      'GET',
      'bodyshop-plan/capacity?branch=${Uri.encodeQueryComponent(pobocka)}',
    );
    if (data == null) {
      throw const ServiceOrderException('Kapacita se nenačetla.');
    }
    return PrehledKapacity.fromJson(_asMap(data));
  }

  @override
  Future<void> zaradCloveka(int id, String? dilna) async {
    await _send(
      'PUT',
      'bodyshop-plan/capacity/people/$id',
      body: {'workshop': dilna},
    );
  }

  @override
  Future<void> nastavKapacituCloveka(int id, int aw) async {
    await _send(
      'PUT',
      'bodyshop-plan/capacity/people/$id/capacity',
      body: {'aw': aw},
    );
  }

  @override
  Future<void> pridejNepritomnost(int id, DateTime od, DateTime do_) async {
    await _send(
      'POST',
      'bodyshop-plan/capacity/people/$id/absences',
      body: {'from': _den(od), 'to': _den(do_)},
    );
  }

  @override
  Future<void> smazNepritomnost(int id) async {
    await _send('DELETE', 'bodyshop-plan/capacity/absences/$id');
  }

  @override
  Future<void> ulozKapacituDne(
    String pobocka,
    DateTime den,
    Dilna dilna,
    int? aw,
  ) async {
    await _send(
      'PUT',
      'bodyshop-plan/capacity/days',
      body: {
        'branch': pobocka,
        'day': _den(den),
        'workshop': dilna.kod,
        'aw': aw,
      },
    );
  }

  @override
  Future<DenniPlan> nactiDenniPlan({String? pobocka, DateTime? den}) async {
    final data = await _send(
      'GET',
      Uri(
        path: 'day-plan',
        queryParameters: {
          'branch': ?pobocka,
          if (den != null) 'date': _den(den),
        },
      ).toString(),
    );
    if (data == null) {
      throw const ServiceOrderException('Denní plán se nenačetl.');
    }
    return DenniPlan.fromJson(_asMap(data));
  }

  @override
  Future<List<ZakazkaKPrirazeni>> nactiZakazkyKPrirazeni(String pobocka) async {
    final data = await _send(
      'GET',
      'day-plan/orders?branch=${Uri.encodeQueryComponent(pobocka)}',
    );
    if (data == null) {
      throw const ServiceOrderException('Zakázky se nenačetly.');
    }
    return [
      for (final z in _asMap(data)['orders'] as List<dynamic>? ?? const [])
        ZakazkaKPrirazeni.fromJson(z as Map<String, dynamic>),
    ];
  }

  @override
  Future<void> pridejPraci({
    required String pobocka,
    required DateTime den,
    required String zakazkaId,
    required VstupPrace vstup,
    UkolKPrirazeni? ukol,
  }) async {
    await _send(
      'POST',
      'day-plan/assignments',
      body: {
        'branch': pobocka,
        'date': _den(den),
        'orderId': zakazkaId,
        ...vstup.toJson(),
        if (ukol != null)
          ukol.druh == DruhUkolu.ukon ? 'plannerTaskId' : 'defectId': ukol.id,
      },
    );
  }

  @override
  Future<void> upravPraci(int id, VstupPrace vstup) async {
    await _send('PUT', 'day-plan/assignments/$id', body: vstup.toJson());
  }

  @override
  Future<void> zrusPraci(int id) async {
    await _send('DELETE', 'day-plan/assignments/$id');
  }

  static String _den(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  @override
  Future<PrehledKampani> nactiKampane() async {
    final data = await _send('GET', 'technical-campaigns');
    if (data == null) {
      return const PrehledKampani(kampane: [], muzeUpravovat: false);
    }
    return PrehledKampani.fromJson(_asMap(data));
  }

  @override
  Future<List<String>> nactiVinyKampane(String id) async {
    final data = await _send(
      'GET',
      'technical-campaigns/${Uri.encodeComponent(id)}/vins',
    );
    if (data == null) return const [];
    return [
      for (final vin in _asMap(data)['vins'] as List<dynamic>? ?? const [])
        vin as String,
    ];
  }

  @override
  Future<TechnickaKampan> ulozKampan(
    TechnickaKampan kampan,
    List<String> viny,
  ) async {
    final id = kampan.id;
    final data = await _send(
      id == null ? 'POST' : 'PUT',
      id == null
          ? 'technical-campaigns'
          : 'technical-campaigns/${Uri.encodeComponent(id)}',
      body: kampan.toJson(viny),
    );
    if (data == null) {
      throw const ServiceOrderException('Server kampaň nevrátil.');
    }
    return TechnickaKampan.fromJson(_asMap(data));
  }

  @override
  Future<void> smazKampan(String id) async {
    await _send('DELETE', 'technical-campaigns/${Uri.encodeComponent(id)}');
  }

  @override
  Future<PrehledKampaniStari> nactiKampaneStari() async {
    final data = await _send('GET', 'age-campaigns');
    if (data == null) {
      return const PrehledKampaniStari(kampane: [], muzeUpravovat: false);
    }
    return PrehledKampaniStari.fromJson(_asMap(data));
  }

  @override
  Future<KampanPodleStari> ulozKampanStari(KampanPodleStari kampan) async {
    final id = kampan.id;
    final data = await _send(
      id == null ? 'POST' : 'PUT',
      id == null ? 'age-campaigns' : 'age-campaigns/${Uri.encodeComponent(id)}',
      body: kampan.toJson(),
    );
    if (data == null) {
      throw const ServiceOrderException('Server kampaň nevrátil.');
    }
    return KampanPodleStari.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> priradObalku(
    String orderId,
    String kod, {
    bool prepsat = false,
  }) async {
    final data = await _send(
      'PUT',
      'orders/${Uri.encodeComponent(orderId)}/envelope',
      body: {'code': kod, 'force': prepsat},
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> uvolniObalku(String orderId) async {
    final data = await _send(
      'DELETE',
      'orders/${Uri.encodeComponent(orderId)}/envelope',
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> pridejRucniUkon(
    String orderId, {
    required String nazev,
    String? poznamka,
  }) async {
    final data = await _send(
      'POST',
      'orders/${Uri.encodeComponent(orderId)}/ukony',
      body: {'title': nazev, 'note': ?poznamka},
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> smazRucniUkon(String orderId, String ukonId) async {
    final data = await _send(
      'DELETE',
      'orders/${Uri.encodeComponent(orderId)}'
          '/ukony/${Uri.encodeComponent(ukonId)}',
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> dokonciStav(String orderId, String zaznamId) async {
    final data = await _send(
      'POST',
      'orders/${Uri.encodeComponent(orderId)}'
          '/stavy/${Uri.encodeComponent(zaznamId)}/dokonceni',
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> zrusStav(String orderId, String zaznamId) async {
    final data = await _send(
      'POST',
      'orders/${Uri.encodeComponent(orderId)}'
          '/stavy/${Uri.encodeComponent(zaznamId)}/zruseni',
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> upravStav(
    String orderId,
    String zaznamId, {
    String? kod,
    String? nazev,
    String? poznamka,
  }) async {
    final data = await _send(
      'PATCH',
      'orders/${Uri.encodeComponent(orderId)}'
          '/stavy/${Uri.encodeComponent(zaznamId)}',
      body: {'code': ?kod, 'label': ?nazev, 'note': ?poznamka},
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<List<NabidkaStavu>> nabidkaStavu({String? poradac}) async {
    final data = await _send(
      'GET',
      'stavy?folder=${Uri.encodeQueryComponent(poradac ?? '')}',
    );
    if (data is! List) return const [];
    return data
        .map((item) => NabidkaStavu.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<ServiceOrderDto?> addNote({
    required String orderId,
    required String text,
    required String author,
    bool zvyraznit = false,
  }) async {
    final data = await _send(
      'POST',
      'orders/${Uri.encodeComponent(orderId)}/notes',
      body: {'text': text, 'author': author, 'highlighted': zvyraznit},
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<List<SkupinaKVyberu>> nabidkaSkupin() async {
    final data = await _send('GET', 'skupiny');
    if (data is! List) return const [];
    return data
        .map((item) => SkupinaKVyberu.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<ServiceOrderDto?> nastavSkupinu(String orderId, String? kod) async {
    final data = await _send(
      'PUT',
      'orders/${Uri.encodeComponent(orderId)}/group',
      body: {'code': kod},
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> zvyrazniPoznamku({
    required String orderId,
    required String noteId,
    required bool zvyraznit,
  }) async {
    final data = await _send(
      'PATCH',
      'orders/${Uri.encodeComponent(orderId)}/notes/'
          '${Uri.encodeComponent(noteId)}',
      body: {'highlighted': zvyraznit},
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<ServiceOrderDto?> setWorkItemDone({
    required String orderId,
    required String workItemId,
    required bool isDone,
  }) async {
    final data = await _send(
      'PATCH',
      'orders/${Uri.encodeComponent(orderId)}'
          '/work-items/${Uri.encodeComponent(workItemId)}',
      body: {'isDone': isDone},
    );
    return data == null ? null : ServiceOrderDto.fromJson(_asMap(data));
  }

  @override
  Future<bool> serverBezi() async {
    try {
      // `/health` visí vedle `/api`, ne pod ním - proto o úroveň výš.
      final odpoved = await _client
          .get(_baseUrl.resolve('../health'))
          .timeout(const Duration(seconds: 5));
      return odpoved.statusCode == 200;
    } catch (_) {
      // Mimo firemní síť, vypnutá služba, špatná adresa - pro uživatele
      // je to jedno, stejně vidí „server nedostupný".
      return false;
    }
  }

  @override
  Future<void> synchronizuj() async {
    await _send('POST', 'sync', timeout: const Duration(seconds: 60));
  }

  @override
  Future<void> oznacVidenou(String orderId) async {
    await _send('POST', 'orders/${Uri.encodeComponent(orderId)}/seen');
  }

  @override
  Future<void> oznacVidene(List<String> orderIds) async {
    if (orderIds.isEmpty) return;
    await _send('POST', 'orders/seen', body: {'ids': orderIds});
  }

  @override
  Future<PrehledUzivatelu> nactiUzivatele() async {
    final data = await _send('GET', 'users');
    if (data == null) {
      throw const ServiceOrderException('Seznam uživatelů se nenačetl.');
    }
    return PrehledUzivatelu.fromJson(_asMap(data));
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
    await _send(
      'PUT',
      'users/${Uri.encodeComponent(email)}',
      body: {
        'role': role,
        'planner': ?planovac,
        if (kapacita != null) 'capacity': {for (final k in kapacita) k: true},
        if (reporty != null) 'reports': {for (final k in reporty) k: true},
        'export': ?exportZakazek,
        'access': prava,
      },
    );
  }

  String _cestaDiagnostiky(String orderId) =>
      'orders/${Uri.encodeComponent(orderId)}/diagnostics';

  @override
  Future<List<ProtokolDiagnostiky>> protokolyZakazky(String orderId) async {
    final data = await _send('GET', _cestaDiagnostiky(orderId));
    final polozky = data == null ? null : _asMap(data)['items'];
    return [
      for (final p in polozky is List ? polozky : const [])
        ProtokolDiagnostiky.fromJson(p as Map<String, dynamic>),
    ];
  }

  @override
  Future<List<SouborDiagnostiky>> souboryProtokolu(
    String orderId,
    String protokolId,
  ) async {
    final data = await _send(
      'GET',
      '${_cestaDiagnostiky(orderId)}/${Uri.encodeComponent(protokolId)}/files',
    );
    final polozky = data == null ? null : _asMap(data)['items'];
    return [
      for (final s in polozky is List ? polozky : const [])
        SouborDiagnostiky.fromJson(s as Map<String, dynamic>),
    ];
  }

  @override
  Future<Uint8List> stahniSouborDiagnostiky(
    String orderId,
    String protokolId,
    String souborId,
  ) async {
    final data = await _send(
      'GET',
      '${_cestaDiagnostiky(orderId)}/${Uri.encodeComponent(protokolId)}'
          '/files/${Uri.encodeComponent(souborId)}',
      binarni: true,
      timeout: const Duration(minutes: 3),
    );
    if (data is! Uint8List) {
      throw const ServiceOrderException('Protokol už na serveru pobočky není.');
    }
    return data;
  }

  @override
  Future<List<UlozenkaPneu>> ulozenkyZakazky(String orderId) async {
    final data = await _send(
      'GET',
      'orders/${Uri.encodeComponent(orderId)}/tire-storage',
    );
    final polozky = data == null ? null : _asMap(data)['items'];
    return [
      for (final u in polozky is List ? polozky : const [])
        UlozenkaPneu.fromJson(u as Map<String, dynamic>),
    ];
  }

  @override
  Future<MaterialZakazky?> materialZakazky(String orderId) async {
    final data = await _send(
      'GET',
      'orders/${Uri.encodeComponent(orderId)}/material',
    );
    final material = data == null ? null : _asMap(data)['material'];
    return material is Map<String, dynamic>
        ? MaterialZakazky.fromJson(material)
        : null;
  }

  String _cestaOdkazu(String orderId) =>
      'orders/${Uri.encodeComponent(orderId)}/customer-link';

  @override
  Future<OdkazZakaznika?> nactiOdkazZakaznika(String orderId) async {
    final data = await _send('GET', _cestaOdkazu(orderId));
    return data == null ? null : OdkazZakaznika.fromJson(_asMap(data)['link']);
  }

  @override
  Future<OdkazZakaznika> vytvorOdkazZakaznika(String orderId) async {
    final data = await _send('POST', _cestaOdkazu(orderId));
    final odkaz = data == null
        ? null
        : OdkazZakaznika.fromJson(_asMap(data)['link']);
    if (odkaz == null) {
      throw const ServiceOrderException('Odkaz se nepodařilo vytvořit.');
    }
    return odkaz;
  }

  @override
  Future<void> zrusOdkazZakaznika(String orderId) async {
    await _send('DELETE', _cestaOdkazu(orderId));
  }

  @override
  Future<PrehledMonitoringu> nactiMonitoring(int dni) async {
    final data = await _send('GET', 'admin/monitoring?days=$dni');
    if (data == null) {
      throw const ServiceOrderException('Monitoring se nenačetl.');
    }
    return PrehledMonitoringu.fromJson(_asMap(data));
  }

  @override
  Future<OsaMonitoringu> nactiOsuMonitoringu(String email, int dni) async {
    final data = await _send(
      'GET',
      'admin/monitoring/users/${Uri.encodeComponent(email)}?days=$dni',
    );
    if (data == null) {
      throw const ServiceOrderException('Časová osa se nenačetla.');
    }
    return OsaMonitoringu.fromJson(_asMap(data));
  }

  @override
  Future<ReportDobStavu> nactiDobyStavu(
    DotazReportu dotaz, {
    String? stav,
  }) async {
    final data = await _send(
      'GET',
      'reports/status-durations?'
          '${Uri(queryParameters: dotaz.parametry(stav: stav)).query}',
    );
    if (data == null) throw const ServiceOrderException('Report se nenačetl.');
    return ReportDobStavu.fromJson(_asMap(data));
  }

  @override
  Future<StrankaLogu> nactiLog(DruhLogu druh, Map<String, String> dotaz) async {
    final data = await _send(
      'GET',
      'admin/logs/${druh.kod}?${Uri(queryParameters: dotaz).query}',
    );
    if (data == null) throw const ServiceOrderException('Log se nenačetl.');
    return StrankaLogu.fromJson(druh, _asMap(data));
  }

  @override
  Future<VolbyLogu> nactiVolbyLogu() async {
    final data = await _send('GET', 'admin/logs/options');
    return data == null ? const VolbyLogu() : VolbyLogu.fromJson(_asMap(data));
  }

  @override
  Future<PrehledZarizeni> nactiZarizeni() async {
    final data = await _send('GET', 'devices');
    if (data == null) {
      throw const ServiceOrderException('Seznam zařízení se nenačetl.');
    }
    return PrehledZarizeni.fromJson(_asMap(data));
  }

  @override
  Future<void> nastavStavZarizeni(int id, StavZarizeni stav) async {
    await _send('PATCH', 'devices/$id', body: {'status': stav.kod});
  }

  @override
  Future<void> pojmenujZarizeni(int id, String? nazev) async {
    await _send('PATCH', 'devices/$id', body: {'name': nazev});
  }

  @override
  Future<List<Novinka>> nactiNovinky() async {
    final data = await _send('GET', 'news');
    final polozky = data == null ? null : _asMap(data)['items'];
    return [
      for (final n in polozky is List ? polozky : const [])
        ?Novinka.fromJson(n),
    ];
  }

  @override
  Future<Map<String, Object?>> nactiNastaveniUctu() async {
    final data = await _send('GET', 'me/settings');
    final nastaveni = data == null ? null : _asMap(data)['settings'];
    return nastaveni is Map<String, Object?> ? nastaveni : const {};
  }

  @override
  Future<void> ulozNastaveniUctu(Map<String, Object?> zmena) async {
    await _send('PATCH', 'me/settings', body: zmena);
  }

  @override
  Future<MojePrava> mojePrava() async {
    try {
      final data = await _send('GET', 'me');
      return data == null ? MojePrava.vse : MojePrava.fromJson(_asMap(data));
    } on ServiceOrderException {
      // Starší služba `/me` nemá - appka nic neschovává, zápis hlídá
      // služba sama.
      return MojePrava.vse;
    }
  }

  @override
  Future<List<Fotka>> fotkyZakazky(String orderId) async {
    final data = await _send(
      'GET',
      // Bez `video=1` služba videa vynechá - starší aplikace je neznají.
      'orders/${Uri.encodeComponent(orderId)}/photos?video=1',
    );
    if (data is! List) return const [];
    return data
        .map((item) => Fotka.fromJson(item as Map<String, dynamic>))
        .toList();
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
    final data = await _send(
      'POST',
      _cestaNahrani(orderId, kategorie, pobocka, klic),
      bajty: jpeg,
      onPrubeh: onPrubeh,
      preruseni: preruseni,
      // Půl megabajtu po dílenské wi-fi - víc času než na běžný dotaz.
      timeout: const Duration(seconds: 90),
    );
    if (data is! Map<String, dynamic>) {
      throw const ServiceOrderException('Fotku se nepodařilo nahrát.');
    }
    return Fotka.fromJson(data);
  }

  String _cestaNahrani(
    String orderId,
    KategorieFotky kategorie,
    String? pobocka,
    String? klic,
  ) =>
      'orders/${Uri.encodeComponent(orderId)}/photos'
      '?category=${Uri.encodeQueryComponent(kategorie.klic)}'
      '${pobocka == null ? '' : '&branch=${Uri.encodeQueryComponent(pobocka)}'}'
      '${klic == null ? '' : '&id=${Uri.encodeQueryComponent(klic)}'}';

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
    final data = await _send(
      'POST',
      _cestaNahrani(orderId, kategorie, pobocka, klic),
      soubor: File(cesta),
      typBajtu: 'video/mp4',
      onPrubeh: onPrubeh,
      preruseni: preruseni,
      timeout: const Duration(seconds: 90),
    );
    if (data is! Map<String, dynamic>) {
      // Služba chybu popíše sama - bez popisu video zastavil server před ní
      // (IIS má vlastní limit velikosti a odpovídá 404).
      throw const ServiceOrderException(
        'Server video nepřijal, nejspíš je moc velké. Řekněte o tom správci '
        'aplikace, nebo natočte kratší.',
      );
    }
    return Fotka.fromJson(data);
  }

  @override
  Future<Uri> odkazNaVideo(String id) async {
    final data = await _send('GET', 'photos/${Uri.encodeComponent(id)}/link');
    if (data case {'url': final String adresa}) return _baseUrl.resolve(adresa);
    throw const ServiceOrderException('Video nebylo nalezeno.');
  }

  @override
  Future<List<String>> slozkyPobocek() async {
    final data = await _send('GET', 'photos/branches');
    if (data is! List) {
      // 404 = služba ještě bez volby pobočky.
      throw const ServiceOrderException(
        'Server seznam poboček zatím nenabízí.',
      );
    }
    return data.whereType<String>().toList();
  }

  @override
  Future<Uint8List> stahniPruvodce() async {
    final data = await _send(
      'GET',
      'guide/video',
      binarni: true,
      timeout: const Duration(minutes: 3),
    );
    if (data is! Uint8List) {
      throw const ServiceOrderException(
        'Video průvodce zatím na serveru není.',
      );
    }
    return data;
  }

  @override
  Future<Uint8List> stahniFotku(String id) async {
    final data = await _send(
      'GET',
      'photos/${Uri.encodeComponent(id)}',
      binarni: true,
      timeout: const Duration(seconds: 60),
    );
    if (data is! Uint8List) {
      throw const ServiceOrderException('Fotka nebyla nalezena.');
    }
    return data;
  }

  @override
  Future<Uint8List> stahniNahled(String id) async {
    final data = await _send(
      'GET',
      'photos/${Uri.encodeComponent(id)}/thumbnail',
      binarni: true,
      // Ručně vložené fotky HEIC služba převádí - u plné složky chvíli trvá.
      timeout: const Duration(seconds: 60),
    );
    // 404: služba bez náhledů (starší verze) - celá fotka jako dřív.
    if (data is! Uint8List) return stahniFotku(id);
    return data;
  }

  @override
  Future<void> smazFotku(String id) async {
    await _send('DELETE', 'photos/${Uri.encodeComponent(id)}');
  }

  String _cestaDokumentu(String orderId) =>
      'orders/${Uri.encodeComponent(orderId)}/documents';

  @override
  Future<List<Dokument>> dokumentyZakazky(String orderId) async {
    final data = await _send('GET', _cestaDokumentu(orderId));
    if (data is! List) return const [];
    return data
        .map((item) => Dokument.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Dokument> vytvorProtokol(String orderId) async {
    final data = await _send(
      'POST',
      'orders/${Uri.encodeComponent(orderId)}/protocol',
      body: const <String, Object?>{},
      // PDF se skládá ze složky na souborovém serveru - může to chvíli trvat.
      timeout: const Duration(seconds: 60),
    );
    if (data == null) throw ServiceOrderNotFoundException(orderId);
    return Dokument.fromJson(_asMap(data));
  }

  @override
  Future<List<Dokument>> dokumentyHeliosu(String orderId) async {
    final data = await _send(
      'GET',
      'orders/${Uri.encodeComponent(orderId)}/helios-documents',
    );
    if (data is! List) return const [];
    return data
        .map((item) => Dokument.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Dokument> nahrajDokument(
    String orderId,
    String nazev,
    Uint8List data, {
    String? pobocka,
  }) async {
    final odpoved = await _send(
      'POST',
      '${_cestaDokumentu(orderId)}'
          '?name=${Uri.encodeQueryComponent(nazev)}'
          '${pobocka == null ? '' : '&branch=${Uri.encodeQueryComponent(pobocka)}'}',
      bajty: data,
      typBajtu: 'application/octet-stream',
      // Sken o desítkách MB po dílenské wi-fi.
      timeout: const Duration(minutes: 3),
    );
    if (odpoved is! Map<String, dynamic>) {
      throw const ServiceOrderException('Zakázka nebyla nalezena.');
    }
    return Dokument.fromJson({
      ...odpoved,
      'modifiedAt': DateTime.now().toIso8601String(),
    });
  }

  @override
  Future<Uint8List> stahniDokument(String orderId, String id) async {
    final data = await _send(
      'GET',
      '${_cestaDokumentu(orderId)}/${Uri.encodeComponent(id)}',
      binarni: true,
      timeout: const Duration(minutes: 3),
    );
    if (data is! Uint8List) {
      throw const ServiceOrderException('Dokument už ve složce zakázky není.');
    }
    return data;
  }

  @override
  Future<Uint8List> stahniNahledDokumentu(
    String orderId,
    String id, {
    bool velky = false,
  }) async {
    final data = await _send(
      'GET',
      '${_cestaDokumentu(orderId)}/${Uri.encodeComponent(id)}/thumbnail'
          '${velky ? '?size=large' : ''}',
      binarni: true,
      // Fotky HEIC z iPhonu služba převádí - u plné složky to chvíli trvá.
      timeout: const Duration(seconds: 60),
    );
    // 404: služba bez náhledů dokumentů (starší verze) - celý obrázek.
    if (data is! Uint8List) return stahniDokument(orderId, id);
    return data;
  }

  String _cestaPrijmu(String orderId) =>
      'orders/${Uri.encodeComponent(orderId)}/intake';

  Prijem _prijem(Object? data) {
    // 404 pod orders/ vrací null: zakázka nebo kontrola na serveru není.
    if (data is! Map<String, dynamic>) {
      throw const ServiceOrderException(
        'Zakázka nebo kontrola příjmu nebyla nalezena.',
      );
    }
    return Prijem.fromJson(data);
  }

  @override
  Future<Prijem> prijemZakazky(String orderId) async =>
      _prijem(await _send('GET', _cestaPrijmu(orderId)));

  @override
  Future<Prijem> zmenPolozku(
    String orderId,
    String kod,
    ZmenaPolozky zmena,
  ) async => _prijem(
    await _send(
      'PUT',
      '${_cestaPrijmu(orderId)}/items/${Uri.encodeComponent(kod)}',
      body: zmena.json,
    ),
  );

  @override
  Future<Prijem> dokonciPrijem(String orderId) async =>
      _prijem(await _send('POST', '${_cestaPrijmu(orderId)}/complete'));

  @override
  Future<Prijem> znovuOtevriPrijem(String orderId) async =>
      _prijem(await _send('DELETE', '${_cestaPrijmu(orderId)}/complete'));

  @override
  Future<List<NalezeneVozidlo>> hledejVozidla(String dotaz) async {
    final data = await _send(
      'GET',
      'vehicles/search?q=${Uri.encodeQueryComponent(dotaz)}',
    );
    if (data is! List) {
      throw const ServiceOrderException('Server vrátil neočekávaná data.');
    }
    return data
        .map((item) => VozidlaJson.nalezene(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<KartaVozidla?> kartaVozidla(int id) async {
    final data = await _send('GET', 'vehicles/$id');
    return data == null ? null : VozidlaJson.karta(_asMap(data));
  }

  /// Jedno místo pro sestavení požadavku, autorizaci a překlad chyb.
  Future<Object?> _send(
    String method,
    String path, {
    Map<String, Object?>? body,
    Uint8List? bajty,
    File? soubor,
    String typBajtu = 'image/jpeg',
    bool binarni = false,
    Duration? timeout,
    void Function(int odeslano)? onPrubeh,
    Future<void>? preruseni,
  }) async {
    // Po vypršení času se požadavek i utne - jinak by na pozadí běžel dál
    // a bral signál dalšímu pokusu.
    final vyprselo = Completer<void>();
    var zastaveno = false;
    final request =
        _Pozadavek(
            method,
            _baseUrl.resolve(path),
            onPrubeh: onPrubeh,
            abortTrigger: Future.any([
              vyprselo.future,
              if (preruseni != null) preruseni.then((_) => zastaveno = true),
            ]),
          )
          ..headers['Accept'] = binarni ? '*/*' : 'application/json'
          // Odkud požadavek přišel - služba si to zapíše do logů, ať jde
          // aplikace odlišit od webu a poznat verze u testerů.
          ..headers['X-Klient'] = 'aplikace';
    if (_verze?.call() case final verze?) {
      request.headers['X-Klient-Verze'] = verze;
    }
    if (_zarizeni?.call() case (:final klic, :final popis)) {
      request.headers['X-Zarizeni'] = klic;
      request.headers['X-Zarizeni-Popis'] = popis;
    }

    final token = await _tokenProvider();
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.telo = utf8.encode(jsonEncode(body));
    }
    if (bajty != null) {
      request.headers['Content-Type'] = typBajtu;
      request.telo = bajty;
    }
    if (soubor != null) {
      request.headers['Content-Type'] = typBajtu;
      request
        ..soubor = soubor
        ..velikostSouboru = await soubor.length();
    }

    final http.Response odpoved;
    try {
      final cekani = timeout ?? this.timeout;
      final streamed = soubor == null
          ? await _client.send(request).timeout(cekani)
          : await _dokudPostupuje(request, cekani);
      odpoved = await http.Response.fromStream(streamed);
    } on TimeoutException {
      vyprselo.complete();
      _hlas('sit_timeout', path, '$method bez odpovědi');
      throw const ServiceOrderException(
        'Server neodpovídá. Zkuste to znovu, až budete v dosahu sítě.',
        kod: ServiceOrderException.bezSpojeni,
        docasna: true,
      );
    } on http.ClientException catch (chyba) {
      if (zastaveno) throw const NahravaniPreruseno();
      _hlas('sit_nedostupna', path, '$method ${chyba.message}');
      throw ServiceOrderException(
        'Nepodařilo se spojit se serverem: ${chyba.message}',
        kod: ServiceOrderException.bezSpojeni,
        docasna: true,
      );
    }

    return _zpracuj(odpoved, path, binarni: binarni);
  }

  /// Video po dílenské wi-fi jde i několik minut. Nehlídá se proto celková
  /// doba, ale jestli odesílání postupuje. Po posledním bajtu služba video
  /// ještě ukládá na souborový server - na to má času víc.
  Future<http.StreamedResponse> _dokudPostupuje(
    _Pozadavek request,
    Duration bezPohybu,
  ) async {
    final stoji = Completer<http.StreamedResponse>();
    void vyprselo() =>
        stoji.completeError(TimeoutException('Odesílání stojí.', bezPohybu));
    var hlidac = Timer(bezPohybu, vyprselo);
    request.onKus = (odeslano) {
      if (stoji.isCompleted) return;
      hlidac.cancel();
      hlidac = Timer(
        odeslano < request.contentLength
            ? bezPohybu
            : const Duration(minutes: 5),
        vyprselo,
      );
    };
    try {
      return await Future.any([_client.send(request), stoji.future]);
    } finally {
      hlidac.cancel();
      request.onKus = null;
    }
  }

  Object? _zpracuj(http.Response odpoved, String path, {bool binarni = false}) {
    final kod = odpoved.statusCode;

    if (kod == 404) {
      // Neznámá obálka u zakázky není chybějící zakázka - hláška ze serveru.
      if (_kodZTela(odpoved) == 'unknown_envelope' &&
          !path.startsWith('envelopes/')) {
        throw ServiceOrderException(
          _chybaZTela(odpoved) ?? 'Obálka v evidenci není.',
          kod: 'unknown_envelope',
        );
      }
      // Volající rozliší chybějící zakázku, vozidlo, obálku nebo video
      // průvodce podle null.
      if (path.startsWith('orders/') ||
          path.startsWith('vehicles/') ||
          path.startsWith('photos/') ||
          path.startsWith('envelopes/') ||
          path.startsWith('guide/')) {
        return null;
      }
      throw const ServiceOrderException('Požadovaný zdroj nebyl nalezen.');
    }
    if (kod == 401 && _kodZTela(odpoved) == 'login_expired') {
      final zprava = _chybaZTela(odpoved) ?? 'Přihlaste se prosím znovu.';
      _onPrihlaseniVyprselo?.call(zprava);
      throw ServiceOrderException(zprava, kod: 'login_expired');
    }
    if (kod == 401 || (kod == 403 && _chybaZTela(odpoved) == null)) {
      throw const ServiceOrderException(
        'Přihlášení vypršelo. Přihlaste se prosím znovu.',
      );
    }
    if (kod >= 500) {
      _hlas('chyba_serveru', path, '$kod ${_chybaZTela(odpoved) ?? ''}');
      // Konkrétní zpráva ze serveru má přednost - u fotek říká, jestli
      // chybí úložiště, nebo nešel zápis na souborový server.
      throw ServiceOrderException(
        _chybaZTela(odpoved) ??
            'Server hlásí chybu. Zkuste to za chvíli znovu.',
        docasna: true,
      );
    }
    if (kod < 200 || kod >= 300) {
      throw ServiceOrderException(
        _chybaZTela(odpoved) ?? 'Chyba serveru ($kod).',
        kod: _kodZTela(odpoved),
        zobrazeni: _zobrazeniZTela(odpoved),
      );
    }
    if (odpoved.bodyBytes.isEmpty) return null;
    if (binarni) return odpoved.bodyBytes;

    try {
      return jsonDecode(utf8.decode(odpoved.bodyBytes));
    } on FormatException {
      throw const ServiceOrderException('Server vrátil poškozenou odpověď.');
    }
  }

  /// API vrací chyby jako `{"error": {"message": "..."}}`.
  /// Kód chyby z těla (`{"error": {"code": ...}}`), nebo `null`.
  String? _kodZTela(http.Response odpoved) {
    try {
      final telo = jsonDecode(utf8.decode(odpoved.bodyBytes));
      if (telo is Map && telo['error'] is Map) {
        final kod = (telo['error'] as Map)['code'];
        if (kod is String && kod.isNotEmpty) return kod;
      }
    } on FormatException {
      // Bez JSON těla kód není.
    }
    return null;
  }

  /// Formátovaná hláška (`{"error": {"display": {...}}}`), nebo `null`.
  ZobrazeniChyby? _zobrazeniZTela(http.Response odpoved) {
    try {
      final telo = jsonDecode(utf8.decode(odpoved.bodyBytes));
      if (telo is Map && telo['error'] is Map) {
        return ZobrazeniChyby.zJson((telo['error'] as Map)['display']);
      }
    } on FormatException {
      // Bez JSON těla formátovaná hláška není.
    }
    return null;
  }

  String? _chybaZTela(http.Response odpoved) {
    try {
      final telo = jsonDecode(utf8.decode(odpoved.bodyBytes));
      if (telo is Map && telo['error'] is Map) {
        final zprava = (telo['error'] as Map)['message'];
        if (zprava is String && zprava.isNotEmpty) return zprava;
      }
    } on FormatException {
      // Chyba bez JSON těla - použije se obecná hláška.
    }
    return null;
  }

  Map<String, dynamic> _asMap(Object data) {
    if (data is Map<String, dynamic>) return data;
    throw const ServiceOrderException('Server vrátil neočekávaná data.');
  }

  void dispose() => _client.close();
}

/// Požadavek, který hlásí, kolik těla už odešlo, a jde utnout.
class _Pozadavek extends http.BaseRequest with http.Abortable {
  _Pozadavek(super.method, super.url, {this.onPrubeh, this.abortTrigger});

  final void Function(int odeslano)? onPrubeh;

  @override
  final Future<void>? abortTrigger;

  List<int> telo = const [];

  /// Místo [telo] se pošle soubor - po kouscích, celý v paměti nikdy není.
  File? soubor;
  int velikostSouboru = 0;

  /// Totéž co [onPrubeh], jen pro hlídání, jestli odesílání nestojí.
  void Function(int odeslano)? onKus;

  /// Po takových kouscích se tělo podává síti a hlásí postup.
  static const _kus = 32 * 1024;

  @override
  int get contentLength => soubor == null ? telo.length : velikostSouboru;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_kusy());
  }

  Stream<List<int>> _kusy() async* {
    if (soubor case final soubor?) {
      var odeslano = 0;
      await for (final kus in soubor.openRead()) {
        yield kus;
        odeslano += kus.length;
        onKus?.call(odeslano);
        onPrubeh?.call(odeslano);
      }
      return;
    }
    for (var od = 0; od < telo.length; od += _kus) {
      final do_ = min(od + _kus, telo.length);
      yield telo.sublist(od, do_);
      onPrubeh?.call(do_);
    }
  }
}
