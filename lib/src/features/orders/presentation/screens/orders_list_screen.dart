import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../akce/presentation/akce_panel.dart';
import '../../../akce/presentation/kampane_panel.dart';
import '../../../../core/layout/rozlozeni.dart';
import '../../../../core/platform/platform_info.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../domain/entities/service_order.dart';
import '../../domain/repositories/service_order_repository.dart';
import '../controllers/orders_providers.dart';
import '../widgets/nova_zmena.dart';
import '../widgets/order_card.dart';
import '../widgets/order_search_field.dart';
import '../../../vozidla/domain/entities/vozidlo.dart';
import '../../../vozidla/presentation/controllers/vozidla_providers.dart';
import '../../../vozidla/presentation/widgets/radek_vozidla.dart';
import '../widgets/orders_empty_state.dart';
import '../widgets/filtr_lista.dart';
import '../widgets/tabulka_zakazek.dart';
import '../../../settings/domain/entities/nastaveni.dart';
import '../../../settings/presentation/controllers/nastaveni_controller.dart';
import '../../../plan/presentation/prepinac_aplikaci.dart';

/// Hlavní obrazovka: všechny zakázky na dílně (ne "moje vozidlo").
class OrdersListScreen extends ConsumerStatefulWidget {
  const OrdersListScreen({
    super.key,
    required this.onOpenOrder,
    this.vRozdelenem = false,
    this.vybranaId,
    required this.onScanCode,
    this.onOpenAkce,
    this.onOpenKampane,
    this.onOpenVozidlo,
  });

  final void Function(ServiceOrder order) onOpenOrder;

  /// Na tabletu je seznam levý sloupec vedle detailu: nemá vlastní spodní
  /// navigaci (ta je jako svislý pruh vlevo) a označuje vybranou zakázku.
  final bool vRozdelenem;

  /// Číslo právě otevřené zakázky - v rozděleném zobrazení musí být na
  /// první pohled poznat, ke které kartě patří detail vedle.
  final String? vybranaId;

  /// Otevření skeneru VINu a SPZ.
  final VoidCallback onScanCode;

  /// Přehled marketingových akcí - klepnutí na pruh s akcemi nad seznamem.
  /// Bez něj se pruh neukáže.
  final VoidCallback? onOpenAkce;

  /// Přehled technických kampaní - druhý řádek pruhu. Bez něj se neukáže.
  final VoidCallback? onOpenKampane;

  /// Karta vozu podle čísla vozu.
  final ValueChanged<int>? onOpenVozidlo;

  @override
  ConsumerState<OrdersListScreen> createState() => _OrdersListScreenState();
}

