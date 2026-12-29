import '../entities/obalka_klice.dart';
import '../entities/plan_klempirny.dart';
import '../entities/dilensky_stav.dart';
import '../entities/service_order.dart';
import '../entities/zpracovatel.dart';
import '../../../../core/chyby/zobrazeni_chyby.dart';

/// Kontrakt datové vrstvy pro servisní zakázky.
///
/// UI a state management znají **jen tohle rozhraní**. Ve fázi 1 ho plní
/// `ServiceOrderRepositoryImpl` nad mock JSONem; v další fázi se vymění
/// datový zdroj za REST API (a případně websocket) bez zásahu do UI.
abstract interface class ServiceOrderRepository {
  /// Proud zakázek na dílně. Emituje znovu po každé mutaci.
  ///
  /// Stav dílny je sdílený mezi více uživateli - proto stream (dnes lokální
  /// broadcast, později polling nebo push z backendu).
  Stream<List<ServiceOrder>> watchOrders();

  /// Jednorázové načtení (pull-to-refresh, cold start).
  Future<List<ServiceOrder>> getOrders();

  /// Tiché obnovení seznamu - načte znovu a pošle do streamu, bez stavu
  /// načítání. Seznam se tak sám dozví o nových změnách od kolegů.
  Future<void> obnov();

  /// Zakázku viděl (otevřel detail) - štítek nové změny zmizí hned,
  /// služba si to zapamatuje na pozadí. Nepovedené uložení nevadí: štítek
  /// se ukáže znovu s další obnovou.
  Future<void> oznacVidenou(String orderId);

  /// „Označit vše jako přečtené" - zakázky ze seznamu najednou.
  Future<void> oznacVidene(List<String> orderIds);

  /// Detail jedné zakázky. Vyhodí [ServiceOrderNotFoundException].
  Future<ServiceOrder> getOrder(String orderId);

  /// Hledání v archivu - i mezi zakázkami, které už na dílně nestojí.
  ///
  /// Neplní stream ani mezipaměť: je to jednorázový dotaz na server,
  /// jehož výsledek se zobrazí zvlášť a zase zmizí.
  Future<List<ServiceOrder>> searchArchive(String query);

