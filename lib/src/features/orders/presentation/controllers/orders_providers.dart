import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/zarizeni/klic_zarizeni.dart';
import '../../data/datasources/mock_service_order_data_source.dart';
import '../../data/datasources/rest_service_order_data_source.dart';
import '../../data/datasources/service_order_data_source.dart';
import '../../data/skener_kodu.dart';
import '../../data/repositories/service_order_repository_impl.dart';
import '../../domain/entities/branch.dart';
import '../../domain/entities/dilensky_stav.dart';
import '../../domain/entities/moje_prava.dart';
import '../../domain/entities/order_filter.dart';
import '../../domain/entities/poradac.dart';
import '../../domain/entities/service_order.dart';
import '../../domain/entities/typ_zakazky.dart';
import '../../domain/entities/zpracovatel.dart';
import '../../domain/repositories/service_order_repository.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../auth/presentation/controllers/stav_serveru.dart';
import '../../../settings/domain/entities/nastaveni.dart';
import '../../../settings/presentation/controllers/nastaveni_controller.dart';
import '../../../../app/log_udalosti_provider.dart';

/// Má build adresu služby (`API_BASE_URL`)? Bez ní jede appka jen na
/// ukázkových datech a není co přepínat. Vlastní provider, ať jde
/// v testech přepnout.
final buildSeSluzbouProvider = Provider<bool>((ref) => AppConfig.pouzivaApi);

/// Jede appka proti ostré službě? Ne, když build službu nemá, nebo když
/// si technik v nastavení zapnul ukázková data (mimo firemní síť).
final pouzivaApiProvider = Provider<bool>(
  (ref) =>
      ref.watch(buildSeSluzbouProvider) &&
      !ref.watch(nastaveniProvider.select((n) => n.ukazkovaData)),
);

/// Klíč tohohle zařízení (core/zarizeni). Doplní ho `main` z úložiště
/// telefonu; v testech a bez úložiště `null`.
final klicZarizeniProvider = Provider<String?>((ref) => null);

/// Zdroj dat: ukázková data z mock JSONu, nebo reálné API.
/// Jediné místo, kde se to rozhoduje - zbytek appky rozdíl nepozná.
/// Po přepnutí v nastavení se zdroj vymění a všechno, co z něj čte,
/// se načte znovu.
final Provider<ServiceOrderDataSource> serviceOrderDataSourceProvider =
    Provider<ServiceOrderDataSource>((ref) {
      if (!ref.watch(pouzivaApiProvider)) return MockServiceOrderDataSource();

      final dataSource = RestServiceOrderDataSource(
        baseUrl: Uri.parse(AppConfig.apiBaseUrl),
        // Token se bere až při volání, ne při sestavení - Firebase ho sám
        // obnovuje a starý by po hodině přestal platit.
        tokenProvider: () async =>
            FirebaseAuth.instance.currentUser?.getIdToken(),
        onChyba: (nazev, detail) =>
            ref.read(logUdalostiProvider).chyba(nazev, detail),
        onPrihlaseniVyprselo: (zprava) => unawaited(
          ref.read(authControllerProvider.notifier).prihlaseniVyprselo(zprava),
        ),
        verze: () => ref.read(verzeAplikaceProvider).valueOrNull,
        zarizeni: () => switch (ref.read(klicZarizeniProvider)) {
          final klic? => (klic: klic, popis: popisTohotoZarizeni()),
          null => null,
        },
      );
      ref.onDispose(dataSource.dispose);
      return dataSource;
    });

