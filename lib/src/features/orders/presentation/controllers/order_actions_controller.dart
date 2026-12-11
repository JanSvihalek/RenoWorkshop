import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/log_udalosti_provider.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../domain/entities/obalka_klice.dart';
import '../../domain/entities/plan_klempirny.dart';
import '../../domain/repositories/service_order_repository.dart';
import 'orders_providers.dart';
import '../../../plan/presentation/plan_providers.dart';

final orderActionsProvider =
    NotifierProvider<OrderActionsController, AsyncValue<void>>(
      OrderActionsController.new,
    );

/// Zápisové operace nad zakázkou (posun stavu, poznámka, úkony).
///
/// Stav controlleru je průběh poslední akce - UI podle něj blokuje CTA
/// a zobrazuje chybu. V produkci sem přibude optimistic update a offline
/// fronta; rozhraní vůči UI zůstane stejné.
class OrderActionsController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  ServiceOrderRepository get _repository =>
      ref.read(serviceOrderRepositoryProvider);

  /// Zakázka mimo dílnu se do detailu nepropíše přes seznam - načte se
  /// znovu ze serveru. U zakázky na dílně to nic nestojí, nikdo ji tak
  /// nesleduje.
  void _obnovMimoDilnu(String orderId) {
    ref.invalidate(zakazkaMimoDilnuProvider(orderId));
    // Plán klempírny ukazuje dílenský stav - po zápisu se načte znovu.
    ref.invalidate(planKlempirnyProvider);
  }

  /// Zápis do logu událostí - ať je v posloupnosti kroků uživatele vidět
  /// i práce s postupem a poznámkami. Text poznámky se nezapisuje, je
  /// v tabulce poznámek; smazaný stav si do logu zapíše služba celý.
  void _zaloguj(String nazev, String orderId, {String? detail}) => ref
      .read(logUdalostiProvider)
      .udalost(nazev, detail: detail, zakazka: orderId);

  /// Přidá dílenský stav do historie zakázky.
  ///
  /// Buď [kod] z číselníku, nebo [nazev] s vlastním textem. Vrací `true`
  /// při úspěchu; chyba se propíše do stavu controlleru.
  Future<bool> pridejStav(
    String orderId, {
    String? kod,
    String? nazev,
    String? poznamka,
    String? misto,
    String? zavadaId,
    String? ukonId,
  }) async {
    if (kod == null && (nazev == null || nazev.trim().isEmpty)) return false;

    state = const AsyncLoading();
    try {
      await _repository.pridejStav(
        orderId,
        kod: kod,
        nazev: nazev?.trim(),
        poznamka: poznamka?.trim().isEmpty ?? true ? null : poznamka!.trim(),
        misto: misto?.trim(),
        zavadaId: zavadaId,
        ukonId: ukonId,
      );
      _zaloguj('stav_pridan', orderId, detail: kod ?? 'vlastní text');
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return true;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return false;
    }
  }

  /// Zapíše jen místo, kde vůz stojí - stav do průběhu se nepřidá.
  /// Prázdný text místo smaže. Vrací `true` při úspěchu.
  Future<bool> zadejMisto(String orderId, String misto) async {
    state = const AsyncLoading();
    try {
      await _repository.zadejMisto(orderId, misto.trim());
      _zaloguj('misto_zadano', orderId);
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return true;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return false;
    }
  }

  /// Přiřadí zakázce obálku s klíčem.
  ///
  /// Obálka jiné rozdělané zakázky nebo jiné pobočky vrátí [otazka] -
  /// po potvrzení technikem zavolat znovu s [prepsat]. Jiná chyba je
  /// v [chyba] (a ve stavu controlleru).
  Future<({bool hotovo, String? otazka, String? chyba})> priradObalku(
    String orderId,
    String kod, {
    bool prepsat = false,
  }) async {
    state = const AsyncLoading();
    try {
      await _repository.priradObalku(orderId, kod, prepsat: prepsat);
      _zaloguj('obalka_prirazena', orderId, detail: kod);
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return (hotovo: true, otazka: null, chyba: null);
    } on ServiceOrderException catch (error, stackTrace) {
      if (otazkyObalky.contains(error.kod)) {
        state = const AsyncData(null);
        return (hotovo: false, otazka: error.message, chyba: null);
      }
      state = AsyncError(error.message, stackTrace);
      return (hotovo: false, otazka: null, chyba: error.message);
    }
  }

  /// Uvolní obálku zakázky - klíč z ní odešel jinak než se zákazníkem.
  Future<bool> uvolniObalku(String orderId) async {
    state = const AsyncLoading();
    try {
      await _repository.uvolniObalku(orderId);
      _zaloguj('obalka_uvolnena', orderId);
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return true;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return false;
    }
  }

  /// Přidá zakázce úkon na klempírně/lakovně, nebo upraví úkon [ukonId].
  /// Chyba (třeba zakázka jiného útvaru) se vrátí jako text.
  Future<String?> ulozUkonPlanu(
    String orderId,
    VstupUkonu ukon, {
    int? ukonId,
  }) async {
    state = const AsyncLoading();
    try {
      if (ukonId == null) {
        await _repository.pridejUkonPlanu(orderId, ukon);
      } else {
        await _repository.upravUkonPlanu(orderId, ukonId, ukon);
      }
      _zaloguj('plan_ukon_ulozen', orderId, detail: ukon.typKod);
      _poZmenePlanu(orderId);
      state = const AsyncData(null);
      return null;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return error.message;
    }
  }

  /// Zruší úkon plánu - nemaže se, zůstane v průběhu se štítkem Zrušeno.
  Future<String?> zrusUkonPlanu(String orderId, int ukonId) async {
    state = const AsyncLoading();
    try {
      await _repository.zrusUkonPlanu(orderId, ukonId);
      _zaloguj('plan_ukon_zrusen', orderId);
      _poZmenePlanu(orderId);
      state = const AsyncData(null);
      return null;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return error.message;
    }
  }

  /// Plán se změnil - zakázka mimo dílnu i plánovač se načtou znovu.
  void _poZmenePlanu(String orderId) => _obnovMimoDilnu(orderId);

  Future<bool> addNote({
    required String orderId,
    required String text,
    bool zvyraznit = false,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;

    final author = ref.read(currentEmployeeProvider)?.displayName ?? 'Dílna';
    state = const AsyncLoading();
    try {
      await _repository.addNote(
        orderId: orderId,
        text: trimmed,
        author: author,
        zvyraznit: zvyraznit,
      );
      _zaloguj(
        'poznamka_pridana',
        orderId,
        detail: 'znaků ${trimmed.length}${zvyraznit ? ', zvýrazněná' : ''}',
      );
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return true;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return false;
    }
  }

  /// Skupina zakázky (Příjem, Dílna), `null` zruší. Člověka nemění.
  Future<bool> nastavSkupinu(String orderId, String? kod) async {
    state = const AsyncLoading();
    try {
      await _repository.nastavSkupinu(orderId, kod);
      _zaloguj('skupina_zmenena', orderId, detail: kod ?? 'žádná');
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return true;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return false;
    }
  }

  /// Zapne nebo vypne zvýraznění poznámky.
  Future<bool> zvyrazniPoznamku({
    required String orderId,
    required String noteId,
    required bool zvyraznit,
  }) async {
    state = const AsyncLoading();
    try {
      await _repository.zvyrazniPoznamku(
        orderId: orderId,
        noteId: noteId,
        zvyraznit: zvyraznit,
      );
      _zaloguj(
        'poznamka_zvyraznena',
        orderId,
        detail: zvyraznit ? 'zapnuto' : 'vypnuto',
      );
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return true;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return false;
    }
  }

  Future<void> setWorkItemDone({
    required String orderId,
    required String workItemId,
    required bool isDone,
  }) async {
    state = const AsyncLoading();
    try {
      await _repository.setWorkItemDone(
        orderId: orderId,
        workItemId: workItemId,
        isDone: isDone,
      );
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
    }
  }

  /// Přepíše předmět opravy. Prázdný text ho smaže - i to je platná úprava.
  Future<bool> ulozPredmetOpravy(String orderId, String text) async {
    state = const AsyncLoading();
    try {
      await _repository.ulozPredmetOpravy(orderId, text.trim());
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return true;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return false;
    }
  }

  /// Zpracovatelem zakázky se stane přihlášený. Když ho server podle
  /// e-mailu v Heliosu nenajde, chyba to řekne - pak se vybere ze seznamu.
  Future<bool> prevezmiZakazku(String orderId) async {
    state = const AsyncLoading();
    try {
      await _repository.prevezmiZakazku(orderId);
      _zaloguj('zakazka_prevzata', orderId);
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return true;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return false;
    }
  }

  /// Přiřadí zpracovatele zakázky; `null` ji uvolní.
  Future<bool> nastavZpracovatele(String orderId, int? zamestnanecId) async {
    state = const AsyncLoading();
    try {
      await _repository.nastavZpracovatele(orderId, zamestnanecId);
      _zaloguj(
        zamestnanecId == null ? 'zakazka_uvolnena' : 'zpracovatel_prirazen',
        orderId,
        detail: zamestnanecId?.toString(),
      );
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return true;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return false;
    }
  }

  /// Přidá ruční úkon - práci mimo Helios.
  Future<bool> pridejRucniUkon(
    String orderId, {
    required String nazev,
    String? poznamka,
  }) async {
    state = const AsyncLoading();
    try {
      await _repository.pridejRucniUkon(
        orderId,
        nazev: nazev.trim(),
        poznamka: poznamka?.trim().isEmpty ?? true ? null : poznamka!.trim(),
      );
      _zaloguj('rucni_ukon_pridan', orderId);
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return true;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return false;
    }
  }

  /// Smaže ruční úkon. Co se zapsalo do průběhu, zůstane.
  Future<bool> smazRucniUkon(String orderId, String ukonId) async {
    state = const AsyncLoading();
    try {
      await _repository.smazRucniUkon(orderId, ukonId);
      _zaloguj('rucni_ukon_smazan', orderId);
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return true;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return false;
    }
  }

  /// Uzavře aktuální stav. Další krok čeká, až ho někdo zahájí.
  Future<bool> dokonciStav(String orderId, String zaznamId) async {
    state = const AsyncLoading();
    try {
      await _repository.dokonciStav(orderId, zaznamId);
      _zaloguj('stav_dokoncen', orderId);
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return true;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return false;
    }
  }

  /// Upraví stav - když se někdo ukliknul.
  Future<bool> upravStav(
    String orderId,
    String zaznamId, {
    String? kod,
    String? nazev,
    String? poznamka,
  }) async {
    state = const AsyncLoading();
    try {
      await _repository.upravStav(
        orderId,
        zaznamId,
        kod: kod,
        nazev: nazev,
        poznamka: poznamka,
      );
      _zaloguj('stav_upraven', orderId);
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return true;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return false;
    }
  }

  /// Zruší stav - nemaže se, zůstane v postupu se štítkem Zrušeno.
  Future<bool> zrusStav(String orderId, String zaznamId) async {
    state = const AsyncLoading();
    try {
      await _repository.zrusStav(orderId, zaznamId);
      _zaloguj('stav_zrusen', orderId);
      _obnovMimoDilnu(orderId);
      state = const AsyncData(null);
      return true;
    } on ServiceOrderException catch (error, stackTrace) {
      state = AsyncError(error.message, stackTrace);
      return false;
    }
  }
}
