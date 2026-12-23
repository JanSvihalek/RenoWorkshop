part of 'plan_screen.dart';

/// Jak se časová osa zakázky ukáže: panel vpravo (tablet, PC), spodní list
/// (telefon na výšku) a užší panel vpravo bez ztmavení (telefon na šířku -
/// plánovač zůstane vidět i se zvýrazněným řádkem).
enum _VariantaOsy { panel, list, bocni }

/// Otevře časovou osu zakázky (návrh 15. 12. 2026): panel vpravo, na
/// telefonu na výšku spodní list, na šířku panel 548 px - všechny úkony
/// zakázky na jedné ose, i když se táhne přes víc týdnů. Jen pro čtení;
/// klepnutí na pruh otevře okno úkonu jako v plánovači. Stejně jako web
/// (OsaZakazky.tsx). Po dobu otevření je zakázka v [osaOtevrenaProvider].
Future<void> otevritOsuZakazky(
  BuildContext context, {
  required String zakazkaId,
  required ValueChanged<String> onOpenOrder,
}) async {
  final telefon = _telefon(context);
  final otevrena = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(osaOtevrenaProvider.notifier);
  otevrena.state = zakazkaId;
  try {
    if (telefon == _Telefon.naVysku) {
      final vyska = MediaQuery.sizeOf(context).height - 52;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        barrierColor: const Color(0x730E1B2C),
        backgroundColor: context.palette.card,
        constraints: BoxConstraints(maxHeight: vyska),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        clipBehavior: Clip.antiAlias,
        builder: (listContext) => SizedBox(
          height: vyska,
          child: _OsaZakazkyPanel(
            zakazkaId: zakazkaId,
            varianta: _VariantaOsy.list,
            onOpenOrder: (id) {
              Navigator.of(listContext).pop();
              onOpenOrder(id);
            },
          ),
        ),
      );
      return;
    }
    final bocni = telefon == _Telefon.naSirku;
    final siroky = MediaQuery.sizeOf(context).width >= 700;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Zavřít',
      barrierColor: bocni ? Colors.transparent : const Color(0x4004121F),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, _, _) => Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: bocni
              ? math.min(548, MediaQuery.sizeOf(dialogContext).width)
              : siroky
              ? 600
              : double.infinity,
          height: double.infinity,
          child: _OsaZakazkyPanel(
            zakazkaId: zakazkaId,
            varianta: bocni ? _VariantaOsy.bocni : _VariantaOsy.panel,
            onOpenOrder: (id) {
              Navigator.of(dialogContext).pop();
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
  } finally {
    if (otevrena.state == zakazkaId) otevrena.state = null;
  }
}

/// Rozsah osy krátce: „1.–21. 12.“, přes měsíce „28. 11. – 21. 12.“.
String _rozsahOsy(OsaZakazky osa, DateTime ted) {
  final od = osa.od;
  final doVcetne = DateTime(osa.do_.year, osa.do_.month, osa.do_.day - 1);
  if (od.year == doVcetne.year && od.month == doVcetne.month) {
    return '${od.day}.–${denMesicRok(doVcetne, ted)}';
  }
  return '${denMesicRok(od, ted)} – ${denMesicRok(doVcetne, ted)}';
}

/// Počty úkonů: „2 hotovo · 1 běží · 3 čeká“.
List<String> _poctyOsy(OsaZakazky osa) {
  final (:hotovo, :bezi, :ceka) = osa.pocty;
  return [
    if (hotovo > 0) '$hotovo hotovo',
    if (bezi > 0) '$bezi běží',
    if (ceka > 0) '$ceka čeká',
  ];
}

/// Den v jiném roce s rokem - termín zadaný o rok vedle je vidět hned.
String _denOsy(DateTime d, DateTime ted) =>
    d.year == ted.year ? denSNazvem(d) : '${denSNazvem(d)} ${d.year}';

class _OsaZakazkyPanel extends ConsumerWidget {
  const _OsaZakazkyPanel({
    required this.zakazkaId,
    required this.onOpenOrder,
    this.varianta = _VariantaOsy.panel,
  });

