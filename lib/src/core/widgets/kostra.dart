import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/dimens.dart';

/// Kostra obsahu při prvním načítání (skeleton loading): šedé plochy v místě
/// budoucích textů, přes které přejíždí světlejší pruh.
///
/// [Kostra] obalí celou obrazovku a drží jednu společnou animaci,
/// [KostraPlocha] obalí kartu nebo řádek a [KostraRadek] je jeden šedý
/// proužek. Se systémovým „omezit pohyb" zůstanou plochy v klidu.
class Kostra extends StatefulWidget {
  const Kostra({super.key, required this.popisek, required this.child});

  /// Co se načítá - pro čtečku obrazovky, plochy samy nic neříkají.
  final String popisek;
  final Widget child;

  @override
  State<Kostra> createState() => _KostraState();
}

class _KostraState extends State<Kostra> with SingleTickerProviderStateMixin {
  late final AnimationController _animace = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _animace
        ..stop()
        ..value = 0;
    } else if (!_animace.isAnimating) {
      _animace.repeat();
    }
  }

  @override
  void dispose() {
    _animace.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    label: widget.popisek,
    child: _AnimaceKostry(animace: _animace, child: widget.child),
  );
}

class _AnimaceKostry extends InheritedWidget {
  const _AnimaceKostry({required this.animace, required super.child});

  final Animation<double> animace;

  static Animation<double> of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AnimaceKostry>()!.animace;

  @override
  bool updateShouldNotify(_AnimaceKostry old) => animace != old.animace;
}

/// Obarví všechny [KostraRadek] uvnitř a přejíždí přes ně světlým pruhem.
/// Smí obsahovat jen proužky - barvu by ztratilo cokoli dalšího (pozadí
/// karty, čára).
class KostraPlocha extends StatelessWidget {
  const KostraPlocha({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tmava = context.isDarkMode;
    final zaklad = tmava ? const Color(0x1FFFFFFF) : const Color(0xFFDDE5E9);
    final pruh = tmava ? const Color(0x3DFFFFFF) : const Color(0xFFE9EFF2);
    final animace = _AnimaceKostry.of(context);
    return AnimatedBuilder(
      animation: animace,
      // Přes celou šířku, ať pruh běží všemi částmi karty stejně.
      child: SizedBox(width: double.infinity, child: child),
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (obdelnik) => LinearGradient(
          colors: [zaklad, pruh, zaklad],
          stops: const [0.35, 0.5, 0.65],
          transform: _PosunPruhu(animace.value),
        ).createShader(obdelnik),
        child: child,
      ),
    );
  }
}

/// Posune pruh zleva (0 - celý mimo plochu) doprava (1 - zase mimo).
class _PosunPruhu extends GradientTransform {
  const _PosunPruhu(this.postup);

  final double postup;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * (postup * 1.4 - 0.7), 0, 0);
}

/// Šedý proužek místo textu nebo štítku. [vyska] je výška celého řádku
/// textu, proužek v něm je o [okraj] nahoře i dole nižší.
class KostraRadek extends StatelessWidget {
  const KostraRadek({
    super.key,
    required this.sirka,
    required this.vyska,
    this.okraj = 3,
  });

  final double sirka;
  final double vyska;
  final double okraj;

  @override
  Widget build(BuildContext context) => Container(
    width: sirka,
    height: vyska,
    padding: EdgeInsets.symmetric(vertical: okraj),
    child: DecoratedBox(
      decoration: BoxDecoration(
        // Barvu dává až maska v [KostraPlocha], tady záleží jen na krytí.
        color: Colors.black,
        borderRadius: BorderRadius.circular(Radii.badge),
      ),
    ),
  );
}