class _OrdersListScreenState extends ConsumerState<OrdersListScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  Timer? _obnova;
  bool _nacitaZHeliosu = false;

  /// Jak často se seznam sám obnoví - ať se nové změny od kolegů ukážou
  /// bez stažení prstem. Jako na webu.
  static const intervalObnovy = Duration(minutes: 1);

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(orderFilterProvider).query;
    _obnova = Timer.periodic(intervalObnovy, (_) {
      // Tiše - bez točícího se kolečka; nepovedené obnovení nevadí,
      // zkusí se za minutu znovu.
      ref.read(serviceOrderRepositoryProvider).obnov().catchError((_) {});
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _obnova?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// Debounce ~250 ms - ve fázi 2 to ušetří dotazy na server.
  void _onQueryChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) ref.read(orderFilterProvider.notifier).setQuery(query);
    });
    setState(() {});
  }

  /// Otevře skener. Vybraný kód se doplní do hledání a rovnou se
  /// hledá v archivu - kvůli tomu se VIN fotí.
  void _skenuj() => widget.onScanCode();

  /// Dotáhne zakázky z Heliosu hned, bez čekání na pětiminutovou
  /// synchronizaci. Služba to pustí nejvýš jednou za minutu pro celou
  /// dílnu - kdo přijde dřív, dostane hlášku, za kolik to zkusit.
  ///
  /// Z prázdného výsledku hledání ([zHledani]) se jediná nalezená zakázka
  /// rovnou otevře - kvůli ní se načítalo.
  Future<void> _nacistZHeliosu({bool zHledani = false}) async {
    if (_nacitaZHeliosu) return;
    setState(() => _nacitaZHeliosu = true);
    try {
      await ref.read(serviceOrderDataSourceProvider).synchronizuj();
      if (zHledani) {
        ref.read(otevritJedinouZakazkuProvider.notifier).state = true;
      }
      ref.invalidate(ordersStreamProvider);
      await ref.read(ordersStreamProvider.future);
      if (!zHledani) _oznam('Zakázky jsou načtené z Heliosu');
    } on ServiceOrderException catch (chyba) {
      _oznam(chyba.message);
    } finally {
      if (mounted) setState(() => _nacitaZHeliosu = false);
    }
  }

  void _oznam(String zprava) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(zprava)));
  }

  /// Po načtení z Heliosu otevře jedinou nalezenou zakázku. Příznak se shodí
  /// v každém případě, ať se zakázka neotevře sama později při psaní.
  void _otevriJedinou(List<ServiceOrder> nalezene) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !ref.read(otevritJedinouZakazkuProvider)) return;
      ref.read(otevritJedinouZakazkuProvider.notifier).state = false;
      if (nalezene.length == 1) widget.onOpenOrder(nalezene.single);
    });
  }

  /// Stažení prstem: dílnu, archiv i vozidla znovu ze serveru.
  Future<void> _obnovit() async {
    ref.invalidate(ordersStreamProvider);
    ref.invalidate(archivProvider);
    ref.invalidate(hledaniVozidelProvider);
  }

  /// Zruší filtry lišty, ale nechá hledaný text - kvůli němu se hledá.
  void _zrusFiltryKromeHledani() {
    final dotaz = ref.read(orderFilterProvider).query;
    ref.read(orderFilterProvider.notifier)
      ..reset()
      ..setQuery(dotaz);
  }

  void _resetFilters() {
    _debounce?.cancel();
    _searchController.clear();
    ref.read(orderFilterProvider.notifier).reset();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final orders = ref.watch(filteredOrdersProvider);
    final filter = ref.watch(orderFilterProvider);
    final zobrazeni = ref.watch(nastaveniProvider).zobrazeniZakazek;
    // Od tří znaků se hledá i v archivu - výsledky jsou pak ve dvou
    // částech, na dílně a v archivu.
    final hledaVArchivu = filter.query.trim().length >= 3;
    final vozidla = hledaVArchivu
        ? ref.watch(hledaniVozidelProvider(filter.query))
        : null;

    // Hledání vyplněné zvenčí (skener) se musí objevit i v poli - seznam
    // zůstává otevřený pod skenerem a pole by jinak ukazovalo starý text.
    ref.listen(orderFilterProvider, (predchozi, novy) {
      if (novy.query == predchozi?.query) return;
      if (novy.query == _searchController.text) return;
      _debounce?.cancel();
      _searchController.text = novy.query;
    });

    // Telefon na šířku: výšky je málo - akce jako čip v liště filtrů,
    // karty menší a ve dvou sloupcích.
    final naSirku = context.jeTelefonNaSirku;

    if (ref.watch(otevritJedinouZakazkuProvider) && orders.hasValue) {
      _otevriJedinou(orders.requireValue);
    }

    return Scaffold(
      backgroundColor: palette.background,
      body: Column(
        children: [
          _ListHeader(
            naTablet: widget.vRozdelenem,
            searchController: _searchController,
            onQueryChanged: _onQueryChanged,
            onScan: _skenuj,
            nacitaZHeliosu: _nacitaZHeliosu,
            onNacistZHeliosu: _nacistZHeliosu,
          ),
          FiltrLista(
            kompaktni: naSirku,
            onAkce: naSirku ? widget.onOpenAkce : null,
          ),
          const _NoveZmeny(),
          if (widget.onOpenAkce case final otevrit? when !naSirku)
            AkcePruh(onTap: otevrit),
          if (widget.onOpenKampane case final otevrit?)
            KampanePruh(onTap: otevrit),
          Expanded(
            child: orders.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _ListError(
                message: '$error',
                onRetry: () => ref.invalidate(ordersStreamProvider),
                // Mimo firemní síť se nenačte nic - aspoň ukázka appky.
                onUkazkovaData: ref.watch(pouzivaApiProvider)
                    ? () => ref
                          .read(nastaveniProvider.notifier)
                          .zmenUkazkovaData(true)
                    : null,
              ),
              // Stažení prstem funguje i nad prázdným a krátkým seznamem:
              // dílenský stav je sdílený a člověk chce vidět, co mezitím
              // udělali ostatní, i když se nemá kam posouvat.
              // Při hledání výsledky ve dvou částech - na dílně a v archivu,
              // v kartách i v tabulce podle zvoleného zobrazení.
              data: (data) => hledaVArchivu
                  ? RefreshIndicator.adaptive(
                      onRefresh: _obnovit,
                      // Tabulka se posouvá i do strany - stažení prstem
                      // poslouchá jen svislý posun.
                      notificationPredicate: (oznameni) =>
                          oznameni.metrics.axis == Axis.vertical,
                      child: _VysledkyHledani(
                        tabulka: zobrazeni == ZobrazeniZakazek.tabulka,
                        naDilne: data,
                        archiv: ref.watch(archivKHledaniProvider),
                        vozidla: vozidla!,
                        onOpenVozidlo: (id) => widget.onOpenVozidlo?.call(id),
                        onZnovuVozidla: () => ref.invalidate(
                          hledaniVozidelProvider(filter.query),
                        ),
                        vybranaId: widget.vybranaId,
                        onOpenOrder: widget.onOpenOrder,
                        // `activeCount` počítá i hledaný text.
                        jineFiltry: filter.activeCount > 1,
                        onZrusitFiltry: _zrusFiltryKromeHledani,
                        nacitaZHeliosu: _nacitaZHeliosu,
                        onNacistZHeliosu: () => _nacistZHeliosu(zHledani: true),
                        onZnovuArchiv: () => ref.invalidate(archivProvider),
                      ),
                    )
                  : data.isEmpty
                  ? RefreshIndicator.adaptive(
                      onRefresh: () async =>
                          ref.invalidate(ordersStreamProvider),
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: MediaQuery.sizeOf(context).height * 0.6,
                          ),
                          // Bez práv k pořadačům služba nic nepošle - ať
                          // nikdo nehledá chybu ve filtrech.
                          child:
                              ref
                                      .watch(mojePravaProvider)
                                      .valueOrNull
                                      ?.bezPristupu ==
                                  true
                              ? const _BezPristupu()
                              : OrdersEmptyState(onResetFilters: _resetFilters),
                        ),
                      ),
                    )
                  : zobrazeni == ZobrazeniZakazek.tabulka
                  ? RefreshIndicator.adaptive(
                      onRefresh: () async =>
                          ref.invalidate(ordersStreamProvider),
                      // Řádky tabulky jsou svislý seznam uvnitř vodorovně
                      // posuvné tabulky - výchozí nastavení poslouchá jen
                      // nejvyšší úroveň, a stažení prstem by nereagovalo.
                      notificationPredicate: (oznameni) =>
                          oznameni.metrics.axis == Axis.vertical,
                      child: TabulkaZakazek(
                        zakazky: data,
                        onOpenOrder: widget.onOpenOrder,
                      ),
                    )
                  : RefreshIndicator.adaptive(
                      onRefresh: () async =>
                          ref.invalidate(ordersStreamProvider),
                      // Na široké obrazovce karty vedle sebe - s novým
                      // detailem je seznam na tabletu přes celou šířku
                      // (detail se otevírá přes celou obrazovku). Na
                      // telefonu a ve sloupci vedle detailu jeden sloupec.
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          // Na šířku vždy dva sloupce menších karet.
                          final sloupcu = naSirku
                              ? 2
                              : sloupcuKaret(constraints.maxWidth);
                          final mezera = naSirku ? Insets.base : Insets.md;
                          final radku = (data.length / sloupcu).ceil();
                          return ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: naSirku
                                ? const EdgeInsets.fromLTRB(
                                    Insets.xl,
                                    Insets.base,
                                    Insets.xl,
                                    Insets.xl,
                                  )
                                : const EdgeInsets.fromLTRB(
                                    Insets.xl,
                                    Insets.lg,
                                    Insets.xl,
                                    Insets.huge,
                                  ),
                            itemCount: radku,
                            separatorBuilder: (_, _) =>
                                SizedBox(height: mezera),
                            itemBuilder: (_, radek) {
                              Widget karta(int index) => OrderCard(
                                order: data[index],
                                onTap: () => widget.onOpenOrder(data[index]),
                                jeVybrana: widget.vybranaId == data[index].id,
                                kompaktni: naSirku,
                              );
                              if (sloupcu == 1) return karta(radek);
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (var s = 0; s < sloupcu; s++) ...[
                                    if (s > 0) SizedBox(width: mezera),
                                    Expanded(
                                      child: radek * sloupcu + s < data.length
                                          ? karta(radek * sloupcu + s)
                                          : const SizedBox.shrink(),
                                    ),
                                  ],
                                ],
                              );
                            },
                          );
                        },
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nejužší karta zakázky v mřížce - užší by se jí lámaly řádky.
const nejuzsiKartaZakazky = 360.0;

