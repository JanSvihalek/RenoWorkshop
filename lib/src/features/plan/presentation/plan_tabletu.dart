part of 'plan_screen.dart';

/// Plánovač na tabletu - rozložení jako seznam zakázek a jako portál na
/// webu (návrh 23. 12. 2026): lišta vlevo, hlavička v jednom řádku, filtry
/// jako čipy, ovládání mřížky, mřížka od kraje ke kraji přes zbylou výšku
/// (záhlaví dnů a sloupec zakázek zůstávají na místě) a legenda dole.
///
/// Stejně je poskládaný telefon na šířku (Jan 23. 12. 2026), jen má nižší
/// řádky a legendu pod tlačítkem, ať zbyde výška na zakázky.
class _PlanTabletu extends ConsumerWidget {
  const _PlanTabletu({
    required this.prehled,
    required this.dny,
    required this.obsah,
    required this.onBack,
    required this.onOpenOrder,
  });

  final PrehledPlanu? prehled;
  final List<DateTime> dny;

  /// Mřížka, nebo místo ní načítání / chyba / bez přístupu.
  final Widget Function(Widget Function(PrehledPlanu prehled) data) obsah;
  final VoidCallback onBack;
  final ValueChanged<String> onOpenOrder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final vidi = ref.watch(vidiPlanovacProvider);
    final data = vidi ? prehled : null;
    final vyber = data == null ? null : _vyberPlanu(ref, data, dny);
    final pobocka = vybranaPobocka(ref, data?.pobocky);
    final naSirku = context.jeTelefonNaSirku;
    Widget sloupec({required bool jenHledani}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _HlavickaTabletu(
          souhrn: vyber?.souhrn,
          pobocka: pobocka,
          pobocky: data?.pobocky,
          hledani: vidi,
          onBack: onBack,
        ),
        if (vidi && !jenHledani) ...[
          Container(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: palette.hairline)),
            ),
            child: _VyberyPlanu(
              polozky: vyber?.vsechny ?? const [],
              kompaktni: naSirku,
            ),
          ),
          _OvladaniTabletu(
            dny: dny,
            pobocka: pobocka,
            pobocky: data?.pobocky,
            kody: vyber?.kody ?? const [],
          ),
        ],
        Expanded(
          child: obsah((p) {
            final v = vyber ?? _vyberPlanu(ref, p, dny);
            return _OsaTabletu(
              polozky: v.polozky,
              dny: dny,
              zatez: v.zatez,
              kapacity: v.kapacity,
              onOpenOrder: onOpenOrder,
            );
          }),
        ),
        if (vyber != null && !naSirku) _PatickaTabletu(pobocka: pobocka),
      ],
    );
    if (!naSirku) return sloupec(jenHledani: false);
    return LayoutBuilder(
      // S otevřenou klávesnicí zbyde výška jen na hledání a výsledky.
      builder: (_, c) => sloupec(jenHledani: c.maxHeight < 260),
    );
  }
}

/// Nadpis se souhrnem, hledání, Kapacita a kolečko uživatele - výška
/// a prvky jako hlavička zakázek. Na užším tabletu (na výšku) je hledání
/// pod nadpisem.
class _HlavickaTabletu extends ConsumerWidget {
  const _HlavickaTabletu({
    required this.souhrn,
    required this.pobocka,
    required this.pobocky,
    required this.hledani,
    required this.onBack,
  });

  /// `null` = plán ještě není načtený.
  final String? souhrn;
  final String? pobocka;
  final List<PobockaPlanu>? pobocky;
  final bool hledani;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final pobocka = this.pobocka;
    final uzivatel = ref.watch(currentEmployeeProvider);
    final naSirku = context.jeTelefonNaSirku;
    final vRadku = context.jeTablet || naSirku;
    final vyska = naSirku ? 36.0 : 40.0;
    // Plocha pro prst kolem kolečka je vyšší než ostatní prvky.
    final presah = MenuUzivatele.presah(vyska);
    final hledaniPod = !vRadku && hledani;

