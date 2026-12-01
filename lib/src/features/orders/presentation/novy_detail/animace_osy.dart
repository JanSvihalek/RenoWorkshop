import 'package:flutter/material.dart';

import '../../../plan/presentation/osa_prubehu.dart' show pulzovaniOsy;
import 'barvy_noveho_detailu.dart';

/// Animace osy průběhu v novém detailu (návrh 1. 12. 2026): bod, který se
/// právě stal hotovým nebo probíhajícím, „poskočí“ (0,3 → 1,2 → 1 za
/// 450 ms) a spojnice, která právě zmodrala, se protáhne (500 ms). Jen při
/// změně - při otevření detailu se nic nehýbe. Se zapnutým omezením pohybu
/// v systému bez animace. Na webu třídy `nd-pop` a `roste` v OsaOpravy.tsx.
class AnimovanyBod extends StatefulWidget {
  const AnimovanyBod({
    super.key,
    required this.stav,
    required this.poskocit,
    required this.child,
  });

  /// Stav bodu - animuje se, když se změní a [poskocit] platí.
  final Object stav;

  /// Nový stav stojí za animaci (hotovo, probíhá).
  final bool poskocit;
  final Widget child;

  @override
  State<AnimovanyBod> createState() => _AnimovanyBodState();
}

class _AnimovanyBodState extends State<AnimovanyBod>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ovladac = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
    value: 1,
  );
  late final Animation<double> _meritko = TweenSequence([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.3,
        end: 1.2,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 60,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.2,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 40,
    ),
  ]).animate(_ovladac);

  @override
  void initState() {
    super.initState();
    // Hned, ne líně (až v dispose by vsync už nešel).
    _meritko;
  }

  @override
  void didUpdateWidget(AnimovanyBod stary) {
    super.didUpdateWidget(stary);
    if (stary.stav != widget.stav &&
        widget.poskocit &&
        !MediaQuery.disableAnimationsOf(context)) {
      _ovladac.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ovladac.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _meritko, child: widget.child);
}

/// Spojnice mezi body osy: šedá, modrá (hotový úsek), nebo žádná (kraj).
/// Když zmodrá, modrá se protáhne od dřívějšího bodu - vodorovně zleva,
/// svisle (obrácená osa) zdola.
class CaraOsy extends StatefulWidget {
  const CaraOsy({
    super.key,
    required this.smer,
    required this.modra,
    this.zadna = false,
  });

  final Axis smer;
  final bool modra;
  final bool zadna;

  @override
  State<CaraOsy> createState() => _CaraOsyState();
}

class _CaraOsyState extends State<CaraOsy> with SingleTickerProviderStateMixin {
  // V initState, ne líně - jinak by u šedé čáry vznikl až v dispose.
  late final AnimationController _ovladac;
  late final CurvedAnimation _delka;

  @override
  void initState() {
    super.initState();
    _ovladac = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
      value: 1,
    );
    _delka = CurvedAnimation(parent: _ovladac, curve: Curves.easeInOut);
  }

  @override
  void didUpdateWidget(CaraOsy stara) {
    super.didUpdateWidget(stara);
    if (!stara.modra &&
        widget.modra &&
        !widget.zadna &&
        !MediaQuery.disableAnimationsOf(context)) {
      _ovladac.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _delka.dispose();
    _ovladac.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = BarvyNovehoDetailu.of(context);
    final vodorovne = widget.smer == Axis.horizontal;
    Widget cara = const SizedBox.expand();
    if (!widget.zadna) {
      cara = ColoredBox(
        color: b.okrajKarty,
        child: !widget.modra
            ? const SizedBox.expand()
            : AnimatedBuilder(
                animation: _delka,
                // Transformace, ne zlomek šířky - ten by u IntrinsicHeight
                // (svislá osa) na začátku dělil nulou.
                builder: (context, _) => Transform(
                  alignment: vodorovne
                      ? Alignment.centerLeft
                      : Alignment.bottomCenter,
                  transform: Matrix4.diagonal3Values(
                    vodorovne ? _delka.value : 1,
                    vodorovne ? 1 : _delka.value,
                    1,
                  ),
                  child: ColoredBox(
                    color: b.primarni,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
      );
    }
    return vodorovne
        ? SizedBox(height: 2, child: cara)
        : SizedBox(width: 2, child: cara);
  }
}

/// Probíhající bod pulzuje jako v původním průběhu (`_PulzujiciTecka`
/// v osa_prubehu.dart): kolem bodu se rozbíhá a mizí kroužek (1,6 s). Se
/// systémovým omezením pohybu (a v testech - [pulzovaniOsy]) klid. Na webu
/// `.nd-bod.probiha::after`.
class PulzBodu extends StatefulWidget {
  const PulzBodu({super.key, required this.barva, required this.child});

  final Color barva;
  final Widget child;

  @override
  State<PulzBodu> createState() => _PulzBoduState();
}

class _PulzBoduState extends State<PulzBodu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulz;

  @override
  void initState() {
    super.initState();
    _pulz = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final pulzovat = pulzovaniOsy && !MediaQuery.disableAnimationsOf(context);
    if (pulzovat && !_pulz.isAnimating) {
      _pulz.repeat();
    } else if (!pulzovat && _pulz.isAnimating) {
      _pulz.stop();
    }
  }

  @override
  void dispose() {
    _pulz.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_pulz.isAnimating) return widget.child;
    // Kroužek přes Transform - velikost bodu (a čáry osy) se nehýbe.
    return Stack(
      key: const Key('nd-pulz'),
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _pulz,
            builder: (context, _) {
              final t = Curves.easeOut.transform(_pulz.value);
              return Transform.scale(
                scale: 1 + 1.8 * t,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.barva.withValues(alpha: 0.5 * (1 - t)),
                  ),
                ),
              );
            },
          ),
        ),
        widget.child,
      ],
    );
  }
}