/// Kolik karet zakázek se vejde vedle sebe (vždy aspoň jedna).
int sloupcuKaret(double sirka) =>
    ((sirka - 2 * Insets.xl + Insets.md) / (nejuzsiKartaZakazky + Insets.md))
        .floor()
        .clamp(1, 6);

/// Lišta změněných zakázek nad seznamem i tabulkou ([ListaZmen]) - ve
/// stejném filtru jako seznam. Bez změněných se schová a filtr vypne.
class _NoveZmeny extends ConsumerStatefulWidget {
  const _NoveZmeny();

  @override
  ConsumerState<_NoveZmeny> createState() => _NoveZmenyState();
}

class _NoveZmenyState extends ConsumerState<_NoveZmeny> {
  bool _uklada = false;

  Future<void> _oznacVse(List<ServiceOrder> zmenene) async {
    setState(() => _uklada = true);
    try {
      await ref.read(serviceOrderRepositoryProvider).oznacVidene([
        for (final z in zmenene) z.id,
      ]);
    } on ServiceOrderException catch (chyba) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(chyba.message)));
      }
    } finally {
      if (mounted) setState(() => _uklada = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zmenene = ref.watch(zmeneneVeFiltruProvider);
    final zapnuto = ref.watch(jenZmeneneProvider);
    // Bez změněných nemá filtr co ukázat - vypnout.
    ref.listen(zmeneneVeFiltruProvider, (_, nove) {
      if (nove.isEmpty && ref.read(jenZmeneneProvider)) {
        ref.read(jenZmeneneProvider.notifier).state = false;
      }
    });
    if (zmenene.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(Insets.xl, Insets.sm, Insets.xl, 0),
      child: ListaZmen(
        pocet: zmenene.length,
        rozsah: ref.watch(nastaveniProvider).rozsahZmen.vListe,
        jenZmenene: zapnuto,
        onJenZmenene: (zapnout) =>
            ref.read(jenZmeneneProvider.notifier).state = zapnout,
        onOznacitVse: _uklada ? null : () => _oznacVse(zmenene),
      ),
    );
  }
}

