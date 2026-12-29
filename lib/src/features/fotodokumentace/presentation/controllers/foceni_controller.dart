import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/log_udalosti_provider.dart';
import '../../data/popis_mp4.dart';
import '../../domain/entities/fotka.dart';
import 'fotky_providers.dart';

/// Co se na obrazovce focení právě děje.
enum FazeFoceni {
  /// Fotí se nebo kontroluje. Nic se neodesílá.
  foceni,
  nahravani,

  /// Něco na server nedorazilo.
  nedokonceno,
  hotovo,
}

enum StavSnimku { ceka, nahravaSe, naServeru, nenahrano }

/// Snímek z dávky, kterou technik poslal na server.
@immutable
class SnimekDavky {
  const SnimekDavky({
    required this.snimek,
    this.stav = StavSnimku.ceka,
    this.chyba,
  });

  final NahravanaFotka snimek;
  final StavSnimku stav;
  final NahraniSelhalo? chyba;

  String get klic => snimek.klic;
  int get velikost => snimek.velikost;

  SnimekDavky ve(StavSnimku stav, [NahraniSelhalo? chyba]) =>
      SnimekDavky(snimek: snimek, stav: stav, chyba: chyba);
}

@immutable
class StavFoceni {
  const StavFoceni({
    this.faze = FazeFoceni.foceni,
    this.davka = const [],
    this.odeslano = 0,
    this.zastavuje = false,
    this.smazana,
  });

  final FazeFoceni faze;

  /// Všechno, co se posílá, i to, co už na serveru je.
  final List<SnimekDavky> davka;

  /// Bajty snímku, který se právě nahrává.
  final int odeslano;

  /// Zastavení čeká, až se dokončí nebo utne rozdělaný snímek.
  final bool zastavuje;

  /// Smazaný snímek, který ještě jde vrátit.
  final NahravanaFotka? smazana;

  /// „5 fotek a 1 video".
  String get popisDavky => davka.map((s) => s.snimek).popisPoctu;

  int get naServeru =>
      davka.where((s) => s.stav == StavSnimku.naServeru).length;
  int get zbyva => davka.length - naServeru;

  /// Podíl odeslaných bajtů, 0 až 1.
  double get podil {
    var celkem = 0;
    var hotovo = 0;
    for (final s in davka) {
      celkem += s.velikost;
      if (s.stav == StavSnimku.naServeru) hotovo += s.velikost;
    }
    return celkem == 0 ? 0 : ((hotovo + odeslano) / celkem).clamp(0, 1);
  }

  /// První důvod, proč se něco nenahrálo.
  NahraniSelhalo? get chyba => davka.map((s) => s.chyba).nonNulls.firstOrNull;

  /// Má smysl nechat zbytek na appce, ať to zkouší sama.
  bool get jdePozdeji => davka.any((s) => s.chyba?.docasna ?? false);

  StavFoceni zmen({
    FazeFoceni? faze,
    List<SnimekDavky>? davka,
    int? odeslano,
    bool? zastavuje,
    NahravanaFotka? Function()? smazana,
  }) => StavFoceni(
    faze: faze ?? this.faze,
    davka: davka ?? this.davka,
    odeslano: odeslano ?? this.odeslano,
    zastavuje: zastavuje ?? this.zastavuje,
    smazana: smazana == null ? this.smazana : smazana(),
  );
}

/// Focení jedné části vozu: kontrola snímků a jejich nahrání pod dohledem
/// technika. Samotné snímky drží [NahravaniFotek].
///
/// Nic se neodešle bez [nahraj]. Co se potvrdilo a nedorazilo, to po
/// odchodu z obrazovky zkouší appka sama ([pozdeji]).
final foceniProvider =
    NotifierProvider.family<
      FoceniController,
      StavFoceni,
      (String, KategorieFotky)
    >(FoceniController.new);

