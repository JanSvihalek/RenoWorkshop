import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/soubory/docasne_soubory.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';
import '../../../settings/domain/entities/nastaveni.dart';
import '../../../settings/presentation/controllers/nastaveni_controller.dart';
import '../../data/prubezne_cteni.dart';
import '../../domain/entities/kod_vozidla.dart';
import '../controllers/orders_providers.dart';
import '../../domain/entities/vyrez_snimku.dart';
import '../controllers/ramecek_skeneru.dart';
import 'package:flutter/services.dart';

/// Načtení VINu nebo SPZ fotoaparátem.
///
/// Vlastní náhled s rámečkem, ne systémový fotoaparát: mechanik vidí, kam
/// má mířit, a je to o dvě klepnutí míň. V rámečku je i světlo, protože
/// štítek s VINem bývá na tmavém místě pod kapotou.
///
/// Snímek se pořizuje spouští. S volbou „Rozpoznat SPZ bez spouště"
/// skener navíc průběžně čte obraz a SPZ v rámečku vyhledá sám
/// (prubezne_cteni.dart); spoušť zůstává pro VIN a pro případ, že se
/// průběžné čtení na daném zařízení nechytí.
class SkenerScreen extends ConsumerStatefulWidget {
  const SkenerScreen({
    super.key,
    required this.onNalezeno,
    required this.onBack,
    this.onRucne,
    this.jenObalky = false,
  });

  /// Skener obálky s klíčem (příjem, detail): čte jen QR kódy obálek,
  /// průběžně a bez ohledu na nastavení - QR se přečte spolehlivě
  /// a technik má jen namířit.
  final bool jenObalky;

  /// Vrací vybraný kód. Prázdné pole znamená, že se nic nenašlo.
  final void Function(KodVozidla kod) onNalezeno;
  final VoidCallback onBack;

  /// Zavřít skener a psát do pole. `null` tlačítko schová - u seznamu
  /// zakázek je pole hledání vidět hned po zavření.
  final VoidCallback? onRucne;

  @override
  ConsumerState<SkenerScreen> createState() => _SkenerScreenState();
}

class _SkenerScreenState extends ConsumerState<SkenerScreen> {
  CameraController? _kamera;
  bool _pripravuje = true;
  bool _pracuje = false;
  bool _svetlo = false;
  String? _chyba;

  /// Rámeček i plocha, ke které patří. Podle ní se přepočítá na výřez
  /// z fotky, takže musí odpovídat tomu, co člověk vidí.
  RamecekSkeneru? _ramecek;
  bool _menilRamecek = false;

  /// Průběžné čtení: u obálek vždy, jinak podle volby v nastavení (stav
  /// při otevření - přepnutí uprostřed skenování se neprojeví).
  late final bool _samo =
      widget.jenObalky || ref.read(nastaveniProvider).samoRozpoznatSpz;
  final _potvrzeni = PotvrzeniSpz();
  bool _zpracovavaSnimek = false;
  bool _nalezeno = false;

  /// Načtený kód, který se právě předává - rámeček na chvilku zezelená
  /// (QR zakázky od 9. 12. 2026, SPZ, VIN a obálky od 10. 12.).
  KodVozidla? _nacteno;
  DateTime _posledniSnimek = DateTime.fromMillisecondsSinceEpoch(0);

  /// Jak často se čte snímek. Častěji to nemá smysl - čtení trvá kolem
  /// desetiny vteřiny a zbytečně by se vybíjela baterie.
  static const _rozestupCteni = Duration(milliseconds: 350);

  @override
  void initState() {
    super.initState();
    _spustKameru();
  }

  @override
  void dispose() {
    _kamera?.dispose();
    super.dispose();
  }

