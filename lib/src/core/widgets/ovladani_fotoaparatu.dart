import 'package:flutter/material.dart';

import '../theme/dimens.dart';

/// Ovládání ležící přímo na obrazu fotoaparátu. Společné pro focení vozu
/// i skener, ať vypadají stejně a tlačítka jsou na stejném místě.

/// Podklad ovládání - bílý text na něm má i nad bílým vozem kontrast
/// přes 5:1.
const podkladFotoaparatu = Color(0x99000000);

/// Červená natáčení - bílý text na ní má kontrast přes 5:1.
const cervenaNataceni = Color(0xFFD40304);

/// Kulaté tlačítko na obrazu (křížek, blesk, svítilna).
final tlacitkoFotoaparatu = IconButton.styleFrom(
  backgroundColor: podkladFotoaparatu,
  disabledBackgroundColor: podkladFotoaparatu,
  minimumSize: const Size(48, 48),
);

/// Popisek na obrazu - co se fotí nebo skenuje.
class PopisekFotoaparatu extends StatelessWidget {
  const PopisekFotoaparatu({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: Insets.base,
      vertical: Insets.xs,
    ),
    decoration: BoxDecoration(
      color: podkladFotoaparatu,
      borderRadius: BorderRadius.circular(Radii.input),
    ),
    child: child,
  );
}

/// Horní řádka: vlevo křížek, uprostřed popisek, vpravo blesk nebo
/// svítilna. Chybějící tlačítko drží místo, ať popisek neuskočí.
class HorniListaFotoaparatu extends StatelessWidget {
  const HorniListaFotoaparatu({
    super.key,
    this.vlevo,
    required this.stred,
    this.vpravo,
  });

  final Widget? vlevo;
  final Widget stred;
  final Widget? vpravo;

  /// Výška řádky s tlačítky - pod ní začíná zbytek ovládání.
  static const double vyska = 48 + 2 * Insets.xs;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Insets.sm,
        vertical: Insets.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          vlevo ?? const SizedBox(width: 48),
          const SizedBox(width: Insets.sm),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Center(heightFactor: 1, child: stred),
            ),
          ),
          const SizedBox(width: Insets.sm),
          vpravo ?? const SizedBox(width: 48),
        ],
      ),
    ),
  );
}

/// Spoušť. Bílá fotí, červená natáčí, při natáčení čtvereček jako stop.
class SpoustFotoaparatu extends StatelessWidget {
  const SpoustFotoaparatu({
    super.key,
    required this.onTap,
    this.foti = false,
    this.zpracovava = false,
    this.video = false,
    this.nataci = false,
  });

  static const double prumer = 76;

  /// Výška řádky se spouští dole na obrazovce.
  static const double vyskaRadky = 112;

  final VoidCallback? onTap;

  /// Krátké zhasnutí při focení - technik pozná, že fotka je.
  final bool foti;

  /// Snímek se čte (skener) - ve spoušti se točí kolečko.
  final bool zpracovava;
  final bool video;
  final bool nataci;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: nataci
        ? 'Ukončit natáčení'
        : video
        ? 'Natočit video'
        : 'Vyfotit',
    child: GestureDetector(
      onTap: foti || zpracovava ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        width: prumer,
        height: prumer,
        padding: EdgeInsets.all(nataci ? 20 : 5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: podkladFotoaparatu,
          border: Border.all(color: Colors.white, width: 3),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(nataci ? 6 : prumer / 2),
            color: (video ? cervenaNataceni : Colors.white).withValues(
              alpha: onTap == null ? 0.3 : (foti ? 0.5 : 1),
            ),
          ),
          child: zpracovava
              ? const Padding(
                  padding: EdgeInsets.all(Insets.lg),
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : null,
        ),
      ),
    ),
  );
}
