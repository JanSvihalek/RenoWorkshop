import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';
import '../../domain/entities/employee.dart';
import '../../domain/pohled_prihlaseni.dart';
import 'ikony_prihlaseni.dart';
import 'microsoft_logo.dart';

/// Barvy ovládání: na tmavém přechodu (telefon) stálé, vpravo na tabletu
/// podle světlého a tmavého vzhledu.
class BarvyPrihlaseni {
  const BarvyPrihlaseni._({
    required this.text,
    required this.vedlejsi,
    required this.hlavni,
    required this.naHlavnim,
    required this.druhe,
    required this.druheOkraj,
    required this.upozorneni,
    required this.upozorneniOkraj,
    required this.upozorneniNadpis,
    required this.upozorneniText,
    required this.zaobleni,
  });

  static const naPrechodu = BarvyPrihlaseni._(
    text: Colors.white,
    vedlejsi: AppColors.loginVedlejsi,
    hlavni: Colors.white,
    naHlavnim: AppColors.primary,
    druhe: AppColors.loginTlacitko,
    druheOkraj: AppColors.loginTlacitkoOkraj,
    upozorneni: AppColors.upozorneniTmave,
    upozorneniOkraj: AppColors.upozorneniTmaveOkraj,
    upozorneniNadpis: AppColors.upozorneniZluta,
    upozorneniText: AppColors.upozorneniTmaveText,
    zaobleni: Radii.card,
  );

  factory BarvyPrihlaseni.naPlose(BuildContext context) {
    final palette = context.palette;
    final tmavy = context.isDarkMode;
    return BarvyPrihlaseni._(
      text: palette.text,
      vedlejsi: palette.muted2,
      hlavni: AppColors.repairBlue,
      naHlavnim: Colors.white,
      druhe: palette.card,
      druheOkraj: tmavy ? palette.hairline2 : AppColors.neutralLight,
      upozorneni: tmavy
          ? AppColors.upozorneniTmave
          : AppColors.upozorneniSvetle,
      upozorneniOkraj: tmavy
          ? AppColors.upozorneniTmaveOkraj
          : AppColors.upozorneniSvetleOkraj,
      upozorneniNadpis: tmavy
          ? AppColors.upozorneniZluta
          : AppColors.upozorneniSvetleNadpis,
      upozorneniText: tmavy ? AppColors.upozorneniTmaveText : palette.text,
      zaobleni: Radii.button,
    );
  }

  final Color text;
  final Color vedlejsi;
  final Color hlavni;
  final Color naHlavnim;
  final Color druhe;
  final Color druheOkraj;
  final Color upozorneni;
  final Color upozorneniOkraj;
  final Color upozorneniNadpis;
  final Color upozorneniText;
  final double zaobleni;
}

/// Kolečko s iniciálami a jméno toho, kdo se odemyká.
class UcetPrihlaseni extends StatelessWidget {
  const UcetPrihlaseni({
    super.key,
    required this.ucet,
    required this.barvy,
    this.nizke = false,
  });

  final Employee ucet;
  final BarvyPrihlaseni barvy;

  /// Telefon naležato - menší, ať se vejde na výšku.
  final bool nizke;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('prihlaseni-ucet'),
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Container(
            width: nizke ? 56 : 88,
            height: nizke ? 56 : 88,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.repairBlue,
              shape: BoxShape.circle,
            ),
            child: Text(
              ucet.initials,
              // Kolečko se s písmem nezvětšuje, písmeno by z něj vylezlo.
              textScaler: TextScaler.noScaling,
              style: AppTextStyles.loginTitle.copyWith(
                fontSize: nizke ? 20 : 30,
                letterSpacing: 0,
                color: Colors.white,
              ),
            ),
          ),
        ),
        SizedBox(height: nizke ? Insets.xs : Insets.xl),
        Text(
          ucet.displayName,
          textAlign: TextAlign.center,
          style: AppTextStyles.loginTitle.copyWith(
            fontSize: nizke ? 22 : 26,
            height: 1.2,
            letterSpacing: -0.3,
            color: barvy.text,
          ),
        ),
        const SizedBox(height: Insets.xxs),
        Text(
          'Firemní účet RENOCAR',
          textAlign: TextAlign.center,
          style: AppTextStyles.noteText.copyWith(color: barvy.vedlejsi),
        ),
      ],
    );
  }
}

