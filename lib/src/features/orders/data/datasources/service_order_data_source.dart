import '../../domain/entities/plan_klempirny.dart';
import '../../domain/entities/obalka_klice.dart';
import '../../domain/entities/dilensky_stav.dart';
import '../../domain/entities/moje_prava.dart';
import '../../domain/entities/zpracovatel.dart';
import '../dtos/service_order_dto.dart';

/// Zdroj dat o zakázkách - jediné místo, které se v další fázi vymění
/// za implementaci nad REST API interního servisního systému (DMS).
///
/// Implementace ve fázi 1: [MockServiceOrderDataSource] (lokální JSON).
/// Plánovaná implementace fáze 2: `RestServiceOrderDataSource` (Dio + auth
/// interceptor s tokenem z Entra ID).
abstract interface class ServiceOrderDataSource {
  /// Žije služba a je na ni z tohohle zařízení vidět?
  ///
  /// `GET /health` - jediný endpoint bez přihlášení. Používá to přihlašovací
  /// obrazovka: technik v hale hned vidí, jestli je na firemní síti, místo
  /// aby se to dozvěděl až chybou po přihlášení.
  Future<bool> serverBezi();

  Future<List<ServiceOrderDto>> fetchOrders();

  Future<ServiceOrderDto?> fetchOrder(String orderId);

  /// Hledání napříč archivem, tedy i mezi uzavřenými zakázkami.
  ///
  /// `GET /orders/search?q=...` - na rozdíl od [fetchOrders] se neomezuje
  /// na dílnu a poslední měsíce. Slouží k dohledání staré zakázky podle
  /// SPZ nebo VINu, typicky kvůli fotodokumentaci.
  Future<List<ServiceOrderDto>> searchOrders(String query);

  /// PATCH /orders/{id} { status }
  /// Přidá dílenský stav. Buď `kod` z číselníku, nebo vlastní `nazev`.
  Future<ServiceOrderDto?> pridejStav(
    String orderId, {
    String? kod,
    String? nazev,
    String? poznamka,

    /// Kde vůz po tomhle kroku stojí. `null` = neměnit, prázdný text
    /// místo smaže.
    String? misto,

    /// Závada z Heliosu, kterou tenhle krok zahajuje.
    String? zavadaId,
    String? ukonId,
  });

  /// `PUT /orders/{id}/bay` - zapíše jen místo, kde vůz stojí, bez stavu
  /// do průběhu. Prázdný text místo smaže.
  Future<ServiceOrderDto?> zadejMisto(String orderId, String misto);

  /// `PUT /orders/{id}/repair-subject` - přepíše předmět opravy, prázdný
  /// text ho smaže.
  Future<ServiceOrderDto?> ulozPredmetOpravy(String orderId, String text);

  /// `POST /orders/{id}/stavy/{zaznamId}/zruseni` - zruší stav. Nemaže
  /// se, zůstane v postupu se štítkem Zrušeno.
  Future<ServiceOrderDto?> zrusStav(String orderId, String zaznamId);

  /// `PATCH /orders/{id}/stavy/{zaznamId}` - oprava stavu: jiný stav
  /// z číselníku ([kod]), vlastní text ([nazev]) nebo poznámka. Co je
  /// `null`, se nemění; prázdná poznámka se smaže.
  Future<ServiceOrderDto?> upravStav(
    String orderId,
    String zaznamId, {
    String? kod,
    String? nazev,
    String? poznamka,
  });

  /// `POST /orders/{id}/stavy/{zaznamId}/dokonceni` - uzavře aktuální stav.
  Future<ServiceOrderDto?> dokonciStav(String orderId, String zaznamId);

  /// Přidá ruční úkon - práci mimo Helios.
  Future<ServiceOrderDto?> pridejRucniUkon(
    String orderId, {
    required String nazev,
    String? poznamka,
  });

  /// Smaže ruční úkon. Co se zapsalo do průběhu, zůstane.
  Future<ServiceOrderDto?> smazRucniUkon(String orderId, String ukonId);

  /// `GET /orders/{id}/assignees` - koho lze přiřadit jako zpracovatele.
  /// Lidé z útvaru zakázky, s [vsichni] všichni zaměstnanci.
  Future<NabidkaZpracovatelu> nabidkaZpracovatelu(
    String orderId, {
    bool vsichni = false,
  });

