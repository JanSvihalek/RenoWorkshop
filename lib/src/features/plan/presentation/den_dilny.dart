part of 'plan_screen.dart';

/// Záložka Den - denní plán dílny jako na webu (`/plan/#/den`): řádky jsou
/// lidé dílen pobočky, sloupce hodiny pracovní doby. Klepnutím do volného
/// místa se přiřadí zakázka, klepnutím na blok upraví, podržením
/// a přetažením přesune. Na tabletu jde zakázka nebo její úkol přetáhnout
/// i ze seznamu vlevo. Totéž ukazuje TV na dílně.
class _DenDilny extends ConsumerStatefulWidget {
  const _DenDilny({required this.onBack, required this.onOpenOrder});

  final VoidCallback onBack;
  final ValueChanged<String> onOpenOrder;

  @override
  ConsumerState<_DenDilny> createState() => _DenDilnyState();
}

/// Co se právě táhne na člověka a hodinu.
sealed class _Tazeni {
  const _Tazeni();

  int delka(HodinyDne hodiny);
}

class _TazenaZakazka extends _Tazeni {
  const _TazenaZakazka(this.zakazka, [this.ukol]);

  final ZakazkaKPrirazeni zakazka;
  final UkolKPrirazeni? ukol;

  @override
  int delka(HodinyDne hodiny) => vychoziDelka(ukol, hodiny);
}

class _TazenaPrace extends _Tazeni {
  const _TazenaPrace(this.prace);

  final PraceDne prace;

  @override
  int delka(HodinyDne hodiny) => prace.do_ - prace.od;
}

class _DenDilnyState extends ConsumerState<_DenDilny> {
  /// Plánují třeba dva mistři najednou a čára „teď“ se musí hýbat.
  late final Timer _obnova;

  @override
  void initState() {
    super.initState();
    _obnova = Timer.periodic(const Duration(minutes: 1), (_) {
      ref
        ..invalidate(tedProvider)
        ..invalidate(denniPlanProvider);
    });
  }

  @override
  void dispose() {
    _obnova.cancel();
    super.dispose();
  }