final serviceOrderRepositoryProvider = Provider<ServiceOrderRepository>((ref) {
  final repository = ServiceOrderRepositoryImpl(
    ref.watch(serviceOrderDataSourceProvider),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

/// Všechny zakázky na dílně (sdílený stav, proto stream).
final ordersStreamProvider = StreamProvider<List<ServiceOrder>>(
  (ref) => ref.watch(serviceOrderRepositoryProvider).watchOrders(),
);

/// Útvary na dané pobočce. `null` jako kód pobočky vrací útvary všechny.
///
/// Parametrizované proto, že se ptají dvě různá místa: filtrovací panel na
/// právě vybranou pobočku a nastavení na tu, která se teprve vybírá jako
/// výchozí.
final departmentsForBranchProvider = Provider.family<List<Department>, String?>(
  (ref, branchCode) {
    final orders = ref.watch(ordersStreamProvider).valueOrNull ?? const [];
    final unikatni = <String, Department>{};
    for (final order in orders) {
      if (branchCode != null && order.branch?.code != branchCode) continue;
      final department = order.department;
      if (department != null) unikatni[department.code] = department;
    }
    // Řadí se podle kódu, protože se podle kódu i zobrazují - útvary
    // jedné pobočky tak jdou za sebou v číselném pořadí.
    final seznam = unikatni.values.toList()
      ..sort((a, b) => a.code.compareTo(b.code));
    return seznam;
  },
);

/// Útvary v rámci vybraných poboček - jemnější filtr ve filtrovacím
/// panelu. Bez vybrané pobočky všechny.
final availableDepartmentsProvider = Provider<List<Department>>((ref) {
  final pobocky = ref.watch(orderFilterProvider.select((f) => f.branchCodes));
  final vse = ref.watch(departmentsForBranchProvider(null));
  return pobocky.isEmpty
      ? vse
      : [
          for (final utvar in vse)
            if (pobocky.contains(utvar.code.length > 1 ? utvar.code[1] : null))
              utvar,
        ];
});

/// Typy zakázek vyskytující se v načtených datech. Číselník je v Heliosu
/// a rozšiřuje se tam, proto se nabídka skládá z dat, ne z pevného výčtu.
final availableOrderTypesProvider = Provider<List<TypZakazky>>((ref) {
  final orders = ref.watch(ordersStreamProvider).valueOrNull ?? const [];
  final unikatni = <String, TypZakazky>{};
  for (final order in orders) {
    final typ = order.typZakazky;
    if (typ != null) unikatni[typ.kod] = typ;
  }
  final seznam = unikatni.values.toList()
    ..sort((a, b) => a.nazev.compareTo(b.nazev));
  return seznam;
});

/// Nabídka dílenských stavů ze serveru.
///
/// Číselník žije v databázi, takže nový stav se v aplikaci objeví sám -
/// bez nové verze v telefonech. Když se nabídku nepodaří načíst, appka
/// dál funguje: stav se dá zapsat ručně.
///
/// Podle pořadače zakázky (kód, `null` = bez pořadače): pořadač s vlastním
/// seznamem má jen svoje stavy, ostatní výchozí.
final nabidkaStavuProvider = FutureProvider.family<List<NabidkaStavu>, String?>(
  (ref, poradac) {
    return ref
        .watch(serviceOrderRepositoryProvider)
        .nabidkaStavu(poradac: poradac);
  },
);

/// Volby filtru Stav dílna: má stav, bez stavu a [stavy] (kód → název).
/// Stejné volby a pořadí jako na webu, i u ostatních výběrů níž.
Map<String, String> moznostiStavu(Map<String, String> stavy) => {
  OrderFilter.cokoli: 'Má stav',
  OrderFilter.bez: 'Bez stavu',
  ...stavy,
};

/// Volby filtru Zodpovídá: uvedeno, neuvedeno a [jmena].
Map<String, String> moznostiZodpovida(Iterable<String> jmena) => {
  OrderFilter.cokoli: 'Uvedeno',
  OrderFilter.bez: 'Neuvedeno',
  for (final jmeno in jmena) jmeno: jmeno,
};

/// Volby filtru Zpracovává nad jmény lidí.
const volbyZpracovatele = <int, String>{
  OrderFilter.ja: 'Já',
  OrderFilter.nekdo: 'Někdo',
  OrderFilter.nikdo: 'Nikdo',
};

/// Volby filtru Skupina: má / bez skupiny, skupiny z číselníku a ty, které
/// u načtených zakázek jsou (i kdyby z číselníku zmizely).
Map<String, String> moznostiSkupin(
  List<SkupinaKVyberu> nabidka,
  Iterable<ServiceOrder> zakazky, [
  Iterable<String> vybrane = const [],
]) {
  final moznosti = {
    OrderFilter.cokoli: 'Má skupinu',
    OrderFilter.bezSkupiny: 'Bez skupiny',
    for (final s in zakazky.map((z) => z.skupina).nonNulls) s.kod: s.nazev,
    for (final s in nabidka) s.kod: s.nazev,
  };
  // Uložená volba, která v datech ani nabídce není - ať filtr neplatí
  // neviditelně.
  for (final kod in vybrane) {
    moznosti.putIfAbsent(kod, () => kod);
  }
  return moznosti;
}

/// Nabídka skupin, které zakázku zpracovávají (Příjem, Dílna) - číselník
/// na serveru, mění se zřídka.
final nabidkaSkupinProvider = FutureProvider<List<SkupinaKVyberu>>((ref) {
  return ref.watch(serviceOrderRepositoryProvider).nabidkaSkupin();
});

/// Koho lze zakázce přiřadit jako zpracovatele - lidé z útvaru zakázky,
/// s `vsichni` všichni zaměstnanci. Čte se pokaždé znovu, nabídka se
/// mění v noci.
final nabidkaZpracovateluProvider = FutureProvider.autoDispose
    .family<NabidkaZpracovatelu, ({String orderId, bool vsichni})>(
      (ref, dotaz) => ref
          .watch(serviceOrderRepositoryProvider)
          .nabidkaZpracovatelu(dotaz.orderId, vsichni: dotaz.vsichni),
    );

/// Stavy, které se vyskytují v načtených zakázkách - podle nich se
/// filtruje. Skládají se z dat, ne z číselníku: filtrovat podle stavu,
/// který na dílně nikdo nemá, nemá smysl.
final pouziteStavyProvider = Provider<List<DilenskyStav>>((ref) {
  final orders = ref.watch(ordersStreamProvider).valueOrNull ?? const [];
  final unikatni = <String, DilenskyStav>{};
  for (final order in orders) {
    final stav = order.stav;
    if (stav?.kod != null) unikatni[stav!.kod!] = stav;
  }
  final seznam = unikatni.values.toList()
    ..sort((a, b) => a.nazev.compareTo(b.nazev));
  return seznam;
});

/// Stavy z Heliosu, které mají načtené zakázky - pro filtr. Z dat, ne
/// z číselníku: nabízet stav, ve kterém žádná zakázka na dílně není,
/// by jen přidalo řádky do nabídky.
final pouziteStavyHeliosProvider = Provider<List<String>>((ref) {
  final orders = ref.watch(ordersStreamProvider).valueOrNull ?? const [];
  return orders
      .map((order) => order.heliosStatus)
      .nonNulls
      .where((stav) => stav.isNotEmpty)
      .toSet()
      .toList()
    ..sort();
});

/// Pořadače, které mají načtené zakázky - pro filtr. Řazené podle názvu,
/// ať jdou značky pohromadě.
final pouzitePoradaceProvider = Provider<List<Poradac>>((ref) {
  final orders = ref.watch(ordersStreamProvider).valueOrNull ?? const [];
  final unikatni = <String, Poradac>{};
  for (final poradac in orders.map((order) => order.poradac).nonNulls) {
    unikatni[poradac.kod] = poradac;
  }
  return unikatni.values.toList()..sort((a, b) => a.nazev.compareTo(b.nazev));
});

/// Čtení VINu a SPZ fotoaparátem. Vlastní provider, aby šel v testech
/// nahradit bez zapojení kamery.
final skenerProvider = Provider<SkenerKodu>((ref) {
  final skener = SkenerKodu();
  ref.onDispose(skener.dispose);
  return skener;
});

/// Výsledek hledání v archivu. `family` podle hledaného textu, takže se
/// stejný dotaz nepouští dvakrát a při návratu na obrazovku je výsledek
/// hned k dispozici.
final archivProvider = FutureProvider.family<List<ServiceOrder>, String>((
  ref,
  dotaz,
) async {
  final ocisteny = dotaz.trim();
  if (ocisteny.length < 3) return const [];
  return ref.watch(serviceOrderRepositoryProvider).searchArchive(ocisteny);
});

/// Jak dlouho se po dopsání čeká, než se hledá v archivu. Hledání v seznamu
/// je místní a okamžité, archiv je dotaz na server - každé písmeno by jinak
/// byl jeden.
const prodlevaHledaniVArchivu = Duration(milliseconds: 300);

/// Uzavřené zakázky k tomu, co je napsané v hledání seznamu. Hledají se
/// samy, bez tlačítka: kdo hledá zpětně, často neví, jestli je zakázka
/// ještě na dílně, nebo už v archivu.
///
/// `null` = nehledá se (dotaz kratší než tři znaky). Zakázky, které jsou
/// na dílně, se vynechají - ty ukazuje seznam nad archivem.
final archivKHledaniProvider = FutureProvider.autoDispose<List<ServiceOrder>?>((
  ref,
) async {
  final dotaz = ref.watch(orderFilterProvider.select((f) => f.query.trim()));
  if (dotaz.length < 3) return null;

  var zruseno = false;
  ref.onDispose(() => zruseno = true);
  await Future<void>.delayed(prodlevaHledaniVArchivu);
  // Uživatel mezitím psal dál - výsledek by patřil ke starému dotazu.
  if (zruseno) return null;

  final nalezene = await ref.watch(archivProvider(dotaz).future);
  final naDilne = {
    for (final zakazka
        in ref.read(ordersStreamProvider).valueOrNull ?? const <ServiceOrder>[])
      zakazka.id,
  };
  final vysledek = [
    for (final zakazka in nalezene)
      if (!naDilne.contains(zakazka.id)) zakazka,
  ];
  // Jen délka dotazu a počet - hledaný text (SPZ, jméno) do logu nepatří.
  ref
      .read(logUdalostiProvider)
      .udalost(
        'hledani_archiv',
        detail: 'znaků ${dotaz.length}, v archivu ${vysledek.length}',
      );
  return vysledek;
});

/// Aktivní filtry seznamu.
final orderFilterProvider =
    NotifierProvider<OrderFilterController, OrderFilter>(
      OrderFilterController.new,
    );

/// Zakázky po aplikaci filtrů a řazení. S přepínačem „N nových změn"
/// ([jenZmeneneProvider]) jen ty se změnou, kterou člověk ještě neviděl.
final filteredOrdersProvider = Provider<AsyncValue<List<ServiceOrder>>>((ref) {
  final filter = ref.watch(orderFilterProvider);
  final jenZmenene = ref.watch(jenZmeneneProvider);
  return ref
      .watch(ordersStreamProvider)
      .whenData(
        (orders) => [
          for (final order in filter.apply(orders))
            if (!jenZmenene || order.novaZmena != null) order,
        ],
      );
});

/// Přepínač v liště seznamu: jen zakázky s novou změnou. Drží se do
/// zavření appky.
final jenZmeneneProvider = StateProvider<bool>((ref) => false);

/// Zakázky s novou změnou v právě nastaveném filtru - počet na přepínači
/// a „Označit vše jako přečtené".
final zmeneneVeFiltruProvider = Provider<List<ServiceOrder>>((ref) {
  final filter = ref.watch(orderFilterProvider);
  final orders = ref.watch(ordersStreamProvider).valueOrNull ?? const [];
  return [
    for (final order in filter.apply(orders))
      if (order.novaZmena != null) order,
  ];
});

/// Počet změněných zakázek u položky Zakázky v navigaci - stejné číslo
/// jako lišta nad seznamem (ve stejném filtru). Jako na webu.
final pocetZmenProvider = Provider<int>(
  (ref) => ref.watch(zmeneneVeFiltruProvider).length,
);

/// Detail jedné zakázky. Čte ze stejného streamu jako seznam, takže posun
/// stavu v detailu se hned projeví i v seznamu.
final orderByIdProvider = Provider.family<AsyncValue<ServiceOrder?>, String>((
  ref,
  orderId,
) {
  return ref
      .watch(ordersStreamProvider)
      .when(
        data: (orders) {
          for (final order in orders) {
            if (order.id == orderId) return AsyncData(order);
          }
          // Na dílně není - ukončená zakázka z archivu nebo z karty vozidla.
          // Dřív tu detail skončil hláškou "nebyla nalezena", přestože
          // server zakázku má.
          return ref.watch(zakazkaMimoDilnuProvider(orderId));
        },
        loading: () => const AsyncLoading(),
        error: AsyncError.new,
      );
});

/// Zakázka, která není v seznamu dílny, načtená přímo ze serveru.
///
/// Po úpravě (přidání stavu, poznámka) ji [OrderActionsController]
/// zneplatní, ať se načte znovu - seznam dílny ji neobsahuje, takže by
/// se změna jinak do detailu nepropsala.
final zakazkaMimoDilnuProvider = FutureProvider.autoDispose
    .family<ServiceOrder?, String>((ref, orderId) async {
      try {
        return await ref
            .watch(serviceOrderRepositoryProvider)
            .getOrder(orderId);
      } on ServiceOrderNotFoundException {
        return null;
      }
    });

/// Mechanici, kterým je aktuálně přiřazená aspoň jedna zakázka (filtr).
final mechanicsProvider = Provider<List<String>>((ref) {
  final orders = ref.watch(ordersStreamProvider).valueOrNull ?? const [];
  final names = <String>{
    for (final order in orders)
      if (order.mechanicName != null) order.mechanicName!,
  }.toList()..sort();
  return names;
});

/// Zpracovatelé, kteří mají aspoň jednu načtenou zakázku (filtr), podle
/// abecedy. Podle id - jméno se v Heliosu může opakovat.
final zpracovateleProvider = Provider<List<Zpracovatel>>((ref) {
  final orders = ref.watch(ordersStreamProvider).valueOrNull ?? const [];
  final podleId = <int, Zpracovatel>{
    for (final kdo in orders.map((order) => order.zpracovatel).nonNulls)
      kdo.id: kdo,
  };
  return podleId.values.toList()..sort((a, b) => a.jmeno.compareTo(b.jmeno));
});

class OrderFilterController extends Notifier<OrderFilter> {
  /// Seznam se otevře rovnou na pobočce, kterou má mechanik v nastavení.
  /// Většina lidí pracuje pořád na jedné a přepínat ji po každém spuštění
  /// je otrava; kdo chce vidět všechno, filtr shodí jedním klepnutím.
  @override
  OrderFilter build() => _vychozi(
    ref.watch(nastaveniProvider),
    ref.watch(currentEmployeeProvider)?.email.trim().toLowerCase(),
  );

  static OrderFilter _vychozi(Nastaveni nastaveni, String? mujEmail) =>
      OrderFilter(
        branchCodes: {...nastaveni.vychoziPobocky},
        departmentCodes: {...nastaveni.vychoziUtvary},
        poradacKody: {...nastaveni.vychoziPoradace},
        heliosStavy: {...nastaveni.vychoziStavyHelios},
        mechanicNames: {...nastaveni.vychoziZodpovedni},
        zpracovatelIds: {...nastaveni.vychoziZpracovatele},
        skupinyKody: {...nastaveni.vychoziSkupiny},
        mujEmail: mujEmail,
      );

  /// Pobočky; útvary jiných poboček se z výběru odeberou.
  void setBranches(Set<String> kody) => state = state.copyWith(
    branchCodes: kody,
    departmentCodes: kody.isEmpty
        ? state.departmentCodes
        : {
            for (final u in state.departmentCodes)
              if (u.length > 1 && kody.contains(u[1])) u,
          },
  );

  void setTypyZakazky(Set<String> kody) =>
      state = state.copyWith(typZakazkyKody: kody);

  void setPoradace(Set<String> kody) =>
      state = state.copyWith(poradacKody: kody);

  void setDepartments(Set<String> kody) =>
      state = state.copyWith(departmentCodes: kody);

  void setStatusy(Set<String> kody) =>
      state = state.copyWith(statusCodes: kody);

  void setHeliosStavy(Set<String> stavy) =>
      state = state.copyWith(heliosStavy: stavy);

  void setMechanici(Set<String> jmena) =>
      state = state.copyWith(mechanicNames: jmena);

  /// [OrderFilter.nikdo] = zakázky bez zpracovatele, [OrderFilter.nekdo] =
  /// s jakýmkoli, [OrderFilter.ja] = moje.
  void setZpracovatele(Set<int> ids) =>
      state = state.copyWith(zpracovatelIds: ids);

  /// [OrderFilter.bezSkupiny] = zakázky bez skupiny.
  void setSkupiny(Set<String> kody) =>
      state = state.copyWith(skupinyKody: kody);

  void setQuery(String query) => state = state.copyWith(query: query);

  void setSort(OrderSort sort) => state = state.copyWith(sort: sort);

  /// Vrací na výchozí filtr z nastavení, ne na prázdný - jinak by
  /// „zrušit filtry" znamenalo něco jiného než otevření appky.
  ///
  /// Když už seznam na výchozím filtru stojí, shodí se i ten. Jinak by
  /// tlačítko v prázdném seznamu nedělalo nic: technik s výchozím filtrem
  /// na sebe, který zrovna nemá žádnou zakázku, by zůstal u prázdné
  /// obrazovky a „Zrušit filtry" by ho vracelo na ni.
  void reset() {
    final email = ref.read(currentEmployeeProvider)?.email.trim().toLowerCase();
    final vychozi = _vychozi(ref.read(nastaveniProvider), email);
    state = state == vychozi ? OrderFilter(mujEmail: email) : vychozi;
  }
}

/// Zakázka se načetla z Heliosu kvůli prázdnému výsledku hledání - jediná
/// nalezená se otevře rovnou. Skener ani psaní rukou zakázku samy neotvírají.
final otevritJedinouZakazkuProvider = StateProvider<bool>((ref) => false);

/// Zakázka otevřená v pravém sloupci rozděleného zobrazení na tabletu.
///
/// Na telefonu se detail otevírá jako samostatná obrazovka a provider
/// nikdo nečte. Na tabletu se seznam kliknutím nepřekresluje celý -
/// drží si posun i rozepsané hledání, mění se jen sloupec vedle.
final vybranaZakazkaProvider = StateProvider<String?>((ref) => null);

/// Práva přihlášeného (`GET /me`). Načtou se znovu s přepnutím zdroje dat
/// (ukázková data / služba).
final mojePravaProvider = FutureProvider<MojePrava>(
  (ref) => ref.watch(serviceOrderDataSourceProvider).mojePrava(),
);

/// Smí přihlášený zapisovat u zakázek pořadače (kód)? Dokud se práva
/// nenačtou, nic se neschovává - zápis bez práva služba odmítne sama.
final smiZapisovatProvider = Provider.family<bool, String?>(
  (ref, poradac) =>
      ref.watch(mojePravaProvider).valueOrNull?.smiZapisovat(poradac) ?? true,
);

/// Smí přihlášený v plánovači u pobočky (kód) plánovat - plán i dílenský
/// stav? Plánovač má práva zvlášť od pořadačů ([MojePrava.smiPlanovat]).
final smiPlanovatProvider = Provider.family<bool, String?>(
  (ref, pobocka) =>
      ref.watch(mojePravaProvider).valueOrNull?.smiPlanovat(pobocka) ?? true,
);

/// Smí přihlášený u pobočky (kód) upravovat kapacitu dílen? Dokud se práva
/// nenačtou, tlačítko se neukáže: kapacitu smí málokdo.
final smiKapacituProvider = Provider.family<bool, String?>(
  (ref, pobocka) =>
      ref.watch(mojePravaProvider).valueOrNull?.smiKapacitu(pobocka) ?? false,
);

/// Vidí zakázky pořadače (kód) - jde z plánovače otevřít detail?
final smiCistProvider = Provider.family<bool, String?>(
  (ref, poradac) =>
      ref.watch(mojePravaProvider).valueOrNull?.smiCist(poradac) ?? true,
);

/// Vidí přihlášený plánovač - má v něm aspoň jednu pobočku?
final vidiPlanovacProvider = Provider<bool>(
  (ref) => ref.watch(mojePravaProvider).valueOrNull?.vidiPlanovac ?? true,
);

/// Vidí přihlášený denní plán dílny? Na rozdíl od plánovače se před
/// načtením práv neukazuje - zatím ho má jen pár lidí (jako na webu).
final vidiDenniPlanProvider = Provider<bool>(
  (ref) => ref.watch(mojePravaProvider).valueOrNull?.vidiDenniPlan ?? false,
);
