part of 'plan_screen.dart';

/// Otevře časovou osu zakázky (návrh 15. 12. 2026): panel vpravo, na
/// telefonu přes celou obrazovku - všechny úkony zakázky na jedné ose, i
/// když se táhne přes víc týdnů. Jen pro čtení; klepnutí na pruh otevře
/// okno úkonu jako v plánovači. Stejně jako web (OsaZakazky.tsx).
Future<void> otevritOsuZakazky(
  BuildContext context, {
  required String zakazkaId,
  required ValueChanged<String> onOpenOrder,
}) {
  final siroky = MediaQuery.sizeOf(context).width >= 700;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Zavřít',
    barrierColor: const Color(0x4004121F),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.centerRight,
      child: SizedBox(
        width: siroky ? 600 : double.infinity,
        height: double.infinity,
        child: _OsaZakazkyPanel(
          zakazkaId: zakazkaId,
          onOpenOrder: (id) {
            Navigator.of(context).pop();
            onOpenOrder(id);
          },
        ),
      ),
    ),
    transitionBuilder: (context, animace, _, child) => SlideTransition(
      position: Tween(
        begin: const Offset(0.08, 0),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: animace, curve: Curves.easeOut)),
      child: FadeTransition(opacity: animace, child: child),
    ),
  );
}

class _OsaZakazkyPanel extends ConsumerWidget {
  const _OsaZakazkyPanel({required this.zakazkaId, required this.onOpenOrder});

  final String zakazkaId;
  final ValueChanged<String> onOpenOrder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    // Aktuální data plánu - po úpravě úkonu se osa překreslí.
    final polozka = ref
        .watch(planKlempirnyProvider)
        .value
        ?.polozky
        .where((p) => p.zakazkaId == zakazkaId)
        .firstOrNull;
    final ted = ref.watch(tedProvider);
    final osa = polozka == null ? null : osaZakazky(polozka, ted);
    final detail =
        polozka != null &&
        ref.watch(smiCistProvider(polozka.zakazka?.poradac?.kod));
    final kod = polozka?.kodLaku;

    return Material(
      key: const Key('osa-zakazky'),
      color: palette.card,
      elevation: 8,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Časová osa zakázky',
                          style: AppTextStyles.metaSmall.copyWith(
                            color: palette.muted,
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (polozka != null)
                          Wrap(
                            spacing: Insets.sm,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (polozka.spz.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: palette.text,
                                      width: 1.5,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    polozka.spz,
                                    style: AppTextStyles.cardBody.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: palette.text,
                                    ),
                                  ),
                                ),
                              if (polozka.model.isNotEmpty)
                                Text(
                                  polozka.model,
                                  style: AppTextStyles.cardBody.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: palette.text,
                                  ),
                                ),
                            ],
                          ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            'Zakázka $zakazkaId',
                            if (polozka != null && polozka.zakaznik.isNotEmpty)
                              polozka.zakaznik,
                            if (kod != null) 'kód laku $kod',
                          ].join(' · '),
                          style: AppTextStyles.metaSmall.copyWith(
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('osa-zakazky-zavrit'),
                    tooltip: 'Zavřít',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: Insets.md),
              Expanded(
                child: osa == null || polozka == null
                    ? Text(
                        'Zakázka zatím nemá plán.',
                        style: AppTextStyles.cardBody.copyWith(
                          color: palette.muted,
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.only(right: 8),
                        children: [
                          _SouhrnOsy(osa: osa),
                          const SizedBox(height: Insets.md),
                          _OsaUkonu(polozka: polozka, osa: osa, ted: ted),
                          const SizedBox(height: Insets.md),
                          const _LegendaOsy(),
                        ],
                      ),
              ),
              Divider(color: palette.hairline, height: Insets.lg),
              Row(
                children: [
                  if (osa != null)
                    Expanded(
                      child: Text(
                        'Rozsah osy podle zakázky: '
                        '${_denMesic(osa.od)} – '
                        '${_denMesic(osa.do_.subtract(const Duration(days: 1)))}',
                        style: AppTextStyles.metaSmall.copyWith(
                          color: palette.muted,
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  if (detail)
                    TextButton(
                      key: const Key('osa-zakazky-detail'),
                      onPressed: () => onOpenOrder(zakazkaId),
                      child: const Text('Otevřít detail zakázky'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _denMesic(DateTime d) => '${d.day}. ${d.month}.';

/// Termín dokončení, konec plánu s rezervou a počty úkonů.
class _SouhrnOsy extends StatelessWidget {
  const _SouhrnOsy({required this.osa});

  final OsaZakazky osa;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final rezerva = osa.rezerva;
    final (:hotovo, :bezi, :ceka) = osa.pocty;
    Widget karta(String popis, Widget hodnota) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: palette.background,
        border: Border.all(color: palette.hairline),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            popis,
            style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
          ),
          const SizedBox(height: 4),
          DefaultTextStyle.merge(
            style: AppTextStyles.cardBody.copyWith(
              fontWeight: FontWeight.w700,
              color: palette.text,
            ),
            child: hodnota,
          ),
        ],
      ),
    );
    final karty = [
      karta(
        'Termín dokončení',
        Text(
          osa.termin == null ? 'nezadán' : denSNazvem(osa.termin!),
          key: const Key('osa-zakazky-termin'),
        ),
      ),
      karta(
        'Plán končí',
        Text.rich(
          key: const Key('osa-zakazky-konec'),
          TextSpan(
            text: denSNazvem(osa.konecPlanu),
            children: [
              if (rezerva != null)
                TextSpan(
                  text: ' · ${textRezervy(rezerva)}',
                  style: rezerva < 0
                      ? TextStyle(
                          color: context.isDarkMode
                              ? const Color(0xFFFFB4AB)
                              : const Color(0xFFB42318),
                        )
                      : null,
                ),
            ],
          ),
        ),
      ),
      karta(
        'Úkony',
        Text(
          [
            if (hotovo > 0) '$hotovo hotovo',
            if (bezi > 0) '$bezi běží',
            if (ceka > 0) '$ceka čeká',
          ].join(' · '),
          key: const Key('osa-zakazky-pocty'),
        ),
      ),
    ];
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 420
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, k) in karty.indexed) ...[
                  if (i > 0) const SizedBox(height: Insets.sm),
                  k,
                ],
              ],
            )
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, k) in karty.indexed) ...[
                    if (i > 0) const SizedBox(width: Insets.sm),
                    Expanded(child: k),
                  ],
                ],
              ),
            ),
    );
  }
}

