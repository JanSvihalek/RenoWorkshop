import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/layout/rozlozeni.dart';
import '../../../../core/platform/kanal_zarizeni.dart';
import '../../../../core/soubory/docasne_soubory.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';
import '../../../orders/domain/entities/vyrez_snimku.dart';
import '../../../orders/presentation/controllers/orders_providers.dart';
import '../../../settings/domain/entities/nastaveni.dart';
import '../../../settings/presentation/controllers/nastaveni_controller.dart';
import '../../domain/entities/fotka.dart';
import '../controllers/foceni_controller.dart';
import '../controllers/fotky_providers.dart';
import '../widgets/foceni_okno.dart';
import '../widgets/foceni_panel.dart';
import '../widgets/foceni_snimky.dart';
import '../widgets/zvetseny_snimek.dart';

/// Sériové focení do jedné kategorie fotodokumentace.
///
/// Vlastní obrazovka nad kamerou, ne systémový fotoaparát: fotí se jedna
/// fotka za druhou bez znovuotevírání, spoušť je tam, kam si ji technik
/// dal v nastavení, a oprávnění ke kameře řeší stejné místo jako skener.
/// Na Androidu by systémový fotoaparát při neudělení oprávnění spadl.
///
/// Samotné focení nic neodesílá. Na telefonu se snímky nejdřív zkontrolují
/// a teprve odtud jdou na server; na tabletu na šířku je kontrola pořád
/// vidět v panelu vlevo.
class SerioveFoceniScreen extends ConsumerStatefulWidget {
  const SerioveFoceniScreen({
    super.key,
    required this.orderId,
    required this.kategorie,
    this.zacitKontrolou = false,
    this.navrat = 'Zpět na zakázku',
  });

  final String orderId;
  final KategorieFotky kategorie;

  /// Rovnou ke kontrole snímků, které zbyly z dřívějška.
  final bool zacitKontrolou;

  /// Tlačítko po nahrání - podle toho, odkud se focení otevřelo.
  final String navrat;

  @override
  ConsumerState<SerioveFoceniScreen> createState() =>
      _SerioveFoceniScreenState();
}

enum _Tvar { telefon, telefonNaSirku, tablet }

enum _Odchod { nahrat, foceni, zahodit }

class _SerioveFoceniScreenState extends ConsumerState<SerioveFoceniScreen> {
  late final _klic = (widget.orderId, widget.kategorie);

  // Přečtené předem - při zavírání obrazovky už `ref` použít nejde.
  late final FoceniController _ovladani;
  late final KanalZarizeni _zarizeni;
  late final AppLifecycleListener _zivot;
  final ScrollController _posunPanelu = ScrollController();

  CameraController? _kamera;
  String? _chyba;

  /// Fotoaparát není povolený - pomůže jen nastavení telefonu.
  bool _nepovoleno = false;
  bool _foti = false;

  FlashMode _blesk = FlashMode.off;

  /// Tablet blesk nemá; pozná se to až podle odmítnutí a tlačítko pak zmizí.
  bool _maBlesk = true;

  /// Telefon: místo fotoaparátu je vidět kontrola snímků.
  late bool _kontrola = widget.zacitKontrolou;

  /// Klíč zvětšeného snímku.
  String? _zvetseny;

  /// Okno „Zastavit nahrávání?", dokud je otevřené.
  BuildContext? _oknoZastaveni;

  @override
  void initState() {
    super.initState();
    _zarizeni = ref.read(kanalZarizeniProvider);
    _ovladani = ref.read(foceniProvider(_klic).notifier)..otevreno();
    _zivot = AppLifecycleListener(
      // Technik fotoaparát mezitím povolil v nastavení.
      onResume: () {
        if (_kamera == null && _chyba != null) unawaited(_spust());
      },
    );
    unawaited(_spust());
  }

