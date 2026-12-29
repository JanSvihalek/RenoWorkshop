import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';
import '../../domain/entities/fotka.dart';
import '../controllers/foceni_controller.dart';
import 'foceni_snimky.dart';

/// Světlá (podle vzhledu) část focení: kontrola, nahrávání a výsledek. Na
/// telefonu celá obrazovka, na tabletu panel vlevo vedle fotoaparátu.
class PanelFoceni extends StatelessWidget {
  const PanelFoceni({
    super.key,
    required this.nadpis,
    required this.popis,
    required this.slivers,
    required this.tlacitka,
    this.vlevo,
    this.nadTlacitky,
    this.posun,
    this.tlacitkaVRadku = false,
  });

  final String nadpis;
  final String popis;

  /// Křížek nebo šipka zpět.
  final Widget? vlevo;
  final List<Widget> slivers;
  final Widget? nadTlacitky;

  /// Prázdné = bez lišty dole (natáčí se video).
  final List<Widget> tlacitka;
  final ScrollController? posun;

  /// Telefon naležato - tlačítka pod sebou by zabrala půl displeje.
  final bool tlacitkaVRadku;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: palette.card,
              border: Border(bottom: BorderSide(color: palette.hairline2)),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  vlevo == null ? Insets.xl : Insets.xs,
                  Insets.sm,
                  Insets.xl,
                  Insets.sm,
                ),
                child: Row(
                  children: [
                    if (vlevo != null) ...[
                      vlevo!,
                      const SizedBox(width: Insets.xs),
                    ],
                    Expanded(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                nadpis,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.sectionTitle.copyWith(
                                  color: palette.text,
                                ),
                              ),
                            ),
                            if (popis.isNotEmpty)
                              Text(
                                popis,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.meta.copyWith(
                                  color: palette.muted2,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              bottom: false,
              child: CustomScrollView(controller: posun, slivers: slivers),
            ),
          ),
          ?nadTlacitky,
          if (tlacitka.isNotEmpty)
            DecoratedBox(
              decoration: BoxDecoration(
                color: palette.card,
                border: Border(top: BorderSide(color: palette.hairline2)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Insets.xl,
                    vertical: Insets.base,
                  ),
                  child: tlacitkaVRadku
                      ? Row(
                          children: [
                            for (final (i, t) in tlacitka.indexed) ...[
                              if (i > 0) const SizedBox(width: Insets.sm),
                              Expanded(child: t),
                            ],
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, t) in tlacitka.indexed) ...[
                              if (i > 0) const SizedBox(height: Insets.sm),
                              t,
                            ],
                          ],
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

const _okraj = EdgeInsets.fromLTRB(Insets.xl, Insets.xl, Insets.xl, 0);

Widget _text(BuildContext context, String text, {bool tucne = false}) => Text(
  text,
  style: AppTextStyles.meta.copyWith(
    color: tucne ? context.palette.text : context.palette.muted2,
    fontWeight: tucne ? FontWeight.w600 : null,
    fontSize: tucne ? 14 : null,
    height: 1.4,
  ),
);

/// Odstavec v panelu.
Widget textPanelu(BuildContext context, String text) => SliverToBoxAdapter(
  child: Padding(
    padding: const EdgeInsets.all(Insets.xl),
    child: _text(context, text),
  ),
);

/// Počet a velikost nad mřížkou - na tabletu, kde je nadpis název části.
Widget souhrnPanelu(BuildContext context, String pocet, String kde) =>
    SliverToBoxAdapter(
      child: Padding(
        padding: _okraj,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [_text(context, pocet, tucne: true), _text(context, kde)],
        ),
      ),
    );

Widget mrizkaPanelu(List<Widget> dlazdice) => SliverPadding(
  padding: _okraj,
  sliver: MrizkaSnimku(dlazdice: dlazdice),
);

Widget _davka(StavFoceni stav) => mrizkaPanelu([
  for (final (i, s) in stav.davka.indexed)
    DlazdiceSnimku(
      key: ValueKey('davka-${s.klic}'),
      snimek: s.snimek,
      popis: poradiSnimku(s.snimek, i, stav.davka.length),
      stav: s.stav,
    ),
]);

/// Průběh: „Na serveru 3 z 6", procenta a stav každého snímku.
List<Widget> obsahNahravani(BuildContext context, StavFoceni stav) => [
  SliverToBoxAdapter(
    child: Padding(
      padding: _okraj,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: _text(
                    context,
                    'Na serveru ${stav.naServeru} z ${stav.davka.length}',
                    tucne: true,
                  ),
                ),
              ),
              _text(context, '${(stav.podil * 100).floor()} %'),
            ],
          ),
          const SizedBox(height: Insets.sm),
          ExcludeSemantics(
            child: LinearProgressIndicator(
              key: const Key('foceni-prubeh'),
              value: stav.podil,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
              color: AppColors.repairBlue,
              backgroundColor: context.palette.plate,
            ),
          ),
        ],
      ),
    ),
  ),
  _davka(stav),
  textPanelu(context, 'Nechte aplikaci otevřenou, dokud se vše nenahraje.'),
];

/// Něco na server nedorazilo - kolik a proč.
List<Widget> obsahNedokonceno(
  BuildContext context,
  StavFoceni stav, {
  required String vZarizeni,
}) {
  final chyba = stav.chyba;
  final duvod = chyba == null || chyba.bezSpojeni
      ? 'Vypadlo připojení.'
      : chyba.zprava;
  final cervena = AppColors.odhlasit(context);
  return [
    SliverToBoxAdapter(
      child: Padding(
        padding: _okraj,
        child: Semantics(
          liveRegion: true,
          child: Container(
            key: const Key('foceni-chyba'),
            padding: const EdgeInsets.all(Insets.lg),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(Radii.button),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Na serveru ${stav.naServeru} z ${stav.davka.length}',
                  style: AppTextStyles.sectionTitle.copyWith(color: cervena),
                ),
                const SizedBox(height: Insets.xxs),
                Text(
                  '$duvod Co se nenahrálo, zůstalo v $vZarizeni.',
                  style: AppTextStyles.cardBody.copyWith(
                    color: context.palette.text,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    _davka(stav),
    const SliverToBoxAdapter(child: SizedBox(height: Insets.xl)),
  ];
}

List<Widget> obsahHotovo(
  BuildContext context,
  StavFoceni stav, {
  required KategorieFotky kategorie,
  required String zakazka,
}) => [
  SliverFillRemaining(
    hasScrollBody: false,
    child: Padding(
      padding: const EdgeInsets.all(Insets.xl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const ExcludeSemantics(
            child: CircleAvatar(
              radius: 32,
              backgroundColor: AppColors.readyGreen,
              child: Icon(Icons.check_rounded, size: 36, color: Colors.white),
            ),
          ),
          const SizedBox(height: Insets.xl),
          Semantics(
            liveRegion: true,
            child: Text(
              'Vše je na serveru',
              textAlign: TextAlign.center,
              style: AppTextStyles.appBarTitle(
                isIOS: false,
              ).copyWith(color: context.palette.text),
            ),
          ),
          const SizedBox(height: Insets.sm),
          Text(
            '${stav.popisDavky} · ${kategorie.kratkyNazev}\n'
            'Zakázka $zakazka',
            textAlign: TextAlign.center,
            style: AppTextStyles.noteText.copyWith(
              color: context.palette.muted2,
            ),
          ),
        ],
      ),
    ),
  ),
];