    final nadpis = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Plán klempírny a lakovny',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.sectionTitle.copyWith(
            fontSize: naSirku ? 16 : 18,
            height: 1.2,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: palette.naHlavicce,
          ),
        ),
        if (souhrn case final souhrn?)
          Text(
            // Vedle hledání se celý na telefon nevejde.
            naSirku ? souhrn.split(' · ').take(2).join(' · ') : souhrn,
            key: const Key('plan-pocet'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.metaSmall.copyWith(
              height: 1.3,
              color: palette.naHlavicceTlumene,
            ),
          ),
      ],
    );
    Widget ikona(Key key, String tooltip, IconData icon, VoidCallback akce) =>
        IconButton(
          key: key,
          tooltip: tooltip,
          constraints: BoxConstraints.tightFor(width: 40, height: vyska),
          padding: EdgeInsets.zero,
          // Bez neviditelného okraje - hlavička má mít výšku jako u zakázek.
          style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          color: palette.naHlavicce,
          onPressed: akce,
          icon: Icon(icon),
        );
    final tlacitka = [
      // Kapacitu dílen upravuje jen mistr a vedoucí, nastavuje admin.
      if (pobocka != null && ref.watch(smiKapacituProvider(pobocka))) ...[
        _TlacitkoOvladani(
          key: const Key('plan-kapacita'),
          bublina: 'Kapacita dílen',
          vyska: vyska,
          ctverec: naSirku,
          onTap: () => _otevriKapacitu(context, pobocka, pobocky),
          child: naSirku
              ? const Icon(Icons.groups_outlined, size: 20)
              : const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.groups_outlined, size: 20),
                    SizedBox(width: Insets.xs),
                    Text('Kapacita'),
                  ],
                ),
        ),
        const SizedBox(width: Insets.sm),
      ],
      MenuUzivatele(
        jmeno: uzivatel?.displayName,
        email: uzivatel?.email,
        initials: uzivatel?.initials ?? 'RW',
        velikost: vyska,
      ),
    ];
    final zpet = Transform.translate(
      offset: const Offset(-8, 0),
      child: ikona(
        const Key('plan-zpet-do-zakazek'),
        'Zpět',
        Icons.arrow_back_rounded,
        onBack,
      ),
    );

    return Container(
      key: const Key('plan-hlavicka-tabletu'),
      decoration: dekoraceHlavicky(palette),
      padding: EdgeInsets.fromLTRB(
        naSirku ? Insets.xl : Insets.xxl,
        MediaQuery.paddingOf(context).top + (naSirku ? 5 : Insets.sm) - presah,
        // Vpravo i výřez telefonu na šířku.
        (naSirku ? Insets.xl : Insets.xxl) +
            MediaQuery.paddingOf(context).right,
        // S linkou dole 56 px jako hlavička zakázek, na šířku 46.
        (naSirku ? 5 : Insets.sm) - 1 - (hledaniPod ? 0 : presah),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              zpet,
              if (vRadku && hledani) ...[
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: naSirku ? 220 : 340),
                  child: nadpis,
                ),
                const SizedBox(width: Insets.lg),
                Expanded(child: _HledaniPlanu(vyska: vyska)),
              ] else
                Expanded(child: nadpis),
              const SizedBox(width: Insets.md),
              ...tlacitka,
            ],
          ),
          if (hledaniPod) ...[
            SizedBox(height: Insets.sm - presah),
            _HledaniPlanu(vyska: vyska),
          ],
        ],
      ),
    );
  }
}

/// Řádek nad mřížkou: vlevo pobočky, Dnes, posun období a společné kódy
/// laku, vpravo Týden / 14 dní a výška řádků. Co se nevejde, zalomí se; na
/// telefonu na šířku je to jeden řádek, který se posune do strany (kódy laku
/// až na konci), a vpravo pevně legenda.
class _OvladaniTabletu extends ConsumerWidget {
  const _OvladaniTabletu({
    required this.dny,
    required this.pobocka,
    required this.pobocky,
    required this.kody,
  });

  final List<DateTime> dny;
  final String? pobocka;
  final List<PobockaPlanu>? pobocky;
  final List<SpolecnyKod> kody;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final tydnu = ref.watch(planTydnuProvider);