  void _hlaska(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Přetažení na člověka a čas.
  Future<void> _pust(
    DenniPlan plan,
    ClovekDne clovek,
    _Tazeni tazeni,
    Usek kam,
  ) async {
    final jinde = prekryva(
      plan.praceCloveka(clovek.id),
      kam,
      ignorovat: tazeni is _TazenaPrace ? tazeni.prace.id : null,
    );
    if (jinde != null) {
      _hlaska(
        '${clovek.kratce} má v tu dobu práci '
        '(${casText(jinde.od)}–${casText(jinde.do_)}).',
      );
      return;
    }
    final zdroj = ref.read(denniPlanDataSourceProvider);
    VstupPrace vstup([String poznamka = '']) => VstupPrace(
      clovekId: clovek.id,
      od: kam.od,
      do_: kam.do_,
      poznamka: poznamka,
    );
    String? zprava;
    try {
      switch (tazeni) {
        case _TazenaPrace(:final prace):
          if (prace.clovekId == clovek.id && prace.od == kam.od) return;
          await zdroj.upravPraci(prace.id, vstup(prace.poznamka));
        case _TazenaZakazka(:final zakazka, :final ukol):
          await zdroj.pridejPraci(
            pobocka: plan.pobocka.kod,
            den: plan.den,
            zakazkaId: zakazka.id,
            vstup: vstup(),
            ukol: ukol,
          );
          zprava =
              '${[zakazka.oznaceni, ?ukol?.nazev].join(' · ')} → '
              '${clovek.kratce} ${casText(kam.od)}';
      }
    } on ServiceOrderException catch (chyba) {
      zprava = chyba.message;
    }
    if (!mounted) return;
    ref.invalidate(denniPlanProvider);
    if (zprava != null) _hlaska(zprava);
  }

  @override
  Widget build(BuildContext context) {
    final nacteni = ref.watch(denniPlanProvider);
    final plan = nacteni.valueOrNull;
    final vybrany = ref.watch(denPlanuDilnyProvider);
    final den = vybrany ?? plan?.dnes;
    // Po přepnutí dne nebo pobočky je chvíli vidět ještě předchozí plán -
    // plánovat do něj nejde.
    final jinyDen = plan != null && plan.den != den;
    final naSirku = context.jeTelefonNaSirku;

    final obsah = !ref.watch(vidiDenniPlanProvider)
        ? const _Chyba(
            key: Key('den-bez-pristupu'),
            text:
                'Denní plán vám není přístupný.\n'
                'Přístup k dennímu plánu dílny vám nastaví admin.',
          )
        : nacteni.when(
            skipLoadingOnReload: true,
            // Nepovedené obnovení po minutě nechá plán vidět, jen to řekne.
            skipError: !jinyDen,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (chyba, _) => _Chyba(
              text: chyba is ServiceOrderException
                  ? chyba.message
                  : 'Denní plán se nepodařilo načíst.',
              zobrazeni: zobrazeniChyby(chyba),
              onZnovu: () => ref.invalidate(denniPlanProvider),
            ),
            data: (plan) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (nacteni.hasError) const _DenZastaraly(),
                if (jinyDen) const LinearProgressIndicator(minHeight: 2),
                Expanded(
                  child: IgnorePointer(
                    ignoring: jinyDen,
                    child: _plan(context, plan),
                  ),
                ),
              ],
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (naSirku)
          _DenHlavickaNaSirku(plan: plan, den: den, onBack: widget.onBack)
        else ...[
          _DenHlavicka(plan: plan, onBack: widget.onBack),
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: context.jeTablet ? Insets.xxl : Insets.xl,
              vertical: Insets.sm,
            ),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: context.palette.hairline2),
              ),
            ),
            child: _DenOvladani(
              plan: plan,
              den: den,
              vyska: context.jeTablet ? 36 : 44,
            ),
          ),
        ],
        Expanded(child: obsah),
      ],
    );
  }

  Widget _plan(BuildContext context, DenniPlan plan) {
    if (plan.lide.isEmpty) {
      return const _Chyba(
        key: Key('den-bez-lidi'),
        text:
            'V dílnách pobočky nikdo není.\n'
            'Lidi dílen bere plán z Heliosu podle tarifu, zařazení upravíte '
            'v Kapacitě plánovače.',
      );
    }
    final naSirku = context.jeTelefonNaSirku;
    final cas = ref.watch(tedProvider);
    final ted = plan.jeDnes ? cas.hour * 60 + cas.minute : null;
    // Seznam zakázek k přetažení se vedle mřížky vejde jen na tabletu.
    final sNabidkou = plan.smiPlanovat && context.jeTablet && !naSirku;

    final mrizka = _DenMrizka(
      plan: plan,
      ted: ted,
      onPust: (clovek, tazeni, kam) => _pust(plan, clovek, tazeni, kam),
      onVolno: (clovek, usek) => otevriOknoPrace(
        context,
        plan: plan,
        noveKam: (clovekId: clovek.id, usek: usek),
        onOpenOrder: widget.onOpenOrder,
      ),
      onPrace: (prace) => otevriOknoPrace(
        context,
        plan: plan,
        prace: prace,
        ted: ted,
        onOpenOrder: widget.onOpenOrder,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: sNabidkou
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: 264, child: _DenNabidka(plan: plan)),
                    Expanded(child: mrizka),
                  ],
                )
              : mrizka,
        ),
        if (plan.smiPlanovat && !naSirku)
          Container(
            key: const Key('den-napoveda'),
            padding: const EdgeInsets.symmetric(
              horizontal: Insets.xl,
              vertical: Insets.sm,
            ),
            decoration: BoxDecoration(
              color: context.palette.card,
              border: Border(top: BorderSide(color: context.palette.hairline2)),
            ),
            child: SafeArea(
              top: false,
              child: Text(
                sNabidkou
                    ? 'Zakázku podržte a přetáhněte ze seznamu na člověka '
                          'a hodinu, nebo klepněte do volného místa · blok '
                          'klepnutím upravíte, podržením přesunete'
                    : 'Klepnutím do volného místa přiřadíte zakázku · blok '
                          'klepnutím upravíte, podržením přesunete',
                style: AppTextStyles.metaSmall.copyWith(
                  color: context.palette.muted,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Obnovení se nepovedlo a vidět je starší plán.
class _DenZastaraly extends ConsumerWidget {
  const _DenZastaraly();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    key: const Key('den-zastaraly'),
    padding: const EdgeInsets.symmetric(horizontal: Insets.xl),
    child: Row(
      children: [
        Expanded(
          child: Text(
            'Plán se nepodařilo obnovit, může být zastaralý.',
            style: AppTextStyles.metaSmall.copyWith(
              color: context.palette.text,
            ),
          ),
        ),
        TextButton(
          onPressed: () => ref.invalidate(denniPlanProvider),
          child: const Text('Zkusit znovu'),
        ),
      ],
    ),
  );
}

/// „Brno · 12 lidí · 2 chybí“
String? _souhrnDne(DenniPlan? plan) {
  if (plan == null) return null;
  final lidi = plan.lide.length;
  final chybi = plan.lide.where((c) => c.nepritomen).length;
  return [
    plan.pobocka.nazev,
    switch (lidi) {
      1 => '1 člověk',
      2 || 3 || 4 => '$lidi lidé',
      _ => '$lidi lidí',
    },
    if (chybi > 0) '$chybi chybí',
  ].join(' · ');
}

class _DenZpet extends StatelessWidget {
  const _DenZpet({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('plan-zpet-do-zakazek'),
    tooltip: 'Zpět',
    constraints: const BoxConstraints.tightFor(width: 40, height: 40),
    padding: EdgeInsets.zero,
    style: IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    color: context.palette.naHlavicce,
    onPressed: onBack,
    icon: const Icon(Icons.arrow_back_rounded),
  );
}

/// Zpět, nadpis se souhrnem a kolečko uživatele - tablet a telefon na výšku.
class _DenHlavicka extends ConsumerWidget {
  const _DenHlavicka({required this.plan, required this.onBack});

  final DenniPlan? plan;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final uzivatel = ref.watch(currentEmployeeProvider);
    final naTelefonu = _telefon(context) == _Telefon.naVysku;
    final okraj = naTelefonu ? Insets.base : Insets.sm;
    return Container(
      key: const Key('den-hlavicka'),
      decoration: dekoraceHlavicky(palette),
      padding: EdgeInsets.fromLTRB(
        naTelefonu ? Insets.xl : Insets.xxl,
        MediaQuery.paddingOf(context).top + okraj,
        naTelefonu ? Insets.xl : Insets.xxl,
        // S linkou dole na tabletu 56 px jako hlavička zakázek.
        okraj - 1,
      ),
      child: Row(
        children: [
          Transform.translate(
            offset: const Offset(-8, 0),
            child: _DenZpet(onBack: onBack),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Denní plán dílny',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.sectionTitle.copyWith(
                    fontSize: naTelefonu ? 20 : 18,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: palette.naHlavicce,
                  ),
                ),
                if (_souhrnDne(plan) case final souhrn?)
                  Text(
                    souhrn,
                    key: const Key('den-souhrn'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.metaSmall.copyWith(
                      height: 1.3,
                      color: palette.naHlavicceTlumene,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: Insets.sm),
          MenuUzivatele(
            jmeno: uzivatel?.displayName,
            email: uzivatel?.email,
            initials: uzivatel?.initials ?? 'RW',
            velikost: naTelefonu ? 44 : 40,
          ),
        ],
      ),
    );
  }
}

/// Telefon na šířku: všechno v jednom řádku jako u plánu.
class _DenHlavickaNaSirku extends StatelessWidget {
  const _DenHlavickaNaSirku({
    required this.plan,
    required this.den,
    required this.onBack,
  });

  final DenniPlan? plan;
  final DateTime? den;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('den-hlavicka'),
    decoration: dekoraceHlavicky(context.palette),
    padding: EdgeInsets.fromLTRB(
      Insets.sm,
      MediaQuery.paddingOf(context).top + Insets.sm,
      Insets.xl + MediaQuery.paddingOf(context).right,
      Insets.sm,
    ),
    child: Row(
      children: [
        _DenZpet(onBack: onBack),
        const SizedBox(width: Insets.xxs),
        Text(
          'Denní plán dílny',
          style: AppTextStyles.cardBody.copyWith(
            fontWeight: FontWeight.w700,
            color: context.palette.naHlavicce,
          ),
        ),
        const SizedBox(width: Insets.xl),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: _DenOvladani(plan: plan, den: den, vyska: 36),
          ),
        ),
      ],
    ),
  );
}

/// Pobočka, Dnes a posun po dnech.
class _DenOvladani extends ConsumerWidget {
  const _DenOvladani({
    required this.plan,
    required this.den,
    required this.vyska,
  });

  final DenniPlan? plan;

  /// Vybraný den; `null` = dnešek se teprve načítá.
  final DateTime? den;
  final double vyska;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final den = this.den;
    final pobocky = plan?.pobocky ?? const <PobockaPlanu>[];
    final vNabidce = !context.jeTablet || context.jeTelefonNaSirku;

    void naDen(DateTime? d) => ref.read(denPlanuDilnyProvider.notifier).state =
        d == plan?.dnes ? null : d;
    Widget sipka(Key key, String popis, IconData ikona, int smer) =>
        _TlacitkoOvladani(
          key: key,
          bublina: popis,
          vyska: vyska,
          ctverec: true,
          onTap: () {
            if (den != null) {
              naDen(DateTime(den.year, den.month, den.day + smer));
            }
          },
          child: Icon(ikona, size: 22),
        );

    return Row(
      mainAxisSize: vNabidce ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (pobocky.length > 1) ...[
          if (vNabidce)
            _PobockaVNabidce(
              pobocky: pobocky,
              pobocka: plan?.pobocka.kod,
              vRamecku: vyska >= 44,
            )
          else
            _PrepinacVRamecku<String>(
              popis: 'Pobočka',
              vybrana: plan?.pobocka.kod,
              volby: [
                for (final p in pobocky)
                  (p.kod, p.nazev, Key('plan-pobocka-${p.kod}')),
              ],
              onVyber: (kod) =>
                  ref.read(planPobockaProvider.notifier).state = kod,
            ),
          const SizedBox(width: 6),
        ],
        _TlacitkoOvladani(
          key: const Key('den-dnes'),
          vyska: vyska,
          onTap: () {
            naDen(null);
            ref.read(_stisknutoDnesProvider.notifier).state++;
          },
          child: const Text('Dnes'),
        ),
        const SizedBox(width: 6),
        sipka(
          const Key('den-zpet'),
          'Předchozí den',
          Icons.chevron_left_rounded,
          -1,
        ),
        Flexible(
          fit: vNabidce ? FlexFit.tight : FlexFit.loose,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Insets.sm),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                den == null
                    ? '…'
                    : '${denSNazvem(den)}'
                          '${den == plan?.dnes ? ' · dnes' : ''}',
                key: const Key('den-datum'),
                maxLines: 1,
                style: AppTextStyles.cardBody.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: context.palette.text,
                ),
              ),
            ),
          ),
        ),
        sipka(
          const Key('den-dal'),
          'Další den',
          Icons.chevron_right_rounded,
          1,
        ),
      ],
    );
  }
}

