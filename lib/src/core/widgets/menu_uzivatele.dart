import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../features/auth/presentation/controllers/auth_controller.dart';
import '../../features/auth/presentation/controllers/stav_serveru.dart';
import '../../features/auth/presentation/widgets/potvrzeni_odhlaseni.dart';
import '../../features/novinky/novinky.dart';
import '../../features/orders/presentation/controllers/orders_providers.dart';
import '../../features/pruvodce/data/pruvodce_data_source.dart';
import '../../features/pruvodce/presentation/pruvodce_screen.dart';
import '../../features/settings/domain/entities/nastaveni.dart';
import '../../features/settings/presentation/controllers/nastaveni_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';
import '../theme/dimens.dart';
import 'prepinac_voleb.dart';

/// Co si uživatel v nabídce vybral. Otevírá se, až když je nabídka pryč.
enum _Volba { novinky, pruvodce, nastaveni, odhlasit }

/// Kolečko s iniciálami v hlavičce Zakázek a plánovače. Otevře pod sebou
/// nabídku účtu: kdo je přihlášený, vzhled, Co je nového, Průvodce,
/// Nastavení a odhlášení. Stejný obsah má nabídka na webu.
class MenuUzivatele extends ConsumerStatefulWidget {
  const MenuUzivatele({
    super.key,
    required this.jmeno,
    required this.email,
    required this.initials,
    this.velikost = 34,
  });

  final String? jmeno;
  final String? email;
  final String initials;
  final double velikost;

  /// O kolik plocha pro prst přesahuje kolečko nahoře i dole (vlevo
  /// dvakrát tolik). Hlavička o to zmenší odsazení, ať zůstane stejně
  /// vysoká a kolečko na svém místě.
  static double presah(double velikost) =>
      math.max(0, Sizes.minTouchTarget - velikost) / 2;

  @override
  ConsumerState<MenuUzivatele> createState() => _MenuUzivateleState();
}

class _MenuUzivateleState extends ConsumerState<MenuUzivatele> {
  final _kolecko = GlobalKey();
  bool _otevreno = false;