  /// Přidá dílenský stav do historie zakázky.
  ///
  /// Buď [kod] z číselníku, nebo [nazev] s vlastním textem. Stav se
  /// přidává, neposouvá - na klempírně se sled prací vrací i přeskakuje.
  Future<ServiceOrder> pridejStav(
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

  /// Zapíše jen místo, kde vůz stojí - bez stavu do průběhu. Prázdný
  /// text místo smaže.
  Future<ServiceOrder> zadejMisto(String orderId, String misto);

  /// Přepíše předmět opravy; prázdný text ho smaže.
  Future<ServiceOrder> ulozPredmetOpravy(String orderId, String text);

  /// Zruší stav - zůstane v postupu se štítkem Zrušeno, nepočítá se.
  Future<ServiceOrder> zrusStav(String orderId, String zaznamId);

  /// Oprava stavu: jiný stav, vlastní text nebo poznámka.
  Future<ServiceOrder> upravStav(
    String orderId,
    String zaznamId, {
    String? kod,
    String? nazev,
    String? poznamka,
  });

  /// Uzavře aktuální stav - další krok čeká, až ho někdo zahájí.
  Future<ServiceOrder> dokonciStav(String orderId, String zaznamId);

  /// Přidá ruční úkon - práci mimo Helios.
  Future<ServiceOrder> pridejRucniUkon(
    String orderId, {
    required String nazev,
    String? poznamka,
  });

  /// Smaže ruční úkon. Co se zapsalo do průběhu, zůstane.
  Future<ServiceOrder> smazRucniUkon(String orderId, String ukonId);

  /// Koho lze zakázce přiřadit jako zpracovatele.
  Future<NabidkaZpracovatelu> nabidkaZpracovatelu(
    String orderId, {
    bool vsichni = false,
  });

  /// Přiřadí zpracovatele; `null` zakázku uvolní.
  Future<ServiceOrder> nastavZpracovatele(String orderId, int? zamestnanecId);

  /// Zpracovatelem se stane přihlášený.
  Future<ServiceOrder> prevezmiZakazku(String orderId);

  /// Obálka s klíčem k zakázce. Obálka jiné rozdělané zakázky nebo jiné
  /// pobočky skončí [ServiceOrderException] s kódem z [otazkyObalky];
  /// s [prepsat] se přiřadí stejně.
  Future<ServiceOrder> priradObalku(
    String orderId,
    String kod, {
    bool prepsat = false,
  });

  /// Uvolní obálku zakázky - klíč z ní odešel jinak než se zákazníkem.
  Future<ServiceOrder> uvolniObalku(String orderId);

  /// Přidá zakázce úkon na klempírně/lakovně.
  Future<ServiceOrder> pridejUkonPlanu(String orderId, VstupUkonu ukon);

  /// Upraví úkon v plánu zakázky.
  Future<ServiceOrder> upravUkonPlanu(
    String orderId,
    int ukonId,
    VstupUkonu ukon,
  );

  /// Smaže úkon z plánu zakázky.
  /// Zruší úkon plánu - nemaže se, zůstane v průběhu se štítkem Zrušeno.
  Future<ServiceOrder> zrusUkonPlanu(String orderId, int ukonId);

  /// Nabídka stavů z číselníku na serveru pro zakázku pořadače [poradac].
  Future<List<NabidkaStavu>> nabidkaStavu({String? poradac});

  /// Přidá poznámku mechanika / poradce, s [zvyraznit] rovnou zvýrazněnou.
  Future<ServiceOrder> addNote({
    required String orderId,
    required String text,
    required String author,
    bool zvyraznit = false,
  });

  /// Nabídka skupin (Příjem, Dílna).
  Future<List<SkupinaKVyberu>> nabidkaSkupin();

  /// Skupina zakázky, `null` zruší.
  Future<ServiceOrder> nastavSkupinu(String orderId, String? kod);

  /// Zapne nebo vypne zvýraznění poznámky.
  Future<ServiceOrder> zvyrazniPoznamku({
    required String orderId,
    required String noteId,
    required bool zvyraznit,
  });

  /// Označí úkon jako provedený / plánovaný.
  Future<ServiceOrder> setWorkItemDone({
    required String orderId,
    required String workItemId,
    required bool isDone,
  });

  /// Uvolní zdroje (stream controller, HTTP klient).
  void dispose();
}

/// Chyba datové vrstvy prezentovatelná uživateli.
class ServiceOrderException implements Exception {
  const ServiceOrderException(
    this.message, {
    this.kod,
    this.zobrazeni,
    this.docasna = false,
  });

  /// [kod], když se telefon se službou vůbec nespojil.
  static const bezSpojeni = 'bez_spojeni';

  final String message;

  /// Formátovaná hláška ze služby (`error.display`) - nadpis, tón, ikona,
  /// tučná část. Bez ní se ukazuje [message].
  final ZobrazeniChyby? zobrazeni;

  /// Kód chyby ze serveru (`envelope_in_use`…), když ho poslal. Podle něj
  /// aplikace pozná otázku od chyby - viz [otazkyObalky].
  final String? kod;

  /// Bez spojení nebo chyba na straně serveru - za chvíli to může projít.
  /// Nenahrané fotky se podle toho zkoušejí samy znovu.
  final bool docasna;

  /// Jen text pro uživatele - chyba se ukazuje přes `'$error'` (seznam
  /// zakázek, lišta v detailu) a název třídy do ní nepatří (15. 12. 2026).
  @override
  String toString() => message;
}

class ServiceOrderNotFoundException extends ServiceOrderException {
  const ServiceOrderNotFoundException(this.orderId)
    : super('Zakázka $orderId nebyla nalezena.');

  final String orderId;
}