  Future<void> _spustKameru() async {
    try {
      final kamery = await availableCameras();
      final zadni = kamery.firstWhere(
        (k) => k.lensDirection == CameraLensDirection.back,
        orElse: () => kamery.first,
      );

      final controller = CameraController(
        zadni,
        // Vyšší rozlišení kvůli malému písmu na štítku; nižší by se
        // sice přeneslo rychleji, ale VIN by se často nepřečetl.
        ResolutionPreset.high,
        enableAudio: false,
        // Formát, který ML Kit přečte bez převodu - jen pro průběžné
        // čtení, jinak zůstává výchozí.
        imageFormatGroup: _samo ? formatProCteni : null,
      );
      try {
        await controller.initialize();
      } catch (_) {
        await controller.dispose();
        rethrow;
      }
      // Ostření na blízko - štítek se fotí z dvaceti centimetrů. Jen pokus:
      // zařízení s pevným ostřením nastavení odmítne a skener musí běžet
      // i tak.
      try {
        await controller.setFocusMode(FocusMode.auto);
      } on CameraException {
        // Pevné ostření - není co nastavovat.
      }

      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _kamera = controller;
        _pripravuje = false;
      });
      if (_samo) await _spustCteni();
    } on CameraException catch (chyba) {
      if (!mounted) return;
      setState(() {
        _pripravuje = false;
        _chyba = chyba.code == 'CameraAccessDenied'
            ? 'Aplikace nemá přístup k fotoaparátu. Povolte ho v nastavení telefonu.'
            : 'Fotoaparát se nepodařilo spustit (${chyba.code}).';
      });
    } catch (_) {
      // Zařízení bez fotoaparátu nebo plugin, který se nenačetl. Radši
      // hláška a funkční tlačítko Zavřít než spadlá obrazovka.
      if (!mounted) return;
      setState(() {
        _pripravuje = false;
        _chyba = 'Fotoaparát není k dispozici.';
      });
    }
  }

  /// Začne posílat snímky náhledu ke čtení. Když to zařízení neumí,
  /// zbývá spoušť - nic se nehlásí.
  Future<void> _spustCteni() async {
    final kamera = _kamera;
    if (kamera == null || kamera.value.isStreamingImages || _nalezeno) return;
    _potvrzeni.vynuluj();
    try {
      await kamera.startImageStream(_noveSnimek);
    } on CameraException {
      // Bez průběžného čtení - spoušť funguje dál.
    }
  }

  Future<void> _zastavCteni() async {
    final kamera = _kamera;
    if (kamera == null || !kamera.value.isStreamingImages) return;
    try {
      await kamera.stopImageStream();
    } on CameraException {
      // Už neběží.
    }
  }

  /// Snímek z náhledu. Čte se jen jeden naráz a nejvýš po
  /// [_rozestupCteni], ostatní se zahodí.
  void _noveSnimek(CameraImage snimek) {
    if (_zpracovavaSnimek || _pracuje || _nalezeno || !mounted) return;
    final ted = DateTime.now();
    if (ted.difference(_posledniSnimek) < _rozestupCteni) return;
    _posledniSnimek = ted;
    _zpracovavaSnimek = true;
    _prectiSnimek(snimek).whenComplete(() => _zpracovavaSnimek = false);
  }

  Future<void> _prectiSnimek(CameraImage snimek) async {
    final kamera = _kamera;
    final ramecek = _ramecek;
    if (kamera == null || ramecek == null) return;

    final otoceni = otoceniSnimku(
      ios: Platform.isIOS,
      snimac: kamera.description.sensorOrientation,
      zarizeni: kamera.value.deviceOrientation,
      snimek: Size(snimek.width.toDouble(), snimek.height.toDouble()),
      plocha: ramecek.plocha,
      predni: kamera.description.lensDirection == CameraLensDirection.front,
    );
    if (otoceni == null) return;
    final obraz = obrazProCteni(snimek, otoceni);
    if (obraz == null) return;

    // Rámeček z obrazovky do souřadnic snímku - stejně jako u spouště.
    final oblast = sRezervou(
      VyrezSnimku.prepocti(
        snimek: vzprimenaVelikost(
          Size(snimek.width.toDouble(), snimek.height.toDouble()),
          otoceni,
        ),
        plocha: ramecek.plocha,
        ramecek: ramecek.obdelnik,
      ),
    );

    final List<KodVozidla> kody;
    try {
      kody = await ref
          .read(skenerProvider)
          .prectiObraz(obraz, oblast, jenQr: widget.jenObalky);
    } catch (_) {
      // Jeden nepřečtený snímek nevadí, přijde další.
      return;
    }
    if (!mounted || _pracuje || _nalezeno) return;

    // Skener obálky bere jen obálky - QR zakázky by se vrátil jako obálka.
    final spz = _potvrzeni.pridej(
      widget.jenObalky
          ? kody.where((k) => k.druh == DruhKodu.obalka).toList()
          : kody,
    );
    if (spz == null) return;
    _nalezeno = true;
    await _zastavCteni();
    // Technik se nedívá na displej, ale na SPZ - ať ví, že je hotovo.
    await HapticFeedback.mediumImpact();
    if (mounted) await _predej(spz);
  }

  /// Předá nalezený kód dál. Předtím se na chvilku ukáže zelený rámeček
  /// s tím, co se načetlo (SPZ, VIN, obálka, zakázka) - ať je jasné, že
  /// je hotovo a co se s tím děje.
  Future<void> _predej(KodVozidla kod, {bool zavibruj = false}) async {
    setState(() => _nacteno = kod);
    if (zavibruj) await HapticFeedback.mediumImpact();
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (mounted) widget.onNalezeno(kod);
  }

  Future<void> _prepniSvetlo() async {
    final kamera = _kamera;
    if (kamera == null) return;
    try {
      await kamera.setFlashMode(_svetlo ? FlashMode.off : FlashMode.torch);
      setState(() => _svetlo = !_svetlo);
    } on CameraException {
      // Některá zařízení svítilnu při náhledu neumí - není to důvod
      // cokoli hlásit, jen se tlačítko chová jako by nic.
    }
  }

  /// Rámeček pro danou plochu. Při prvním sestavení se založí výchozí,
  /// po otočení telefonu se přepočítá, jinak se vrátí ten, který si
  /// uživatel nastavil.
  RamecekSkeneru _ramecekPro(
    Size plocha, {
    required double vlevo,
    required double vpravo,
  }) {
    final soucasny = _ramecek;
    final novy = soucasny == null
        ? RamecekSkeneru.vychozi(plocha, vlevo: vlevo, vpravo: vpravo)
        : soucasny.sPlochou(plocha).sOkraji(vlevo: vlevo, vpravo: vpravo);
    _ramecek = novy;
    return novy;
  }

  /// Tažení za jednu stranu. Ostatní zůstanou, kde byly.
  void _tahniStranu(StranaRamecku strana, Offset posun) {
    final soucasny = _ramecek;
    if (soucasny == null) return;

    setState(() {
      _ramecek = soucasny.tahni(strana, posun);
      _menilRamecek = true;
    });
  }

  /// Jeden prst posouvá celý rámeček, dva mění velikost. Obojí přes
  /// stejné gesto, protože se počet prstů může během tahu změnit.
  void _menRamecek(ScaleUpdateDetails detaily) {
    final soucasny = _ramecek;
    if (soucasny == null) return;

    setState(() {
      _ramecek = detaily.pointerCount < 2
          ? soucasny.posunuty(detaily.focalPointDelta)
          : soucasny.zvetseny(
              vodorovne: detaily.horizontalScale,
              svisle: detaily.verticalScale,
            );
      _menilRamecek = true;
    });
  }

  void _vratRamecek() {
    final soucasny = _ramecek;
    if (soucasny == null) return;

    setState(() {
      _ramecek = RamecekSkeneru.vychozi(
        soucasny.plocha,
        vlevo: soucasny.vlevo,
        vpravo: soucasny.vpravo,
      );
      _menilRamecek = true;
    });
  }

  Future<void> _vyfot() async {
    final kamera = _kamera;
    if (kamera == null || _pracuje || _nalezeno) return;

    setState(() => _pracuje = true);
    // Fotit a zároveň posílat snímky ke čtení některá zařízení neumí.
    await _zastavCteni();
    try {
      final snimek = await kamera.takePicture();
      final ramecek = _ramecek;
      final precteno = await ref
          .read(skenerProvider)
          .precti(
            snimek.path,
            ramecek: ramecek?.obdelnik,
            plochaNahledu: ramecek?.plocha,
          )
          .whenComplete(() => unawaited(smazSnimek(snimek.path)));
      final kody = widget.jenObalky
          ? precteno.where((k) => k.druh == DruhKodu.obalka).toList()
          : precteno;

      if (!mounted) return;
      if (kody.isEmpty) {
        _pokracujVeCteni();
        _zprava(
          widget.jenObalky
              ? 'QR kód obálky se nenašel. Zkuste to blíž, nebo přisviťte.'
              : 'Nic se nenašlo. Zkuste to blíž, nebo přisviťte.',
        );
        return;
      }

      final vybrany = kody.length == 1 ? kody.single : await _vyberKod(kody);
      if (!mounted) return;
      if (vybrany == null) {
        _pokracujVeCteni();
        return;
      }
      _nalezeno = true;
      await _predej(vybrany, zavibruj: true);
    } catch (chyba) {
      if (!mounted) return;
      _pokracujVeCteni();
      _zprava('Snímek se nepodařilo zpracovat: $chyba');
    }
  }

  /// Po spoušti bez výsledku zpátky k míření - i průběžné čtení.
  void _pokracujVeCteni() {
    setState(() => _pracuje = false);
    if (_samo) _spustCteni();
  }

  Future<KodVozidla?> _vyberKod(List<KodVozidla> kody) {
    return showModalBottomSheet<KodVozidla>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(Insets.xl),
              child: Text('Co se má hledat?'),
            ),
            for (final kod in kody)
              ListTile(
                leading: Icon(
                  kod.druh == DruhKodu.vin
                      ? Icons.tag_rounded
                      : Icons.directions_car_rounded,
                ),
                title: Text(kod.hodnota),
                subtitle: Text(kod.druh.label),
                onTap: () => Navigator.of(context).pop(kod),
              ),
            const SizedBox(height: Insets.sm),
          ],
        ),
      ),
    );
  }

  void _zprava(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final kamera = _kamera;
    final spoust = ref.watch(nastaveniProvider).spoust;
    final bezpecne = MediaQuery.paddingOf(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Obrazovka zůstává tmavá i ve světlém vzhledu - bílé hodiny
      // a baterie, jinak by na tmavém pozadí zmizely.
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: LayoutBuilder(
          builder: (context, constraints) {
            // Spoušť na boku: rámeček se vyhne pruhu s tlačítky, jinak by je
            // na úzkém telefonu překrýval a za okraj pod nimi by nešlo vzít.
            final ramecek = _ramecekPro(
              constraints.biggest,
              vlevo: spoust == UmisteniSpouste.vlevo
                  ? bezpecne.left + _Ovladani.sirkaPruhu
                  : RamecekSkeneru.okraj,
              vpravo: spoust == UmisteniSpouste.vpravo
                  ? bezpecne.right + _Ovladani.sirkaPruhu
                  : RamecekSkeneru.okraj,
            );

            return Stack(
              fit: StackFit.expand,
              children: [
                if (kamera != null)
                  FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox.fromSize(
                      size: VyrezSnimku.velikostNahledu(
                        nahledKamery:
                            kamera.value.previewSize ?? const Size(16, 9),
                        plocha: constraints.biggest,
                      ),
                      child: CameraPreview(kamera),
                    ),
                  ),
                if (_pripravuje)
                  const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
                if (_chyba != null) _Chyba(text: _chyba!),
                if (kamera != null)
                  GestureDetector(
                    // Celá plocha náhledu, ať se nemusí trefovat do rámečku.
                    behavior: HitTestBehavior.opaque,
                    onScaleUpdate: _menRamecek,
                    onDoubleTap: _vratRamecek,
                    child: RamecekNahledu(
                      ramecek: ramecek.obdelnik,
                      napoveda: widget.jenObalky
                          ? 'Namiřte na QR kód obálky s klíčem'
                          : _samo
                          ? 'Namiřte na SPZ nebo QR kód. VIN vyfoťte spouští.'
                          : 'Namiřte na VIN, SPZ nebo QR kód',
                      ukazNapovedu: !_menilRamecek,
                      nacteno: _nacteno,
                      onTahni: _tahniStranu,
                    ),
                  ),
                // Až za rámečkem, aby tlačítka dostala doteky přednostně.
                _Ovladani(
                  umisteni: spoust,
                  svetlo: _svetlo,
                  pracuje: _pracuje,
                  muzeFotit: kamera != null && _chyba == null,
                  onSvetlo: _prepniSvetlo,
                  onVyfot: _vyfot,
                  onZpet: widget.onBack,
                  onRucne: widget.onRucne,
                  titulek: widget.jenObalky
                      ? 'Naskenujte QR kód obálky s klíčem'
                      : 'Naskenujte SPZ, VIN nebo QR kód zakázky',
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Rámeček, kam mířit. Okolí je ztmavené, ať je jasné, co se čte —
/// a čte se doopravdy jen jeho obsah, snímek se na něj ořízne.
/// Rámeček, do kterého se míří, s nápovědou pod ním.
@visibleForTesting
class RamecekNahledu extends StatelessWidget {
  const RamecekNahledu({
    super.key,
    required this.ramecek,
    required this.napoveda,
    required this.ukazNapovedu,
    required this.onTahni,
    this.nacteno,
  });

  final Rect ramecek;

  /// Co a jak se čte - podle režimu skeneru.
  final String napoveda;

  /// Napoví, jak se velikost mění. Zmizí, jakmile to člověk jednou udělá —
  /// pak už jen překáží.
  final bool ukazNapovedu;

  final void Function(StranaRamecku strana, Offset posun) onTahni;

  /// Načtený kód: zelený rámeček a místo nápovědy co se načetlo a co se
  /// děje - „SPZ 1AB 2345 · hledám…“, „Zakázka … · otevírám…“.
  final KodVozidla? nacteno;

  /// Text pod zeleným rámečkem podle druhu kódu.
  static String popisNacteneho(KodVozidla kod) => switch (kod.druh) {
    DruhKodu.zakazka => 'Zakázka ${kod.hodnota} · otevírám…',
    DruhKodu.obalka => 'Obálka ${kod.hodnota} · načteno',
    DruhKodu.spz ||
    DruhKodu.vin => '${kod.druh.label} ${kod.hodnota} · hledám…',
  };

  @override
  Widget build(BuildContext context) {
    if (ramecek.isEmpty) return const SizedBox.shrink();
    final nacteno = this.nacteno;

    final okraje = EdgeInsets.only(left: ramecek.left, top: ramecek.top);
    final tvar = BorderRadius.circular(Radii.button);

    return Stack(
      children: [
        ColorFiltered(
          colorFilter: ColorFilter.mode(
            Colors.black.withValues(alpha: 0.55),
            BlendMode.srcOut,
          ),
          child: Stack(
            children: [
              Container(
                decoration: const BoxDecoration(
                  color: Colors.black,
                  backgroundBlendMode: BlendMode.dstOut,
                ),
              ),
              Padding(
                padding: okraje,
                child: Container(
                  width: ramecek.width,
                  height: ramecek.height,
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: tvar,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: okraje,
          child: AnimatedContainer(
            key: Key(
              nacteno == null ? 'skener-ramecek' : 'skener-ramecek-nacteno',
            ),
            duration: const Duration(milliseconds: 150),
            width: ramecek.width,
            height: ramecek.height,
            decoration: BoxDecoration(
              color: nacteno == null
                  ? null
                  : AppColors.readyGreen.withValues(alpha: 0.18),
              border: Border.all(
                color: nacteno == null
                    ? AppColors.accent
                    : AppColors.readyGreen,
                width: nacteno == null ? 2 : 3,
              ),
              borderRadius: tvar,
            ),
          ),
        ),
        // Úchyty až nad rámečkem, aby doteky bral tah za stranu, ne
        // gesto pod nimi.
        _Uchyt(
          strana: StranaRamecku.vlevo,
          stred: Offset(ramecek.left, ramecek.center.dy),
          onTahni: onTahni,
        ),
        _Uchyt(
          strana: StranaRamecku.vpravo,
          stred: Offset(ramecek.right, ramecek.center.dy),
          onTahni: onTahni,
        ),
        _Uchyt(
          strana: StranaRamecku.nahore,
          stred: Offset(ramecek.center.dx, ramecek.top),
          onTahni: onTahni,
        ),
        _Uchyt(
          strana: StranaRamecku.dole,
          stred: Offset(ramecek.center.dx, ramecek.bottom),
          onTahni: onTahni,
        ),
        Positioned(
          top: ramecek.bottom + Insets.giant,
          left: Insets.xl,
          right: Insets.xl,
          child: Column(
            children: [
              if (nacteno != null)
                Text(
                  popisNacteneho(nacteno),
                  key: const Key('skener-nacteno'),
                  textAlign: TextAlign.center,
                  style: AppTextStyles.cardBody.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                )
              else
                Text(
                  napoveda,
                  key: const Key('napoveda-skeneru'),
                  textAlign: TextAlign.center,
                  style: AppTextStyles.cardBody.copyWith(color: Colors.white),
                ),
              if (ukazNapovedu && nacteno == null) ...[
                const SizedBox(height: Insets.xs),
                Text(
                  'Táhněte za strany rámečku, dvojklik ho vrátí zpět',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.cardBody.copyWith(
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Úchyt na straně rámečku. Táhne se jedním prstem a hýbe jen svou stranou.
class _Uchyt extends StatelessWidget {
  const _Uchyt({
    required this.strana,
    required this.stred,
    required this.onTahni,
  });

  final StranaRamecku strana;

  /// Střed úchytu na obrazovce — leží přímo na hraně rámečku.
  final Offset stred;

  final void Function(StranaRamecku strana, Offset posun) onTahni;

  /// Doteková plocha na rukavici; čára samotná je mnohem tenčí.
  static const double _plocha = Sizes.minTouchTarget;

  @override
  Widget build(BuildContext context) {
    final naVysku =
        strana == StranaRamecku.vlevo || strana == StranaRamecku.vpravo;

    return Positioned(
      left: stred.dx - _plocha / 2,
      top: stred.dy - _plocha / 2,
      width: _plocha,
      height: _plocha,
      child: Semantics(
        label: 'Změnit velikost rámečku',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (detaily) => onTahni(strana, detaily.delta),
          child: Center(
            child: Container(
              width: naVysku ? 5 : 30,
              height: naVysku ? 30 : 5,
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(Radii.badge),
                // Aby byl úchyt vidět i na světlém pozadí.
                border: Border.all(
                  color: Colors.black.withValues(alpha: 0.3),
                  width: 0.5,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Ovladani extends StatelessWidget {
  const _Ovladani({
    required this.umisteni,
    required this.svetlo,
    required this.pracuje,
    required this.muzeFotit,
    required this.onSvetlo,
    required this.onVyfot,
    required this.onZpet,
    this.onRucne,
    required this.titulek,
  });

  /// Co se od technika čeká - velký text v pruhu nahoře.
  final String titulek;

  final UmisteniSpouste umisteni;
  final bool svetlo;
  final bool pracuje;
  final bool muzeFotit;
  final VoidCallback onSvetlo;
  final VoidCallback onVyfot;
  final VoidCallback onZpet;
  final VoidCallback? onRucne;

  /// Šířka pruhu u kraje, který zabírá sloupec se spouští na boku - odstup
  /// od kraje, spoušť a mezera k rámečku.
  static const double sirkaPruhu = Insets.xl + _Spoust.prumer + Insets.xl;

  @override
  Widget build(BuildContext context) {
    final svetlo = IconButton(
      onPressed: muzeFotit ? onSvetlo : null,
      icon: Icon(
        this.svetlo ? Icons.flashlight_on : Icons.flashlight_off,
        color: Colors.white,
      ),
      tooltip: 'Přisvítit',
    );
    final spoust = _Spoust(pracuje: pracuje, onTap: muzeFotit ? onVyfot : null);

    return SafeArea(
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: IconButton(
              onPressed: onZpet,
              icon: const Icon(Icons.close_rounded, color: Colors.white),
              tooltip: 'Zavřít',
            ),
          ),
          // Co se od technika čeká - skener se na Příjmu a Vozidlech
          // otevírá sám, tak ať je hned jasné, proč.
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Insets.xl, 56, Insets.xl, 0),
              // Velká a výrazná - technik se dívá na vůz, ne na displej,
              // a malý popisek přes obraz kamery přehlédne.
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Container(
                  key: const Key('skener-napoveda'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: Insets.xl,
                    vertical: Insets.base,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(Radii.card),
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.7),
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.document_scanner_outlined,
                        color: AppColors.accent,
                        size: 30,
                      ),
                      const SizedBox(width: Insets.base),
                      Flexible(
                        child: Text(
                          titulek,
                          style: AppTextStyles.sectionTitle.copyWith(
                            color: Colors.white,
                            fontSize: 19,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (onRucne != null)
            Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(right: Insets.sm),
                child: TextButton.icon(
                  key: const Key('skener-rucne'),
                  onPressed: onRucne,
                  icon: const Icon(Icons.keyboard_outlined, size: 20),
                  label: const Text('Zadat ručně'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.black38,
                  ),
                ),
              ),
            ),
          switch (umisteni) {
            UmisteniSpouste.dole => Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: Insets.giant),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Štítek s VINem bývá na tmavém místě pod kapotou.
                    svetlo,
                    const SizedBox(width: Insets.giant),
                    spoust,
                    const SizedBox(width: Insets.giant),
                    // Protiváha svítilny, ať je spoušť opravdu uprostřed.
                    const SizedBox(width: 48),
                  ],
                ),
              ),
            ),
            // Na boku uprostřed výšky - tam, kam sahá palec ruky, která
            // tablet drží. Svítilna nad spouští, ať ji palec nezakrývá.
            UmisteniSpouste.vlevo || UmisteniSpouste.vpravo => Align(
              alignment: umisteni == UmisteniSpouste.vlevo
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Insets.xl),
                child: Column(
                  key: const Key('spoust-na-boku'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    svetlo,
                    const SizedBox(height: Insets.xl),
                    spoust,
                  ],
                ),
              ),
            ),
          },
        ],
      ),
    );
  }
}

class _Spoust extends StatelessWidget {
  const _Spoust({required this.pracuje, required this.onTap});

  static const double prumer = 72;

  final bool pracuje;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Vyfotit',
      child: GestureDetector(
        onTap: pracuje ? null : onTap,
        child: Container(
          width: prumer,
          height: prumer,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: onTap == null ? 0.3 : 1),
            border: Border.all(color: Colors.white54, width: 4),
          ),
          child: pracuje
              ? const Padding(
                  padding: EdgeInsets.all(Insets.xxl),
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : null,
        ),
      ),
    );
  }
}

class _Chyba extends StatelessWidget {
  const _Chyba({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Insets.giant),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.no_photography_outlined,
              color: Colors.white54,
              size: 44,
            ),
            const SizedBox(height: Insets.lg),
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppTextStyles.cardBody.copyWith(color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}
