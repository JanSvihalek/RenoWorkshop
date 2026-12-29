import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/layout/rozlozeni.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';
import '../../../settings/presentation/controllers/nastaveni_controller.dart';
import '../../domain/entities/auth_state.dart';
import '../../domain/pohled_prihlaseni.dart';
import '../controllers/auth_controller.dart';
import '../controllers/stav_serveru.dart';
import '../widgets/ikony_prihlaseni.dart';
import '../widgets/prvky_prihlaseni.dart';

/// Přihlášení firemním účtem a odemčení biometrií. Registrace se tu nikdy
/// neobjeví - účty zaměstnanců spravuje IT.
///
/// Co je na obrazovce, určuje [PohledPrihlaseni]; tady je jen rozložení.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  late final AppLifecycleListener _zivot;

  @override
  void initState() {
    super.initState();
    _zivot = AppLifecycleListener(onResume: _odemkniSamo);
    WidgetsBinding.instance.addPostFrameCallback((_) => _odemkniSamo());
  }

  @override
  void dispose() {
    _zivot.dispose();
    super.dispose();
  }

  /// Jednou po otevření aplikace. Systémové okno jde ukázat, jen když je
  /// aplikace vidět - jinak se počká na návrat.
  void _odemkniSamo() {
    final zivot = WidgetsBinding.instance.lifecycleState;
    if (!mounted || (zivot != null && zivot != AppLifecycleState.resumed)) {
      return;
    }
    final biometrie = ref.read(biometrieZarizeniProvider);
    if (biometrie.isLoading) return;
    ref
        .read(authControllerProvider.notifier)
        .odemkniSamo(
          jdeOdemknout:
              biometrie.valueOrNull != null &&
              ref.read(authRepositoryProvider).currentEmployee != null,
        );
  }

  /// Skrytá cesta k ukázkovým datům mimo firemní síť: přepínač je až
  /// v nastavení po přihlášení a tam se bez služby nedá. Tlačítko by
  /// mechaniky mátlo, proto jen podržení prstu na verzi s dotazem.
  Future<void> _prepniUkazkovaData() async {
    if (ref.read(authControllerProvider) is! AuthSignedOut) return;
    final zapnout = !ref.read(nastaveniProvider).ukazkovaData;
    final potvrzeno = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog.adaptive(
        title: Text(
          zapnout ? 'Zapnout ukázková data?' : 'Vypnout ukázková data?',
        ),
        content: Text(
          zapnout
              ? 'Místo zakázek z Heliosu uvidíte smyšlené. '
                    'Nic, co v nich změníte, se neuloží.'
              : 'Po přihlášení uvidíte zase zakázky z Heliosu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Zrušit'),
          ),
          TextButton(
            key: const Key('potvrdit-ukazkova-data'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(zapnout ? 'Zapnout' : 'Vypnout'),
          ),
        ],
      ),
    );
    if (!mounted || !(potvrzeno ?? false)) return;
    ref.read(nastaveniProvider.notifier).zmenUkazkovaData(zapnout);
    // Ukázková data službu nepotřebují - upozornění na výpadek už neplatí.
    if (zapnout) ref.read(authControllerProvider.notifier).sluzbaOdpovida();
  }

  @override
  Widget build(BuildContext context) {
    final stav = ref.watch(authControllerProvider);
    final biometrie = ref.watch(biometrieZarizeniProvider);
    ref.listen(biometrieZarizeniProvider, (_, _) => _odemkniSamo());

    final upozorneni = switch (stav) {
      AuthSignedOut(:final upozorneni) => upozorneni,
      AuthSigningIn(:final predchozi) => predchozi,
      AuthSignedIn() => null,
    };
    // Ptá se pořád dokola (stav_serveru.dart), takže se výpadek ukáže dole
    // ještě před přihlášením a upozornění po připojení zmizí samo.
    final stavServeru = ref.watch(stavServeruProvider);
    ref.listen(stavServeruProvider, (_, stavServeru) {
      if (stavServeru.isLoading) return;
      if (stavServeru.valueOrNull == StavServeru.online) {
        ref.read(authControllerProvider.notifier).sluzbaOdpovida();
      }
    });

    // Než zařízení řekne, co umí, tlačítka nejsou - jméno by pak bliklo.
    final pohled = biometrie.isLoading && !biometrie.hasValue
        ? null
        : PohledPrihlaseni.sestav(
            ucet: ref.watch(authRepositoryProvider).currentEmployee,
            biometrie: biometrie.valueOrNull,
            upozorneni: upozorneni,
            naTabletu: MediaQuery.sizeOf(context).shortestSide >= 600,
          );
    // Telefon naležato má stejné rozložení jako tablet, jen menší prvky.
    final nizke = context.jeTelefonNaSirku;
    final vedleSebe = context.jeTablet || nizke;

    AkcePrihlaseni? bezi;
    if (stav is AuthSigningIn && pohled != null) {
      bezi = pohled.hlavni.metoda == stav.method
          ? pohled.hlavni.akce
          : pohled.vedlejsi?.akce;
    }

    final verze = _Paticka(
      vlevo: vedleSebe,
      server: stavServeru.valueOrNull ?? StavServeru.zjistuje,
      verze: ref.watch(verzeAplikaceProvider).valueOrNull,
      // Build bez služby jede na ukázkových datech vždycky.
      onPodrzeni: ref.watch(buildSeSluzbouProvider)
          ? _prepniUkazkovaData
          : null,
    );
    final ukazkovaData =
        ref.watch(buildSeSluzbouProvider) &&
        ref.watch(nastaveniProvider.select((n) => n.ukazkovaData));

    void akce(TlacitkoPrihlaseni tlacitko) =>
        ref.read(authControllerProvider.notifier).signIn(tlacitko.metoda);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Obrazovka zůstává tmavá i ve světlém vzhledu - bílé hodiny
      // a baterie, jinak by na tmavém pozadí zmizely.
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: vedleSebe
            ? context.palette.background
            : AppColors.loginGradientBottom,
        body: vedleSebe
            ? Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: _Panel(
                      verze: verze,
                      ukazkovaData: ukazkovaData,
                      nizke: nizke,
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: _Plocha(
                      pohled: pohled,
                      bezi: bezi,
                      onAkce: akce,
                      nizke: nizke,
                    ),
                  ),
                ],
              )
            : _Telefon(
                pohled: pohled,
                bezi: bezi,
                onAkce: akce,
                verze: verze,
                ukazkovaData: ukazkovaData,
              ),
      ),
    );
  }
}