  @override
  void dispose() {
    _zivot.dispose();
    _posunPanelu.dispose();
    unawaited(_kamera?.dispose());
    unawaited(_zarizeni.nezhasinej(false));
    // Až po zavření obrazovky - uprostřed něj se stav měnit nesmí.
    final ovladani = _ovladani;
    scheduleMicrotask(ovladani.zavreno);
    super.dispose();
  }

  Future<void> _spust() async {
    if (_chyba != null) setState(() => _chyba = null);
    try {
      final kamery = await availableCameras();
      final zadni = kamery.firstWhere(
        (k) => k.lensDirection == CameraLensDirection.back,
        orElse: () => kamery.first,
      );
      final kamera = CameraController(
        zadni,
        // Dokumentace poškození potřebuje detail - plné rozlišení se před
        // nahráním zmenší na 2000 px v pozadí.
        ResolutionPreset.max,
        enableAudio: false,
      );
      try {
        await kamera.initialize();
      } catch (_) {
        await kamera.dispose();
        rethrow;
      }
      // Začíná se bez blesku - odlesky na laku schovají škrábance. Jen
      // pokus: tablet bez blesku nastavení odmítne (setFlashModeFailed)
      // a kvůli tomu se focení nesmí zastavit.
      try {
        await kamera.setFlashMode(FlashMode.off);
      } on CameraException {
        if (mounted) setState(() => _maBlesk = false);
      }
      if (!mounted) {
        await kamera.dispose();
        return;
      }
      setState(() => _kamera = kamera);
    } on CameraException catch (chyba) {
      if (!mounted) return;
      setState(() {
        _nepovoleno = const {
          'CameraAccessDenied',
          'CameraAccessDeniedWithoutPrompt',
          'CameraAccessRestricted',
        }.contains(chyba.code);
        _chyba = _nepovoleno
            ? 'Aplikace nemá přístup k fotoaparátu. Povolte ho v nastavení '
                  'zařízení a vraťte se sem.'
            : 'Fotoaparát se nepodařilo spustit (${chyba.code}).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _chyba = 'Fotoaparát není k dispozici.');
    }
  }

  void _oznam(String zprava) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(zprava)));
  }

  /// Přepíná vypnuto → automaticky → zapnuto. Když zařízení blesk nemá,
  /// tlačítko po prvním pokusu zmizí.
  Future<void> _prepniBlesk() async {
    final kamera = _kamera;
    if (kamera == null) return;
    final novy = switch (_blesk) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.always,
      _ => FlashMode.off,
    };
    try {
      await kamera.setFlashMode(novy);
      if (mounted) setState(() => _blesk = novy);
    } on CameraException {
      if (!mounted) return;
      setState(() => _maBlesk = false);
      _oznam('Tohle zařízení blesk nemá.');
    }
  }

  Future<void> _vyfot() async {
    final kamera = _kamera;
    if (kamera == null || _foti) return;

    setState(() => _foti = true);
    try {
      final snimek = await kamera.takePicture();
      final data = await File(snimek.path).readAsBytes();
      unawaited(smazSnimek(snimek.path));
      // Obrazovku mezitím něco zavřelo - o snímku by nikdo nevěděl.
      if (mounted) _ovladani.vyfoceno(data);
    } on FileSystemException {
      _oznam(
        'Fotku se nepodařilo uložit. Zkontrolujte, jestli je v $_vZarizeni '
        'volné místo.',
      );
    } on CameraException {
      _oznam('Fotku se nepodařilo pořídit.');
    } finally {
      if (mounted) setState(() => _foti = false);
    }
  }

  // --- Kontrola a odchod -------------------------------------------------

  List<NahravanaFotka> get _snimky => ref.read(rozfoceneFotkyProvider(_klic));

  bool get _tabletVRuce =>
      MediaQuery.sizeOf(context).shortestSide >= _tabletOdKratsiStrany;
  static const double _tabletOdKratsiStrany = 600;

  /// „v telefonu", „v tabletu".
  String get _vZarizeni => _tabletVRuce ? 'tabletu' : 'telefonu';

  _Tvar get _tvar {
    final velikost = MediaQuery.sizeOf(context);
    if (velikost.width <= velikost.height) return _Tvar.telefon;
    return velikost.width >= Rozlozeni.tabletOd &&
            velikost.height >= Rozlozeni.nizkaDo
        ? _Tvar.tablet
        : _Tvar.telefonNaSirku;
  }

  void _zavri() => Navigator.of(context).pop();

  /// Křížek, šipka i systémové zpět - vždycky o krok zpátky.
  void _zpet() {
    if (_zvetseny != null) {
      setState(() => _zvetseny = null);
      return;
    }
    switch (ref.read(foceniProvider(_klic)).faze) {
      case FazeFoceni.nahravani:
        unawaited(_zeptejSeNaZastaveni());
      case FazeFoceni.nedokonceno:
        unawaited(_ovladani.zpetKeKontrole());
      case FazeFoceni.hotovo:
        _zavri();
      case FazeFoceni.foceni:
        if (_kontrola && _tvar != _Tvar.tablet) {
          setState(() => _kontrola = false);
        } else if (!_foti) {
          _snimky.isEmpty ? _zavri() : unawaited(_zeptejSeNaOdchod());
        }
    }
  }

  Future<void> _zeptejSeNaOdchod() async {
    final pocet = _snimky.length;
    final naTabletu = _tvar == _Tvar.tablet;
    final volba = await zobrazOkno<_Odchod>(
      context,
      naTabletu: _tabletVRuce,
      nadpis: 'Odejít bez nahrání?',
      text: (_) => Text(
        'V $_vZarizeni máte ${pocetFotek(pocet)}. Na serveru zatím nic '
        'z toho není.',
      ),
      volby: [
        VolbaOkna(
          naTabletu ? 'Nahrát na server ($pocet)' : 'Zkontrolovat a nahrát',
          _Odchod.nahrat,
        ),
        const VolbaOkna('Zpět k focení', _Odchod.foceni, DruhTlacitka.vedlejsi),
        const VolbaOkna(
          'Zahodit a odejít',
          _Odchod.zahodit,
          DruhTlacitka.nebezpecne,
        ),
      ],
    );
    if (!mounted) return;
    switch (volba) {
      case _Odchod.nahrat:
        naTabletu ? _nahraj() : setState(() => _kontrola = true);
      case _Odchod.zahodit:
        _ovladani.zahodVse();
        _zavri();
      case _Odchod.foceni || null:
    }
  }

  Future<void> _zahodVse() async {
    final pocet = _snimky.length;
    final sloveso = pocet >= 2 && pocet <= 4 ? 'Smažou' : 'Smaže';
    final zahodit = await zobrazOkno<bool>(
      context,
      naTabletu: _tabletVRuce,
      nadpis: 'Zahodit vše?',
      text: (_) =>
          Text('$sloveso se ${pocetFotek(pocet)}. Obnovit to nepůjde.'),
      volby: const [
        VolbaOkna('Zahodit', true, DruhTlacitka.nebezpecne),
        VolbaOkna('Ponechat', false, DruhTlacitka.vedlejsi),
      ],
    );
    if (zahodit != true || !mounted) return;
    _ovladani.zahodVse();
    _zavri();
  }

  void _smaz(String klic) {
    setState(() => _zvetseny = null);
    _ovladani.smaz(klic);
  }

  // --- Nahrávání ---------------------------------------------------------

  void _nahraj() {
    setState(() {
      _zvetseny = null;
      // Po zastavení nebo výpadku se jde zpátky ke kontrole, ne k focení.
      _kontrola = true;
    });
    unawaited(_ovladani.nahraj());
  }

  /// Dokud je otázka otevřená, další snímek se posílat nezačne.
  Future<void> _zeptejSeNaZastaveni() async {
    if (_oknoZastaveni != null || ref.read(foceniProvider(_klic)).zastavuje) {
      return;
    }
    _ovladani.pozastav();
    final zastavit = await zobrazOkno<bool>(
      context,
      naTabletu: _tabletVRuce,
      nadpis: 'Zastavit nahrávání?',
      text: (okno) {
        _oknoZastaveni = okno;
        return Consumer(
          builder: (_, ref, _) {
            final stav = ref.watch(foceniProvider(_klic));
            final hotovo = stav.naServeru == 0
                ? 'Na serveru zatím nic není.'
                : 'Na serveru už je ${stav.naServeru} z ${stav.davka.length} '
                      'a zůstane tam.';
            return Text(
              '$hotovo Zbytek zůstane v $_vZarizeni a můžete ho nahrát '
              'znovu, nebo zahodit.',
            );
          },
        );
      },
      volby: const [
        VolbaOkna('Pokračovat v nahrávání', false),
        VolbaOkna('Zastavit', true, DruhTlacitka.nebezpecne),
      ],
    );
    _oknoZastaveni = null;
    zastavit ?? false ? _ovladani.zastav() : _ovladani.pokracuj();
  }

  void _poZmeneStavu(StavFoceni? pred, StavFoceni po) {
    if (pred?.faze == po.faze) return;
    unawaited(_zarizeni.nezhasinej(po.faze == FazeFoceni.nahravani));
    // Nahrávání skončilo dřív, než technik odpověděl - není co zastavovat.
    if (_oknoZastaveni case final okno? when okno.mounted) {
      if (po.faze != FazeFoceni.nahravani) Navigator.of(okno).pop();
    }
  }

  /// Nový snímek musí být v panelu vidět; a když se ho nepovedlo uložit
  /// (plné zařízení), technik to musí vědět dřív, než aplikaci zavře.
  void _poZmeneSnimku(List<NahravanaFotka>? pred, List<NahravanaFotka> po) {
    if (po.length > (pred?.length ?? 0)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_posunPanelu.hasClients) {
          _posunPanelu.jumpTo(_posunPanelu.position.maxScrollExtent);
        }
      });
    }
    bool jenVPameti(NahravanaFotka f) =>
        f.pripravena && !f.ulozena && f.majitel != null && !f.selhala;
    final bylo = {
      for (final f in pred ?? const <NahravanaFotka>[])
        if (jenVPameti(f)) f.klic,
    };
    if (po.any((f) => jenVPameti(f) && !bylo.contains(f.klic))) {
      _oznam(
        'V $_vZarizeni došlo místo. Nahrajte snímky na server dřív, než '
        'aplikaci zavřete.',
      );
    }
  }

  // --- Vzhled ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    ref.listen(foceniProvider(_klic), _poZmeneStavu);
    ref.listen(rozfoceneFotkyProvider(_klic), _poZmeneSnimku);
    final stav = ref.watch(foceniProvider(_klic));
    final snimky = ref.watch(rozfoceneFotkyProvider(_klic));
    final tvar = _tvar;

    final Widget obsah;
    final bool tmaveNahore;
    if (tvar == _Tvar.tablet) {
      obsah = _tablet(stav, snimky);
      tmaveNahore = context.isDarkMode;
    } else if (_zvetsenyZ(snimky) case final zvetseny?) {
      obsah = zvetseny;
      tmaveNahore = true;
    } else if (stav.faze == FazeFoceni.foceni && !_kontrola) {
      obsah = _telefon(snimky, naSirku: tvar == _Tvar.telefonNaSirku);
      tmaveNahore = true;
    } else {
      obsah = _panel(stav, snimky, tvar);
      tmaveNahore = context.isDarkMode;
    }

    return PopScope(
      // Platí i pro systémové zpět na Androidu.
      canPop: false,
      onPopInvokedWithResult: (odeslo, _) {
        if (!odeslo) _zpet();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        // Hodiny a baterie: nad fotoaparátem bílé i ve světlém vzhledu.
        value: tmaveNahore
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: Scaffold(backgroundColor: AppColors.bgDark, body: obsah),
      ),
    );
  }

  Widget? _zvetsenyZ(List<NahravanaFotka> snimky, {bool naTabletu = false}) {
    final klic = _zvetseny;
    if (klic == null || !snimky.any((f) => f.klic == klic)) return null;
    return ZvetsenySnimek(
      snimky: snimky,
      klic: klic,
      naTabletu: naTabletu,
      onZmena: (novy) => setState(() => _zvetseny = novy),
      onSmazat: _smaz,
      onZpet: () => setState(() => _zvetseny = null),
    );
  }

  /// SPZ a model vozu.
  String get _vuz {
    final zakazka = ref.watch(orderByIdProvider(widget.orderId)).valueOrNull;
    return [
      if (zakazka?.licensePlate case final spz? when spz.isNotEmpty) spz,
      if (zakazka?.model case final model? when model.isNotEmpty) model,
    ].join(' · ');
  }

  Widget _krizek({required Color barva}) => IconButton(
    key: const Key('foceni-zpet'),
    tooltip: 'Zavřít focení',
    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    onPressed: _zpet,
    icon: Icon(Icons.close_rounded, color: barva),
  );

  Widget _tlacitkoBlesku() => IconButton(
    key: const Key('foceni-blesk'),
    tooltip: switch (_blesk) {
      FlashMode.off => 'Blesk vypnutý',
      FlashMode.auto => 'Blesk automaticky',
      _ => 'Blesk zapnutý',
    },
    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    onPressed: _kamera == null ? null : _prepniBlesk,
    icon: Icon(switch (_blesk) {
      FlashMode.off => Icons.flash_off_rounded,
      FlashMode.auto => Icons.flash_auto_rounded,
      _ => Icons.flash_on_rounded,
    }, color: _blesk == FlashMode.off ? Colors.white : AppColors.accent),
  );

  Widget _spoustTlacitko() =>
      _Spoust(foti: _foti, onTap: _kamera == null ? null : _vyfot);

  Widget _hotovo() => FilledButton(
    key: const Key('foceni-hotovo'),
    onPressed: _foti ? null : () => setState(() => _kontrola = true),
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.repairBlue,
      disabledBackgroundColor: AppColors.repairBlue,
      disabledForegroundColor: Colors.white,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: Insets.xl),
    ),
    child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Hotovo')),
  );

  Widget _nahled(List<NahravanaFotka> snimky) => _NahledPosledni(
    fotka: snimky.last.jpeg,
    pocet: snimky.length,
    onTap: _foti ? null : () => setState(() => _kontrola = true),
  );

  /// Obraz fotoaparátu, nebo proč není.
  Widget _obraz() {
    final kamera = _kamera;
    if (kamera != null) {
      return LayoutBuilder(
        builder: (context, constraints) => FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox.fromSize(
            size: VyrezSnimku.velikostNahledu(
              nahledKamery: kamera.value.previewSize ?? const Size(16, 9),
              plocha: constraints.biggest,
            ),
            child: CameraPreview(kamera),
          ),
        ),
      );
    }
    final chyba = _chyba;
    if (chyba == null) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Insets.huge),
        child: Column(
          children: [
            Text(
              chyba,
              textAlign: TextAlign.center,
              style: AppTextStyles.noteText.copyWith(color: Colors.white),
            ),
            if (_nepovoleno) ...[
              const SizedBox(height: Insets.xl),
              TlacitkoFoceni(
                key: const Key('foceni-nastaveni'),
                popis: 'Otevřít nastavení',
                onPressed: () => unawaited(_zarizeni.otevriNastaveni()),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _telefon(List<NahravanaFotka> snimky, {required bool naSirku}) {
    final vuz = _vuz;
    final spoust = ref.watch(nastaveniProvider).spoust;
    final horniLista = SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Insets.xs),
        child: Row(
          children: [
            _krizek(barva: Colors.white),
            Expanded(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: naSirku ? 48 : 60),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      widget.kategorie.nazev,
                      maxLines: naSirku ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.sectionTitle.copyWith(
                        color: Colors.white,
                      ),
                    ),
                    if (vuz.isNotEmpty)
                      Text(
                        vuz,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.metaSmall.copyWith(
                          color: AppColors.neutralLight,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (_maBlesk) _tlacitkoBlesku() else const SizedBox(width: 48),
          ],
        ),
      ),
    );

    if (naSirku) {
      final pruh = SafeArea(
        top: false,
        left: spoust == UmisteniSpouste.vlevo,
        right: spoust != UmisteniSpouste.vlevo,
        child: SizedBox(
          width: 136,
          child: Padding(
            padding: const EdgeInsets.all(Insets.base),
            child: Column(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: snimky.isEmpty ? null : _nahled(snimky),
                  ),
                ),
                _spoustTlacitko(),
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: snimky.isEmpty ? null : _hotovo(),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return Column(
        children: [
          horniLista,
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (spoust == UmisteniSpouste.vlevo) pruh,
                Expanded(child: _obraz()),
                if (spoust != UmisteniSpouste.vlevo) pruh,
              ],
            ),
          ),
        ],
      );
    }

    final dole = spoust == UmisteniSpouste.dole;
    return Column(
      children: [
        horniLista,
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _obraz(),
              if (!dole)
                Align(
                  alignment: spoust == UmisteniSpouste.vlevo
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Insets.xl),
                    child: _spoustTlacitko(),
                  ),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: SizedBox(
            // Stejně vysoká i bez snímků - obraz po prvním neuskočí.
            height: 112,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Insets.xl),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: snimky.isEmpty ? null : _nahled(snimky),
                    ),
                  ),
                  if (dole) _spoustTlacitko(),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: snimky.isEmpty ? null : _hotovo(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tablet(StavFoceni stav, List<NahravanaFotka> snimky) {
    final vlevo = ref.watch(nastaveniProvider).spoust == UmisteniSpouste.vlevo;
    final fotiSe = stav.faze == FazeFoceni.foceni;
    final pruh = SafeArea(
      left: false,
      right: !vlevo,
      child: SizedBox(
        width: 136,
        child: Column(
          children: [
            const SizedBox(height: Insets.base),
            SizedBox(height: 48, child: _maBlesk ? _tlacitkoBlesku() : null),
            Expanded(child: Center(child: fotiSe ? _spoustTlacitko() : null)),
            const SizedBox(height: 48 + Insets.base),
          ],
        ),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 360 + MediaQuery.paddingOf(context).left,
          child: MediaQuery.removePadding(
            context: context,
            removeRight: true,
            child: _panel(stav, snimky, _Tvar.tablet),
          ),
        ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (vlevo) pruh,
                  Expanded(child: _obraz()),
                  if (!vlevo) pruh,
                ],
              ),
              if (!fotiSe)
                ColoredBox(
                  color: const Color(0xB3000000),
                  child: Center(
                    child: Text(
                      switch (stav.faze) {
                        FazeFoceni.nahravani =>
                          'Focení je pozastavené, dokud se nahrává.',
                        FazeFoceni.nedokonceno => 'Focení je pozastavené.',
                        _ => '',
                      },
                      textAlign: TextAlign.center,
                      style: AppTextStyles.sectionTitle.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ),
                )
              else
                ?_zvetsenyZ(snimky, naTabletu: true),
            ],
          ),
        ),
      ],
    );
  }

  /// Kontrola, nahrávání a výsledek - na telefonu celá obrazovka.
  Widget _panel(StavFoceni stav, List<NahravanaFotka> snimky, _Tvar tvar) {
    final naTabletu = tvar == _Tvar.tablet;
    final vRadku = tvar == _Tvar.telefonNaSirku;
    final cast = widget.kategorie.kratkyNazev;
    final davka = '$cast · ${pocetFotek(stav.davka.length)}';

    switch (stav.faze) {
      case FazeFoceni.foceni:
        final velikost = pribliznaVelikost(
          snimky.fold(0, (soucet, f) => soucet + f.velikost),
        );
        final pocet = pocetFotek(snimky.length);
        final tlacitka = [
          TlacitkoFoceni(
            key: const Key('foceni-nahrat'),
            popis: snimky.isEmpty
                ? 'Nahrát na server'
                : 'Nahrát na server (${snimky.length})',
            ikona: Icons.arrow_upward_rounded,
            onPressed: snimky.isEmpty || _foti ? null : _nahraj,
          ),
          if (snimky.isNotEmpty)
            TlacitkoFoceni(
              key: const Key('foceni-zahodit-vse'),
              popis: 'Zahodit vše',
              druh: DruhTlacitka.nebezpecne,
              onPressed: _foti ? null : _zahodVse,
            ),
        ];
        final dlazdice = [
          for (final (i, f) in snimky.indexed)
            DlazdiceSnimku(
              key: ValueKey('snimek-${f.klic}'),
              jpeg: f.jpeg,
              popis: 'Fotka ${i + 1} z ${snimky.length}',
              onTap: () => setState(() => _zvetseny = f.klic),
              onSmazat: () => _smaz(f.klic),
            ),
          if (!naTabletu)
            _Dofotit(onTap: () => setState(() => _kontrola = false)),
        ];
        return PanelFoceni(
          nadpis: naTabletu
              ? widget.kategorie.nazev
              : 'Zkontrolujte před nahráním',
          popis: naTabletu
              ? _vuz
              : snimky.isEmpty
              ? cast
              : '$cast · $pocet · $velikost',
          vlevo: naTabletu
              ? _krizek(barva: context.palette.text)
              : IconButton(
                  key: const Key('foceni-zpet'),
                  tooltip: 'Zpět k focení',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: _zpet,
                  icon: Icon(
                    Icons.arrow_back_rounded,
                    color: context.palette.text,
                  ),
                ),
          posun: naTabletu ? _posunPanelu : null,
          tlacitkaVRadku: vRadku,
          nadTlacitky: stav.smazana == null
              ? null
              : PruhVraceni(onVratit: _ovladani.vrat),
          tlacitka: tlacitka,
          slivers: [
            if (naTabletu && snimky.isEmpty)
              textPanelu(
                context,
                'Zatím nic nevyfoceno. Snímky se objeví tady a na server je '
                'nahrajete, až budete chtít.',
              )
            else ...[
              if (naTabletu)
                souhrnPanelu(
                  context,
                  pocet,
                  'Zatím jen v $_vZarizeni · $velikost',
                ),
              mrizkaPanelu(dlazdice),
              if (naTabletu || snimky.isEmpty)
                const SliverToBoxAdapter(child: SizedBox(height: Insets.xl))
              else
                textPanelu(
                  context,
                  'Zatím je vše jen v $_vZarizeni. Klepnutím snímek zvětšíte.',
                ),
            ],
          ],
        );

      case FazeFoceni.nahravani:
        return PanelFoceni(
          nadpis: 'Nahrává se na server',
          popis: davka,
          tlacitkaVRadku: vRadku,
          tlacitka: [
            TlacitkoFoceni(
              key: const Key('foceni-zastavit'),
              popis: stav.zastavuje ? 'Zastavuje se…' : 'Zastavit nahrávání',
              druh: DruhTlacitka.vedlejsi,
              onPressed: stav.zastavuje
                  ? null
                  : () => unawaited(_zeptejSeNaZastaveni()),
            ),
          ],
          slivers: obsahNahravani(context, stav),
        );

      case FazeFoceni.nedokonceno:
        return PanelFoceni(
          nadpis: 'Nahrávání se nedokončilo',
          popis: davka,
          tlacitkaVRadku: vRadku,
          tlacitka: [
            TlacitkoFoceni(
              key: const Key('foceni-nahrat-zbytek'),
              popis: 'Nahrát zbývající (${stav.zbyva})',
              ikona: Icons.arrow_upward_rounded,
              onPressed: () => unawaited(_ovladani.nahrajZbyvajici()),
            ),
            TlacitkoFoceni(
              popis: naTabletu ? 'Pokračovat ve focení' : 'Zpět ke kontrole',
              druh: DruhTlacitka.vedlejsi,
              onPressed: () => unawaited(_ovladani.zpetKeKontrole()),
            ),
            // V hale bez signálu by jinak zbývalo jen fotky zahodit.
            if (stav.jdePozdeji)
              TlacitkoFoceni(
                key: const Key('foceni-pozdeji'),
                popis: 'Odejít a nahrát později',
                druh: DruhTlacitka.vedlejsi,
                onPressed: () {
                  _ovladani.pozdeji();
                  _zavri();
                },
              ),
          ],
          slivers: obsahNedokonceno(context, stav, vZarizeni: _vZarizeni),
        );

      case FazeFoceni.hotovo:
        return PanelFoceni(
          nadpis: widget.kategorie.nazev,
          popis: _vuz,
          vlevo: _krizek(barva: context.palette.text),
          tlacitkaVRadku: vRadku,
          tlacitka: [
            TlacitkoFoceni(
              key: const Key('foceni-navrat'),
              popis: widget.navrat,
              onPressed: _zavri,
            ),
            TlacitkoFoceni(
              popis: 'Pokračovat ve focení',
              druh: DruhTlacitka.vedlejsi,
              onPressed: () {
                setState(() => _kontrola = false);
                _ovladani.znovuFotit();
              },
            ),
          ],
          slivers: obsahHotovo(
            context,
            stav,
            kategorie: widget.kategorie,
            zakazka: widget.orderId,
          ),
        );
    }
  }
}