  final String zakazkaId;
  final ValueChanged<String> onOpenOrder;
  final _VariantaOsy varianta;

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
    final bezPlanu = Text(
      'Zakázka zatím nemá plán.',
      style: AppTextStyles.cardBody.copyWith(color: palette.muted),
    );
    final zavrit = IconButton(
      key: const Key('osa-zakazky-zavrit'),
      tooltip: 'Zavřít',
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
      icon: const Icon(Icons.close_rounded),
      onPressed: () => Navigator.of(context).pop(),
    );
    final tucne = AppTextStyles.cardBody.copyWith(
      fontWeight: FontWeight.w700,
      color: palette.text,
    );
    final tlumene = AppTextStyles.metaSmall.copyWith(color: palette.muted);

    switch (varianta) {
      case _VariantaOsy.list:
        final poradce = polozka?.zakazka?.serviceAdvisorName ?? '';
        return Material(
          key: const Key('osa-zakazky'),
          color: palette.card,
          child: SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 8),
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.hairline2,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 6, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Časová osa zakázky', style: tlumene),
                              const SizedBox(height: 6),
                              if (polozka != null && polozka.spz.isNotEmpty)
                                SpzRamecek(
                                  licensePlate: polozka.spz,
                                  maly: true,
                                ),
                              if (polozka != null &&
                                  polozka.model.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(polozka.model, style: tucne),
                              ],
                              const SizedBox(height: 2),
                              Text(
                                [
                                  'Zakázka $zakazkaId',
                                  if (poradce.isNotEmpty) poradce,
                                  if (kod != null) 'kód laku $kod',
                                ].join(' · '),
                                style: tlumene,
                              ),
                            ],
                          ),
                        ),
                      ),
                      zavrit,
                    ],
                  ),
                ),
                const SizedBox(height: Insets.md),
                Expanded(
                  child: osa == null || polozka == null
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: bezPlanu,
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          children: [
                            _SouhrnOsy(osa: osa, ted: ted, kompaktni: true),
                            const SizedBox(height: Insets.base),
                            _OsaUkonu(
                              polozka: polozka,
                              osa: osa,
                              ted: ted,
                              dvouradkove: true,
                            ),
                          ],
                        ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: palette.hairline)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _LegendaOsy(kratka: true),
                      if (detail) ...[
                        const SizedBox(height: Insets.md),
                        SizedBox(
                          height: 44,
                          child: OutlinedButton(
                            key: const Key('osa-zakazky-detail'),
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  Radii.button,
                                ),
                              ),
                            ),
                            onPressed: () => onOpenOrder(zakazkaId),
                            child: const Text('Otevřít detail zakázky'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      case _VariantaOsy.bocni:
        final rezerva = osa?.rezerva;
        return Material(
          key: const Key('osa-zakazky'),
          color: palette.card,
          elevation: 8,
          shadowColor: const Color(0x400E1B2C),
          child: SafeArea(
            left: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 4, 2),
                  child: Row(
                    children: [
                      if (polozka != null && polozka.spz.isNotEmpty) ...[
                        SpzRamecek(licensePlate: polozka.spz, maly: true),
                        const SizedBox(width: Insets.md),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (polozka != null && polozka.model.isNotEmpty)
                              Text(
                                polozka.model,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tucne,
                              ),
                            Text(
                              [
                                'Zakázka $zakazkaId',
                                if (kod != null) 'kód laku $kod',
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tlumene,
                            ),
                          ],
                        ),
                      ),
                      if (detail)
                        TextButton(
                          key: const Key('osa-zakazky-detail'),
                          onPressed: () => onOpenOrder(zakazkaId),
                          child: const Text('Detail zakázky'),
                        ),
                      zavrit,
                    ],
                  ),
                ),
                if (osa != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                    child: Text.rich(
                      key: const Key('osa-zakazky-souhrn'),
                      TextSpan(
                        children: [
                          TextSpan(
                            text: osa.termin == null
                                ? 'Termín nezadán'
                                : 'Termín ${_denOsy(osa.termin!, ted)}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(
                            text:
                                ' · plán končí ${_denOsy(osa.konecPlanu, ted)}',
                          ),
                          if (rezerva != null)
                            TextSpan(
                              text: ', ${textRezervy(rezerva)}',
                              style: rezerva < 0
                                  ? TextStyle(
                                      color: context.isDarkMode
                                          ? const Color(0xFFFFB4AB)
                                          : const Color(0xFFB42318),
                                      fontWeight: FontWeight.w700,
                                    )
                                  : null,
                            ),
                          for (final p in _poctyOsy(osa))
                            TextSpan(text: ' · $p'),
                        ],
                      ),
                      maxLines: 2,
                      style: AppTextStyles.metaSmall.copyWith(
                        color: palette.text,
                      ),
                    ),
                  ),
                Divider(color: palette.hairline, height: 1),
                Expanded(
                  child: osa == null || polozka == null
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: bezPlanu,
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                          children: [
                            _OsaUkonu(
                              polozka: polozka,
                              osa: osa,
                              ted: ted,
                              sirkaNazvu: 136,
                            ),
                            const SizedBox(height: Insets.md),
                            const _LegendaOsy(),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      case _VariantaOsy.panel:
        break;
    }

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
                        Text('Časová osa zakázky', style: tlumene),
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
                                  child: Text(polozka.spz, style: tucne),
                                ),
                              if (polozka.model.isNotEmpty)
                                Text(polozka.model, style: tucne),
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
                          style: tlumene,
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
                    ? bezPlanu
                    : ListView(
                        padding: const EdgeInsets.only(right: 8),
                        children: [
                          _SouhrnOsy(osa: osa, ted: ted),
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
                        '${denMesicRok(osa.od, ted)} – '
                        '${denMesicRok(DateTime(osa.do_.year, osa.do_.month, osa.do_.day - 1), ted)}',
                        style: tlumene,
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

/// Termín dokončení, konec plánu s rezervou a počty úkonů.
/// Na telefonu ([kompaktni]) dvě dlaždice a pod nimi řádek s počty
/// a rozsahem osy.
class _SouhrnOsy extends StatelessWidget {
  const _SouhrnOsy({
    required this.osa,
    required this.ted,
    this.kompaktni = false,
  });

  final OsaZakazky osa;
  final DateTime ted;
  final bool kompaktni;

  String _sNazvem(DateTime d) => _denOsy(d, ted);

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final rezerva = osa.rezerva;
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
    if (kompaktni) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: karta(
                    'Termín dokončení',
                    Text(
                      osa.termin == null ? 'nezadán' : _sNazvem(osa.termin!),
                      key: const Key('osa-zakazky-termin'),
                    ),
                  ),
                ),
                const SizedBox(width: Insets.sm),
                Expanded(
                  child: karta(
                    'Plán končí',
                    Column(
                      key: const Key('osa-zakazky-konec'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_sNazvem(osa.konecPlanu)),
                        if (rezerva != null)
                          Text(
                            textRezervy(rezerva),
                            style: AppTextStyles.metaSmall.copyWith(
                              fontWeight: FontWeight.w600,
                              color: rezerva < 0
                                  ? (context.isDarkMode
                                        ? const Color(0xFFFFB4AB)
                                        : const Color(0xFFB42318))
                                  : palette.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Insets.sm),
          Text(
            [..._poctyOsy(osa), 'osa ${_rozsahOsy(osa, ted)}'].join(' · '),
            key: const Key('osa-zakazky-pocty'),
            style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
          ),
        ],
      );
    }
    final karty = [
      karta(
        'Termín dokončení',
        Text(
          osa.termin == null ? 'nezadán' : _sNazvem(osa.termin!),
          key: const Key('osa-zakazky-termin'),
        ),
      ),
      karta(
        'Plán končí',
        Text.rich(
          key: const Key('osa-zakazky-konec'),
          TextSpan(
            text: _sNazvem(osa.konecPlanu),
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
        Text(_poctyOsy(osa).join(' · '), key: const Key('osa-zakazky-pocty')),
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

/// Záhlaví s popisky dnů, teď a termínem; pod ním řádek za každý úkon.
/// Hustota mřížky podle šířky dne ([mrizkaOsy]); den užší než 6 px - osa
/// se posouvá do stran (úkony vlevo stojí) a po otevření stojí na teď.
///
/// [dvouradkove] (telefon na výšku): úkon na dva řádky - název, hodiny
/// a štítek nahoře, pruh přes celou šířku pod ním; teď a termín přes
/// všechny úkony. [sirkaNazvu] - pevný sloupec názvů (telefon na šířku).
class _OsaUkonu extends ConsumerStatefulWidget {
  const _OsaUkonu({
    required this.polozka,
    required this.osa,
    required this.ted,
    this.dvouradkove = false,
    this.sirkaNazvu,
  });

  final PolozkaPlanu polozka;
  final OsaZakazky osa;
  final DateTime ted;
  final bool dvouradkove;
  final double? sirkaNazvu;

  @override
  ConsumerState<_OsaUkonu> createState() => _OsaUkonuState();
}

class _OsaUkonuState extends ConsumerState<_OsaUkonu> {
  final _posun = ScrollController();
  var _posunuto = false;

  PolozkaPlanu get polozka => widget.polozka;

  @override
  void dispose() {
    _posun.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final osa = widget.osa;
    final ted = widget.ted;
    final smi = ref.watch(smiPlanovatProvider(polozka.pobockaKod));
    final dny = osa.dny;
    final tedNaOse = !ted.isBefore(osa.od) && ted.isBefore(osa.do_);
    final termin = osa.termin;
    final konecTerminu = termin != null && osa.terminNaOse
        ? DateTime(termin.year, termin.month, termin.day + 1)
        : null;
    final tmava = context.isDarkMode;
    final linkaSlaba = tmava
        ? const Color(0x0DFFFFFF)
        : const Color(0xFFEEF0F3);
    final linkaSilna = tmava
        ? const Color(0x1FFFFFFF)
        : const Color(0xFFDDE2E8);
    // Termín na telefonu sytější jantarová (návrh 15. 12. 2026).
    final barvaTerminu = widget.dvouradkove
        ? const Color(0xFFC27A00)
        : const Color(0xFFE8A93A);
    return LayoutBuilder(
      builder: (context, c) {
        final nazvy = widget.dvouradkove
            ? 0.0
            : widget.sirkaNazvu ?? (c.maxWidth < 420 ? 110.0 : 150.0);
        final misto = c.maxWidth - nazvy;
        final mrizka = mrizkaOsy(dny, misto);
        final sirka = mrizka.posuvna ? dny.length * mrizka.pxDen : misto;
        final sirkaDne = sirka / dny.length;
        double x(DateTime t) => osa.podil(t) * sirka;

        // Posuvná osa po otevření stojí na teď.
        if (mrizka.posuvna && !_posunuto) {
          _posunuto = true;
          if (tedNaOse) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!_posun.hasClients) return;
              _posun.jumpTo(
                (x(ted) - misto / 2).clamp(
                  0.0,
                  _posun.position.maxScrollExtent,
                ),
              );
            });
          }
        }

        // Mřížka, víkendy a čáry teď / termín přes celý řádek.
        List<Widget> pozadi() => [
          if (mrizka.vikendy)
            for (final (i, d) in dny.indexed)
              if (jeVikend(d))
                Positioned(
                  left: i * sirkaDne,
                  width: sirkaDne,
                  top: 0,
                  bottom: 0,
                  child: ColoredBox(color: palette.background),
                ),
          for (final l in mrizka.linky)
            Positioned(
              left: l.i * sirkaDne,
              width: 1,
              top: 0,
              bottom: 0,
              child: ColoredBox(color: l.silna ? linkaSilna : linkaSlaba),
            ),
          if (konecTerminu != null)
            Positioned(
              left: x(konecTerminu) - 0.75,
              width: 1.5,
              top: 0,
              bottom: 0,
              child: CustomPaint(painter: _CarkovanaCara(barva: barvaTerminu)),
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

        Widget stitek(String text, {required bool termin}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: termin ? palette.card : palette.text,
            border: termin ? Border.all(color: barvaTerminu) : null,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            text,
            style: AppTextStyles.metaSmall.copyWith(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: termin ? const Color(0xFFB8740A) : palette.card,
            ),
          ),
        );
        final popisek = AppTextStyles.metaSmall.copyWith(
          fontSize: 11,
          color: palette.muted,
        );
        final okrajHlavicky = BoxDecoration(
          border: Border.symmetric(
            horizontal: BorderSide(color: palette.hairline),
          ),
        );
        final okrajRadku = BoxDecoration(
          border: Border(bottom: BorderSide(color: palette.hairline)),
        );

        final hlavickaCasu = Container(
          height: 48,
          width: sirka,
          decoration: okrajHlavicky,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final p in mrizka.popisky)
                if (p.denni)
                  Positioned(
                    left: p.i * sirkaDne,
                    width: sirkaDne,
                    top: 4,
                    child: Column(
                      children: [
                        for (final cast in p.text.split(' '))
                          Text(
                            cast,
                            style: popisek.copyWith(
                              fontSize: 10.5,
                              height: 1.15,
                            ),
                          ),
                      ],
                    ),
                  )
                else
                  Positioned(
                    left: p.i * sirkaDne,
                    top: 4,
                    child: Container(
                      padding: const EdgeInsets.only(left: 3),
                      decoration: BoxDecoration(
                        border: Border(left: BorderSide(color: linkaSilna)),
                      ),
                      child: Text(p.text, style: popisek),
                    ),
                  ),
              // Teď na střed čáry, termín končí na čáře.
              if (konecTerminu != null)
                Positioned(
                  right: math.max(0, sirka - x(konecTerminu)),
                  bottom: 3,
                  child: stitek(
                    'termín ${denMesicRok(termin!, ted)}',
                    termin: true,
                  ),
                ),
              // Termín daleko po úkonech jen štítkem na pravém kraji;
              // daleko před nimi jen v souhrnu (vlevo by se tloukl s teď).
              if (termin != null &&
                  !osa.terminNaOse &&
                  !termin.isBefore(osa.do_))
                Positioned(
                  key: const Key('osa-zakazky-termin-mimo'),
                  right: 0,
                  bottom: 3,
                  child: stitek(
                    'termín ${denMesicRok(termin, ted)} →',
                    termin: true,
                  ),
                ),
              if (tedNaOse)
                Positioned(
                  left: math.max(0, x(ted) - 14),
                  bottom: 3,
                  child: stitek('teď', termin: false),
                ),
            ],
          ),
        );

        if (widget.dvouradkove) {
          return _dvaRadky(
            context,
            hlavickaCasu: hlavickaCasu,
            pozadi: pozadi(),
            x: x,
            sirka: sirka,
            misto: misto,
            posuvna: mrizka.posuvna,
            okrajRadku: okrajRadku,
            smi: smi,
          );
        }

        Widget cas = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            hlavickaCasu,
            for (final r in osa.radky)
              Container(
                height: 34,
                width: sirka,
                decoration: okrajRadku,
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    ...pozadi(),
                    ..._pruhOsy(context, ref, r, x, sirka, smi: smi),
                  ],
                ),
              ),
          ],
        );
        if (mrizka.posuvna) {
          cas = SingleChildScrollView(
            key: const Key('osa-zakazky-posun'),
            controller: _posun,
            scrollDirection: Axis.horizontal,
            child: cas,
          );
        }

        return Row(
          key: const Key('osa-zakazky-osa'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: nazvy,
              child: Column(
                children: [
                  Container(
                    height: 48,
                    decoration: okrajHlavicky,
                    alignment: Alignment.bottomLeft,
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      'Úkon',
                      style: AppTextStyles.metaSmall.copyWith(
                        color: palette.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  for (final r in osa.radky)
                    Container(
                      key: Key('osa-zakazky-radek-${r.ukon.id}'),
                      height: 34,
                      decoration: okrajRadku,
                      alignment: Alignment.centerLeft,
                      child: _NazevUkonuOsy(radek: r),
                    ),
                ],
              ),
            ),
            Expanded(child: cas),
          ],
        );
      },
    );
  }

  /// Telefon na výšku: nad každým pruhem řádek s názvem (při posouvání osy
  /// stojí), pruh přes celou šířku osy, čáry teď a termínu přes všechno.
  Widget _dvaRadky(
    BuildContext context, {
    required Widget hlavickaCasu,
    required List<Widget> pozadi,
    required double Function(DateTime) x,
    required double sirka,
    required double misto,
    required bool posuvna,
    required BoxDecoration okrajRadku,
    required bool smi,
  }) {
    const vyskaNazvu = 24.0;
    const vyskaPruhu = 26.0;
    Widget stoji(Widget child) => posuvna
        ? AnimatedBuilder(
            animation: _posun,
            builder: (context, child) => Transform.translate(
              offset: Offset(_posun.hasClients ? _posun.offset : 0, 0),
              child: child,
            ),
            child: child,
          )
        : child;
    Widget obsah = SizedBox(
      width: sirka,
      child: Stack(
        children: [
          Positioned(
            top: 48,
            left: 0,
            right: 0,
            bottom: 0,
            child: Stack(children: pozadi),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              hlavickaCasu,
              for (final r in widget.osa.radky)
                Container(
                  key: Key('osa-zakazky-radek-${r.ukon.id}'),
                  decoration: okrajRadku,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      stoji(
                        SizedBox(
                          width: misto,
                          height: vyskaNazvu,
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            child: _NazevUkonuOsy(radek: r, sCipem: true),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: sirka,
                        height: vyskaPruhu,
                        child: Stack(
                          clipBehavior: Clip.hardEdge,
                          children: _pruhOsy(
                            context,
                            ref,
                            r,
                            x,
                            sirka,
                            smi: smi,
                            sCipem: false,
                            nahore: 5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    if (posuvna) {
      obsah = SingleChildScrollView(
        key: const Key('osa-zakazky-posun'),
        controller: _posun,
        scrollDirection: Axis.horizontal,
        child: obsah,
      );
    }
    return KeyedSubtree(key: const Key('osa-zakazky-osa'), child: obsah);
  }

  /// Pruh úkonu bez textu - šrafy, rysky, štítek vedle.
  List<Widget> _pruhOsy(
    BuildContext context,
    WidgetRef ref,
    RadekOsyZakazky r,
    double Function(DateTime) x,
    double sirka, {
    required bool smi,
    bool sCipem = true,
    double nahore = 9,
  }) {
    final s = r.skutecnost;
    final barvy = _barvyPruhu(context, r.stav);
    final mimoPlan = _barvyMimoPlan(context);
    final vlevo = x(s.zacatek);
    final delka = math.max(x(s.konec) - vlevo, 6.0);
    double vPruhu(DateTime t) => (x(t) - vlevo).clamp(0.0, delka);
    final cip = sCipem ? s.cip : null;
    // Štítek za pruhem, u pravého kraje osy před ním.
    final cipVlevo = vlevo + delka > sirka * 0.7;
    return [
      Positioned(
        left: vlevo,
        width: delka,
        top: nahore,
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
  const _NazevUkonuOsy({required this.radek, this.sCipem = false});

  final RadekOsyZakazky radek;

  /// Štítek úkonu vpravo v řádku (telefon na výšku - pruh je pod ním).
  final bool sCipem;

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
          if (sCipem && radek.skutecnost.cip != null) ...[
            const SizedBox(width: 6),
            _CipPruhu(
              key: Key('osa-zakazky-cip-${radek.ukon.id}'),
              text: radek.skutecnost.cip!.text,
              uroven: radek.skutecnost.cip!.uroven,
            ),
          ],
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
/// [kratka] - jen Mimo plán, Termín a Teď (telefon na výšku, stavy
/// úkonů jsou vidět u názvů).
class _LegendaOsy extends StatelessWidget {
  const _LegendaOsy({this.kratka = false});

  final bool kratka;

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
        if (!kratka) ...[
          polozka(pruh(StavPruhu.planovano), 'Plánováno'),
          polozka(pruh(StavPruhu.probiha), 'Probíhá'),
          polozka(pruh(StavPruhu.hotovo), 'Hotovo'),
        ],
        polozka(pruh(StavPruhu.probiha, sraf: true), 'Mimo plán'),
        polozka(
          SizedBox(
            width: 2,
            height: 13,
            child: CustomPaint(
              painter: _CarkovanaCara(
                barva: kratka
                    ? const Color(0xFFC27A00)
                    : const Color(0xFFE8A93A),
              ),
            ),
          ),
          kratka ? 'Termín' : 'Termín dokončení',
        ),
        polozka(Container(width: 1.5, height: 13, color: palette.text), 'Teď'),
      ],
    );
  }
}

/// Ikona časové osy: tři posunuté vodorovné čárky (jako na webu, Ikona
/// „osa“) - úkony zakázky po sobě.
class _IkonaOsy extends CustomPainter {
  const _IkonaOsy(this.barva);

  final Color barva;

  @override
  void paint(Canvas canvas, Size size) {
    final m = size.width / 24;
    final stetec = Paint()..color = barva;
    for (final (x, y, w) in const [
      (3.0, 5.0, 10.0),
      (8.0, 10.5, 11.0),
      (14.0, 16.0, 7.0),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x * m, y * m, w * m, 3 * m),
          Radius.circular(1.5 * m),
        ),
        stetec,
      );
    }
  }

  @override
  bool shouldRepaint(_IkonaOsy old) => old.barva != barva;
}

/// Buňka zakázky s ikonou časové osy vpravo. Ve Standardní a Podrobné je
/// ikona vidět stále, v Kompaktní jen pod myší; bez myši (tablet,
/// telefon) i v Kompaktní stále a s místem vedle textu - jako na webu
/// (`@media (hover: none)`). Na dotyk jde osa otevřít i podržením buňky.
/// Otevřená osa: ikona modrá s bílými čárkami. Na telefonu větší (36 px)
/// u prvního řádku buňky.
class _BunkaSOsou extends ConsumerStatefulWidget {
  const _BunkaSOsou({
    required this.zakazkaId,
    required this.kompaktni,
    required this.onOsa,
    required this.child,
    this.naTelefonu = false,
    this.naVysku = false,
  });

  final String zakazkaId;
  final bool kompaktni;
  final bool naTelefonu;

  /// Telefon na výšku: ikona 36 px i v Kompaktní, místo pro ni drží jen
  /// první řádek buňky.
  final bool naVysku;

  /// `null` = zakázka nemá plán, osa není.
  final VoidCallback? onOsa;
  final Widget child;

  @override
  ConsumerState<_BunkaSOsou> createState() => _BunkaSOsouState();
}

class _BunkaSOsouState extends ConsumerState<_BunkaSOsou> {
  var _mys = false;

  @override
  Widget build(BuildContext context) {
    final onOsa = widget.onOsa;
    if (onOsa == null) return widget.child;
    final palette = context.palette;
    final otevrena = ref.watch(osaOtevrenaProvider) == widget.zakazkaId;
    // Bez myši by ikona v Kompaktní nebyla k nalezení.
    final kompaktni =
        widget.kompaktni &&
        RendererBinding.instance.mouseTracker.mouseIsConnected;
    final videt = !kompaktni || _mys || otevrena;
    final velka = widget.naTelefonu && !widget.kompaktni;
    final rozmer = velka || widget.naVysku ? 36.0 : 28.0;
    const modra = Color(0xFF1F6FD1);
    final tlacitko = Material(
      color: otevrena
          ? modra
          : kompaktni
          ? palette.background
          : Colors.transparent,
      borderRadius: BorderRadius.circular(velka ? 9 : 7),
      child: InkWell(
        key: Key('plan-osa-${widget.zakazkaId}'),
        borderRadius: BorderRadius.circular(velka ? 9 : 7),
        onTap: onOsa,
        child: Tooltip(
          message: 'Časová osa zakázky',
          child: SizedBox(
            width: rozmer,
            height: rozmer,
            child: Center(
              child: CustomPaint(
                size: Size.square(velka ? 20 : 18),
                painter: _IkonaOsy(otevrena ? Colors.white : palette.muted),
              ),
            ),
          ),
        ),
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _mys = true),
      onExit: (_) => setState(() => _mys = false),
      child: Stack(
        // Přes celou výšku řádku - text na střed a klepnout jde kamkoli.
        fit: StackFit.expand,
        children: [
          Padding(
            padding: EdgeInsets.only(
              right: kompaktni || widget.naVysku
                  ? 0
                  : velka
                  ? rozmer + 4
                  : rozmer + 8,
            ),
            child: widget.child,
          ),
          if (videt)
            if (velka)
              Positioned(right: 2, top: widget.naVysku ? 2 : 4, child: tlacitko)
            else
              Positioned(
                right: widget.naVysku ? 2 : 4,
                top: 0,
                bottom: 0,
                child: Center(child: tlacitko),
              ),
        ],
      ),
    );
  }
}
