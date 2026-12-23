part of 'plan_screen.dart';

/// Plánovač na telefonu na výšku - jako na tabletu ([_PlanTabletu]), jen
/// záložky jsou dole: hlavička s hledáním a filtry, řádek s pobočkou
/// a obdobím a stejná mřížka až k liště. Co je na tabletu v ovládání
/// a v legendě, je v listu Zobrazení (tři tečky).
class _PlanTelefonu extends ConsumerWidget {
  const _PlanTelefonu({
    required this.prehled,
    required this.dny,
    required this.obsah,
    required this.onBack,
    required this.onOpenOrder,
    required this.onOpenSettings,
    required this.onOpenReporty,
  });

  final PrehledPlanu? prehled;
  final List<DateTime> dny;

  /// Mřížka, nebo místo ní načítání / chyba / bez přístupu.
  final Widget Function(Widget Function(PrehledPlanu prehled) data) obsah;
  final VoidCallback onBack;
  final ValueChanged<String> onOpenOrder;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenReporty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prava = ref.watch(mojePravaProvider).valueOrNull;
    final vidi = ref.watch(vidiPlanovacProvider);
    final data = vidi ? prehled : null;
    final vyber = data == null ? null : _vyberPlanu(ref, data, dny);

    return Scaffold(
      backgroundColor: context.palette.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HlavickaPlanuTelefonu(
            polozky: vyber?.vsechny ?? const [],
            // Celý souhrn je v listu Zobrazení, sem se nevejde.
            souhrn: vyber?.souhrn.split(' · ').take(2).join(' · '),
            hledani: vidi,
            onBack: onBack,
          ),
          if (vidi)
            _OvladaniNaVysku(
              dny: dny,
              pobocka: vybranaPobocka(ref, data?.pobocky),
              pobocky: data?.pobocky,
            ),
          Expanded(
            child: obsah((p) {
              final v = vyber ?? _vyberPlanu(ref, p, dny);
              return _OsaTabletu(
                polozky: v.polozky,
                dny: dny,
                zatez: v.zatez,
                kapacity: v.kapacity,
                onOpenOrder: onOpenOrder,
                naTelefonu: true,
              );
            }),
          ),
        ],
      ),
      bottomNavigationBar: RamSpodniNavigace(
        polozky: [
          const PolozkaSpodniNavigace(
            key: Key('plan-nav-plan'),
            popisek: 'Plán',
            ikona: Icons.calendar_month_outlined,
            ikonaAktivni: Icons.calendar_month,
            jeAktivni: true,
            onTap: null,
          ),
          if (prava?.vidiReporty ?? false)
            PolozkaSpodniNavigace(
              key: const Key('plan-reporty'),
              popisek: 'Reporty',
              ikona: Icons.insert_chart_outlined,
              jeAktivni: false,
              onTap: onOpenReporty,
            ),
          PolozkaSpodniNavigace(
            key: const Key('plan-nastaveni'),
            popisek: 'Nastavení',
            ikona: Icons.settings_outlined,
            jeAktivni: false,
            onTap: onOpenSettings,
          ),
          if (prava?.jeAdmin ?? false)
            PolozkaSpodniNavigace(
              key: const Key('plan-admin'),
              popisek: 'Admin',
              ikona: Icons.admin_panel_settings_outlined,
              jeAktivni: false,
              onTap: () => _otevriAdmin(context),
            ),
          PolozkaSpodniNavigace(
            key: const Key('nav-aplikace'),
            popisek: 'Aplikace',
            ikona: Icons.apps_rounded,
            jeAktivni: false,
            onTap: () => zobrazPrepinacAplikaci(context, ref, vPlanovaci: true),
          ),
        ],
      ),
    );
  }
}

/// Zpět, nadpis se souhrnem, Zobrazení a kolečko uživatele, pod tím hledání
/// a Filtry s počtem zapnutých.
class _HlavickaPlanuTelefonu extends ConsumerWidget {
  const _HlavickaPlanuTelefonu({
    required this.polozky,
    required this.souhrn,
    required this.hledani,
    required this.onBack,
  });

  /// Všechny zakázky pobočky - nabídka filtrů.
  final List<PolozkaPlanu> polozky;

  /// `null` = plán ještě není načtený.
  final String? souhrn;
  final bool hledani;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final uzivatel = ref.watch(currentEmployeeProvider);