/// Záhlaví s pondělky, teď a termínem; pod ním řádek za každý úkon.
class _OsaUkonu extends ConsumerWidget {
  const _OsaUkonu({
    required this.polozka,
    required this.osa,
    required this.ted,
  });

  final PolozkaPlanu polozka;
  final OsaZakazky osa;
  final DateTime ted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final smi = ref.watch(smiPlanovatProvider(polozka.pobockaKod));
    final dny = osa.dny;
    final tedNaOse = !ted.isBefore(osa.od) && ted.isBefore(osa.do_);
    final konecTerminu = switch (osa.termin) {
      final t? => DateTime(t.year, t.month, t.day + 1),
      null => null,
    };
    final terminNaOse = konecTerminu != null && !konecTerminu.isAfter(osa.do_);
    return LayoutBuilder(
      builder: (context, c) {
        final nazvy = c.maxWidth < 420 ? 110.0 : 150.0;
        final sirka = c.maxWidth - nazvy;
        final sirkaDne = sirka / dny.length;
        double x(DateTime t) => osa.podil(t) * sirka;

        // Víkendy a čáry teď / termín přes celý řádek.
        List<Widget> pozadi() => [
          for (final (i, d) in dny.indexed)
            if (jeVikend(d))
              Positioned(
                left: i * sirkaDne,
                width: sirkaDne,
                top: 0,
                bottom: 0,
                child: ColoredBox(color: palette.background),
              ),
          if (terminNaOse)
            Positioned(
              left: x(konecTerminu) - 0.75,
              width: 1.5,
              top: 0,
              bottom: 0,
              child: const CustomPaint(
                painter: _CarkovanaCara(barva: Color(0xFFE8A93A)),
              ),
            ),
          if (tedNaOse)
            Positioned(
              left: x(ted) - 0.75,
              width: 1.5,
              top: 0,
              bottom: 0,
              child: ColoredBox(color: palette.text),
            ),
        ];

        Widget znacka(String text, double vlevo, {required bool termin}) {
          final styl = AppTextStyles.metaSmall.copyWith(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: termin ? const Color(0xFFB8740A) : palette.card,
          );
          return Positioned(
            // Teď na střed čáry, termín končí na čáře.
            left: termin ? null : math.max(0, vlevo - 14),
            right: termin ? math.max(0, sirka - vlevo) : null,
            bottom: 3,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: termin ? palette.card : palette.text,
                border: termin
                    ? Border.all(color: const Color(0xFFE8A93A))
                    : null,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(text, style: styl),
            ),
          );
        }

        return Column(
          key: const Key('osa-zakazky-osa'),
          children: [
            Container(
              height: 48,
              decoration: BoxDecoration(
                border: Border.symmetric(
                  horizontal: BorderSide(color: palette.hairline),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SizedBox(
                    width: nazvy,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        'Úkon',
                        style: AppTextStyles.metaSmall.copyWith(
                          color: palette.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: sirka,
                    height: 48,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (final (i, d) in dny.indexed)
                          if (d.weekday == DateTime.monday)
                            Positioned(
                              left: i * sirkaDne,
                              top: 4,
                              child: Container(
                                padding: const EdgeInsets.only(left: 3),
                                decoration: BoxDecoration(
                                  border: Border(
                                    left: BorderSide(color: palette.hairline2),
                                  ),
                                ),
                                child: Text(
                                  'Po ${_denMesic(d)}',
                                  style: AppTextStyles.metaSmall.copyWith(
                                    fontSize: 11,
                                    color: palette.muted,
                                  ),
                                ),
                              ),
                            ),
                        if (terminNaOse)
                          znacka(
                            'termín ${_denMesic(osa.termin!)}',
                            x(konecTerminu),
                            termin: true,
                          ),
                        if (tedNaOse) znacka('teď', x(ted), termin: false),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            for (final r in osa.radky)
              Container(
                key: Key('osa-zakazky-radek-${r.ukon.id}'),
                height: 34,
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: palette.hairline)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: nazvy,
                      child: _NazevUkonuOsy(radek: r),
                    ),
                    SizedBox(
                      width: sirka,
                      height: 34,
                      child: Stack(
                        clipBehavior: Clip.hardEdge,
                        children: [
                          ...pozadi(),
                          ..._pruhOsy(context, ref, r, x, sirka, smi: smi),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  /// Pruh úkonu bez textu - šrafy, rysky, štítek vedle.
  List<Widget> _pruhOsy(
    BuildContext context,
    WidgetRef ref,
    RadekOsyZakazky r,
    double Function(DateTime) x,
    double sirka, {
    required bool smi,
  }) {
    final s = r.skutecnost;
    final barvy = _barvyPruhu(context, r.stav);
    final mimoPlan = _barvyMimoPlan(context);
    final vlevo = x(s.zacatek);
    final delka = math.max(x(s.konec) - vlevo, 6.0);
    double vPruhu(DateTime t) => (x(t) - vlevo).clamp(0.0, delka);
    final cip = s.cip;
    // Štítek za pruhem, u pravého kraje osy před ním.
    final cipVlevo = vlevo + delka > sirka * 0.7;
    return [
      Positioned(
        left: vlevo,
        width: delka,
        top: 9,
        height: 16,
        child: Material(
          key: Key('osa-zakazky-pruh-${r.ukon.id}'),
          color: barvy.pozadi,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(5),
            side: BorderSide(color: barvy.okraj),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: smi
                ? () => naplanovatKlempirnu(
                    context,
                    ref,
                    zakazkaId: polozka.zakazkaId,
                    spz: polozka.spz,
                    plan: polozka.plan,
                    ukon: r.ukon,
                    barva: polozka.barva,
                    zakazka: polozka.zakazka,
                  )
                : null,
            child: Stack(
              children: [
                for (final u in s.srafy)
                  if (vPruhu(u.do_) - vPruhu(u.od) > 0.5)
                    Positioned(
                      left: vPruhu(u.od),
                      width: vPruhu(u.do_) - vPruhu(u.od),
                      top: 0,
                      bottom: 0,
                      child: CustomPaint(
                        painter: u.predStartem
                            ? _Srafa(
                                barva: mimoPlan.sraf,
                                pozadi: mimoPlan.pozadi,
                              )
                            : _Srafa(barva: barvy.sraf),
                      ),
                    ),
                for (final h in s.hranice)
                  Positioned(
                    left: vPruhu(h) - 1,
                    width: 2,
                    top: 2,
                    bottom: 2,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: mimoPlan.hranice,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      if (cip != null)
        Positioned(
          left: cipVlevo ? null : vlevo + delka + 4,
          right: cipVlevo ? sirka - vlevo + 4 : null,
          top: 0,
          bottom: 0,
          child: Center(
            child: _CipPruhu(
              key: Key('osa-zakazky-cip-${r.ukon.id}'),
              text: cip.text,
              uroven: cip.uroven,
            ),
          ),
        ),
    ];
  }
}

/// Stav, název a hodiny úkonu vlevo od osy.
class _NazevUkonuOsy extends StatelessWidget {
  const _NazevUkonuOsy({required this.radek});

  final RadekOsyZakazky radek;

  @override
  Widget build(BuildContext context) {
    final barvy = _barvyPruhu(context, radek.stav);
    final palette = context.palette;
    final aw = radek.ukon.aw;
    return Padding(
      padding: const EdgeInsets.only(right: Insets.sm),
      child: Row(
        children: [
          if (radek.stav == StavPruhu.hotovo)
            Icon(Icons.check_rounded, size: 14, color: barvy.ikona)
          else
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: radek.stav == StavPruhu.probiha ? barvy.ikona : null,
                border: Border.all(color: barvy.ikona, width: 1.5),
              ),
            ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              radek.ukon.typ.nazev,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.metaSmall.copyWith(
                fontWeight: FontWeight.w700,
                color: radek.stav == StavPruhu.planovano
                    ? palette.text
                    : barvy.text,
              ),
            ),
          ),
          if (aw != null)
            Text(
              '${hodinyText(aw / awZaHodinu)} h',
              style: AppTextStyles.metaSmall.copyWith(
                fontSize: 10.5,
                color: context.isDarkMode
                    ? const Color(0xFF9AA7B5)
                    : const Color(0xFF5B6675),
              ),
            ),
        ],
      ),
    );
  }
}

/// Svislá čárkovaná čára - termín dokončení.
class _CarkovanaCara extends CustomPainter {
  const _CarkovanaCara({required this.barva});

  final Color barva;

  @override
  void paint(Canvas canvas, Size size) {
    final cara = Paint()
      ..color = barva
      ..strokeWidth = size.width;
    final x = size.width / 2;
    for (var y = 0.0; y < size.height; y += 6) {
      canvas.drawLine(
        Offset(x, y),
        Offset(x, math.min(y + 3, size.height)),
        cara,
      );
    }
  }

  @override
  bool shouldRepaint(_CarkovanaCara old) => old.barva != barva;
}

/// Co které barvy a čáry na ose znamenají.
class _LegendaOsy extends StatelessWidget {
  const _LegendaOsy();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final styl = AppTextStyles.metaSmall.copyWith(color: palette.text);
    Widget polozka(Widget vzorek, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        vzorek,
        const SizedBox(width: Insets.xs),
        Text(text, style: styl),
      ],
    );
    Widget pruh(StavPruhu stav, {bool sraf = false}) {
      final b = _barvyPruhu(context, stav);
      return Container(
        width: 20,
        height: 11,
        decoration: BoxDecoration(
          color: b.pozadi,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: b.okraj),
        ),
        child: sraf
            ? ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: CustomPaint(painter: _Srafa(barva: b.sraf)),
              )
            : null,
      );
    }

    return Wrap(
      spacing: Insets.md,
      runSpacing: Insets.xs,
      children: [
        polozka(pruh(StavPruhu.planovano), 'Plánováno'),
        polozka(pruh(StavPruhu.probiha), 'Probíhá'),
        polozka(pruh(StavPruhu.hotovo), 'Hotovo'),
        polozka(pruh(StavPruhu.probiha, sraf: true), 'Mimo plán'),
        polozka(
          const SizedBox(
            width: 2,
            height: 13,
            child: CustomPaint(
              painter: _CarkovanaCara(barva: Color(0xFFE8A93A)),
            ),
          ),
          'Termín dokončení',
        ),
        polozka(Container(width: 1.5, height: 13, color: palette.text), 'Teď'),
      ],
    );
  }
}

/// Buňka zakázky s ikonou časové osy vpravo. Ve Standardní a Podrobné má
/// ikona své místo; v Kompaktní (Jan: zachovat kompaktnost) nezabírá nic -
/// ukáže se jen při najetí myší přes kraj buňky a na dotykovém displeji
/// osu otevře podržení buňky.
class _BunkaSOsou extends StatefulWidget {
  const _BunkaSOsou({
    required this.zakazkaId,
    required this.kompaktni,
    required this.onOsa,
    required this.child,
  });

  final String zakazkaId;
  final bool kompaktni;

  /// `null` = zakázka nemá plán, osa není.
  final VoidCallback? onOsa;
  final Widget child;

  @override
  State<_BunkaSOsou> createState() => _BunkaSOsouState();
}

class _BunkaSOsouState extends State<_BunkaSOsou> {
  var _mys = false;

  @override
  Widget build(BuildContext context) {
    final onOsa = widget.onOsa;
    if (onOsa == null) return widget.child;
    final palette = context.palette;
    final videt = !widget.kompaktni || _mys;
    return MouseRegion(
      onEnter: (_) => setState(() => _mys = true),
      onExit: (_) => setState(() => _mys = false),
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(right: widget.kompaktni ? 0 : 36),
            child: widget.child,
          ),
          if (videt)
            Positioned(
              right: 4,
              top: 0,
              bottom: 0,
              child: Center(
                child: Material(
                  color: widget.kompaktni
                      ? palette.background
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                  child: IconButton(
                    key: Key('plan-osa-${widget.zakazkaId}'),
                    tooltip: 'Časová osa zakázky',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                    padding: EdgeInsets.zero,
                    iconSize: 18,
                    color: palette.muted,
                    icon: const Icon(Icons.view_timeline_outlined),
                    onPressed: onOsa,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