  /// Kde je kolečko na obrazovce; `null`, když už na ní není.
  Rect? _poloha() {
    final box = _kolecko.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _otevri() async {
    final poloha = _poloha();
    if (poloha == null || _otevreno) return;
    setState(() => _otevreno = true);
    final volba = await Navigator.of(context, rootNavigator: true).push(
      _NabidkaRoute(
        poloha: poloha,
        zmer: _poloha,
        // Na telefonu nabídka zakryje skoro celou šířku - ztmavení ukáže,
        // že stránka pod ní čeká. Podle kratší strany: iPad na výšku je
        // užší než rozložení tabletu, ale místa má dost.
        ztmavit: MediaQuery.sizeOf(context).shortestSide < 600,
        jmeno: widget.jmeno,
        email: widget.email,
        initials: widget.initials,
      ),
    );
    if (!mounted) return;
    setState(() => _otevreno = false);
    switch (volba) {
      case _Volba.novinky:
        final novinky = ref.read(novinkyProvider).valueOrNull;
        if (novinky != null) await ukazNovinky(context, novinky);
      case _Volba.pruvodce:
        final zdroj = ref.read(serviceOrderDataSourceProvider);
        if (zdroj is PruvodceDataSource) {
          await ukazPruvodce(context, zdroj as PruvodceDataSource);
        }
      case _Volba.nastaveni:
        context.go(AppRoutes.settings);
      case _Volba.odhlasit:
        await potvrdOdhlaseni(context, ref);
      case null:
    }
  }

  @override
  Widget build(BuildContext context) {
    final velikost = widget.velikost;
    final plocha = math.max(velikost, Sizes.minTouchTarget);
    return Tooltip(
      message: [?widget.jmeno, ?widget.email].join('\n'),
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        expanded: _otevreno,
        label: ['Účet', ?widget.jmeno].join(': '),
        excludeSemantics: true,
        onTap: _otevri,
        child: GestureDetector(
          key: const Key('menu-uzivatele'),
          behavior: HitTestBehavior.opaque,
          onTap: _otevri,
          // Malé kolečko má větší plochu pro prst, pravý okraj mu zůstává.
          child: SizedBox(
            width: plocha,
            height: plocha,
            child: Align(
              alignment: Alignment.centerRight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  _Kolecko(
                    key: _kolecko,
                    initials: widget.initials,
                    velikost: velikost,
                  ),
                  if (_otevreno)
                    const Positioned(
                      key: Key('ucet-otevreny'),
                      left: -4,
                      top: -4,
                      right: -4,
                      bottom: -4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.fromBorderSide(
                            BorderSide(color: AppColors.accent, width: 2),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Kolecko extends StatelessWidget {
  const _Kolecko({super.key, required this.initials, required this.velikost});

  final String initials;
  final double velikost;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: velikost,
      height: velikost,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.accent,
        shape: BoxShape.circle,
      ),
      child: Text(
        initials,
        style: TextStyle(
          fontFamily: AppFonts.sans,
          fontSize: velikost >= 48 ? 17 : 12.5,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// Nabídka nad celou obrazovkou. Klepnutí mimo chytí plocha pod ní, takže
/// neotevře zakázku; zavře ji i tlačítko a gesto zpět.
class _NabidkaRoute extends PopupRoute<_Volba> {
  _NabidkaRoute({
    required this.poloha,
    required this.zmer,
    required this.ztmavit,
    required this.jmeno,
    required this.email,
    required this.initials,
  });

  final Rect poloha;
  final Rect? Function() zmer;
  final bool ztmavit;
  final String? jmeno;
  final String? email;
  final String initials;

  @override
  Color? get barrierColor => ztmavit ? Colors.black26 : null;

  @override
  bool get barrierDismissible => true;

  @override
  String get barrierLabel => 'Zavřít';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 150);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => _Umisteni(
    poloha: poloha,
    zmer: zmer,
    child: _Nabidka(jmeno: jmeno, email: email, initials: initials),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: child,
  );
}

/// Umístí nabídku pod kolečko. Po otočení zařízení se přeměří; když
/// kolečko na obrazovce už není, nabídka se zavře.
class _Umisteni extends StatefulWidget {
  const _Umisteni({
    required this.poloha,
    required this.zmer,
    required this.child,
  });

  final Rect poloha;
  final Rect? Function() zmer;
  final Widget child;

  @override
  State<_Umisteni> createState() => _UmisteniState();
}

class _UmisteniState extends State<_Umisteni> with WidgetsBindingObserver {
  static const _sirka = 328.0;
  static const _mezera = Insets.sm;
  static const _okraj = Insets.base;

  late Rect _kolecko = widget.poloha;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final nova = widget.zmer();
      if (nova == null) {
        if (ModalRoute.of(context)?.isCurrent ?? false) {
          Navigator.of(context).pop();
        }
      } else if (nova != _kolecko) {
        setState(() => _kolecko = nova);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final obrazovka = MediaQuery.sizeOf(context);
    final vyrez = MediaQuery.paddingOf(context);
    final vpravo = math.max(
      obrazovka.width - _kolecko.right,
      _okraj + vyrez.right,
    );
    final nahore = _kolecko.bottom + _mezera;
    final sirka = math.min(
      _sirka,
      obrazovka.width - vpravo - _okraj - vyrez.left,
    );
    return Stack(
      children: [
        Positioned(
          top: nahore,
          right: vpravo,
          width: math.max(0, sirka),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.max(
                0,
                obrazovka.height - nahore - _okraj - vyrez.bottom,
              ),
            ),
            child: widget.child,
          ),
        ),
      ],
    );
  }
}

class _Nabidka extends ConsumerWidget {
  const _Nabidka({
    required this.jmeno,
    required this.email,
    required this.initials,
  });

  final String? jmeno;
  final String? email;
  final String initials;

  static const _odsazeni = EdgeInsets.symmetric(horizontal: Insets.xl);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final verze = ref.watch(verzeAplikaceProvider).valueOrNull;
    // Ukázkový účet útvar nemá, jen kmenovou pobočku.
    final zarazeni =
        ref.watch(mojePravaProvider).valueOrNull?.zarazeni ??
        ref.watch(currentEmployeeProvider)?.homeBranch?.label;
    final maNovinky =
        ref.watch(novinkyProvider).valueOrNull?.isNotEmpty ?? false;
    // Video je na službě - ukázková data ho nemají.
    final maPruvodce =
        ref.watch(serviceOrderDataSourceProvider) is PruvodceDataSource;
    void vyber(_Volba volba) => Navigator.of(context).pop(volba);
    final predel = Divider(
      height: Insets.xl + 1,
      thickness: 1,
      indent: Insets.sm,
      endIndent: Insets.sm,
      color: palette.hairline2,
    );

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: 'Účet',
      child: Material(
        key: const Key('nabidka-uctu'),
        color: palette.card,
        elevation: 8,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: BorderSide(color: palette.hairline),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: Insets.base),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: _odsazeni,
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: _Kolecko(initials: initials, velikost: 48),
                    ),
                    const SizedBox(width: Insets.base),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (jmeno case final jmeno?)
                            Text(
                              jmeno,
                              style: AppTextStyles.sectionTitle.copyWith(
                                color: palette.text,
                              ),
                            ),
                          if (zarazeni != null)
                            Text(
                              zarazeni,
                              key: const Key('ucet-zarazeni'),
                              style: AppTextStyles.metaSmall.copyWith(
                                color: palette.text,
                              ),
                            ),
                          if (email case final email?)
                            Text(
                              email,
                              style: AppTextStyles.metaSmall.copyWith(
                                color: palette.muted2,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Insets.xl,
                  Insets.base,
                  Insets.xl,
                  Insets.xs,
                ),
                child: Text(
                  'Vzhled',
                  style: AppTextStyles.metaSmall.copyWith(
                    color: palette.muted2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Padding(
                padding: _odsazeni,
                child: PrepinacVoleb<RezimVzhledu>(
                  key: const Key('ucet-vzhled'),
                  hodnoty: RezimVzhledu.values,
                  vybrana: ref.watch(nastaveniProvider).vzhled,
                  popisek: (rezim) => rezim == RezimVzhledu.podleSystemu
                      ? 'Systém'
                      : rezim.label,
                  ikona: (rezim) => switch (rezim) {
                    RezimVzhledu.podleSystemu => Icons.contrast_rounded,
                    RezimVzhledu.svetly => Icons.light_mode_outlined,
                    RezimVzhledu.tmavy => Icons.dark_mode_outlined,
                  },
                  vyska: 44,
                  onZmena: ref.read(nastaveniProvider.notifier).zmenVzhled,
                ),
              ),
              const SizedBox(height: Insets.xs),
              predel,
              if (maNovinky)
                _Radek(
                  key: const Key('ucet-novinky'),
                  ikona: Icons.notifications_rounded,
                  text: 'Co je nového',
                  onTap: () => vyber(_Volba.novinky),
                ),
              if (maPruvodce)
                _Radek(
                  key: const Key('ucet-pruvodce'),
                  ikona: Icons.play_circle_outline_rounded,
                  text: 'Průvodce aplikací',
                  onTap: () => vyber(_Volba.pruvodce),
                ),
              _Radek(
                key: const Key('ucet-nastaveni'),
                ikona: Icons.settings_outlined,
                text: 'Nastavení',
                onTap: () => vyber(_Volba.nastaveni),
              ),
              predel,
              _Radek(
                key: const Key('ucet-odhlasit'),
                ikona: Icons.logout_rounded,
                text: 'Odhlásit',
                barva: AppColors.odhlasit(context),
                onTap: () => vyber(_Volba.odhlasit),
              ),
              if (verze != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Insets.xl,
                    Insets.sm,
                    Insets.xl,
                    0,
                  ),
                  child: Text(
                    // Bez čísla buildu, to je v Nastavení.
                    'Verze ${verze.split(' ').first}',
                    style: AppTextStyles.metaSmall.copyWith(
                      color: palette.muted2,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Radek extends StatelessWidget {
  const _Radek({
    super.key,
    required this.ikona,
    required this.text,
    required this.onTap,
    this.barva,
  });

  final IconData ikona;
  final String text;
  final VoidCallback onTap;

  /// Barva ikony i textu, jinak běžná.
  final Color? barva;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Insets.xl,
              vertical: Insets.xs,
            ),
            child: Row(
              children: [
                Icon(ikona, size: 22, color: barva ?? palette.muted2),
                const SizedBox(width: Insets.base),
                Expanded(
                  child: Text(
                    text,
                    style: AppTextStyles.cardBody.copyWith(
                      color: barva ?? palette.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