const _prechod = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment(-0.03, -1),
    end: Alignment(0.03, 1),
    colors: [
      AppColors.loginGradientTop,
      AppColors.primary,
      AppColors.loginGradientBottom,
    ],
    stops: [0, 0.58, 1],
  ),
);

/// Obsah rozložený na celou výšku; když se nevejde (malý telefon, naležato,
/// velké písmo), posouvá se.
class _NaCelouVysku extends StatelessWidget {
  const _NaCelouVysku({
    required this.okraje,
    required this.children,
    this.vpravo = true,
  });

  final EdgeInsets okraje;

  /// Sahá až k pravému okraji displeje (výřez naležato)?
  final bool vpravo;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    right: vpravo,
    child: LayoutBuilder(
      builder: (context, misto) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: misto.maxHeight),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: misto.maxHeight,
                maxWidth: 400 + okraje.horizontal,
              ),
              child: Padding(
                padding: okraje,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Všechno pod sebou na tmavém přechodu - telefon a tablet na výšku.
class _Telefon extends StatelessWidget {
  const _Telefon({
    required this.pohled,
    required this.bezi,
    required this.onAkce,
    required this.verze,
    required this.ukazkovaData,
  });

  final PohledPrihlaseni? pohled;
  final AkcePrihlaseni? bezi;
  final void Function(TlacitkoPrihlaseni) onAkce;
  final Widget verze;
  final bool ukazkovaData;

  @override
  Widget build(BuildContext context) {
    const barvy = BarvyPrihlaseni.naPrechodu;
    final pohled = this.pohled;
    // Malá hlavička nechá místo jménu nebo upozornění na výpadek.
    final mala = pohled != null && (pohled.ucet != null || pohled.bezSluzby);
    const stitek = StitekUkazkovychDat();

    return DecoratedBox(
      decoration: _prechod,
      child: _NaCelouVysku(
        okraje: const EdgeInsets.fromLTRB(
          Insets.huge,
          Insets.giant,
          Insets.huge,
          Insets.xxl,
        ),
        children: [
          if (mala)
            Row(
              children: [
                const ZnakAplikace(velikost: 44),
                const SizedBox(width: Insets.base),
                Expanded(
                  child: Text(
                    'RenoWorkshop',
                    style: AppTextStyles.sectionTitle.copyWith(
                      fontSize: 20,
                      color: Colors.white,
                    ),
                  ),
                ),
                if (ukazkovaData) stitek,
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const ZnakAplikace(velikost: 72),
                    if (ukazkovaData) stitek,
                  ],
                ),
                const SizedBox(height: Insets.huge),
                const _Znacka(),
              ],
            ),
          if (pohled?.ucet case final ucet?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Insets.huge),
              child: UcetPrihlaseni(ucet: ucet, barvy: barvy),
            ),
          Padding(
            padding: const EdgeInsets.only(top: Insets.xxl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (pohled != null) ...[
                  OvladaniPrihlaseni(
                    pohled: pohled,
                    barvy: barvy,
                    bezi: bezi,
                    onAkce: onAkce,
                  ),
                  NapovedaPrihlaseni(vety: pohled.napoveda, barvy: barvy),
                ],
                const SizedBox(height: Insets.xxs),
                verze,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Levý tmavý panel - tablet a telefon naležato.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.verze,
    required this.ukazkovaData,
    required this.nizke,
  });

  final Widget verze;
  final bool ukazkovaData;
  final bool nizke;

  @override
  Widget build(BuildContext context) {
    final okraj = nizke ? Insets.xxl : Insets.giant;
    return DecoratedBox(
      decoration: _prechod,
      child: _NaCelouVysku(
        vpravo: false,
        okraje: EdgeInsets.all(okraj),
        children: [
          SizedBox(
            height: Insets.giant,
            child: ukazkovaData
                ? const Align(
                    alignment: Alignment.topLeft,
                    child: StitekUkazkovychDat(),
                  )
                : null,
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ZnakAplikace(velikost: nizke ? 56 : 80),
              SizedBox(height: nizke ? Insets.lg : Insets.huge),
              _Znacka(velikost: nizke ? 32 : 44),
            ],
          ),
          Align(alignment: Alignment.bottomLeft, heightFactor: 1, child: verze),
        ],
      ),
    );
  }
}

/// Pravá plocha s přihlášením - tablet a telefon naležato.
class _Plocha extends StatelessWidget {
  const _Plocha({
    required this.pohled,
    required this.bezi,
    required this.onAkce,
    required this.nizke,
  });

  final PohledPrihlaseni? pohled;
  final AkcePrihlaseni? bezi;
  final void Function(TlacitkoPrihlaseni) onAkce;
  final bool nizke;

  @override
  Widget build(BuildContext context) {
    final barvy = BarvyPrihlaseni.naPlose(context);
    final pohled = this.pohled;
    if (pohled == null) return const SizedBox.shrink();

    return SafeArea(
      left: false,
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: Insets.xxl,
            vertical: nizke ? Insets.sm : Insets.xxl,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (pohled.ucet case final ucet?)
                  UcetPrihlaseni(ucet: ucet, barvy: barvy, nizke: nizke)
                else ...[
                  Text(
                    'Přihlášení',
                    style: AppTextStyles.loginTitle.copyWith(
                      fontSize: 30,
                      color: barvy.text,
                    ),
                  ),
                  const SizedBox(height: Insets.sm),
                  Text(
                    PohledPrihlaseni.firemniUcet,
                    style: AppTextStyles.loginSubtitle.copyWith(
                      color: barvy.vedlejsi,
                    ),
                  ),
                ],
                SizedBox(height: nizke ? Insets.lg : 32),
                OvladaniPrihlaseni(
                  pohled: pohled,
                  barvy: barvy,
                  bezi: bezi,
                  onAkce: onAkce,
                  nizke: nizke,
                ),
                // Větu o firemním účtu má tablet už nad tlačítkem.
                NapovedaPrihlaseni(
                  vety: [
                    for (final veta in pohled.napoveda)
                      if (veta != PohledPrihlaseni.firemniUcet) veta,
                  ],
                  barvy: barvy,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Znacka extends StatelessWidget {
  const _Znacka({this.velikost});

  final double? velikost;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // Jedno dlouhé slovo - v úzkém panelu se zmenší, nerozdělí.
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          'RenoWorkshop',
          style: AppTextStyles.loginTitle.copyWith(
            fontSize: velikost,
            color: Colors.white,
          ),
        ),
      ),
      const SizedBox(height: Insets.sm),
      Text(
        'Stav zakázek na dílně,\nv reálném čase.',
        style: AppTextStyles.loginSubtitle.copyWith(
          color: AppColors.loginVedlejsi,
        ),
      ),
    ],
  );
}

/// Jak dlouho držet prst na verzi. Výchozí půlvteřina se povede i omylem.
const _podrzeniVerze = Duration(seconds: 5);

/// Dole: dostupnost služby a verze. Podržení prstu přepíná ukázková data.
class _Paticka extends StatelessWidget {
  const _Paticka({
    required this.vlevo,
    required this.server,
    required this.verze,
    required this.onPodrzeni,
  });

  /// V levém panelu zarovnané vlevo, na telefonu na střed.
  final bool vlevo;
  final StavServeru server;
  final String? verze;
  final VoidCallback? onPodrzeni;

  @override
  Widget build(BuildContext context) {
    final styl = AppTextStyles.meta.copyWith(
      fontSize: 13,
      color: AppColors.loginVerze,
    );
    return RawGestureDetector(
      key: const Key('prihlaseni-verze'),
      behavior: HitTestBehavior.opaque,
      gestures: {
        if (onPodrzeni != null)
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(duration: _podrzeniVerze),
                (podrzeni) => podrzeni.onLongPress = onPodrzeni,
              ),
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Sizes.minTouchTarget),
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          alignment: Alignment.bottomCenter,
          // V úzkém panelu je verze pod stavem serveru.
          child: Wrap(
            alignment: vlevo ? WrapAlignment.start : WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Insets.lg,
            runSpacing: 2,
            children: [
              // S ukázkovými daty se na službu nikdo neptá.
              if (server != StavServeru.ukazka)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: switch (server) {
                          StavServeru.online => AppColors.heliosGreenOnDark,
                          StavServeru.nedostupny => AppColors.upozorneniZluta,
                          _ => AppColors.loginVerze,
                        },
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: Insets.xs),
                    Flexible(
                      child: Text(
                        'Server: ${server.popisek.toLowerCase()}',
                        style: styl,
                      ),
                    ),
                  ],
                ),
              if (verze != null) Text('Verze $verze', style: styl),
            ],
          ),
        ),
      ),
    );
  }
}