    return Container(
      key: const Key('plan-hlavicka-telefonu'),
      decoration: dekoraceHlavicky(palette),
      padding: EdgeInsets.fromLTRB(
        Insets.xl,
        MediaQuery.paddingOf(context).top + Insets.base,
        Insets.xl,
        Insets.base,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Transform.translate(
                offset: const Offset(-10, 0),
                child: IconButton(
                  key: const Key('plan-zpet-do-zakazek'),
                  tooltip: 'Zpět',
                  constraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 44,
                  ),
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  color: palette.naHlavicce,
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Na užším telefonu se zmenší, ať je nadpis celý.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Plán klempírny a lakovny',
                        style: AppTextStyles.sectionTitle.copyWith(
                          fontSize: 20,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: palette.naHlavicce,
                        ),
                      ),
                    ),
                    if (souhrn case final souhrn?)
                      Text(
                        souhrn,
                        key: const Key('plan-pocet'),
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
              if (hledani) ...[
                _TlacitkoOvladani(
                  key: const Key('plan-zobrazeni'),
                  bublina: 'Zobrazení',
                  vyska: 44,
                  ctverec: true,
                  onTap: () => _otevritZobrazeni(context),
                  child: const Icon(Icons.more_horiz_rounded, size: 22),
                ),
                const SizedBox(width: Insets.sm),
              ],
              MenuUzivatele(
                jmeno: uzivatel?.displayName,
                email: uzivatel?.email,
                initials: uzivatel?.initials ?? 'RW',
                velikost: 44,
              ),
            ],
          ),
          if (hledani) ...[
            const SizedBox(height: Insets.base),
            Row(
              children: [
                const Expanded(child: _HledaniPlanu(vyska: 44)),
                const SizedBox(width: Insets.sm),
                _SOdznakem(
                  pocet: _pocetFiltru(ref),
                  child: _TlacitkoOvladani(
                    key: const Key('plan-filtry'),
                    vyska: 44,
                    onTap: () => _otevritFiltry(context, polozky),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.filter_list_rounded, size: 20),
                        SizedBox(width: Insets.sm),
                        Text('Filtry'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Řádek nad mřížkou: pobočka, Dnes a posun období.
class _OvladaniNaVysku extends ConsumerWidget {
  const _OvladaniNaVysku({
    required this.dny,
    required this.pobocka,
    required this.pobocky,
  });

  final List<DateTime> dny;
  final String? pobocka;
  final List<PobockaPlanu>? pobocky;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final tydnu = ref.watch(planTydnuProvider);
    Widget sipka(Key key, String popis, IconData ikona, int smer) =>
        _TlacitkoOvladani(
          key: key,
          bublina: popis,
          vyska: 44,
          ctverec: true,
          onTap: () => _posunPlan(ref, smer * tydnu),
          child: Icon(ikona, size: 22),
        );

    return Container(
      key: const Key('plan-ovladani'),
      padding: const EdgeInsets.symmetric(
        horizontal: Insets.xl,
        vertical: Insets.sm,
      ),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.hairline2)),
      ),
      child: Row(
        children: [
          if (pobocky case final nabidka? when nabidka.length > 1) ...[
            _PobockaVNabidce(
              pobocky: nabidka,
              pobocka: pobocka,
              vRamecku: true,
            ),
            const SizedBox(width: 6),
          ],
          _TlacitkoOvladani(
            key: const Key('plan-dnes'),
            vyska: 44,
            onTap: () => _naDnesek(ref),
            child: const Text('Dnes'),
          ),
          const SizedBox(width: 6),
          sipka(
            const Key('plan-zpet'),
            'Předchozí',
            Icons.chevron_left_rounded,
            -1,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Insets.xs),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  kratkeObdobiPlanu(dny.first, dny.last),
                  key: const Key('plan-obdobi-text'),
                  maxLines: 1,
                  style: AppTextStyles.cardBody.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
              ),
            ),
          ),
          sipka(const Key('plan-dal'), 'Další', Icons.chevron_right_rounded, 1),
        ],
      ),
    );
  }
}

/// List Zobrazení: souhrn, období, výška řádků, kapacita, společné kódy laku
/// a legenda. Změny jsou v plánu vidět hned.
Future<void> _otevritZobrazeni(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  backgroundColor: context.palette.card,
  builder: (_) => _ZobrazeniPlanu(
    // Kapacita se otevře nad plánem, ne nad zavřeným listem.
    onKapacita: (pobocka, pobocky) =>
        _otevriKapacitu(context, pobocka, pobocky),
  ),
);

class _ZobrazeniPlanu extends ConsumerWidget {
  const _ZobrazeniPlanu({required this.onKapacita});