/// Navy hlavička seznamu - titul, hledání, výběr útvaru.
class _ListHeader extends ConsumerWidget {
  const _ListHeader({
    required this.naTablet,
    required this.searchController,
    required this.onQueryChanged,
    required this.onScan,
    required this.nacitaZHeliosu,
    required this.onNacistZHeliosu,
  });

  /// Na tabletu leží hlavička ve stejné šedé jako seznam pod ní. Tmavomodrý
  /// pruh v úzkém sloupci vedle navy navigace a detailu tvořil těžký blok;
  /// na telefonu je hlavička přes celou šířku a navy zůstává.
  final bool naTablet;

  final TextEditingController searchController;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onScan;
  final bool nacitaZHeliosu;
  final VoidCallback onNacistZHeliosu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isIOS = context.isIOS;
    final palette = context.palette;
    final employee = ref.watch(currentEmployeeProvider);
    final text = naTablet ? palette.text : palette.naHlavicce;
    // Tmavé prvky (průsvitné pole, bílé ikony) jen na opravdu tmavé
    // hlavičce - ve světlém vzhledu je hlavička bílá.
    final naTmavem = !naTablet && context.isDarkMode;

    final titul = AppTextStyles.appBarTitle(isIOS: isIOS).copyWith(color: text);
    Widget hledani({required bool nizke}) => OrderSearchField(
      controller: searchController,
      onChanged: onQueryChanged,
      onScan: onScan,
      naTmavem: naTmavem,
      // Hledá se i mezi uzavřenými - ať to je vidět dřív, než člověk
      // začne psát.
      hintText: 'SPZ, VIN, zakázka – i ukončené',
      vyska: nizke ? 40 : Sizes.searchFieldHeight,
      zaobleni: nizke ? 12 : Radii.input,
    );
    // Přepínač aplikací jako na webu - Zakázky / Plán klempírny. Ve
    // sloupci vedle detailu je v boční navigaci, v úzkém sloupci by
    // zalomil nadpis.
    List<Widget> prepinac({required bool velky}) => [
      if (!naTablet) ...[
        PrepinacAplikaci(naTmavem: naTmavem, velky: velky),
        SizedBox(width: velky ? Insets.xs : 6),
      ],
    ];
    List<Widget> tlacitka({required bool velka}) => [
      _TlacitkoHeliosu(
        naTmavem: naTmavem,
        nacita: nacitaZHeliosu,
        onPressed: onNacistZHeliosu,
        velikost: velka ? 40 : 34,
      ),
      const SizedBox(width: Insets.sm),
      _PrepinacZobrazeni(naTmavem: naTmavem, vyska: velka ? 32 : 30),
      const SizedBox(width: Insets.sm),
      _MenuUzivatele(
        jmeno: employee?.displayName,
        email: employee?.email,
        initials: employee?.initials ?? 'RW',
        velikost: velka ? 40 : 34,
      ),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        // Od 600 px (tablet přes celou šířku, telefon na šířku) je hledání
        // v jednom řádku mezi nadpisem a tlačítky - hlavička je o řádek
        // nižší (Jan 15. 12. 2026). Ve sloupci vedle detailu a na telefonu
        // na výšku by se pole nevešlo, tam je pod nadpisem.
        if (c.maxWidth >= 600) {
          final naSirku = context.jeTelefonNaSirku;
          return Container(
            key: const Key('hlavicka-v-radku'),
            decoration: naTablet
                ? BoxDecoration(color: palette.background)
                : dekoraceHlavicky(palette),
            padding: EdgeInsets.fromLTRB(
              naSirku ? Insets.xl : Insets.xxl,
              MediaQuery.paddingOf(context).top + Insets.sm,
              naSirku ? Insets.xl : Insets.xxl,
              // S linkou dole přesně 56 px.
              Insets.sm - 1,
            ),
            child: Row(
              children: [
                ...prepinac(velky: true),
                Text(
                  'Zakázky na dílně',
                  maxLines: 1,
                  softWrap: false,
                  style: titul.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(width: Insets.lg),
                Expanded(child: hledani(nizke: true)),
                const SizedBox(width: Insets.md),
                ...tlacitka(velka: true),
              ],
            ),
          );
        }
        return Container(
          decoration: naTablet
              ? BoxDecoration(color: palette.background)
              : dekoraceHlavicky(palette),
          padding: EdgeInsets.fromLTRB(
            Insets.xxl,
            MediaQuery.paddingOf(context).top + Insets.base,
            Insets.xxl,
            Insets.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...prepinac(velky: false),
                  Expanded(child: Text('Zakázky na dílně', style: titul)),
                  ...tlacitka(velka: false),
                ],
              ),
              const SizedBox(height: Insets.lg),
              hledani(nizke: false),
            ],
          ),
        );
      },
    );
  }
}