    Widget sipka(Key key, String popis, IconData ikona, int smer) =>
        _TlacitkoOvladani(
          key: key,
          bublina: popis,
          ctverec: true,
          onTap: () => _posunPlan(ref, smer * tydnu),
          child: Icon(ikona, size: 22),
        );

    final naSirku = context.jeTelefonNaSirku;
    final leve = <Widget>[
      if (pobocky case final nabidka? when nabidka.length > 1)
        _PrepinacVRamecku<String>(
          popis: 'Pobočka',
          vybrana: pobocka,
          volby: [
            for (final p in nabidka)
              (p.kod, p.nazev, Key('plan-pobocka-${p.kod}')),
          ],
          onVyber: (kod) => ref.read(planPobockaProvider.notifier).state = kod,
        ),
      // Posun období drží pohromadě - zalomí se celý.
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TlacitkoOvladani(
            key: const Key('plan-dnes'),
            onTap: () => _naDnesek(ref),
            child: const Text('Dnes'),
          ),
          const SizedBox(width: Insets.sm),
          sipka(
            const Key('plan-zpet'),
            'Předchozí',
            Icons.chevron_left_rounded,
            -1,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Insets.sm),
            child: Text(
              naSirku
                  ? kratkeObdobiPlanu(dny.first, dny.last)
                  : obdobiPlanu(dny.first, dny.last),
              key: const Key('plan-obdobi-text'),
              maxLines: 1,
              style: AppTextStyles.cardBody.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: palette.text,
              ),
            ),
          ),
          sipka(const Key('plan-dal'), 'Další', Icons.chevron_right_rounded, 1),
        ],
      ),
      if (kody.isNotEmpty && !naSirku) _KodyVOvladani(kody: kody),
    ];
    final prave = <Widget>[
      _PrepinacVRamecku<int>(
        key: const Key('plan-rozsah'),
        popis: 'Rozsah',
        vybrana: tydnu,
        volby: const [(1, 'Týden', null), (2, '14 dní', null)],
        onVyber: (v) => ref.read(planTydnuProvider.notifier).state = v,
      ),
      _PrepinacVRamecku<HustotaPlanu>(
        key: const Key('plan-hustota'),
        popis: 'Výška řádků',
        vybrana: aktualniHustota(context, ref),
        volby: [for (final h in HustotaPlanu.values) (h, h.popisek, null)],
        onVyber: (v) => ref.read(planHustotaProvider.notifier).state = v,
      ),
      if (kody.isNotEmpty && naSirku) _KodyVOvladani(kody: kody),
    ];

    Widget vRadku(List<Widget> prvky) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, p) in prvky.indexed) ...[
          if (i > 0) const SizedBox(width: Insets.sm),
          p,
        ],
      ],
    );
    Widget zalomit(List<Widget> prvky) => Wrap(
      spacing: Insets.sm,
      runSpacing: Insets.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: prvky,
    );

    return Container(
      key: const Key('plan-ovladani'),
      padding: naSirku
          ? EdgeInsets.only(
              top: 4,
              bottom: 4,
              right: MediaQuery.paddingOf(context).right,
            )
          : const EdgeInsets.symmetric(
              horizontal: Insets.xxl,
              vertical: Insets.sm,
            ),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.hairline2)),
      ),
      child: naSirku
          ? Row(
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (_, c) => SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.only(left: Insets.xl),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: math.max(0, c.maxWidth - Insets.xl),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            vRadku(leve),
                            const SizedBox(width: Insets.sm),
                            vRadku(prave),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: Insets.sm),
                _TlacitkoOvladani(
                  key: const Key('plan-legenda-otevrit'),
                  bublina: 'Legenda',
                  ctverec: true,
                  onTap: () => _otevritLegendu(context, pobocka),
                  child: const Icon(Icons.info_outline_rounded, size: 20),
                ),
                const SizedBox(width: Insets.xl),
              ],
            )
          : Wrap(
              spacing: Insets.base,
              runSpacing: Insets.sm,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [zalomit(leve), zalomit(prave)],
            ),
    );
  }
}