/// Upozornění a tlačítka - na telefonu i na tabletu stejná.
class OvladaniPrihlaseni extends StatelessWidget {
  const OvladaniPrihlaseni({
    super.key,
    required this.pohled,
    required this.barvy,
    required this.bezi,
    required this.onAkce,
    this.nizke = false,
  });

  final PohledPrihlaseni pohled;
  final BarvyPrihlaseni barvy;

  /// Kterým tlačítkem se právě ověřuje, nebo `null`.
  final AkcePrihlaseni? bezi;
  final void Function(TlacitkoPrihlaseni) onAkce;

  /// Telefon naležato - nižší tlačítka.
  final bool nizke;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pohled.upozorneni case final upozorneni?) ...[
          _Upozorneni(upozorneni: upozorneni, barvy: barvy),
          const SizedBox(height: Insets.base),
        ],
        _tlacitko(pohled.hlavni, hlavni: true),
        if (pohled.vedlejsi case final vedlejsi?) ...[
          const SizedBox(height: Insets.base),
          _tlacitko(vedlejsi, hlavni: false),
        ],
      ],
    );
  }

  Widget _tlacitko(TlacitkoPrihlaseni tlacitko, {required bool hlavni}) =>
      _Tlacitko(
        key: Key('prihlaseni-${tlacitko.akce.name}'),
        tlacitko: tlacitko,
        hlavni: hlavni,
        obliceje: pohled.biometrieObliceje,
        barvy: barvy,
        bezi: bezi == tlacitko.akce,
        vyska: nizke ? 48 : Sizes.primaryButtonHeight,
        onTap: bezi == null ? () => onAkce(tlacitko) : null,
      );
}

class _Tlacitko extends StatelessWidget {
  const _Tlacitko({
    super.key,
    required this.tlacitko,
    required this.hlavni,
    required this.obliceje,
    required this.barvy,
    required this.bezi,
    required this.vyska,
    required this.onTap,
  });

  final TlacitkoPrihlaseni tlacitko;
  final bool hlavni;
  final bool obliceje;
  final BarvyPrihlaseni barvy;
  final bool bezi;
  final double vyska;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final barva = hlavni ? barvy.naHlavnim : barvy.text;
    final podklad = hlavni ? barvy.hlavni : barvy.druhe;
    // Tlačítko, na které se čeká, nebledne - točí se v něm kolečko.
    final pusobiAktivne = onTap != null || bezi;