/// Výsledky hledání: nejdřív zakázky na dílně, pod nimi uzavřené
/// z archivu. Archiv se hledá sám, bez tlačítka - kdo hledá zpětně, často
/// neví, jestli je zakázka ještě na dílně.
class _VysledkyHledani extends StatelessWidget {
  const _VysledkyHledani({
    required this.tabulka,
    required this.naDilne,
    required this.archiv,
    required this.vybranaId,
    required this.onOpenOrder,
    required this.jineFiltry,
    required this.onZrusitFiltry,
    required this.nacitaZHeliosu,
    required this.onNacistZHeliosu,
    required this.onZnovuArchiv,
    required this.vozidla,
    required this.onOpenVozidlo,
    required this.onZnovuVozidla,
  });

  /// Řádková tabulka místo karet - podle zobrazení zvoleného v hlavičce.
  final bool tabulka;

  final List<ServiceOrder> naDilne;

  /// `null` uvnitř = ještě se nehledá (uživatel dopisuje).
  final AsyncValue<List<ServiceOrder>?> archiv;
  final String? vybranaId;
  final void Function(ServiceOrder order) onOpenOrder;

  /// Kromě hledání je zapnutý i filtr lišty - na dílně pak může něco
  /// chybět kvůli němu.
  final bool jineFiltry;
  final VoidCallback onZrusitFiltry;
  final bool nacitaZHeliosu;
  final VoidCallback onNacistZHeliosu;
  final VoidCallback onZnovuArchiv;

  /// Vozy z evidence Heliosu podle SPZ a VIN - i bez jediné zakázky.
  final AsyncValue<List<NalezeneVozidlo>> vozidla;
  final void Function(int id) onOpenVozidlo;
  final VoidCallback onZnovuVozidla;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final zArchivu = archiv.valueOrNull;
    final hleda = archiv.isLoading || (archiv.hasValue && zArchivu == null);

    // Obě zobrazení mají stejné části a hlášky; liší se jen tím, jestli
    // je zakázka karta, nebo řádek tabulky.
    final dilna = <Object>[
      _NadpisSekce(
        key: const Key('sekce-dilna'),
        ikona: Icons.garage_rounded,
        text: 'Otevřené',
        pocet: naDilne.length,
      ),
      if (naDilne.isEmpty)
        _NicNaDilne(
          jineFiltry: jineFiltry,
          onZrusitFiltry: onZrusitFiltry,
          nacitaZHeliosu: nacitaZHeliosu,
          onNacistZHeliosu: onNacistZHeliosu,
        )
      else
        ...naDilne,
    ];
    final ukoncene = <Object>[
      _NadpisSekce(
        key: const Key('sekce-archiv'),
        ikona: Icons.inventory_2_outlined,
        text: 'Ukončené',
        pocet: hleda || archiv.hasError ? null : zArchivu?.length,
      ),
      if (archiv.hasError && !hleda)
        _RadekArchivu(
          key: const Key('archiv-chyba'),
          text: archiv.error is ServiceOrderException
              ? (archiv.error! as ServiceOrderException).message
              : 'V archivu se nepodařilo hledat.',
          barva: AppColors.danger,
          akce: TextButton(
            onPressed: onZnovuArchiv,
            child: const Text('Zkusit znovu'),
          ),
        )
      else if (hleda)
        const _RadekArchivu(
          key: Key('archiv-hleda'),
          text: 'Hledám i mezi ukončenými zakázkami…',
          nacita: true,
        )
      else if (zArchivu!.isEmpty)
        _RadekArchivu(text: 'Žádná ukončená zakázka.', barva: palette.muted)
      else
        ...zArchivu,
    ];