/// Legenda mřížky na telefonu na šířku - pod mřížku by se nevešla.
Future<void> _otevritLegendu(BuildContext context, String? pobocka) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: context.palette.card,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          key: const Key('plan-legenda-list'),
          padding: const EdgeInsets.fromLTRB(
            Insets.xl,
            0,
            Insets.xl,
            Insets.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Legenda',
                style: AppTextStyles.sectionTitle.copyWith(
                  fontWeight: FontWeight.w700,
                  color: context.palette.text,
                ),
              ),
              const SizedBox(height: Insets.base),
              const _Legenda(),
              const SizedBox(height: Insets.base),
              _NapovedaTelefonu(pobocka: pobocka),
            ],
          ),
        ),
      ),
    );

/// Kódy laku, které se v období opakují, v řádku ovládání - „416 2×“,
/// klepnutím které vozy.
class _KodyVOvladani extends StatelessWidget {
  const _KodyVOvladani({required this.kody});

  final List<SpolecnyKod> kody;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Wrap(
      key: const Key('plan-spolecne-kody'),
      spacing: Insets.sm,
      runSpacing: Insets.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Tooltip(
          message: 'Společné kódy laku - jdou lakovat v jedné várce',
          triggerMode: TooltipTriggerMode.tap,
          child: Icon(Icons.palette_outlined, size: 18, color: palette.text),
        ),
        for (final k in kody)
          Tooltip(
            message: [
              for (final p in k.polozky) p.spz.isEmpty ? p.zakazkaId : p.spz,
            ].join(', '),
            triggerMode: TooltipTriggerMode.tap,
            child: Container(
              key: Key('plan-kod-${k.kod}'),
              padding: const EdgeInsets.symmetric(
                horizontal: Insets.md,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.accent.withValues(alpha: 0.35),
                ),
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: k.kod,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: ' ${k.polozky.length}×'),
                  ],
                ),
                style: AppTextStyles.metaSmall.copyWith(
                  fontSize: 12.5,
                  color: palette.text,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Přepínač z několika voleb v bílém rámečku (36 px), vybraná šedá - jako
/// přepínače na webu.
class _PrepinacVRamecku<T> extends StatelessWidget {
  const _PrepinacVRamecku({
    super.key,
    required this.popis,
    required this.volby,
    required this.vybrana,
    required this.onVyber,
    this.naTelefonu = false,
  });

  /// Telefon: 44 px a volby přes celou šířku.
  final bool naTelefonu;

  /// Pro čtečku obrazovky - vedle přepínače popisek není.
  final String popis;

  /// Hodnota, popisek a klíč tlačítka.
  final List<(T, String, Key?)> volby;
  final T? vybrana;
  final ValueChanged<T> onVyber;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      container: true,
      label: popis,
      child: Container(
        height: naTelefonu ? 44 : 36,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: palette.hairline2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (hodnota, popisek, klic) in volby)
              _pres(
                Semantics(
                  button: true,
                  selected: hodnota == vybrana,
                  child: Material(
                    key: klic,
                    color: hodnota == vybrana
                        ? palette.hairline2
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: hodnota == vybrana ? null : () => onVyber(hodnota),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            popisek,
                            maxLines: 1,
                            style: AppTextStyles.chip.copyWith(
                              fontSize: 13,
                              color: hodnota == vybrana
                                  ? palette.text
                                  : palette.muted2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pres(Widget volba) => naTelefonu ? Expanded(child: volba) : volba;
}

/// Tlačítko v bílém rámečku vedle přepínačů - Dnes, šipky, Kapacita.
class _TlacitkoOvladani extends StatelessWidget {
  const _TlacitkoOvladani({
    super.key,
    required this.onTap,
    required this.child,
    this.bublina,
    this.vyska = 36,
    this.ctverec = false,
  });

  final VoidCallback onTap;
  final Widget child;
  final String? bublina;
  final double vyska;

  /// Jen ikona (šipky).
  final bool ctverec;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tlacitko = SizedBox(
      width: ctverec ? vyska : null,
      height: vyska,
      child: Material(
        color: palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(vyska > 36 ? 12 : 10),
          side: BorderSide(color: palette.hairline2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: ctverec ? 0 : 13),
            child: IconTheme.merge(
              data: IconThemeData(color: palette.text),
              child: DefaultTextStyle.merge(
                style: AppTextStyles.chip.copyWith(
                  fontSize: 13,
                  color: palette.text,
                ),
                child: Center(widthFactor: 1, child: child),
              ),
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      child: bublina == null
          ? tlacitko
          : Tooltip(message: bublina, child: tlacitko),
    );
  }
}

/// Neprůhledný podklad mřížky - pod přilepeným sloupcem a záhlavím projíždí
/// zbytek mřížky.
Color _podkladMrizky(BuildContext context) {
  final palette = context.palette;
  return Color.alphaBlend(palette.card, palette.background);
}

/// Obsah, který při posunu mřížky do strany zůstává vlevo na místě.
class _Prilepeny extends StatelessWidget {
  const _Prilepeny({required this.posun, required this.child});

  final ScrollController posun;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: posun,
    child: child,
    builder: (_, child) => Transform.translate(
      // Přetažení za levý kraj (iOS) jede s mřížkou.
      offset: Offset(math.max(0, posun.hasClients ? posun.offset : 0), 0),
      child: child,
    ),
  );
}

/// Podklad a linka levého sloupce mřížky.
class _LevySloupec extends StatelessWidget {
  const _LevySloupec({this.podbarveni, this.child});

  /// Řádek s otevřenou časovou osou.
  final Color? podbarveni;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final podklad = _podkladMrizky(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: podbarveni == null
            ? podklad
            : Color.alphaBlend(podbarveni!, podklad),
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(right: BorderSide(color: context.palette.hairline)),
        ),
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
  }
}

/// Mřížka plánu: vyplní zbytek obrazovky a posouvá se uvnitř. Záhlaví dnů
/// zůstává nahoře, sloupec se zakázkou vlevo.
///
/// Na telefonu má sloupec zakázek 168 px, den aspoň 118 px a dnešek je po
/// otevření i po Dnes hned vedle zakázek.
class _OsaTabletu extends ConsumerStatefulWidget {
  const _OsaTabletu({
    required this.polozky,
    required this.dny,
    required this.zatez,
    required this.kapacity,
    required this.onOpenOrder,
  });

  final List<PolozkaPlanu> polozky;
  final List<DateTime> dny;
  final Map<DateTime, Map<Dilna, double>> zatez;
  final Map<DateTime, Map<Dilna, KapacitaDne>> kapacity;
  final ValueChanged<String> onOpenOrder;

  @override
  ConsumerState<_OsaTabletu> createState() => _OsaTabletuState();
}

class _OsaTabletuState extends ConsumerState<_OsaTabletu> {
  final _posun = ScrollController();
  var _sirky = const <double>[];

  @override
  void initState() {
    super.initState();
    _naDnes();
  }

  @override
  void didUpdateWidget(_OsaTabletu old) {
    super.didUpdateWidget(old);
    if (old.dny.first != widget.dny.first ||
        old.dny.length != widget.dny.length) {
      _naDnes();
    }
  }

  /// Dnešek vedle sloupce zakázek; v jiném období od začátku.
  void _naDnes({bool plynule = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_posun.hasClients || !_naTelefonu(context)) return;
      final dnes = ref.read(dnesProvider);
      final i = widget.dny.indexWhere((d) => _jeDnes(d, dnes));
      final kam = math.min(
        _sirky.take(math.max(i, 0)).fold(0.0, (soucet, s) => soucet + s),
        _posun.position.maxScrollExtent,
      );
      if (plynule) {
        _posun.animateTo(
          kam,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      } else {
        _posun.jumpTo(kam);
      }
    });
  }

  @override
  void dispose() {
    _posun.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dny = widget.dny;
    final naTelefonu = _naTelefonu(context);
    ref.listen(_stisknutoDnesProvider, (_, _) => _naDnes(plynule: true));
    // Nadpisy skupin a zakázky v jedné řadě - staví se jen viditelné.
    final radky = <Object>[
      for (final (nadpis, sekce) in _skupinyPlanu(
        ref,
        widget.polozky,
        dny,
      )) ...[?nadpis, ...sekce],
    ];
    return ColoredBox(
      color: _podkladMrizky(context),
      // Vpravo výřez telefonu na šířku.
      child: SafeArea(
        left: false,
        top: false,
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final sirka = constraints.maxWidth;
            final levy = naTelefonu
                ? 168.0
                : sirka >= 910
                ? 336.0
                : sirka >= 730
                ? 280.0
                : 230.0;
            final sirky = _sirky = sirkySloupcu(
              dny,
              sirka - levy,
              minDen: naTelefonu ? 118 : null,
            );
            return RefreshIndicator.adaptive(
              // Mřížka je uvnitř vodorovného posunu, obnovuje jen svislý.
              notificationPredicate: (n) => n.metrics.axis == Axis.vertical,
              onRefresh: () => ref.refresh(planKlempirnyProvider.future),
              child: SingleChildScrollView(
                key: const Key('plan-osa-posun'),
                controller: _posun,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: sirky.fold<double>(levy, (soucet, s) => soucet + s),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ZahlaviDnu(
                        dny: dny,
                        levy: levy,
                        sirky: sirky,
                        zatez: widget.zatez,
                        kapacity: widget.kapacity,
                        naTelefonu: naTelefonu,
                        posun: _posun,
                      ),
                      Expanded(
                        child: CustomScrollView(
                          key: const Key('plan-mrizka'),
                          // I krátký plán jde stáhnout dolů a obnovit.
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            if (widget.polozky.isEmpty)
                              const SliverToBoxAdapter(child: _Prazdno()),
                            SliverList.builder(
                              itemCount: radky.length,
                              itemBuilder: (context, i) => switch (radky[i]) {
                                final PolozkaPlanu polozka => _Radek(
                                  polozka: polozka,
                                  dny: dny,
                                  levy: levy,
                                  sirky: sirky,
                                  onOpenOrder: widget.onOpenOrder,
                                  posun: _posun,
                                ),
                                final nadpis => _NadpisSekce(
                                  text: nadpis as String,
                                  posun: _posun,
                                ),
                              },
                            ),
                            // Sloupce dnů pokračují až k legendě.
                            if (widget.polozky.isNotEmpty)
                              SliverFillRemaining(
                                hasScrollBody: false,
                                // Poslední řádek nad okraj displeje dole.
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: MediaQuery.paddingOf(
                                      context,
                                    ).bottom,
                                  ),
                                  child: _VyplnMrizky(
                                    dny: dny,
                                    levy: levy,
                                    sirky: sirky,
                                    posun: _posun,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Prázdné místo pod posledním řádkem - jen sloupce dnů a čára „teď“.
class _VyplnMrizky extends ConsumerWidget {
  const _VyplnMrizky({
    required this.dny,
    required this.levy,
    required this.sirky,
    required this.posun,
  });

  final List<DateTime> dny;
  final double levy;
  final List<double> sirky;
  final ScrollController posun;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dnes = ref.watch(dnesProvider);
    final ted = ref.watch(tedProvider);
    return Stack(
      children: [
        Positioned.fill(
          left: levy,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, d) in dny.indexed)
                Container(
                  width: sirky[i],
                  decoration: _dekoraceDne(context, d, i, dnes),
                ),
            ],
          ),
        ),
        if (dny.any((d) => _jeDnes(d, ted)))
          Positioned(
            left: levy + _xCasuVOse(dny, sirky, ted) - 0.75,
            width: 1.5,
            top: 0,
            bottom: 0,
            child: ColoredBox(color: context.palette.text),
          ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: levy,
          child: _Prilepeny(posun: posun, child: const _LevySloupec()),
        ),
      ],
    );
  }
}

/// Hlavička dne jako na webu: nahoře den, datum, procento a hodiny, pod nimi
/// proužky K, M, L. V užším sloupci jen naplánované hodiny, pak bez nich;
/// ve 14 dnech proužky bez písmen a procento vedle nich. Celé hodiny jsou
/// vždy v rozpadu po klepnutí.
class _ObsahDneTabletu extends StatelessWidget {
  const _ObsahDneTabletu({
    required this.den,
    required this.sirka,
    required this.vytizeni,
    required this.barvaDatumu,
  });

  final DateTime den;

  /// Šířka bez okrajů sloupce.
  final double sirka;
  final ({List<(Dilna, RadekVytizeni)> dilny, RadekVytizeni celkem}) vytizeni;
  final Color? barvaDatumu;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final celkem = vytizeni.celkem;
    final uzky = sirka <= 112;
    final hodiny = sirka > 180
        ? celkem.hodinyZKapacity
        : sirka > 145
        ? '${hodinyText(celkem.hodin)} h'
        : null;

    final datum = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${_dnyTydne[den.weekday - 1]} ',
            style: AppTextStyles.metaSmall.copyWith(
              fontWeight: FontWeight.w600,
              color: barvaDatumu ?? palette.muted,
            ),
          ),
          TextSpan(
            text: AppDateFormat.dayMonth(den),
            style: AppTextStyles.cardBody.copyWith(
              fontSize: 13,
              letterSpacing: 0,
              fontWeight: FontWeight.w600,
              color: barvaDatumu ?? palette.text,
            ),
          ),
        ],
      ),
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.clip,
    );
    final procento = Text(
      celkem.procentText,
      key: Key('plan-mini-${den.day}'),
      maxLines: 1,
      style: AppTextStyles.metaSmall.copyWith(
        fontSize: uzky ? 11.5 : 12.5,
        fontWeight: FontWeight.w600,
        color: _barvyVytizeni(context, celkem.uroven).text,
      ),
    );
    final prouzky = Row(
      children: [
        for (final (i, (dilna, radek)) in vytizeni.dilny.indexed) ...[
          if (i > 0) SizedBox(width: uzky ? 3 : 8),
          if (!uzky) ...[
            Text(
              dilna.nazev[0],
              style: AppTextStyles.monoLabel.copyWith(
                fontSize: 10.5,
                height: 1,
                letterSpacing: 0,
                fontWeight: FontWeight.w600,
                color: palette.muted,
              ),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Container(
              key: Key('plan-segment-${den.day}-${dilna.kod}'),
              height: 5,
              decoration: BoxDecoration(
                color: _barvyVytizeni(context, radek.uroven).segment,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ],
      ],
    );

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (uzky)
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: datum,
          )
        else
          Row(
            children: [
              // Při větším písmu v zařízení se raději zmenší, než aby přeteklo.
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: sirka * 0.55),
                child: FittedBox(fit: BoxFit.scaleDown, child: datum),
              ),
              const SizedBox(width: Insets.xs),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Row(
                    children: [
                      procento,
                      if (hodiny != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          hodiny,
                          key: Key('plan-mini-hodiny-${den.day}'),
                          style: AppTextStyles.metaSmall.copyWith(
                            fontSize: 11.5,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        const SizedBox(height: 6),
        if (uzky)
          Row(
            children: [
              Expanded(child: prouzky),
              const SizedBox(width: 6),
              procento,
            ],
          )
        else
          prouzky,
      ],
    );
  }
}

/// Bílý pruh pod mřížkou: legenda a co jde v mřížce klepnutím udělat.
class _PatickaTabletu extends ConsumerWidget {
  const _PatickaTabletu({required this.pobocka});

  final String? pobocka;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    return Container(
      key: const Key('plan-legenda-dole'),
      padding: const EdgeInsets.symmetric(
        horizontal: Insets.xxl,
        vertical: Insets.sm,
      ),
      decoration: BoxDecoration(
        color: palette.card,
        border: Border(top: BorderSide(color: palette.hairline2)),
      ),
      child: SafeArea(
        top: false,
        child: Wrap(
          spacing: Insets.xl,
          runSpacing: Insets.xs,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const _Legenda(),
            Text(
              ref.watch(smiPlanovatProvider(pobocka))
                  ? 'Klepnutím na den zobrazíte vytížení · klepnutím do '
                        'mřížky přidáte úkon'
                  : 'Klepnutím na den zobrazíte vytížení',
              key: const Key('plan-napoveda'),
              style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
            ),
          ],
        ),
      ),
    );
  }
}
