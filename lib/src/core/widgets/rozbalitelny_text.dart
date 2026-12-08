import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Kolik řádků dlouhého textu je vidět, než se sbalí. Stejně jako na webu
/// (`RADKY_SBALENE` v web/src/spolecne/DlouhyText.tsx).
const radkySbalenehoTextu = 4;

/// Text, který se po [maxRadku] řádcích sbalí a pod ním je „Zobrazit celé".
///
/// Závady a úkony z Heliosu mají někdy celé odstavce a řádek by se natáhl
/// přes půl obrazovky. Krátký text odkaz nemá - jestli se vejde, se měří
/// podle skutečné šířky, ne podle počtu znaků.
class RozbalitelnyText extends StatefulWidget {
  const RozbalitelnyText(
    this.text, {
    super.key,
    this.style,
    this.maxRadku = radkySbalenehoTextu,
  });

  final String text;
  final TextStyle? style;
  final int maxRadku;

  @override
  State<RozbalitelnyText> createState() => _RozbalitelnyTextState();
}

class _RozbalitelnyTextState extends State<RozbalitelnyText> {
  bool _rozbaleno = false;

  @override
  Widget build(BuildContext context) {
    final styl = DefaultTextStyle.of(context).style.merge(widget.style);
    return LayoutBuilder(
      builder: (context, constraints) {
        final mereni = TextPainter(
          text: TextSpan(text: widget.text, style: styl),
          maxLines: widget.maxRadku,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final dlouhy = mereni.didExceedMaxLines;
        mereni.dispose();

        if (!dlouhy) return SelectableText(widget.text, style: widget.style);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_rozbaleno)
              SelectableText(widget.text, style: widget.style)
            else
              Text(
                widget.text,
                style: widget.style,
                maxLines: widget.maxRadku,
                overflow: TextOverflow.ellipsis,
              ),
            InkWell(
              onTap: () => setState(() => _rozbaleno = !_rozbaleno),
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  _rozbaleno ? 'Sbalit' : 'Zobrazit celé',
                  style: AppTextStyles.metaSmall.copyWith(
                    color: AppColors.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