/// Mřížka lidé × hodiny. Záhlaví hodin zůstává nahoře a sloupec se jmény
/// vlevo, jako u plánu.
class _DenMrizka extends ConsumerStatefulWidget {
  const _DenMrizka({
    required this.plan,
    required this.ted,
    required this.onPust,
    required this.onVolno,
    required this.onPrace,
  });

  final DenniPlan plan;

  /// Minuty od půlnoci, `null` = zobrazený den není dnešek.
  final int? ted;
  final void Function(ClovekDne clovek, _Tazeni tazeni, Usek kam) onPust;
  final void Function(ClovekDne clovek, Usek usek) onVolno;
  final ValueChanged<PraceDne> onPrace;

  @override
  ConsumerState<_DenMrizka> createState() => _DenMrizkaState();
}

class _DenMrizkaState extends ConsumerState<_DenMrizka> {
  final _posun = ScrollController();
  double _sirkaStopy = 0;

  @override
  void initState() {
    super.initState();
    _naTed();
  }

  @override
  void didUpdateWidget(_DenMrizka old) {
    super.didUpdateWidget(old);
    if (old.plan.den != widget.plan.den) _naTed();
  }

  @override
  void dispose() {
    _posun.dispose();
    super.dispose();
  }

  /// Na telefonu se celý den nevejde - dnes začne hodinu před „teď“, jindy
  /// ráno.
  void _naTed() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_posun.hasClients) return;
    final hodiny = widget.plan.hodiny;
    final od = (widget.ted ?? hodiny.od) - 60;
    final x = (od - hodiny.od) / hodiny.delka * _sirkaStopy;
    _posun.jumpTo(x.clamp(0, _posun.position.maxScrollExtent));
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final plan = widget.plan;
    final hodiny = plan.hodiny;
    ref.listen(_stisknutoDnesProvider, (_, _) => _naTed());
    final radky = <Object>[
      for (final (dilna, lide) in plan.poDilnach) ...[dilna, ...lide],
    ];
    final ted = widget.ted;

    return ColoredBox(
      color: _podkladMrizky(context),
      child: LayoutBuilder(
        builder: (context, c) {
          final siroka = c.maxWidth >= 760;
          final levy = siroka ? 190.0 : 122.0;
          final stopa = _sirkaStopy = math.max(
            c.maxWidth - levy,
            hodiny.delka / 60 * (siroka ? 64 : 80),
          );
          double x(int minut) => (minut - hodiny.od) / hodiny.delka * stopa;

          final zahlavi = Container(
            height: 34,
            decoration: BoxDecoration(
              color: _podkladMrizky(context),
              border: Border(bottom: BorderSide(color: palette.hairline2)),
            ),
            child: Stack(
              children: [
                for (final m in hodiny.celeHodiny)
                  Positioned(
                    left: levy + x(m) + Insets.xxs,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: Text(
                        casText(m),
                        style: AppTextStyles.metaSmall.copyWith(
                          fontWeight: FontWeight.w600,
                          color: palette.muted,
                        ),
                      ),
                    ),
                  ),
                if (ted != null && ted >= hodiny.od && ted <= hodiny.do_)
                  Positioned(
                    key: const Key('den-ted'),
                    left: levy + x(ted) - 1,
                    width: 2,
                    top: 24,
                    bottom: 0,
                    child: ColoredBox(color: _barvaTed(context)),
                  ),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: levy,
                  child: _Prilepeny(posun: _posun, child: const _LevySloupec()),
                ),
              ],
            ),
          );

          return RefreshIndicator.adaptive(
            notificationPredicate: (n) => n.metrics.axis == Axis.vertical,
            onRefresh: () => ref.refresh(denniPlanProvider.future),
            child: SingleChildScrollView(
              key: const Key('den-posun'),
              controller: _posun,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: levy + stopa,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    zahlavi,
                    Expanded(
                      child: ListView.builder(
                        key: const Key('den-mrizka'),
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.zero,
                        itemCount: radky.length,
                        itemBuilder: (context, i) => switch (radky[i]) {
                          final ClovekDne clovek => _DenRadek(
                            key: Key('den-radek-${clovek.id}'),
                            plan: plan,
                            clovek: clovek,
                            ted: ted,
                            levy: levy,
                            siroky: siroka,
                            posun: _posun,
                            onPust: (t, kam) => widget.onPust(clovek, t, kam),
                            onVolno: (usek) => widget.onVolno(clovek, usek),
                            onPrace: widget.onPrace,
                          ),
                          final dilna => _NadpisSekce(
                            text: (dilna as Dilna).nazev.toUpperCase(),
                            posun: _posun,
                          ),
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

Color _barvaTed(BuildContext context) =>
    context.isDarkMode ? const Color(0xFFFF7A7A) : AppColors.danger;

/// Řádek jednoho člověka: jméno s volnem a jeho práce přes den.
class _DenRadek extends StatelessWidget {
  const _DenRadek({
    super.key,
    required this.plan,
    required this.clovek,
    required this.ted,
    required this.levy,
    required this.siroky,
    required this.posun,
    required this.onPust,
    required this.onVolno,
    required this.onPrace,
  });

  final DenniPlan plan;
  final ClovekDne clovek;
  final int? ted;
  final double levy;

  /// Vejdou se i iniciály.
  final bool siroky;
  final ScrollController posun;
  final void Function(_Tazeni tazeni, Usek kam) onPust;
  final ValueChanged<Usek> onVolno;
  final ValueChanged<PraceDne> onPrace;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final prace = plan.praceCloveka(clovek.id);
    final jmeno = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          clovek.kratce,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.cardBody.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: clovek.nepritomen ? palette.muted : palette.text,
          ),
        ),
        Text(
          popisCloveka(clovek, prace, plan.hodiny),
          maxLines: siroky ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.metaSmall.copyWith(
            fontSize: 11.5,
            height: 1.2,
            color: palette.muted,
          ),
        ),
      ],
    );

    // Řádek má pevnou výšku - písmo se podle zařízení zvětší jen trochu.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: Container(
        height: 60,
        decoration: BoxDecoration(
          color: clovek.nepritomen ? palette.background : null,
          border: Border(bottom: BorderSide(color: palette.hairline)),
        ),
        child: Stack(
          children: [
            Positioned(
              left: levy,
              right: 0,
              top: 0,
              bottom: 0,
              child: _DenStopa(
                plan: plan,
                clovek: clovek,
                prace: prace,
                ted: ted,
                onPust: onPust,
                onVolno: onVolno,
                onPrace: onPrace,
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: levy,
              child: _Prilepeny(
                posun: posun,
                child: _LevySloupec(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: siroky ? Insets.base : Insets.md,
                    ),
                    child: siroky
                        ? Row(
                            children: [
                              CircleAvatar(
                                radius: 16,
                                backgroundColor: clovek.nepritomen
                                    ? palette.muted
                                    : AppColors.primary,
                                child: Text(
                                  clovek.inicialy,
                                  textScaler: TextScaler.noScaling,
                                  style: AppTextStyles.metaSmall.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: Insets.sm),
                              Expanded(child: jmeno),
                            ],
                          )
                        : jmeno,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pracovní doba člověka: políčka po půlhodinách, bloky práce, náhled při
/// přetahování a čára „teď“ za bloky.
class _DenStopa extends StatefulWidget {
  const _DenStopa({
    required this.plan,
    required this.clovek,
    required this.prace,
    required this.ted,
    required this.onPust,
    required this.onVolno,
    required this.onPrace,
  });

  final DenniPlan plan;
  final ClovekDne clovek;
  final List<PraceDne> prace;
  final int? ted;
  final void Function(_Tazeni tazeni, Usek kam) onPust;
  final ValueChanged<Usek> onVolno;
  final ValueChanged<PraceDne> onPrace;

  @override
  State<_DenStopa> createState() => _DenStopaState();
}

class _DenStopaState extends State<_DenStopa> {
  /// Kam by táhnutá práce padla.
  Usek? _cil;

  bool get _smi => widget.plan.smiPlanovat && !widget.clovek.nepritomen;

  /// Úsek od půlhodiny, ve které je [x] (od začátku pracovní doby).
  Usek _usek(double x, double sirka, int delka) {
    final hodiny = widget.plan.hodiny;
    final minut = x / sirka * hodiny.delka;
    final policko = (minut / hodiny.krok).floor() * hodiny.krok;
    return polozeni(hodiny.od + policko, delka, hodiny);
  }

  /// [bod] je prst na obrazovce (globálně).
  Usek _kam(_Tazeni tazeni, Offset bod) {
    final box = context.findRenderObject()! as RenderBox;
    return _usek(
      box.globalToLocal(bod).dx,
      box.size.width,
      tazeni.delka(widget.plan.hodiny),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hodiny = widget.plan.hodiny;
    final ted = widget.ted;

    return DragTarget<_Tazeni>(
      onWillAcceptWithDetails: (_) => _smi,
      onMove: (d) {
        if (!_smi) return;
        final kam = _kam(d.data, d.offset);
        if (kam != _cil) setState(() => _cil = kam);
      },
      onLeave: (_) => setState(() => _cil = null),
      onAcceptWithDetails: (d) {
        final kam = _kam(d.data, d.offset);
        setState(() => _cil = null);
        widget.onPust(d.data, kam);
      },
      builder: (context, _, _) => LayoutBuilder(
        builder: (context, c) {
          double x(int minut) =>
              ((minut - hodiny.od) / hodiny.delka * c.maxWidth).clamp(
                0,
                c.maxWidth,
              );
          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  key: Key('den-volno-${widget.clovek.id}'),
                  behavior: HitTestBehavior.opaque,
                  onTapUp: _smi
                      ? (d) => widget.onVolno(
                          _usek(d.localPosition.dx, c.maxWidth, 60),
                        )
                      : null,
                  child: CustomPaint(
                    painter: _LinkyHodin(
                      hodiny: hodiny,
                      cela: palette.hairline2,
                      pul: palette.hairline,
                    ),
                  ),
                ),
              ),
              if (ted != null && ted >= hodiny.od && ted <= hodiny.do_)
                Positioned(
                  left: x(ted) - 1,
                  width: 2,
                  top: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: ColoredBox(color: _barvaTed(context)),
                  ),
                ),
              if (widget.clovek.nepritomen)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Center(
                      child: Text(
                        'nepřítomen',
                        style: AppTextStyles.meta.copyWith(
                          fontWeight: FontWeight.w600,
                          color: palette.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              for (final p in widget.prace)
                Positioned(
                  key: Key('den-prace-${p.id}'),
                  left: x(p.od) + 1.5,
                  width: math.max(0, x(p.do_) - x(p.od) - 3),
                  top: 3,
                  bottom: 3,
                  child: _DenBlok(
                    prace: p,
                    ted: ted,
                    presouvat: widget.plan.smiPlanovat,
                    onTap: () => widget.onPrace(p),
                  ),
                ),
              if (_cil case final cil?)
                Positioned(
                  key: const Key('den-nahled-tazeni'),
                  left: x(cil.od) + 1.5,
                  width: math.max(0, x(cil.do_) - x(cil.od) - 3),
                  top: 3,
                  bottom: 3,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.accent, width: 2),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Svislé linky: celá hodina výraznější, půlhodina slabá.
class _LinkyHodin extends CustomPainter {
  const _LinkyHodin({
    required this.hodiny,
    required this.cela,
    required this.pul,
  });

  final HodinyDne hodiny;
  final Color cela;
  final Color pul;

  @override
  void paint(Canvas canvas, Size size) {
    for (final m in hodiny.policka.skip(1)) {
      final x = (m - hodiny.od) / hodiny.delka * size.width;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()..color = m % 60 == 0 ? cela : pul,
      );
    }
  }

  @override
  bool shouldRepaint(_LinkyHodin old) =>
      old.hodiny.od != hodiny.od ||
      old.hodiny.do_ != hodiny.do_ ||
      old.hodiny.krok != hodiny.krok ||
      old.cela != cela ||
      old.pul != pul;
}

/// Práce v řádku - barvy jako na webu a na TV: naplánováno bílá, probíhá
/// modrá, hotovo zelená, zpoždění červený okraj se štítkem.
class _DenBlok extends StatelessWidget {
  const _DenBlok({
    required this.prace,
    required this.ted,
    required this.presouvat,
    required this.onTap,
  });

  final PraceDne prace;
  final int? ted;
  final bool presouvat;
  final VoidCallback onTap;

  static const _cervena = Color(0xFFE5484D);
  static const _modra = Color(0xFF1F6FD1);

  @override
  Widget build(BuildContext context) {
    final p = prace;
    final stav = stavBloku(p, ted);
    final uzky = p.do_ - p.od <= 60;
    final barvy = _barvyPruhu(context, switch (stav.stav) {
      StavUkolu.hotovo => StavPruhu.hotovo,
      StavUkolu.probiha => StavPruhu.probiha,
      StavUkolu.planovano => StavPruhu.planovano,
    });
    final probiha = stav.stav == StavUkolu.probiha;
    final text = probiha ? Colors.white : barvy.text;
    final tlumeny = probiha
        ? const Color(0xD9FFFFFF)
        : stav.stav == StavUkolu.hotovo
        ? barvy.text
        : context.palette.muted;
    final drobne = AppTextStyles.metaSmall.copyWith(
      fontSize: 11,
      height: 1.25,
      color: tlumeny,
    );
    final zpozdeni = stav.zpozdeni;

    final druhyRadek = Row(
      children: [
        // V úzkém bloku je štítek zpoždění důležitější než číslo zakázky.
        if (!uzky || zpozdeni == null)
          Flexible(
            child: Text(
              p.zakazkaId,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: drobne,
            ),
          ),
        if (!uzky) const SizedBox(width: Insets.xs),
        if (zpozdeni != null)
          Flexible(
            child: Container(
              key: Key('den-zpozdeni-${p.id}'),
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                color: _cervena,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                uzky ? zpozdeni.kratce : zpozdeni.text,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: drobne.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          )
        else if (!uzky)
          Flexible(
            child: Text(
              stav.text ?? '${casText(p.od)}–${casText(p.do_)}',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: drobne.copyWith(
                fontWeight: stav.text == null ? null : FontWeight.w600,
              ),
            ),
          ),
      ],
    );

    final blok = Material(
      color: probiha ? _modra : barvy.pozadi,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          width: 1.5,
          color: zpozdeni != null
              ? _cervena
              : probiha
              ? _modra
              : barvy.okraj,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: CustomPaint(
          // Nezahájená práce: šrafa od začátku bloku do teď.
          painter: stav.nezahajeno
              ? _SrafaNezahajeno(
                  podil: ((ted! - p.od) / (p.do_ - p.od)).clamp(0.0, 1.0),
                )
              : null,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: uzky ? 5 : 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: p.oznaceni,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (!uzky && p.model != null)
                        TextSpan(
                          text: '  ${p.model}',
                          style: const TextStyle(fontSize: 12),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.cardBody.copyWith(
                    fontSize: 13,
                    height: 1.25,
                    letterSpacing: 0,
                    color: text,
                  ),
                ),
                druhyRadek,
                if (!uzky && p.popis.isNotEmpty)
                  Text(
                    p.popis,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: drobne,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!presouvat) return blok;
    return LongPressDraggable<_Tazeni>(
      data: _TazenaPrace(p),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: _BublinaTazeni(text: [p.oznaceni, ?p.ukol?.nazev].join(' · ')),
      childWhenDragging: Opacity(opacity: 0.4, child: blok),
      child: blok,
    );
  }
}

class _SrafaNezahajeno extends CustomPainter {
  const _SrafaNezahajeno({required this.podil});

  /// Jaká část bloku už měla běžet (0-1).
  final double podil;

  @override
  void paint(Canvas canvas, Size size) {
    final sirka = size.width * podil;
    canvas.clipRect(Rect.fromLTWH(0, 0, sirka, size.height));
    final linka = Paint()
      ..color = _DenBlok._cervena.withValues(alpha: 0.18)
      ..strokeWidth = 4;
    for (var x = -size.height; x < sirka; x += 12) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        linka,
      );
    }
  }

  @override
  bool shouldRepaint(_SrafaNezahajeno old) => old.podil != podil;
}

/// Co se táhne - nad prstem, ať je pod ním vidět, kam práce padne.
class _BublinaTazeni extends StatelessWidget {
  const _BublinaTazeni({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => FractionalTranslation(
    translation: const Offset(-0.5, -1.4),
    child: Material(
      color: AppColors.primary,
      elevation: 6,
      borderRadius: BorderRadius.circular(Radii.button),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 260),
        padding: const EdgeInsets.symmetric(
          horizontal: Insets.base,
          vertical: Insets.sm,
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.chip.copyWith(color: Colors.white),
        ),
      ),
    ),
  );
}

/// Zakázky plánovače pobočky vedle mřížky (tablet) - podržením se táhnou na
/// lidi, celé nebo po úkolech.
class _DenNabidka extends ConsumerStatefulWidget {
  const _DenNabidka({required this.plan});

  final DenniPlan plan;

  @override
  ConsumerState<_DenNabidka> createState() => _DenNabidkaState();
}

class _DenNabidkaState extends ConsumerState<_DenNabidka> {
  final _hledani = TextEditingController();
  final _rozbalene = <String>{};

  @override
  void dispose() {
    _hledani.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final pobocka = widget.plan.pobocka.kod;
    final nacteni = ref.watch(zakazkyKPrirazeniProvider(pobocka));
    final okraj = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: palette.hairline2),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: palette.hairline2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(Insets.md),
            child: SizedBox(
              height: 40,
              child: TextField(
                key: const Key('den-nabidka-hledani'),
                controller: _hledani,
                onChanged: (_) => setState(() {}),
                textAlignVertical: TextAlignVertical.center,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: 'SPZ, zakázka, zákazník…',
                  filled: true,
                  fillColor: palette.card,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  border: okraj,
                  enabledBorder: okraj,
                ),
              ),
            ),
          ),
          Expanded(
            child: nacteni.when(
              skipLoadingOnReload: true,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (chyba, _) => _Chyba(
                text: chyba is ServiceOrderException
                    ? chyba.message
                    : 'Zakázky se nepodařilo načíst.',
                onZnovu: () =>
                    ref.invalidate(zakazkyKPrirazeniProvider(pobocka)),
              ),
              data: (zakazky) {
                final nalezene = hledejZakazky(zakazky, _hledani.text);
                if (nalezene.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(Insets.xl),
                    child: Text(
                      _hledani.text.trim().isEmpty
                          ? 'V plánovači pobočky teď nejsou žádné zakázky.'
                          : 'Nic takového.',
                      style: AppTextStyles.meta.copyWith(color: palette.muted),
                    ),
                  );
                }
                return ListView.separated(
                  key: const Key('den-nabidka'),
                  padding: const EdgeInsets.fromLTRB(
                    Insets.md,
                    0,
                    Insets.md,
                    Insets.md,
                  ),
                  itemCount: nalezene.length,
                  separatorBuilder: (_, _) => const SizedBox(height: Insets.xs),
                  itemBuilder: (_, i) => _karta(nalezene[i], palette),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// „2,5 h“ naplánované v zobrazený den, `null` = nic.
  String? _naplanovano(bool Function(PraceDne p) podminka) {
    final minut = widget.plan.prace
        .where(podminka)
        .fold(0, (soucet, p) => soucet + p.do_ - p.od);
    return minut == 0 ? null : 'v plánu ${hodinyText(minut / 60)} h';
  }

  Widget _tahatelne(_TazenaZakazka data, String text, Widget child) =>
      LongPressDraggable<_Tazeni>(
        data: data,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: _BublinaTazeni(text: text),
        childWhenDragging: Opacity(opacity: 0.4, child: child),
        child: child,
      );

  Widget _karta(ZakazkaKPrirazeni z, AppPalette palette) {
    final den = widget.plan.den;
    final drobne = AppTextStyles.metaSmall.copyWith(color: palette.muted);
    final modre = drobne.copyWith(
      color: AppColors.accent,
      fontWeight: FontWeight.w600,
    );
    final otevrena = _rozbalene.contains(z.id);
    final vPlanu = _naplanovano((p) => p.zakazkaId == z.id);

    Widget radek(List<String> texty) => Text(
      texty.join(' · '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: drobne,
    );

    return Container(
      key: Key('den-zakazka-${z.id}'),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(Radii.button),
        border: Border.all(color: palette.hairline2),
      ),
      padding: const EdgeInsets.fromLTRB(Insets.md, Insets.sm, Insets.md, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _tahatelne(
            _TazenaZakazka(z),
            z.oznaceni,
            Container(
              // Táhnout jde i za prázdné místo vedle textu.
              color: Colors.transparent,
              padding: const EdgeInsets.only(bottom: Insets.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    [z.oznaceni, ?z.model].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.cardBody.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                  radek([z.id, ?z.zakaznik]),
                  if (z.termin case final t?)
                    radek(['termín ${AppDateFormat.dayMonth(t)}']),
                  if (vPlanu != null) Text(vPlanu, style: modre),
                ],
              ),
            ),
          ),
          if (z.ukoly.isNotEmpty)
            InkWell(
              key: Key('den-ukoly-${z.id}'),
              onTap: () => setState(
                () => otevrena ? _rozbalene.remove(z.id) : _rozbalene.add(z.id),
              ),
              child: SizedBox(
                height: 32,
                child: Row(
                  children: [
                    Icon(
                      otevrena
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    const SizedBox(width: Insets.xxs),
                    Text(
                      otevrena ? 'Skrýt úkoly' : 'Úkoly (${z.ukoly.length})',
                      style: modre,
                    ),
                  ],
                ),
              ),
            ),
          if (otevrena)
            for (final u in z.ukolyProDen(den))
              Padding(
                padding: const EdgeInsets.only(bottom: Insets.xs),
                child: _tahatelne(
                  _TazenaZakazka(z, u),
                  '${z.oznaceni} · ${u.nazev}',
                  _ukol(z, u, drobne, modre, palette),
                ),
              ),
        ],
      ),
    );
  }

  Widget _ukol(
    ZakazkaKPrirazeni z,
    UkolKPrirazeni u,
    TextStyle drobne,
    TextStyle modre,
    AppPalette palette,
  ) {
    final den = widget.plan.den;
    final vPlanu = _naplanovano(
      (p) =>
          p.zakazkaId == z.id && p.ukol?.druh == u.druh && p.ukol?.id == u.id,
    );
    return Opacity(
      // Hotové a na jiný den jen tlumeně, přiřadit jdou.
      opacity: u.stav == StavUkolu.hotovo || u.jindyNez(den) ? 0.6 : 1,
      child: Container(
        key: Key('den-ukol-${u.druh.name}-${u.id}'),
        padding: const EdgeInsets.symmetric(
          horizontal: Insets.sm,
          vertical: Insets.xs,
        ),
        decoration: BoxDecoration(
          color: palette.background,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: palette.hairline2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              u.nazev,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.meta.copyWith(
                fontWeight: FontWeight.w600,
                color: palette.text,
              ),
            ),
            if (podrobnostiUkolu(u, den) case final text when text.isNotEmpty)
              Text(text, style: drobne),
            if (vPlanu != null) Text(vPlanu, style: modre),
          ],
        ),
      ),
    );
  }
}