/// Poslední dlaždice kontroly - zpátky k fotoaparátu.
class _Dofotit extends StatelessWidget {
  const _Dofotit({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return OutlinedButton(
      key: const Key('foceni-dofotit'),
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.text,
        backgroundColor: palette.card,
        textStyle: AppTextStyles.chip,
        padding: const EdgeInsets.all(Insets.xs),
        side: BorderSide(color: palette.hairline2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.input),
        ),
      ),
      child: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(children: [Icon(Icons.add_rounded), Text('Dofotit')]),
      ),
    );
  }
}

/// Poslední vyfocená fotka a kolik jich je. Klepnutím se otevře kontrola.
class _NahledPosledni extends StatelessWidget {
  const _NahledPosledni({
    required this.fotka,
    required this.pocet,
    required this.onTap,
  });

  final Uint8List fotka;
  final int pocet;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Zkontrolovat, ${pocetFotek(pocet)}',
      excludeSemantics: true,
      child: GestureDetector(
        key: const Key('foceni-nahled'),
        onTap: onTap,
        child: SizedBox(
          width: 66,
          height: 66,
          child: Stack(
            children: [
              Align(
                alignment: Alignment.bottomLeft,
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Radii.input),
                    border: Border.all(color: Colors.white70, width: 2),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.input - 2),
                    child: Image.memory(
                      fotka,
                      fit: BoxFit.cover,
                      // Zmenšený - fotka z telefonu má i deset megapixelů.
                      cacheWidth: 180,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const SizedBox(),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.topRight,
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 24,
                    maxHeight: 24,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$pocet',
                      style: AppTextStyles.chip.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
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

class _Spoust extends StatelessWidget {
  const _Spoust({required this.foti, required this.onTap});

  final bool foti;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Vyfotit',
      child: GestureDetector(
        key: const Key('foceni-spoust'),
        onTap: foti ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          width: 76,
          height: 76,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              // Krátké zhasnutí při focení - technik pozná, že fotka je.
              color: Colors.white.withValues(
                alpha: onTap == null ? 0.3 : (foti ? 0.5 : 1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