    // Hledání podle jména zákazníka vozidla nezná - prázdná část by jen
    // překážela, proto se bez výsledku neukáže.
    final zEvidence = vozidla.valueOrNull ?? const <NalezeneVozidlo>[];
    Widget nadpisVozidel(int? pocet) => _NadpisSekce(
      key: const Key('sekce-vozidla'),
      ikona: Icons.directions_car_outlined,
      text: 'Vozidla z evidence',
      pocet: pocet,
    );
    final evidence = <Widget>[
      if (vozidla.isLoading) ...[
        nadpisVozidel(null),
        const _RadekArchivu(
          key: Key('vozidla-hleda'),
          text: 'Hledám ve vozidlech…',
          nacita: true,
        ),
      ] else if (vozidla.hasError) ...[
        nadpisVozidel(null),
        _RadekArchivu(
          key: const Key('vozidla-chyba'),
          text: vozidla.error is ServiceOrderException
              ? (vozidla.error! as ServiceOrderException).message
              : 'Ve vozidlech se nepodařilo hledat.',
          barva: AppColors.danger,
          akce: TextButton(
            onPressed: onZnovuVozidla,
            child: const Text('Zkusit znovu'),
          ),
        ),
      ] else if (zEvidence.isNotEmpty) ...[
        nadpisVozidel(zEvidence.length),
        for (final vozidlo in zEvidence)
          Padding(
            padding: const EdgeInsets.only(bottom: Insets.md),
            child: RadekVozidla(
              vozidlo: vozidlo,
              onTap: () => onOpenVozidlo(vozidlo.id),
            ),
          ),
      ],
    ];

    if (tabulka) {
      return TabulkaZakazek.sPolozkami(
        key: const Key('tabulka-hledani'),
        onOpenOrder: onOpenOrder,
        polozky: [
          for (final polozka in [...dilna, ...ukoncene, ...evidence])
            polozka is ServiceOrder
                ? RadekTabulky(polozka)
                : VlozkaTabulky(polozka as Widget),
        ],
      );
    }

    Widget karta(ServiceOrder zakazka) => Padding(
      padding: const EdgeInsets.only(bottom: Insets.md),
      child: OrderCard(
        order: zakazka,
        onTap: () => onOpenOrder(zakazka),
        jeVybrana: vybranaId == zakazka.id,
      ),
    );
    Widget prvek(Object polozka) =>
        polozka is ServiceOrder ? karta(polozka) : polozka as Widget;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        Insets.xl,
        Insets.lg,
        Insets.xl,
        Insets.huge,
      ),
      children: [
        for (final polozka in dilna) prvek(polozka),
        const SizedBox(height: Insets.lg),
        for (final polozka in ukoncene) prvek(polozka),
        if (evidence.isNotEmpty) const SizedBox(height: Insets.lg),
        ...evidence,
      ],
    );
  }
}

class _NadpisSekce extends StatelessWidget {
  const _NadpisSekce({
    super.key,
    required this.ikona,
    required this.text,
    required this.pocet,
  });

  final IconData ikona;
  final String text;

  /// `null` = ještě se neví (hledá se).
  final int? pocet;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: Insets.sm),
      child: Row(
        children: [
          Icon(ikona, size: 16, color: palette.muted),
          const SizedBox(width: Insets.sm),
          Text(
            pocet == null
                ? text.toUpperCase()
                : '${text.toUpperCase()} · $pocet',
            style: AppTextStyles.metaSmall.copyWith(
              color: palette.muted,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(width: Insets.md),
          Expanded(child: Container(height: 1, color: palette.hairline)),
        ],
      ),
    );
  }
}

class _NicNaDilne extends StatelessWidget {
  const _NicNaDilne({
    required this.jineFiltry,
    required this.onZrusitFiltry,
    required this.nacitaZHeliosu,
    required this.onNacistZHeliosu,
  });

