import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';
import '../controllers/foceni_controller.dart';

/// Mřížka náhledů - po třech, na širokém displeji víc vedle sebe.
class MrizkaSnimku extends StatelessWidget {
  const MrizkaSnimku({super.key, required this.dlazdice});

  final List<Widget> dlazdice;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final sirka = constraints.crossAxisExtent;
      return SliverGrid.count(
        crossAxisCount: sirka < 520 ? 3 : (sirka / 150).floor(),
        mainAxisSpacing: Insets.sm,
        crossAxisSpacing: Insets.sm,
        children: dlazdice,
      );
    },
  );
}

/// Náhled snímku. Při kontrole s křížkem na smazání, při nahrávání se
/// značkou, jestli už je na serveru.
class DlazdiceSnimku extends StatelessWidget {
  const DlazdiceSnimku({
    super.key,
    required this.jpeg,
    required this.popis,
    this.onTap,
    this.onSmazat,
    this.stav,
  });

  final Uint8List jpeg;

  /// „Fotka 2 z 6" - pro čtečku displeje.
  final String popis;
  final VoidCallback? onTap;
  final VoidCallback? onSmazat;
  final StavSnimku? stav;

  @override
  Widget build(BuildContext context) {
    final obrazek = ClipRRect(
      borderRadius: BorderRadius.circular(Radii.input),
      child: ColoredBox(
        color: context.palette.plate,
        child: Image.memory(
          jpeg,
          excludeFromSemantics: true,
          fit: BoxFit.cover,
          // Náhled se dekóduje zmenšený - fotka z telefonu má i deset
          // megapixelů a v plné velikosti by ukrojila z paměti.
          cacheWidth: 320,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) =>
              Icon(Icons.broken_image_outlined, color: context.palette.muted),
        ),
      ),
    );
    final (popisStavu, ikona, barva) = switch (stav) {
      null => (null, null, null),
      StavSnimku.ceka => ('čeká', null, null),
      StavSnimku.nahravaSe => (
        'nahrává se',
        Icons.arrow_upward_rounded,
        AppColors.repairBlue,
      ),
      StavSnimku.naServeru => (
        'na serveru',
        Icons.check_rounded,
        AppColors.readyGreen,
      ),
      StavSnimku.nenahrano => (
        'nenahráno',
        Icons.priority_high_rounded,
        const Color(0xFFD40304),
      ),
    };

    return Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          image: true,
          button: onTap != null,
          label: popisStavu == null ? popis : '$popis, $popisStavu',
          child: GestureDetector(
            onTap: onTap,
            child: Opacity(
              opacity: stav == StavSnimku.ceka ? 0.45 : 1,
              child: obrazek,
            ),
          ),
        ),
        if (stav == StavSnimku.nahravaSe)
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radii.input),
                border: Border.all(color: AppColors.repairBlue, width: 3),
              ),
            ),
          ),
        if (ikona != null)
          Positioned(
            top: Insets.xxs,
            right: Insets.xxs,
            child: ExcludeSemantics(
              child: _Kolecko(ikona: ikona, barva: barva!),
            ),
          ),
        if (onSmazat != null)
          Positioned(
            top: 0,
            right: 0,
            child: Semantics(
              button: true,
              label: 'Smazat: $popis',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onSmazat,
                child: const SizedBox(
                  width: 44,
                  height: 44,
                  child: Align(
                    alignment: Alignment(0.5, -0.5),
                    child: _Kolecko(
                      ikona: Icons.close_rounded,
                      barva: Color(0xE604121F),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Kolecko extends StatelessWidget {
  const _Kolecko({required this.ikona, required this.barva});

  final IconData ikona;
  final Color barva;

  @override
  Widget build(BuildContext context) => Container(
    width: 26,
    height: 26,
    decoration: BoxDecoration(
      color: barva,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white70),
    ),
    child: Icon(ikona, size: 16, color: Colors.white),
  );
}

/// „Fotka smazána" a Vrátit - dokud to jde.
class PruhVraceni extends StatelessWidget {
  const PruhVraceni({super.key, required this.onVratit});

  final VoidCallback onVratit;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      Insets.base,
      0,
      Insets.base,
      Insets.base,
    ),
    child: Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(Radii.button),
        ),
        child: Row(
          children: [
            const SizedBox(width: Insets.xl),
            Expanded(
              child: Text(
                'Fotka smazána',
                style: AppTextStyles.noteText.copyWith(color: Colors.white),
              ),
            ),
            TextButton(
              key: const Key('foceni-vratit'),
              onPressed: onVratit,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accent,
                textStyle: AppTextStyles.buttonLabel,
                minimumSize: const Size(48, 48),
              ),
              child: const Text('Vrátit'),
            ),
          ],
        ),
      ),
    ),
  );
}