  /// `PUT /orders/{id}/assignee` - přiřadí zpracovatele, `null` zakázku
  /// uvolní.
  Future<ServiceOrderDto?> nastavZpracovatele(
    String orderId,
    int? zamestnanecId,
  );

  /// `PUT /orders/{id}/assignee/me` - zpracovatelem se stane přihlášený.
  /// Když ho server podle e-mailu v Heliosu nenajde, [ServiceOrderException]
  /// s hláškou pro uživatele.
  Future<ServiceOrderDto?> prevezmiZakazku(String orderId);

  /// `PUT /orders/{id}/envelope` - obálka s klíčem k zakázce. Otázka
  /// (obálka jiné zakázky, jiné pobočky) je [ServiceOrderException]
  /// s kódem z [otazkyObalky]; [prepsat] ji odsouhlasí.
  Future<ServiceOrderDto?> priradObalku(
    String orderId,
    String kod, {
    bool prepsat = false,
  });

  /// `DELETE /orders/{id}/envelope` - uvolní obálku zakázky.
  Future<ServiceOrderDto?> uvolniObalku(String orderId);

  /// `POST /orders/{id}/bodyshop-plan/blocks` - přidat úkon na klempírnu/
  /// lakovnu. Zakázka jiného než klempířského útvaru je
  /// [ServiceOrderException] s hláškou.
  Future<ServiceOrderDto?> pridejUkonPlanu(String orderId, VstupUkonu ukon);

  /// `PUT /orders/{id}/bodyshop-plan/blocks/{ukonId}` - upravit úkon.
  Future<ServiceOrderDto?> upravUkonPlanu(
    String orderId,
    int ukonId,
    VstupUkonu ukon,
  );

  /// `DELETE /orders/{id}/bodyshop-plan/blocks/{ukonId}` - smazat úkon.
  /// `POST /orders/{id}/bodyshop-plan/blocks/{ukonId}/zruseni` - úkon se
  /// nemaže, zůstane v průběhu zakázky se štítkem Zrušeno.
  Future<ServiceOrderDto?> zrusUkonPlanu(String orderId, int ukonId);

  /// `POST /sync` - okamžité dotažení zakázek z Heliosu. Server ho pustí
  /// nejvýš jednou za minutu pro celou dílnu; jinak chyba s počtem vteřin.
  Future<void> synchronizuj();

  /// `POST /orders/{id}/seen` - zakázku viděl (otevřel detail), nové
  /// změny do teď pro něj už nové nejsou.
  Future<void> oznacVidenou(String orderId);

  /// `POST /orders/seen` { ids } - „Označit vše jako přečtené".
  Future<void> oznacVidene(List<String> orderIds);

  /// `GET /me` - role a práva k pořadačům přihlášeného.
  Future<MojePrava> mojePrava();

  /// `GET /stavy?folder=` - nabídka stavů z číselníku na serveru pro
  /// zakázku pořadače [poradac]: pořadač s vlastním seznamem má jen svoje,
  /// ostatní (i `null`) výchozí. Rozhoduje služba.
  Future<List<NabidkaStavu>> nabidkaStavu({String? poradac});

  /// POST /orders/{id}/notes - [zvyraznit] rovnou zvýrazněnou.
  Future<ServiceOrderDto?> addNote({
    required String orderId,
    required String text,
    required String author,
    bool zvyraznit = false,
  });

  /// `GET /skupiny` - nabídka skupin (Příjem, Dílna).
  Future<List<SkupinaKVyberu>> nabidkaSkupin();

  /// `PUT /orders/{id}/group` { code } - skupina zakázky, `null` zruší.
  Future<ServiceOrderDto?> nastavSkupinu(String orderId, String? kod);

  /// PATCH /orders/{id}/notes/{noteId} { highlighted } - zvýraznění
  /// poznámky zapne nebo vypne.
  Future<ServiceOrderDto?> zvyrazniPoznamku({
    required String orderId,
    required String noteId,
    required bool zvyraznit,
  });

  /// PATCH /orders/{id}/work-items/{workItemId} { isDone }
  Future<ServiceOrderDto?> setWorkItemDone({
    required String orderId,
    required String workItemId,
    required bool isDone,
  });
}