  final bool jineFiltry;
  final VoidCallback onZrusitFiltry;
  final bool nacitaZHeliosu;
  final VoidCallback onNacistZHeliosu;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final styl = TextButton.styleFrom(
      foregroundColor: AppColors.accent,
      padding: const EdgeInsets.symmetric(horizontal: Insets.sm),
      textStyle: AppTextStyles.cardBody.copyWith(fontWeight: FontWeight.w600),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Insets.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            jineFiltry
                ? 'Mezi otevřenými nic neodpovídá hledání a zapnutým filtrům.'
                : 'Mezi otevřenými nic neodpovídá. Zakázku, kterou poradce právě '
                      'založil, načtete z Heliosu.',
            style: AppTextStyles.cardBody.copyWith(color: palette.muted),
          ),
          Wrap(
            spacing: Insets.sm,
            children: [
              TextButton.icon(
                onPressed: nacitaZHeliosu ? null : onNacistZHeliosu,
                style: styl,
                icon: nacitaZHeliosu
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded, size: 18),
                label: const Text('Načíst nové zakázky z Heliosu'),
              ),
              if (jineFiltry)
                TextButton.icon(
                  onPressed: onZrusitFiltry,
                  style: styl,
                  icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                  label: const Text('Zrušit filtry'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RadekArchivu extends StatelessWidget {
  const _RadekArchivu({
    super.key,
    required this.text,
    this.barva,
    this.nacita = false,
    this.akce,
  });

  final String text;
  final Color? barva;
  final bool nacita;
  final Widget? akce;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Insets.sm),
      child: Row(
        children: [
          if (nacita) ...[
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: Insets.md),
          ],
          Expanded(
            child: Text(
              text,
              style: AppTextStyles.cardBody.copyWith(
                color: barva ?? palette.muted,
              ),
            ),
          ),
          ?akce,
        ],
      ),
    );
  }
}

/// Přepnutí mezi kartami a řádkovou tabulkou. Volba se pamatuje
/// v nastavení telefonu, takže seznam se příště otevře stejně.
class _PrepinacZobrazeni extends ConsumerWidget {
  const _PrepinacZobrazeni({required this.naTmavem, this.vyska = 30});

  /// V navy hlavičce (telefon) jsou ikony bílé, v šedé na tabletu tmavé.
  final bool naTmavem;

  /// Výška jednoho tlačítka; v hlavičce v jednom řádku 32 px.
  final double vyska;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final vybrane = ref.watch(nastaveniProvider).zobrazeniZakazek;
    final barva = naTmavem ? Colors.white : palette.text;

    Widget tlacitko(ZobrazeniZakazek zobrazeni, IconData ikona) {
      final aktivni = zobrazeni == vybrane;
      return Semantics(
        button: true,
        selected: aktivni,
        label: 'Zobrazení: ${zobrazeni.label}',
        child: GestureDetector(
          key: Key('zobrazeni-${zobrazeni.name}'),
          onTap: () => ref
              .read(nastaveniProvider.notifier)
              .zmenZobrazeniZakazek(zobrazeni),
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 34,
            height: vyska,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: aktivni
                  ? (naTmavem ? Colors.white24 : palette.hairline2)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(Radii.chip),
            ),
            child: Icon(
              ikona,
              size: 18,
              color: aktivni ? barva : barva.withValues(alpha: 0.55),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        border: Border.all(
          color: naTmavem ? Colors.white30 : palette.hairline2,
        ),
        borderRadius: BorderRadius.circular(Radii.chip + 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          tlacitko(ZobrazeniZakazek.karty, Icons.view_agenda_outlined),
          tlacitko(ZobrazeniZakazek.tabulka, Icons.table_rows_outlined),
        ],
      ),
    );
  }
}

/// Ruční načtení z Heliosu - pro zakázku, kterou poradce právě založil
/// a mechanik na ni čeká. Stažení prstem dolů Helios nevolá, jen znovu
/// načte naši databázi.
class _TlacitkoHeliosu extends StatelessWidget {
  const _TlacitkoHeliosu({
    required this.naTmavem,
    required this.nacita,
    required this.onPressed,
    this.velikost = 34,
  });

  final bool naTmavem;
  final bool nacita;
  final VoidCallback onPressed;

  /// V hlavičce v jednom řádku 40 px - dotykový cíl.
  final double velikost;

