import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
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
import '../../../../core/widgets/prehravac_videa.dart';
import '../../../orders/domain/entities/vyrez_snimku.dart';
import '../../../orders/presentation/controllers/orders_providers.dart';
import '../../../settings/domain/entities/nastaveni.dart';
import '../../../settings/presentation/controllers/nastaveni_controller.dart';
import '../../domain/entities/fotka.dart';
import '../../domain/entities/natocene_video.dart';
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
/// Přepínačem se místo focení natáčí video - bez zvuku, nejvýš
/// [nejdelsiVideo]. Přidá se mezi snímky jako další.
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

  /// Spoušť natáčí video, místo aby fotila.
  bool _video = false;

  /// Natáčí se. Od té chvíle do dopsání souboru se nedá nic jiného.
  bool _nataci = false;
  bool _ukoncuje = false;

  /// Odměřuje vteřiny natáčení a po [nejdelsiVideo] ho ukončí.
  Timer? _hodiny;
  Duration _natoceno = Duration.zero;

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
      // Hovor nebo jiná aplikace. iPhone na pozadí video nedopíše, musí se
      // ukončit dřív, než aplikace zmizí; Android chvíli počká a zpráva
      // „neaktivní" u něj chodí i při stažení lišty s upozorněními.
      onStateChange: (stav) {
        final odchod =
            stav == AppLifecycleState.hidden ||
            (stav == AppLifecycleState.inactive &&
                defaultTargetPlatform == TargetPlatform.iOS);
        if (odchod && _nataci) unawaited(_ukonciNataceni());
      },
    );
    unawaited(_spust());
  }

  @override
  void dispose() {
    _zivot.dispose();
    _hodiny?.cancel();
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
        // nahráním zmenší na 2000 px v pozadí. Video se natáčí v 720p.
        _video ? ResolutionPreset.high : ResolutionPreset.max,
        videoBitrate: _video ? datovyTokVidea : null,
        // Bez zvuku - k mikrofonu aplikace přístup nemá a nechce ho.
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
        await kamera.setFlashMode(_video ? FlashMode.off : _blesk);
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

  /// Hláška přes obraz fotoaparátu - nesmí zakrýt spoušť ani tlačítka, ať
  /// jde hned zkusit znovu.
  void _oznam(String zprava) {
    if (!mounted) return;
    final kraj = MediaQuery.paddingOf(context);
    const pruh = 136 + Insets.base;
    final okraj = switch (_tvar) {
      _Tvar.telefon => const EdgeInsets.fromLTRB(
        Insets.base,
        0,
        Insets.base,
        _vyskaOvladani + Insets.base,
      ),
      _Tvar.telefonNaSirku => const EdgeInsets.fromLTRB(
        pruh,
        0,
        pruh,
        Insets.base,
      ),
      _Tvar.tablet => const EdgeInsets.fromLTRB(
        360 + pruh,
        0,
        pruh,
        Insets.base,
      ),
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: okraj + EdgeInsets.fromLTRB(kraj.left, 0, kraj.right, 0),
          content: Text(zprava),
        ),
      );
  }

  /// Přepínač a spoušť pod obrazem na telefonu.
  static const double _vyskaPrepinace = 64;
  static const double _vyskaSpouste = 112;
  static const double _vyskaOvladani = _vyskaPrepinace + _vyskaSpouste;

  /// Přepíná vypnuto → automaticky → zapnuto; u videa jen vypnuto
  /// a zapnuto - a svítí teprve při natáčení. Když zařízení blesk nemá,
  /// tlačítko po prvním pokusu zmizí.
  Future<void> _prepniBlesk() async {
    final kamera = _kamera;
    if (kamera == null) return;
    final novy = switch (_blesk) {
      FlashMode.always => FlashMode.off,
      FlashMode.off when !_video => FlashMode.auto,
      _ => FlashMode.always,
    };
    try {
      if (!_video) {
        await kamera.setFlashMode(novy);
      } else if (_nataci) {
        await _sviti(kamera, novy == FlashMode.always);
      }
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

  // --- Video ---------------------------------------------------------------

  /// Focení a natáčení mají jiné rozlišení, fotoaparát se proto spustí
  /// znovu.
  Future<void> _prepniRezim(bool video) async {
    if (video == _video || _foti || _nataci) return;
    // Ještě se rozbíhá v předchozím režimu.
    if (_kamera == null && _chyba == null) return;
    final kamera = _kamera;
    setState(() {
      _video = video;
      _kamera = null;
      _chyba = null;
    });
    await kamera?.dispose();
    if (mounted) await _spust();
  }

  Future<void> _sviti(CameraController kamera, bool zapnuto) =>
      kamera.setFlashMode(zapnuto ? FlashMode.torch : FlashMode.off);

  Future<void> _zacniNataceni() async {
    final kamera = _kamera;
    if (kamera == null || _nataci) return;
    setState(() {
      _nataci = true;
      _natoceno = Duration.zero;
      _zvetseny = null;
    });
    unawaited(_zarizeni.nezhasinej(true));
    try {
      await kamera.startVideoRecording();
    } catch (_) {
      _poNataceni();
      _oznam('Natáčení se nepodařilo spustit.');
      return;
    }
    if (!mounted) return;
    // Aplikace mezitím odešla na pozadí a ukončení nemělo co ukončit.
    if (_ukoncuje) {
      _ukoncuje = false;
      return _ukonciNataceni();
    }
    _hodiny = Timer.periodic(const Duration(seconds: 1), (hodiny) {
      setState(() => _natoceno = Duration(seconds: hodiny.tick));
      if (_natoceno >= nejdelsiVideo) unawaited(_ukonciNataceni());
    });
    if (_blesk == FlashMode.always) {
      try {
        await _sviti(kamera, true);
      } on CameraException {
        // Natáčí se dál, jen potmě.
      }
    }
  }

  /// Ukončí natáčení - tlačítkem, po [nejdelsiVideo] i při odchodu
  /// z aplikace. Natočená část se přidá mezi snímky.
  Future<void> _ukonciNataceni() async {
    final kamera = _kamera;
    if (kamera == null || !_nataci || _ukoncuje) return;
    setState(() => _ukoncuje = true);
    // Ještě se rozbíhá; ukončí se, jakmile začne.
    if (!kamera.value.isRecordingVideo) return;
    _hodiny?.cancel();
    var ulozeno = false;
    var spustitZnovu = false;
    try {
      // Dvě minuty videa telefon dopíše za zlomek vteřiny; když se neozve
      // vůbec, nesmí na něm obrazovka zůstat viset.
      final soubor = await kamera.stopVideoRecording().timeout(
        const Duration(seconds: 20),
      );
      ulozeno = await _ovladani.natoceno(soubor.path);
      if (!ulozeno) unawaited(smazSnimek(soubor.path));
    } catch (_) {
      spustitZnovu = true;
    }
    if (!mounted) return;
    if (!ulozeno) {
      _oznam(
        'Video se nepodařilo uložit. Zkontrolujte, jestli je v $_vZarizeni '
        'volné místo.',
      );
    }
    if (spustitZnovu) {
      setState(() => _kamera = null);
      unawaited(kamera.dispose());
      _poNataceni();
      await _spust();
      return;
    }
    _poNataceni();
    if (_maBlesk) {
      try {
        await _sviti(kamera, false);
      } on CameraException {
        // Světlo zhasne nejpozději se zavřením fotoaparátu.
      }
    }
  }

  void _poNataceni() {
    if (!mounted) return;
    _hodiny?.cancel();
    unawaited(_zarizeni.nezhasinej(false));
    setState(() {
      _nataci = false;
      _ukoncuje = false;
    });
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
    if (_nataci) {
      unawaited(_ukonciNataceni());
      return;
    }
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
        'V $_vZarizeni máte ${_snimky.popisPoctu}. Na serveru zatím nic '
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
    final snimky = _snimky;
    // Sloveso se řídí prvním počtem: „Smažou se 2 fotky a 1 video".
    final fotek = snimky.where((f) => !f.jeVideo).length;
    final prvni = fotek > 0 ? fotek : snimky.length;
    final sloveso = prvni >= 2 && prvni <= 4 ? 'Smažou' : 'Smaže';
    final zahodit = await zobrazOkno<bool>(
      context,
      naTabletu: _tabletVRuce,
      nadpis: 'Zahodit vše?',
      text: (_) =>
          Text('$sloveso se ${snimky.popisPoctu}. Obnovit to nepůjde.'),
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

  /// Video automatický blesk nezná, svítí se buď pořád, nebo vůbec.
  FlashMode get _ukazanyBlesk =>
      _video && _blesk == FlashMode.auto ? FlashMode.off : _blesk;

  Widget _tlacitkoBlesku() => IconButton(
    key: const Key('foceni-blesk'),
    tooltip: switch (_ukazanyBlesk) {
      FlashMode.off => 'Blesk vypnutý',
      FlashMode.auto => 'Blesk automaticky',
      _ => 'Blesk zapnutý',
    },
    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    onPressed: _kamera == null ? null : _prepniBlesk,
    icon: Icon(switch (_ukazanyBlesk) {
      FlashMode.off => Icons.flash_off_rounded,
      FlashMode.auto => Icons.flash_auto_rounded,
      _ => Icons.flash_on_rounded,
    }, color: _ukazanyBlesk == FlashMode.off ? Colors.white : AppColors.accent),
  );

  Widget _spoustTlacitko() => _Spoust(
    foti: _foti || _ukoncuje,
    video: _video,
    nataci: _nataci,
    onTap: _kamera == null
        ? null
        : _nataci
        ? _ukonciNataceni
        : _video
        ? _zacniNataceni
        : _vyfot,
  );

  Widget _prepinac({bool podSebou = false}) => _PrepinacRezimu(
    video: _video,
    podSebou: podSebou,
    onZmena: (video) => unawaited(_prepniRezim(video)),
  );

  /// Co říct při natáčení. Obcházet vůz dává smysl jen u exteriéru.
  String? get _napoveda => widget.kategorie == KategorieFotky.exterier
      ? 'Obejděte vůz pomalu dokola'
      : null;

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
    snimky: snimky,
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
    final umiVidea = ref.watch(umiVideaProvider);
    final bezNahledu = snimky.isEmpty || _nataci;
    final horniLista = SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Insets.xs),
        child: Row(
          children: [
            if (_nataci)
              const SizedBox(width: 48)
            else
              _krizek(barva: Colors.white),
            Expanded(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: naSirku ? 48 : 60),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: _nataci
                      ? [_CasNataceni(_natoceno)]
                      : [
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
                    child: bezNahledu ? null : _nahled(snimky),
                  ),
                ),
                _spoustTlacitko(),
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: bezNahledu ? null : _hotovo(),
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
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _obraz(),
                      // V pruhu 136 bodů na výšku telefonu místo není.
                      if (_nataci && _napoveda != null)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: _Napoveda(_napoveda!, naObraze: true),
                        )
                      else if (umiVidea && !_nataci)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: Padding(
                            padding: const EdgeInsets.all(Insets.base),
                            child: _prepinac(),
                          ),
                        ),
                    ],
                  ),
                ),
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
          child: Column(
            children: [
              if (umiVidea)
                ConstrainedBox(
                  // Při natáčení je tu místo přepínače nápověda - lišta
                  // nesmí změnit výšku, obraz by uskočil.
                  constraints: const BoxConstraints(minHeight: _vyskaPrepinace),
                  child: Center(
                    heightFactor: 1,
                    child: !_nataci
                        ? Padding(
                            padding: const EdgeInsets.only(top: Insets.sm),
                            child: _prepinac(),
                          )
                        : _napoveda == null
                        ? null
                        : _Napoveda(_napoveda!),
                  ),
                ),
              SizedBox(
                // Stejně vysoká i bez snímků - obraz po prvním neuskočí.
                height: _vyskaSpouste,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Insets.xl),
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: bezNahledu ? null : _nahled(snimky),
                        ),
                      ),
                      if (dole) _spoustTlacitko(),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: bezNahledu ? null : _hotovo(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tablet(StavFoceni stav, List<NahravanaFotka> snimky) {
    final vlevo = ref.watch(nastaveniProvider).spoust == UmisteniSpouste.vlevo;
    final fotiSe = stav.faze == FazeFoceni.foceni;
    final prepinac = fotiSe && !_nataci && ref.watch(umiVideaProvider);
    final pruh = SafeArea(
      left: false,
      right: !vlevo,
      child: SizedBox(
        width: 136,
        child: Column(
          children: [
            const SizedBox(height: Insets.base),
            SizedBox(height: 48, child: _maBlesk ? _tlacitkoBlesku() : null),
            const Spacer(),
            // Místo drží i prázdné, ať spoušť zůstane uprostřed výšky.
            const SizedBox(height: _PrepinacRezimu.vyskaPodSebou),
            SizedBox(height: 76, child: fotiSe ? _spoustTlacitko() : null),
            SizedBox(
              height: _PrepinacRezimu.vyskaPodSebou,
              child: prepinac ? _prepinac(podSebou: true) : null,
            ),
            const Spacer(),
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
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _obraz(),
                        if (_nataci)
                          Align(
                            alignment: Alignment.topCenter,
                            child: SafeArea(
                              child: Padding(
                                padding: const EdgeInsets.all(Insets.lg),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _CasNataceni(_natoceno),
                                    if (_napoveda case final napoveda?)
                                      _Napoveda(napoveda, naObraze: true),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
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
    final davka = '$cast · ${stav.popisDavky}';

    switch (stav.faze) {
      case FazeFoceni.foceni:
        final velikost = pribliznaVelikost(
          snimky.fold(0, (soucet, f) => soucet + f.velikost),
        );
        final pocet = snimky.popisPoctu;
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
              snimek: f,
              popis: poradiSnimku(f, i, snimky.length),
              onTap: _nataci ? null : () => setState(() => _zvetseny = f.klic),
              onSmazat: _nataci ? null : () => _smaz(f.klic),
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
          vlevo: _nataci
              ? null
              : naTabletu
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
          nadTlacitky: switch (stav.smazana) {
            final smazana? when !_nataci => PruhVraceni(
              video: smazana.jeVideo,
              onVratit: _ovladani.vrat,
            ),
            _ => null,
          },
          tlacitka: _nataci ? const [] : tlacitka,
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
  const _NahledPosledni({required this.snimky, required this.onTap});

  final List<NahravanaFotka> snimky;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Zkontrolovat, ${snimky.popisPoctu}',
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
                    child: ObrazSnimku(snimky.last),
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
                      '${snimky.length}',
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
  const _Spoust({
    required this.foti,
    required this.video,
    required this.nataci,
    required this.onTap,
  });

  final bool foti;
  final bool video;
  final bool nataci;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: nataci
          ? 'Ukončit natáčení'
          : video
          ? 'Natočit video'
          : 'Vyfotit',
      child: GestureDetector(
        key: const Key('foceni-spoust'),
        onTap: foti ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          width: 76,
          height: 76,
          // Při natáčení čtvereček - jako tlačítko stop.
          padding: EdgeInsets.all(nataci ? 20 : 5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(nataci ? 6 : 38),
              // Krátké zhasnutí při focení - technik pozná, že fotka je.
              color: (video ? _cervena : Colors.white).withValues(
                alpha: onTap == null ? 0.3 : (foti ? 0.5 : 1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Červená natáčení - bílý text na ní má kontrast přes 5:1.
const _cervena = Color(0xFFD40304);

/// Foto / Video. Na tabletu pod sebou v pruhu se spouští, na telefonu
/// vedle sebe nad ní.
class _PrepinacRezimu extends StatelessWidget {
  const _PrepinacRezimu({
    required this.video,
    required this.podSebou,
    required this.onZmena,
  });

  final bool video;
  final bool podSebou;
  final ValueChanged<bool> onZmena;

  /// Dvě tlačítka po 48 bodech, okraje a mezera od spouště.
  static const double vyskaPodSebou = 2 * 48 + 2 * Insets.xxs + Insets.xl;

  @override
  Widget build(BuildContext context) {
    final volby = [
      for (final (popis, jeVideo) in const [('Foto', false), ('Video', true)])
        Semantics(
          button: true,
          selected: video == jeVideo,
          label: jeVideo ? 'Natáčet video' : 'Fotit',
          excludeSemantics: true,
          child: GestureDetector(
            key: Key('foceni-rezim-${jeVideo ? 'video' : 'foto'}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onZmena(jeVideo),
            child: Container(
              width: 84,
              height: 48,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: Insets.sm),
              decoration: BoxDecoration(
                color: video == jeVideo ? Colors.white : null,
                borderRadius: BorderRadius.circular(Radii.input),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  popis,
                  style: AppTextStyles.chip.copyWith(
                    color: video == jeVideo ? AppColors.primary : Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
    ];
    return Align(
      alignment: podSebou ? Alignment.bottomCenter : Alignment.center,
      widthFactor: 1,
      heightFactor: podSebou ? null : 1,
      child: Container(
        padding: const EdgeInsets.all(Insets.xxs),
        decoration: BoxDecoration(
          color: AppColors.loginTlacitko,
          borderRadius: BorderRadius.circular(Radii.input + Insets.xxs),
        ),
        child: podSebou
            ? Column(mainAxisSize: MainAxisSize.min, children: volby)
            : Row(mainAxisSize: MainAxisSize.min, children: volby),
      ),
    );
  }
}

/// „0:12 / 2:00" na červeném - natáčí se.
class _CasNataceni extends StatelessWidget {
  const _CasNataceni(this.natoceno);

  final Duration natoceno;

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        'Natáčí se, ${casVidea(natoceno)} z nejvýš ${casVidea(nejdelsiVideo)}',
    excludeSemantics: true,
    child: Container(
      key: const Key('foceni-cas'),
      padding: const EdgeInsets.symmetric(
        horizontal: Insets.base,
        vertical: Insets.xs,
      ),
      decoration: BoxDecoration(
        color: _cervena,
        borderRadius: BorderRadius.circular(Radii.input),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          children: [
            const Icon(Icons.circle, size: 10, color: Colors.white),
            const SizedBox(width: Insets.sm),
            Text(
              '${casVidea(natoceno)} / ${casVidea(nejdelsiVideo)}',
              style: AppTextStyles.sectionTitle.copyWith(color: Colors.white),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Rada při natáčení; přes obraz fotoaparátu na tmavém podkladu.
class _Napoveda extends StatelessWidget {
  const _Napoveda(this.text, {this.naObraze = false});

  final String text;
  final bool naObraze;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.all(Insets.sm),
    padding: const EdgeInsets.symmetric(
      horizontal: Insets.base,
      vertical: Insets.xs,
    ),
    decoration: naObraze
        ? BoxDecoration(
            color: const Color(0xE604121F),
            borderRadius: BorderRadius.circular(Radii.input),
          )
        : null,
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: AppTextStyles.cardBody.copyWith(color: Colors.white),
    ),
  );
}
