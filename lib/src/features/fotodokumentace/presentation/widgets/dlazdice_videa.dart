import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';
import '../../../../core/widgets/prehravac_videa.dart';

/// Video mezi náhledy fotek: šedá plocha s ikonou přehrání a délkou. Obraz
/// z videa tu není - na serveru by ho musel vyrábět další program.
class DlazdiceVidea extends StatelessWidget {
  const DlazdiceVidea({super.key, required this.delka});

  /// `null`, když ji služba nezjistila.
  final Duration? delka;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      label: ['Video', if (delka case final d?) casVidea(d)].join(' '),
      excludeSemantics: true,
      child: ColoredBox(
        color: palette.plate,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Výš než uprostřed - na malém náhledu ji nesmí zakrýt délka.
            FractionallySizedBox(
              alignment: const Alignment(0, -0.3),
              widthFactor: 0.45,
              heightFactor: 0.45,
              child: FittedBox(
                child: Icon(Icons.videocam_rounded, color: palette.muted2),
              ),
            ),
            if (delka case final d?)
              Align(
                alignment: Alignment.bottomLeft,
                child: Container(
                  margin: const EdgeInsets.all(Insets.xxs),
                  padding: const EdgeInsets.symmetric(horizontal: Insets.xs),
                  height: 20,
                  decoration: BoxDecoration(
                    color: const Color(0xE604121F),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        const Icon(
                          Icons.play_arrow_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                        Text(
                          casVidea(d),
                          style: AppTextStyles.metaSmall.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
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