  final void Function(String pobocka, List<PobockaPlanu>? pobocky) onKapacita;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final tydnu = ref.watch(planTydnuProvider);
    final prehled = ref.watch(planKlempirnyProvider).valueOrNull;
    final pobocka = vybranaPobocka(ref, prehled?.pobocky);
    final vyber = prehled == null
        ? null
        : _vyberPlanu(
            ref,
            prehled,
            dnyOsy(ref.watch(planZacatekProvider), tydnu),
          );
    final kody = vyber?.kody ?? const <SpolecnyKod>[];
    final tlumene = AppTextStyles.metaSmall.copyWith(
      fontSize: 13,
      color: palette.muted,
    );
    List<Widget> oddil(String nazev, Widget obsah) => [
      const SizedBox(height: Insets.xl),
      Text(
        nazev.toUpperCase(),
        style: AppTextStyles.overline.copyWith(color: palette.muted),
      ),
      const SizedBox(height: Insets.sm),
      obsah,
    ];

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              key: const Key('plan-zobrazeni-list'),
              padding: const EdgeInsets.symmetric(horizontal: Insets.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Zobrazení',
                    style: AppTextStyles.sectionTitle.copyWith(
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                  if (vyber != null) ...[
                    const SizedBox(height: Insets.xs),
                    Text(vyber.souhrn, style: tlumene),
                  ],
                  ...oddil(
                    'Období',
                    _PrepinacVRamecku<int>(
                      key: const Key('plan-rozsah'),
                      popis: 'Období',
                      naTelefonu: true,
                      vybrana: tydnu,
                      volby: const [(1, 'Týden', null), (2, '14 dní', null)],
                      onVyber: (v) =>
                          ref.read(planTydnuProvider.notifier).state = v,
                    ),
                  ),
                  ...oddil(
                    'Výška řádků',
                    _PrepinacVRamecku<HustotaPlanu>(
                      key: const Key('plan-hustota'),
                      popis: 'Výška řádků',
                      naTelefonu: true,
                      vybrana: aktualniHustota(context, ref),
                      volby: [
                        for (final h in HustotaPlanu.values)
                          (h, h.popisek, null),
                      ],
                      onVyber: (v) =>
                          ref.read(planHustotaProvider.notifier).state = v,
                    ),
                  ),
                  // Kapacitu dílen upravuje jen mistr a vedoucí, nastavuje
                  // admin.
                  if (pobocka != null &&
                      ref.watch(smiKapacituProvider(pobocka))) ...[
                    const SizedBox(height: Insets.xl),
                    _TlacitkoOvladani(
                      key: const Key('plan-kapacita'),
                      vyska: 48,
                      onTap: () {
                        Navigator.of(context).pop();
                        onKapacita(pobocka, prehled?.pobocky);
                      },
                      child: const Row(
                        children: [
                          Icon(Icons.groups_outlined, size: 20),
                          SizedBox(width: Insets.md),
                          Expanded(child: Text('Kapacita dílen')),
                          Icon(Icons.chevron_right_rounded, size: 20),
                        ],
                      ),
                    ),
                  ],
                  if (kody.isNotEmpty) ...[
                    const SizedBox(height: Insets.xl),
                    _SpolecneKody(kody: kody),
                  ],
                  ...oddil('Legenda', const _Legenda()),
                  const SizedBox(height: Insets.md),
                  Text(
                    'Štítek AW znamená, že je potřeba doplnit AW. Klepnutím '
                    'na den zobrazíte vytížení'
                    '${ref.watch(smiPlanovatProvider(pobocka)) ? ', klepnutím '
                              'do mřížky přidáte úkon' : ''}.',
                    key: const Key('plan-napoveda'),
                    style: tlumene,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(Insets.xl),
            child: FilledButton(
              key: const Key('plan-zobrazeni-hotovo'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Hotovo'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Hlavička dne na telefonu: datum, pod ním čtverečky K, M, L a procento.
/// Hodiny jsou v rozpadu po klepnutí.
class _ObsahDneTelefonu extends StatelessWidget {
  const _ObsahDneTelefonu({
    required this.den,
    required this.vytizeni,
    required this.barvaDatumu,
  });

  final DateTime den;
  final ({List<(Dilna, RadekVytizeni)> dilny, RadekVytizeni celkem}) vytizeni;
  final Color? barvaDatumu;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final celkem = vytizeni.celkem;
    // Při větším písmu v zařízení se raději zmenší, než aby přeteklo.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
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
            style: const TextStyle(height: 1.2),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              for (final (dilna, radek) in vytizeni.dilny)
                Container(
                  key: Key('plan-segment-${den.day}-${dilna.kod}'),
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(right: 3),
                  decoration: BoxDecoration(
                    color: _barvyVytizeni(context, radek.uroven).segment,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              const SizedBox(width: 4),
              Text(
                celkem.procentText,
                key: Key('plan-mini-${den.day}'),
                style: AppTextStyles.metaSmall.copyWith(
                  fontSize: 12,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: _barvyVytizeni(context, celkem.uroven).text,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Levý sloupec řádku na telefonu na výšku (168 px). Kompaktní: SPZ
/// s termínem. Standardní: SPZ s kódem laku, zákazník, stav dílny a termín.
/// Podrobná navíc zakázka a model.
class _BunkaNaVysku extends StatelessWidget {
  const _BunkaNaVysku({
    required this.polozka,
    required this.hustota,
    required this.termin,
    required this.barvaTerminu,
    required this.smi,
    required this.sOsou,
  });

  final PolozkaPlanu polozka;
  final HustotaPlanu hustota;
  final TerminDokonceni? termin;
  final ({Color text, Color pozadi})? barvaTerminu;
  final bool smi;

  /// Ikona časové osy vpravo - první řádek jí nechá místo.
  final bool sOsou;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final kompaktni = hustota == HustotaPlanu.compact;
    final spz = Text(
      polozka.spz.isNotEmpty ? polozka.spz : polozka.zakazkaId,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.cardBody.copyWith(
        fontSize: 13,
        height: 1.3,
        fontWeight: FontWeight.w700,
        color: palette.text,
      ),
    );
    final stitekTerminu = switch (termin) {
      null => null,
      final t => Tooltip(
        message:
            'Předpokládaný termín dokončení ${AppDateFormat.date(t.termin)}',
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: barvaTerminu == null ? 0 : (kompaktni ? 3 : 5),
            vertical: 1,
          ),
          decoration: BoxDecoration(
            color: barvaTerminu?.pozadi,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            // Že je po termínu, řekne ve vyšším řádku barva.
            kompaktni
                ? kratkyTermin(t)
                : 'do ${t.termin.day}. ${t.termin.month}.',
            key: Key('plan-termin-${polozka.zakazkaId}'),
            maxLines: 1,
            softWrap: false,
            style: AppTextStyles.metaSmall.copyWith(
              fontSize: kompaktni ? 10.5 : 11,
              fontWeight: FontWeight.w600,
              color: barvaTerminu?.text ?? palette.muted,
            ),
          ),
        ),
      ),
    };
    // Při větším písmu v zařízení se termín zmenší, ne aby řádek přetekl.
    final uzkyTermin = stitekTerminu == null
        ? null
        : ConstrainedBox(
            constraints: BoxConstraints(maxWidth: kompaktni ? 60 : 100),
            child: FittedBox(fit: BoxFit.scaleDown, child: stitekTerminu),
          );
    final prvni = Padding(
      padding: EdgeInsets.only(right: sOsou ? 34 : 0),
      child: Row(
        children: [
          if (kompaktni)
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: spz,
              ),
            )
          else
            Flexible(child: spz),
          if (kompaktni) ...[
            if (uzkyTermin != null) ...[const SizedBox(width: 3), uzkyTermin],
          ] else if (polozka.barva case final barva?) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: barva.popis,
              child: KodLaku(
                key: Key('plan-barva-${polozka.zakazkaId}'),
                kod: barva.kod,
                kratky: true,
              ),
            ),
          ],
        ],
      ),
    );
    if (kompaktni) return prvni;

    Widget radek(String text) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.metaSmall.copyWith(
        fontSize: 11.5,
        height: 1.4,
        color: palette.muted,
      ),
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        prvni,
        if (hustota == HustotaPlanu.detailed)
          radek(
            [
              polozka.zakazkaId,
              if (polozka.model.isNotEmpty) polozka.model,
            ].join(' · '),
          ),
        radek(polozka.zakaznik),
        const SizedBox(height: 4),
        Row(
          children: [
            if (polozka.zakazka case final zakazka?) ...[
              Flexible(
                child: _StavDilny(
                  zakazka: zakazka,
                  smi: smi,
                  jenZnacka: true,
                  tesne: true,
                ),
              ),
              const SizedBox(width: 6),
            ],
            ?uzkyTermin,
          ],
        ),
      ],
    );
  }
}