class FoceniController
    extends FamilyNotifier<StavFoceni, (String, KategorieFotky)> {
  /// Jak dlouho jde smazaný snímek vrátit.
  static const dobaVraceni = Duration(seconds: 6);

  /// Snímek, který už celý odešel, při zastavení ještě chvíli počká na
  /// potvrzení - utnout ho by znamenalo nevědět, jestli na serveru je.
  static const cekaniNaPotvrzeni = Duration(seconds: 10);

  Timer? _vraceni;
  Timer? _utnuti;
  Completer<void>? _pauza;
  Completer<void>? _preruseni;
  bool _zastavit = false;
  bool _otevreno = false;
  bool _zruseno = false;

  @override
  StavFoceni build((String, KategorieFotky) arg) {
    ref.onDispose(() {
      _zruseno = true;
      _vraceni?.cancel();
      _utnuti?.cancel();
    });
    return const StavFoceni();
  }

  NahravaniFotek get _fronta =>
      ref.read(nahravaniFotekProvider(arg.$1).notifier);
  List<NahravanaFotka> get _nepotvrzene =>
      ref.read(rozfoceneFotkyProvider(arg));

  /// Obrazovka je vidět. Nahrávání, které mezitím běželo, v ní pokračuje.
  void otevreno() => _otevreno = true;

  /// Obrazovka zmizela - třeba i jinak než tlačítkem.
  void zavreno() {
    _otevreno = false;
    if (_zruseno) return;
    _dokonciSmazani();
    switch (state.faze) {
      case FazeFoceni.nahravani:
        pokracuj();
      case FazeFoceni.nedokonceno:
        pozdeji();
      case FazeFoceni.foceni || FazeFoceni.hotovo:
        state = const StavFoceni();
    }
  }

  void vyfoceno(Uint8List data) => _fronta.vyfot(arg.$2, data);

  /// Přidá natočené video. `false`, když soubor není celé video - zařízení
  /// ho nedopsalo, třeba když došlo místo.
  Future<bool> natoceno(String cesta) async {
    final video = await prectiVideo(cesta);
    if (video == null || _zruseno) return false;
    _fronta.natoc(arg.$2, video);
    return true;
  }

  /// Snímek hned zmizí, ale ze zařízení až po [dobaVraceni].
  void smaz(String klic) {
    _dokonciSmazani();
    final snimek = _nepotvrzene.where((f) => f.klic == klic).firstOrNull;
    if (snimek == null) return;
    _fronta.oznacSmazanou(klic, true);
    state = state.zmen(smazana: () => snimek);
    _vraceni = Timer(dobaVraceni, _dokonciSmazani);
  }

  void vrat() {
    final klic = state.smazana?.klic;
    if (klic == null) return;
    _vraceni?.cancel();
    _fronta.oznacSmazanou(klic, false);
    state = state.zmen(smazana: () => null);
  }

  void _dokonciSmazani() {
    _vraceni?.cancel();
    final klic = state.smazana?.klic;
    if (klic == null) return;
    state = state.zmen(smazana: () => null);
    unawaited(_fronta.zahod(klic));
  }

  /// Zahodí všechno, co ještě není na serveru.
  void zahodVse() {
    _dokonciSmazani();
    for (final fotka in _nepotvrzene) {
      unawaited(_fronta.zahod(fotka.klic));
    }
  }

  /// Pošle na server všechno nafocené.
  Future<void> nahraj() async {
    if (state.faze != FazeFoceni.foceni) return;
    _dokonciSmazani();
    final snimky = _nepotvrzene;
    if (snimky.isEmpty) return;
    ref
        .read(logUdalostiProvider)
        .udalost('fotky_potvrzeny', detail: '${arg.$2.klic}, ${snimky.length}');
    await _spust([for (final f in snimky) SnimekDavky(snimek: f)]);
  }

  /// Po výpadku pošle, co na serveru chybí.
  Future<void> nahrajZbyvajici() async {
    if (state.faze != FazeFoceni.nedokonceno) return;
    await _spust([
      for (final s in state.davka)
        s.stav == StavSnimku.naServeru ? s : s.ve(StavSnimku.ceka),
    ]);
  }

  /// Další snímek se nezačne posílat - technik má otevřenou otázku.
  void pozastav() => _pauza ??= Completer<void>();

  void pokracuj() {
    _pauza?.complete();
    _pauza = null;
  }

  /// Zastaví nahrávání; co je na serveru, tam zůstane, zbytek se vrátí ke
  /// kontrole.
  void zastav() {
    if (state.faze != FazeFoceni.nahravani) return;
    _zastavit = true;
    state = state.zmen(zastavuje: true);
    pokracuj();
    final posilany = state.davka
        .where((s) => s.stav == StavSnimku.nahravaSe)
        .firstOrNull;
    if (posilany == null) return;
    if (state.odeslano >= posilany.velikost) {
      _utnuti = Timer(cekaniNaPotvrzeni, _utni);
    } else {
      _utni();
    }
  }

  void _utni() {
    final preruseni = _preruseni;
    if (preruseni != null && !preruseni.isCompleted) preruseni.complete();
  }

  /// Nenahrané se vrátí mezi snímky ke kontrole.
  Future<void> zpetKeKontrole() async {
    final zbytek = _nenahrane;
    state = const StavFoceni();
    await _fronta.potvrd(zbytek, potvrzeno: false);
  }

  /// Odchod po výpadku: potvrzené snímky zůstanou v telefonu a appka je
  /// nahraje sama, jakmile to půjde.
  void pozdeji() {
    _fronta.nechNaPozdeji({for (final s in state.davka) s.klic: ?s.chyba});
    state = const StavFoceni();
  }

  /// Po úspěšném nahrání zpátky k prázdnému fotoaparátu.
  void znovuFotit() {
    if (state.faze == FazeFoceni.hotovo) state = const StavFoceni();
  }

  List<String> get _nenahrane => [
    for (final s in state.davka)
      if (s.stav != StavSnimku.naServeru) s.klic,
  ];

  void _oznac(String klic, StavSnimku stav, [NahraniSelhalo? chyba]) =>
      state = state.zmen(
        odeslano: 0,
        davka: [
          for (final s in state.davka)
            if (s.klic == klic) s.ve(stav, chyba) else s,
        ],
      );

  Future<void> _spust(List<SnimekDavky> davka) async {
    _zastavit = false;
    _pauza = null;
    state = StavFoceni(faze: FazeFoceni.nahravani, davka: davka);
    final fronta = _fronta;
    // Právě vyfocené se ještě zmenšují a ukládají.
    await fronta.pripraveno;
    if (_zruseno) return;
    await fronta.potvrd(_nenahrane, potvrzeno: true);
    if (_zruseno) return;
    _srovnejVelikosti();

    while (!_zastavit) {
      final dalsi = state.davka
          .where((s) => s.stav == StavSnimku.ceka)
          .firstOrNull;
      if (dalsi == null) break;
      if (_pauza case final pauza?) {
        await pauza.future;
        if (_zruseno) return;
        continue;
      }

      _oznac(dalsi.klic, StavSnimku.nahravaSe);
      final preruseni = _preruseni = Completer<void>();
      final vysledek = await fronta.nahrajJednu(
        dalsi.klic,
        onPrubeh: (odeslano) {
          if (!_zruseno && identical(_preruseni, preruseni)) {
            state = state.zmen(odeslano: odeslano);
          }
        },
        preruseni: preruseni.future,
      );
      _preruseni = null;
      _utnuti?.cancel();
      if (_zruseno) return;
      switch (vysledek) {
        case NahraniHotovo():
          _oznac(dalsi.klic, StavSnimku.naServeru);
        case NahraniZastaveno():
          _oznac(dalsi.klic, StavSnimku.ceka);
        case NahraniOdpadlo():
          // Odhlášení. Potvrzené se nahrají, až se autor zase přihlásí.
          state = const StavFoceni();
          return;
        case final NahraniSelhalo chyba:
          _oznac(dalsi.klic, StavSnimku.nenahrano, chyba);
          if (!chyba.docasna) continue;
          // Bez spojení by další čekaly na totéž, každý minutu a půl.
          state = state.zmen(
            davka: [
              for (final s in state.davka)
                if (s.stav == StavSnimku.ceka)
                  s.ve(StavSnimku.nenahrano, chyba)
                else
                  s,
            ],
          );
      }
    }

    if (state.zbyva == 0) {
      state = _otevreno
          ? state.zmen(faze: FazeFoceni.hotovo, zastavuje: false)
          : const StavFoceni();
    } else if (_zastavit) {
      await zpetKeKontrole();
    } else {
      state = state.zmen(faze: FazeFoceni.nedokonceno);
      if (!_otevreno) pozdeji();
    }
  }

  /// Fotky se mezitím zmenšily a videa převedla - ať procenta sedí na to, co se posílá.
  void _srovnejVelikosti() {
    final fotky = {
      for (final f in ref.read(nahravaniFotekProvider(arg.$1))) f.klic: f,
    };
    state = state.zmen(
      davka: [
        for (final s in state.davka)
          if (fotky[s.klic] case final f?)
            SnimekDavky(snimek: f, stav: s.stav)
          else
            s,
      ],
    );
  }
}