  @override
  Widget build(BuildContext context) {
    final barva = naTmavem ? Colors.white : context.palette.text;
    return Tooltip(
      message: 'Načíst nové zakázky z Heliosu',
      child: Semantics(
        button: true,
        label: 'Načíst nové zakázky z Heliosu',
        child: GestureDetector(
          key: const Key('nacist-z-heliosu'),
          onTap: nacita ? null : onPressed,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: velikost,
            height: velikost,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border.all(
                color: naTmavem ? Colors.white30 : context.palette.hairline2,
              ),
              borderRadius: BorderRadius.circular(Radii.chip + 2),
            ),
            child: nacita
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: barva,
                    ),
                  )
                : Icon(Icons.sync_rounded, size: 19, color: barva),
          ),
        ),
      ),
    );
  }
}

/// Avatar v hlavičce otevře rychlou volbu vzhledu - světlý na slunci
/// před dílnou, tmavý večer v hale, bez chození do nastavení.
class _MenuUzivatele extends ConsumerWidget {
  const _MenuUzivatele({
    required this.jmeno,
    required this.email,
    required this.initials,
    this.velikost = 34,
  });

  final String? jmeno;
  final String? email;
  final String initials;
  final double velikost;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final vzhled = ref.watch(nastaveniProvider).vzhled;

    return PopupMenuButton<RezimVzhledu>(
      key: const Key('menu-uzivatele'),
      tooltip: 'Vzhled',
      position: PopupMenuPosition.under,
      onSelected: (rezim) =>
          ref.read(nastaveniProvider.notifier).zmenVzhled(rezim),
      itemBuilder: (_) => [
        if (jmeno != null)
          PopupMenuItem<RezimVzhledu>(
            enabled: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  jmeno!,
                  style: AppTextStyles.cardBody.copyWith(
                    color: palette.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (email != null)
                  Text(
                    email!,
                    style: AppTextStyles.metaSmall.copyWith(
                      color: palette.muted,
                    ),
                  ),
              ],
            ),
          ),
        if (jmeno != null) const PopupMenuDivider(),
        PopupMenuItem<RezimVzhledu>(
          enabled: false,
          height: 28,
          child: Text(
            'VZHLED',
            style: AppTextStyles.overline.copyWith(color: palette.muted),
          ),
        ),
        for (final rezim in RezimVzhledu.values)
          CheckedPopupMenuItem<RezimVzhledu>(
            key: Key('vzhled-${rezim.name}'),
            value: rezim,
            checked: rezim == vzhled,
            child: Text(rezim.label),
          ),
      ],
      child: _EmployeeAvatar(initials: initials, velikost: velikost),
    );
  }
}

class _EmployeeAvatar extends StatelessWidget {
  const _EmployeeAvatar({required this.initials, this.velikost = 34});

  final String initials;
  final double velikost;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: velikost,
      height: velikost,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.accent,
        shape: BoxShape.circle,
      ),
      child: Text(
        initials,
        style: const TextStyle(
          fontFamily: AppFonts.sans,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _ListError extends StatelessWidget {
  const _ListError({
    required this.message,
    required this.onRetry,
    this.onUkazkovaData,
  });

  final String message;
  final VoidCallback onRetry;

  /// Přepne na ukázková data; `null` = tlačítko se neukáže.
  final VoidCallback? onUkazkovaData;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Insets.huge),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_outlined, size: 34, color: palette.muted),
            const SizedBox(height: Insets.base),
            Text(
              'Zakázky se nepodařilo načíst',
              style: AppTextStyles.sectionTitle.copyWith(color: palette.text),
            ),
            const SizedBox(height: Insets.xs),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
            ),
            const SizedBox(height: Insets.xl),
            FilledButton(onPressed: onRetry, child: const Text('Zkusit znovu')),
            if (onUkazkovaData != null) ...[
              const SizedBox(height: Insets.sm),
              TextButton(
                key: const Key('zapnout-ukazkova-data'),
                onPressed: onUkazkovaData,
                child: const Text('Zobrazit ukázková data'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Uživatel zatím nemá práva k žádnému pořadači.
class _BezPristupu extends StatelessWidget {
  const _BezPristupu();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      key: const Key('bez-pristupu'),
      padding: const EdgeInsets.all(Insets.xxl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.lock_outline_rounded, size: 40, color: palette.muted),
          const SizedBox(height: Insets.md),
          Text(
            'Zatím nemáte přístup k zakázkám',
            textAlign: TextAlign.center,
            style: AppTextStyles.cardBody.copyWith(
              color: palette.text,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Insets.xs),
          Text(
            'Požádejte správce RenoWorkshopu o práva k pořadačům '
            'své pobočky.',
            textAlign: TextAlign.center,
            style: AppTextStyles.cardBody.copyWith(color: palette.muted),
          ),
        ],
      ),
    );
  }
}