    final ikona = bezi
        ? SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: barva,
              semanticsLabel: 'Ověřuji',
            ),
          )
        : switch (tlacitko.akce) {
            AkcePrihlaseni.biometrie =>
              obliceje
                  ? IkonaObliceje(barva: barva)
                  : Icon(Icons.fingerprint_rounded, size: 24, color: barva),
            AkcePrihlaseni.microsoft => _logo(podklad),
            AkcePrihlaseni.zopakovat => null,
          };

    return Opacity(
      opacity: pusobiAktivne ? 1 : 0.55,
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: podklad,
          foregroundColor: barva,
          disabledBackgroundColor: podklad,
          disabledForegroundColor: barva,
          minimumSize: Size.fromHeight(vyska),
          padding: const EdgeInsets.symmetric(
            horizontal: Insets.xl,
            vertical: Insets.md,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(barvy.zaobleni),
            side: hlavni
                ? BorderSide.none
                : BorderSide(color: barvy.druheOkraj),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (ikona != null) ...[
              if (bezi) ikona else ExcludeSemantics(child: ikona),
              const SizedBox(width: Insets.base),
            ],
            Flexible(
              child: Text(
                tlacitko.popisek,
                textAlign: TextAlign.center,
                style: AppTextStyles.buttonLabel.copyWith(
                  fontSize: 17,
                  color: barva,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Na modrém tlačítku by barevné čtverce splývaly - dostanou bílý podklad.
  Widget _logo(Color podklad) => podklad == AppColors.repairBlue
      ? const DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.all(Radius.circular(4)),
          ),
          child: Padding(padding: EdgeInsets.all(4), child: MicrosoftLogo()),
        )
      : const MicrosoftLogo();
}

class _Upozorneni extends StatefulWidget {
  const _Upozorneni({required this.upozorneni, required this.barvy});

  final TextUpozorneni upozorneni;
  final BarvyPrihlaseni barvy;

  @override
  State<_Upozorneni> createState() => _UpozorneniState();
}

class _UpozorneniState extends State<_Upozorneni> {
  @override
  void initState() {
    super.initState();
    _precti();
  }

  @override
  void didUpdateWidget(_Upozorneni old) {
    super.didUpdateWidget(old);
    if (old.upozorneni.nadpis != widget.upozorneni.nadpis) _precti();
  }

  /// Android přečte živou oblast sám, VoiceOver ji nezná a musí se mu říct.
  void _precti() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || Theme.of(context).platform != TargetPlatform.iOS) return;
      SemanticsService.sendAnnouncement(
        View.of(context),
        '${widget.upozorneni.nadpis}. ${widget.upozorneni.text}',
        TextDirection.ltr,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final barvy = widget.barvy;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        key: const Key('prihlaseni-upozorneni'),
        padding: const EdgeInsets.all(Insets.xl),
        decoration: BoxDecoration(
          color: barvy.upozorneni,
          borderRadius: BorderRadius.circular(barvy.zaobleni),
          border: Border.all(color: barvy.upozorneniOkraj),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(
                widget.upozorneni.bezSite
                    ? Icons.wifi_off_rounded
                    : Icons.error_outline_rounded,
                size: 22,
                color: barvy.upozorneniNadpis,
              ),
            ),
            const SizedBox(width: Insets.base),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.upozorneni.nadpis,
                    style: AppTextStyles.sectionTitle.copyWith(
                      color: barvy.upozorneniNadpis,
                    ),
                  ),
                  const SizedBox(height: Insets.xxs),
                  Text(
                    widget.upozorneni.text,
                    style: AppTextStyles.noteText.copyWith(
                      height: 1.4,
                      color: barvy.upozorneniText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Vysvětlivka pod tlačítky, každá věta na svém řádku.
class NapovedaPrihlaseni extends StatelessWidget {
  const NapovedaPrihlaseni({
    super.key,
    required this.vety,
    required this.barvy,
  });

  final List<String> vety;
  final BarvyPrihlaseni barvy;

  @override
  Widget build(BuildContext context) => vety.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: Insets.xl),
          child: Text(
            vety.join('\n'),
            textAlign: TextAlign.center,
            style: AppTextStyles.noteText.copyWith(color: barvy.vedlejsi),
          ),
        );
}

/// Žlutý štítek, když jsou v nastavení zapnutá ukázková data.
class StitekUkazkovychDat extends StatelessWidget {
  const StitekUkazkovychDat({super.key});

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('prihlaseni-ukazkova-data'),
    padding: const EdgeInsets.symmetric(
      horizontal: Insets.md,
      vertical: Insets.xxs,
    ),
    decoration: BoxDecoration(
      color: AppColors.upozorneniZluta,
      borderRadius: BorderRadius.circular(Radii.badge),
    ),
    child: Text(
      'Ukázková data',
      style: AppTextStyles.badge.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppColors.stitekUkazkyText,
      ),
    ),
  );
}
