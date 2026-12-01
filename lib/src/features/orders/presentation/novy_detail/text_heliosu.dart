import 'package:flutter/material.dart';

import '../../../../core/theme/app_typography.dart';
import '../../domain/helios_text.dart';
import 'barvy_noveho_detailu.dart';

/// Text závady z Heliosu v novém detailu: oddělovače jako čára, „Klíč:
/// hodnota“ s tučným klíčem, prázdné hodnoty skryté. Pod tím vždy „Celý text
/// z Heliosu“ s původním textem - kdyby rozbor něco pokazil. Na webu
/// `TextHeliosu` v zakazky/novyDetail/TextHeliosu.tsx.
class TextHeliosu extends StatefulWidget {
  const TextHeliosu({super.key, required this.text, required this.idZavady});

  final String text;
  final String idZavady;

  @override
  State<TextHeliosu> createState() => _TextHeliosuState();
}

class _TextHeliosuState extends State<TextHeliosu> {
  bool _cely = false;

  @override
  Widget build(BuildContext context) {
    final b = BarvyNovehoDetailu.of(context);
    final casti = rozeberTextHeliosu(widget.text);
    if (widget.text.trim().isEmpty) return const SizedBox.shrink();
    final styl = AppTextStyles.cardBody.copyWith(
      fontSize: 13.5,
      height: 1.45,
      color: b.textTerciarni,
    );

    return Column(
      key: Key('nd-text-heliosu-${widget.idZavady}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_cely || casti.isEmpty)
          SelectableText(widget.text.trim(), style: styl)
        else
          for (final cast in casti)
            switch (cast) {
              OddelovacHeliosu() => Divider(
                height: 16,
                thickness: 1,
                color: b.okrajKarty,
              ),
              ParHeliosu(:final klic, :final hodnota) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: SelectableText.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$klic: ',
                        style: TextStyle(
                          color: b.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      TextSpan(text: hodnota),
                    ],
                  ),
                  style: styl,
                ),
              ),
              OdstavecHeliosu(:final text) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: SelectableText(text, style: styl),
              ),
            },
        if (casti.isNotEmpty)
          TextButton(
            key: Key('nd-cely-text-${widget.idZavady}'),
            onPressed: () => setState(() => _cely = !_cely),
            style: TextButton.styleFrom(
              foregroundColor: b.primarniText,
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: EdgeInsets.zero,
              textStyle: AppTextStyles.metaSmall.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(_cely ? 'Zobrazit přehledně' : 'Celý text z Heliosu'),
          ),
      ],
    );
  }
}
