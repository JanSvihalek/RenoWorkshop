import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/platform/kanal_zarizeni.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../orders/domain/repositories/service_order_repository.dart';
import '../../../orders/presentation/controllers/orders_providers.dart';
import '../../../settings/presentation/controllers/nastaveni_controller.dart';
import '../../data/fotky_data_source.dart';
import '../../data/popis_mp4.dart';
import '../../data/uloziste_fotek.dart';
import '../../domain/entities/dokument.dart';
import '../../domain/entities/fotka.dart';
import '../../domain/entities/natocene_video.dart';
import '../../../../app/log_udalosti_provider.dart';

/// Zdroj fotek je tentýž jako zdroj zakázek - vrací je stejná služba.
final fotkyDataSourceProvider = Provider<FotkyDataSource>((ref) {
  final zdroj = ref.watch(serviceOrderDataSourceProvider);
  if (zdroj is FotkyDataSource) return zdroj as FotkyDataSource;
  throw StateError(
    'Zdroj dat ${zdroj.runtimeType} neumí fotky (FotkyDataSource).',
  );
});

/// Nahrané fotky zakázky, nejnovější první.
final fotkyZakazkyProvider = FutureProvider.autoDispose
    .family<List<Fotka>, String>((ref, orderId) async {
      try {
        return await ref.watch(fotkyDataSourceProvider).fotkyZakazky(orderId);
      } on ServiceOrderException {
        rethrow;
      } catch (chyba) {
        throw ServiceOrderException('Fotky se nepodařilo načíst: $chyba');
      }
    });

/// Dokumenty ze složky zakázky, nejnovější první. Čtou se pokaždé znovu -
/// kolega mohl mezitím soubor vložit z počítače.
/// Dokumenty zakázky z EDM Heliosu - karta Dokumenty Helios v detailu.
final dokumentyHeliosuProvider = FutureProvider.autoDispose
    .family<List<Dokument>, String>((ref, orderId) async {
      try {
        return await ref
            .watch(fotkyDataSourceProvider)
            .dokumentyHeliosu(orderId);
      } on ServiceOrderException {
        rethrow;
      } catch (chyba) {
        throw ServiceOrderException(
          'Dokumenty z Heliosu se nepodařilo načíst: $chyba',
        );
      }
    });

final dokumentyZakazkyProvider = FutureProvider.autoDispose
    .family<List<Dokument>, String>((ref, orderId) async {
      try {
        return await ref
            .watch(fotkyDataSourceProvider)
            .dokumentyZakazky(orderId);
      } on ServiceOrderException {
        rethrow;
      } catch (chyba) {
        throw ServiceOrderException('Dokumenty se nepodařilo načíst: $chyba');
      }
    });

/// Složky poboček ve Foto-doc - nabídka v nastavení.
final slozkyPobocekProvider = FutureProvider.autoDispose<List<String>>((ref) {
  return ref.watch(fotkyDataSourceProvider).slozkyPobocek();
});

/// Bajty jedné fotky. Fotka se pod stejným id nikdy nemění, takže se po
/// načtení drží, dokud ji někdo zobrazuje.
final obrazekFotkyProvider = FutureProvider.autoDispose
    .family<Uint8List, String>((ref, id) {
      return ref.watch(fotkyDataSourceProvider).stahniFotku(id);
    });

/// Zmenšený náhled fotky pro mřížky a dlaždice - desítky kB místo celé
/// fotky. Celá ([obrazekFotkyProvider]) jen v prohlížení.
final nahledFotkyProvider = FutureProvider.autoDispose
    .family<Uint8List, String>((ref, id) {
      return ref.watch(fotkyDataSourceProvider).stahniNahled(id);
    });

/// Náhled obrázku ze složky zakázky (`Dokument.jeObrazek`) - (zakázka, id).
final nahledDokumentuProvider = FutureProvider.autoDispose
    .family<Uint8List, (String, String)>((ref, klic) {
      return ref
          .watch(fotkyDataSourceProvider)
          .stahniNahledDokumentu(klic.$1, klic.$2);
    });

/// Obrázek ze složky zakázky v prohlížení - velký náhled ze služby
/// (2000 px JPEG, i z HEIC, který Android neukáže) - (zakázka, id).
final obrazekDokumentuProvider = FutureProvider.autoDispose
    .family<Uint8List, (String, String)>((ref, klic) {
      return ref
          .watch(fotkyDataSourceProvider)
          .stahniNahledDokumentu(klic.$1, klic.$2, velky: true);
    });

/// Příprava fotky k nahrání (srovnání, zmenšení, JPEG). Vlastní provider,
/// ať testy nemusí pouštět izolát.
final pripravaFotkyProvider = Provider<Future<Uint8List?> Function(Uint8List)>(
  (ref) =>
      (data) => Isolate.run(() => pripravFotku(data)),
);

/// Nabízí se při focení i natáčení videa? Dokud se neví, že ho služba umí
/// uložit, ne - video by z telefonu nemělo kam odejít.
final umiVideaProvider = Provider<bool>(
  (ref) => ref.watch(mojePravaProvider).valueOrNull?.videa ?? false,
);

/// Úložiště nenahraných fotek v telefonu.
final ulozisteFotekProvider = Provider<UlozisteFotek>((ref) => SouboryFotek());

/// Pod kým se fotí a nahrává. `null` = nikdo není přihlášený, nebo jede
/// appka na ukázkových datech - tam se fotky do telefonu neukládají a hlavně
/// se neposílají ty skutečné: ukázka by je „nahrála" a smazala.
final majitelFotekProvider = Provider<String?>((ref) {
  if (!ref.watch(pouzivaApiProvider)) return null;
  final email = ref.watch(currentEmployeeProvider)?.email.trim().toLowerCase();
  return email == null || email.isEmpty ? null : email;
});

/// Po přihlášení se vrátí k fotkám, které zbyly z minula - appka se zavřela
/// dřív, než se odeslaly. Potvrzené nahraje, ostatní počkají na kontrolu.
/// Sleduje ho kořen appky.
final obnovaFotekProvider = Provider<void>((ref) {
  Future<void> obnov(String majitel) async {
    // Mezitím se odhlásil nebo se přihlásil někdo jiný.
    bool zruseno() => ref.read(majitelFotekProvider) != majitel;
    try {
      final fotky = await ref.read(ulozisteFotekProvider).nacti(majitel);
      if (zruseno() || fotky.isEmpty) return;
      ref
          .read(logUdalostiProvider)
          .udalost('fotky_obnoveny', detail: '${fotky.length}');
      final podleZakazek = <String, List<UlozenaFotka>>{};
      for (final fotka in fotky) {
        (podleZakazek[fotka.orderId] ??= []).add(fotka);
      }
      for (final MapEntry(:key, :value) in podleZakazek.entries) {
        unawaited(ref.read(nahravaniFotekProvider(key).notifier).obnov(value));
      }
    } catch (chyba, zasobnik) {
      ref
          .read(logUdalostiProvider)
          .chyba('fotky_neobnoveny', chyba, zasobnik: zasobnik);
    }
  }

  // `listen`, ne `watch`: obnova běží přes několik čekání a po `watch` by
  // se `ref` mezi změnou uživatele a přestavěním nesměl použít.
  ref.listen(majitelFotekProvider, (_, majitel) {
    if (majitel != null) unawaited(obnov(majitel));
  }, fireImmediately: true);
});

/// Kolikrát se appka vrátila do popředí. Fronty fotek podle toho zkusí
/// nahrát, co předtím nešlo.
final navratDoAppkyProvider = StateProvider<int>((ref) => 0);

/// Hlídá návrat do appky; sleduje ho kořen appky. Zvlášť od
/// [navratDoAppkyProvider], ať fronta nepotřebuje běžící rozhraní.
final sledovaniNavratuProvider = Provider<void>((ref) {
  final zivot = AppLifecycleListener(
    onResume: () => ref.read(navratDoAppkyProvider.notifier).state++,
  );
  ref.onDispose(zivot.dispose);
});

/// Fotka nebo video, které ještě není na serveru.
@immutable
class NahravanaFotka {
  const NahravanaFotka({
    required this.klic,
    required this.kategorie,
    this.jpeg,
    this.video,
    this.majitel,
    this.ulozena = false,
    this.pripravena = true,
    this.rozfocena = false,
    this.smazana = false,
    this.chyba,
    this.docasna = false,
  }) : assert((jpeg == null) != (video == null), 'Buď fotka, nebo video.');

  /// Místní identifikátor, posílá se i na server - viz [NahravaniFotek].
  final String klic;
  final KategorieFotky kategorie;

  /// JPEG - náhled i data pro „Zkusit znovu". Dokud fotka není
  /// [pripravena], je tu v plném rozlišení z fotoaparátu.
  final Uint8List? jpeg;

  /// Vyplněné místo [jpeg], když jde o video.
  final NatoceneVideo? video;

  /// Kdo ji vyfotil ([majitelFotekProvider]).
  final String? majitel;

  /// Je i v telefonu ([UlozisteFotek]), takže přežije zavření appky.
  final bool ulozena;
  final bool pripravena;

  /// Technik ji ještě nepotvrdil k nahrání - sama se nikdy neodešle.
  final bool rozfocena;

  /// Smazaná při kontrole, ale ještě jde vrátit. Nikde se neukazuje.
  final bool smazana;

  /// `null` = nahrává se nebo čeká; text = nahrát nešla.
  final String? chyba;

  /// Nešla kvůli spojení nebo serveru - zkouší se znovu sama.
  final bool docasna;

  bool get selhala => chyba != null;
  bool get jeVideo => video != null;

  /// Kolik se bude nahrávat. Nepřipravená fotka se ještě zmenší, bere se
  /// tedy obvyklá velikost.
  int get velikost {
    if (video case final video?) return video.velikost;
    final delka = jpeg!.length;
    return pripravena ? delka : min(delka, 700 * 1024);
  }

  NahravanaFotka sChybou(String? chyba, {bool docasna = false}) =>
      _zmen(chyba: () => chyba, docasna: docasna);

  NahravanaFotka jakoRozfocena(bool rozfocena) => _zmen(rozfocena: rozfocena);

  NahravanaFotka jakoSmazana(bool smazana) => _zmen(smazana: smazana);

  NahravanaFotka sVideem(NatoceneVideo video, {bool? ulozena}) =>
      _zmen(video: video, ulozena: ulozena, pripravena: true);

  NahravanaFotka _zmen({
    bool? rozfocena,
    bool? smazana,
    String? Function()? chyba,
    bool? docasna,
    NatoceneVideo? video,
    bool? ulozena,
    bool? pripravena,
  }) => NahravanaFotka(
    klic: klic,
    kategorie: kategorie,
    jpeg: jpeg,
    video: video ?? this.video,
    majitel: majitel,
    ulozena: ulozena ?? this.ulozena,
    pripravena: pripravena ?? this.pripravena,
    rozfocena: rozfocena ?? this.rozfocena,
    smazana: smazana ?? this.smazana,
    chyba: chyba == null ? this.chyba : chyba(),
    docasna: docasna ?? this.docasna,
  );
}

extension PocetSnimku on Iterable<NahravanaFotka> {
  /// „5 fotek a 1 video".
  String get popisPoctu {
    final videi = where((f) => f.jeVideo).length;
    return pocetFotekAVidei(length - videi, videi);
  }
}

/// Jak dopadl jeden pokus o nahrání.
sealed class VysledekNahrani {
  const VysledekNahrani();
}

/// Je na serveru - služba to potvrdila.
class NahraniHotovo extends VysledekNahrani {
  const NahraniHotovo();
}

/// Technik nahrávání zastavil.
class NahraniZastaveno extends VysledekNahrani {
  const NahraniZastaveno();
}

/// Není co nahrávat - fotka byla zahozená, nebo se mezitím přihlásil
/// někdo jiný.
class NahraniOdpadlo extends VysledekNahrani {
  const NahraniOdpadlo();
}

class NahraniSelhalo extends VysledekNahrani {
  const NahraniSelhalo(
    this.zprava, {
    this.docasna = false,
    this.bezSpojeni = false,
  });

  final String zprava;

  /// Za chvíli to může projít (spojení, chyba serveru).
  final bool docasna;

  /// Telefon se se službou vůbec nespojil.
  final bool bezSpojeni;
}

/// Fotky zakázky, které ještě nejsou na serveru.
///
/// Nahrávají se po jedné za sebou: sériové focení umí vyrobit deset fotek
/// za chvíli a deset souběžných uploadů po dílenské wi-fi by spadlo spíš
/// než jeden po druhém. Stav přežije odchod z obrazovky - fotky se
/// dohrají, i když se technik mezitím vrátí na seznam. Zavření appky
/// přežijí v telefonu ([UlozisteFotek]); po přihlášení se potvrzené
/// nahrají samy a ostatní čekají na kontrolu ([obnovaFotekProvider]).
///
/// Focení části vozu posílá fotky jinudy, po jedné a pod dohledem
/// obrazovky (foceni_controller.dart). Tady jsou i jeho nepotvrzené.
final nahravaniFotekProvider =
    NotifierProvider.family<NahravaniFotek, List<NahravanaFotka>, String>(
      NahravaniFotek.new,
    );

/// Fotky jedné kategorie, které čekají na kontrolu a potvrzení (zakázka,
/// kategorie) - z právě probíhajícího focení i z dřívějška.
final rozfoceneFotkyProvider = Provider.autoDispose
    .family<List<NahravanaFotka>, (String, KategorieFotky)>(
      (ref, klic) => [
        for (final f in ref.watch(nahravaniFotekProvider(klic.$1)))
          if (f.rozfocena && !f.smazana && f.kategorie == klic.$2) f,
      ],
    );

class NahravaniFotek extends FamilyNotifier<List<NahravanaFotka>, String> {
  /// Příprava a uložení do telefonu běží zvlášť, nečeká na nahrávání: bez
  /// signálu trvá jeden pokus i minutu a další fotky by do té doby byly
  /// jen v paměti.
  Future<void> _priprava = Future.value();

  /// Převod videa trvá i desítky vteřin, nesmí zdržet ukládání fotek.
  Future<void> _prevody = Future.value();
  Future<void> _fronta = Future.value();
  static int _posledniCas = 0;
  static final Random _nahoda = Random.secure();

  /// Jak často se samy zkoušejí fotky, které nešly kvůli spojení.
  static const intervalOpakovani = Duration(minutes: 1);
  Timer? _opakovani;
  bool _zkousi = false;
  bool _zruseno = false;

  /// Nahrané a zahozené - ve frontě nebo v přípravě ještě být můžou.
  final Set<String> _vyrizene = {};

  /// Co už je v logu - opakované pokusy stejnou chybu nezapisují.
  final Set<String> _zapsane = {};

  String get _orderId => arg;

  /// Po odhlášení se seznam vyprázdní - na společném iPadu další člověk
  /// cizí fotky nevidí. V telefonu zůstanou, dokud se jejich autor
  /// nepřihlásí. `listen`, ne `watch`: rozdělaná příprava a nahrávání
  /// běží dál i přes odhlášení a `ref` musí zůstat použitelný.
  @override
  List<NahravanaFotka> build(String arg) {
    ref.listen(majitelFotekProvider, (_, _) => state = const []);
    ref.listen(navratDoAppkyProvider, (_, _) => unawaited(zkusSama()));
    ref.onDispose(() {
      _zruseno = true;
      _opakovani?.cancel();
    });
    return const [];
  }

  bool _patriPrihlasenemu(NahravanaFotka fotka) =>
      fotka.majitel == ref.read(majitelFotekProvider);

  /// Začíná časem, ať se podle něj fotky řadí, a pokračuje náhodou, ať je
  /// jedinečný i mezi telefony - služba podle něj pozná opakovaně poslanou
  /// fotku (`idZAplikace`, tvar musí sedět).
  static String _novyKlic() {
    _posledniCas = max(DateTime.now().microsecondsSinceEpoch, _posledniCas + 1);
    final konec = [
      for (var i = 0; i < 12; i++) _nahoda.nextInt(16).toRadixString(16),
    ].join();
    return '$_posledniCas-$konec';
  }

  void _odeber(String klic) => state = [
    for (final f in state)
      if (f.klic != klic) f,
  ];

  void _nahrad(String klic, NahravanaFotka Function(NahravanaFotka) zmena) =>
      state = [
        for (final f in state)
          if (f.klic == klic) zmena(f) else f,
      ];

  /// Fotka z probíhajícího focení. Hned se připraví a uloží do telefonu,
  /// neodesílá se - to až po kontrole.
  void vyfot(KategorieFotky kategorie, Uint8List data) {
    final majitel = ref.read(majitelFotekProvider);
    final klic = _novyKlic();
    state = [
      ...state,
      NahravanaFotka(
        klic: klic,
        kategorie: kategorie,
        jpeg: data,
        majitel: majitel,
        pripravena: false,
        rozfocena: true,
      ),
    ];
    _priprava = _priprava.then((_) async {
      if (_vyrizene.contains(klic)) return;
      final fotka = await _priprav(
        klic,
        kategorie,
        data,
        majitel,
        potvrzena: false,
      );
      _nahrad(
        klic,
        (f) => fotka.jakoRozfocena(f.rozfocena).jakoSmazana(f.smazana),
      );
    });
  }

  /// Video z probíhajícího natáčení. Hned se přesune z dočasné složky
  /// k nenahraným fotkám a podle potřeby převede, neodesílá se.
  void natoc(KategorieFotky kategorie, NatoceneVideo video) {
    final majitel = ref.read(majitelFotekProvider);
    final klic = _novyKlic();
    state = [
      ...state,
      NahravanaFotka(
        klic: klic,
        kategorie: kategorie,
        video: video,
        majitel: majitel,
        pripravena: false,
        rozfocena: true,
      ),
    ];
    _priprava = _priprava.then((_) async {
      if (_vyrizene.contains(klic)) return;
      final ulozena = majitel == null
          ? null
          : await _uloz(klic, kategorie, majitel, video: video);
      final presunute = ulozena?.video ?? video;
      _nahrad(klic, (f) => f.sVideem(presunute, ulozena: ulozena != null));
      // Zahozené, zatímco se ukládalo.
      if (_vyrizene.contains(klic)) {
        await _smazVideo(klic, presunute, ulozene: ulozena != null);
      } else if (presunute.prevest) {
        _prevody = _prevody.then((_) => _preved(klic, presunute));
      }
    });
  }

  /// Převede video do H.264. Vrátí převedené, nebo `null`, když to nešlo -
  /// třeba proto, že aplikace mezitím odešla na pozadí; před nahráním se to
  /// pak zkusí znovu.
  Future<NatoceneVideo?> _preved(String klic, NatoceneVideo video) async {
    if (_vyrizene.contains(klic)) return null;
    final cil = video.cesta.replaceFirst(RegExp(r'\.mp4$'), '.prevod.mp4');
    try {
      final hotovo = await ref
          .read(kanalZarizeniProvider)
          .prevedVideo(z: video.cesta, na: cil);
      final prevedene = hotovo ? await prectiVideo(cil) : null;
      if (prevedene == null || prevedene.prevest) {
        if (await File(cil).exists()) await File(cil).delete();
        return null;
      }
      if (_vyrizene.contains(klic)) {
        await File(cil).delete();
        return null;
      }
      await File(cil).rename(video.cesta);
      final vysledek = prevedene.naCeste(video.cesta);
      _nahrad(klic, (f) => f.sVideem(vysledek));
      return vysledek;
    } catch (chyba, zasobnik) {
      _zapisChybuUloziste('video_neprevedeno', chyba, zasobnik);
      return null;
    }
  }

  /// Dokončená příprava všeho, co se zatím vyfotilo a natočilo.
  Future<void> get pripraveno => _priprava.then((_) => _prevody);

  void oznacSmazanou(String klic, bool smazana) =>
      _nahrad(klic, (f) => f.jakoSmazana(smazana));

  /// Potvrdí fotky k nahrání, nebo je vrátí ke kontrole. Pamatuje si to
  /// i telefon - zavřená appka pak pozná, co smí poslat sama.
  Future<void> potvrd(Iterable<String> klice, {required bool potvrzeno}) async {
    final vybrane = klice.toSet();
    state = [
      for (final f in state)
        if (vybrane.contains(f.klic)) f.jakoRozfocena(!potvrzeno) else f,
    ];
    for (final f in [...state]) {
      if (!vybrane.contains(f.klic) || !f.ulozena) continue;
      try {
        await ref.read(ulozisteFotekProvider).potvrd(f.klic, potvrzeno);
      } catch (chyba, zasobnik) {
        _zapisChybuUloziste('fotka_neoznacena', chyba, zasobnik);
      }
    }
  }

  /// Nahraje jednu fotku a řekne, jak to dopadlo. Chybu si do seznamu
  /// nezapisuje a sama ji znovu nezkouší - o tom rozhoduje volající.
  Future<VysledekNahrani> nahrajJednu(
    String klic, {
    void Function(int odeslano)? onPrubeh,
    Future<void>? preruseni,
  }) async {
    final fotka = state.where((f) => f.klic == klic).firstOrNull;
    if (fotka == null) return const NahraniOdpadlo();
    if (fotka.chyba case final chyba?) return NahraniSelhalo(chyba);
    return _posli(fotka, onPrubeh: onPrubeh, preruseni: preruseni);
  }

  /// Potvrzené fotky, které nešly nahrát a technik na ně nečeká. Dál je
  /// zkouší appka sama jako ostatní nenahrané.
  void nechNaPozdeji(Map<String, NahraniSelhalo> chyby) {
    for (final MapEntry(key: klic, value: chyba) in chyby.entries) {
      _nahrad(klic, (f) => f.sChybou(chyba.zprava, docasna: chyba.docasna));
    }
    _naplanujOpakovani();
  }

  /// Přidá fotky do fronty. Připraví je, uloží do telefonu a nahraje jednu
  /// po druhé.
  Future<void> pridej(KategorieFotky kategorie, List<Uint8List> surove) {
    final majitel = ref.read(majitelFotekProvider);
    for (final data in surove) {
      final pripravena = _priprava.then((_) async {
        final fotka = await _priprav(_novyKlic(), kategorie, data, majitel);
        if (_patriPrihlasenemu(fotka)) state = [...state, fotka];
        return fotka;
      });
      _priprava = pripravena;
      _fronta = _fronta.then((_) async {
        final fotka = await pripravena;
        if (!fotka.selhala) await _nahraj(fotka);
      });
    }
    return _fronta;
  }

  /// Fotky z telefonu, které se minule nestihly nahrát. Nepotvrzené se
  /// jen ukážou u své části vozu.
  Future<void> obnov(List<UlozenaFotka> fotky) {
    for (final ulozena in fotky) {
      if (state.any((f) => f.klic == ulozena.klic)) continue;
      // Na serveru už je, jen ji minule nešlo z telefonu smazat.
      if (_vyrizene.contains(ulozena.klic)) continue;
      final fotka = NahravanaFotka(
        klic: ulozena.klic,
        kategorie: ulozena.kategorie,
        jpeg: ulozena.jpeg,
        video: ulozena.video,
        majitel: ulozena.majitel,
        ulozena: true,
        rozfocena: !ulozena.potvrzena,
      );
      state = [...state, fotka];
      if (ulozena.potvrzena) _fronta = _fronta.then((_) => _nahraj(fotka));
    }
    return _fronta;
  }

  /// Připravená fotka uložená v telefonu, nebo s chybou, když ji nejde
  /// přečíst. Nikdy nevyhodí výjimku - další fotky by ve frontě zůstaly
  /// viset.
  Future<NahravanaFotka> _priprav(
    String klic,
    KategorieFotky kategorie,
    Uint8List data,
    String? majitel, {
    bool potvrzena = true,
  }) async {
    Uint8List? jpeg;
    try {
      jpeg = await ref.read(pripravaFotkyProvider)(data);
    } catch (_) {
      jpeg = null;
    }
    if (jpeg == null) {
      return NahravanaFotka(
        klic: klic,
        kategorie: kategorie,
        jpeg: data,
        majitel: majitel,
        chyba: 'Obrázek se nepodařilo přečíst.',
      );
    }

    final fotka = NahravanaFotka(
      klic: klic,
      kategorie: kategorie,
      jpeg: jpeg,
      majitel: majitel,
      ulozena:
          majitel != null &&
          await _uloz(
                klic,
                kategorie,
                majitel,
                jpeg: jpeg,
                potvrzena: potvrzena,
              ) !=
              null,
    );
    // Zahozená, zatímco se ukládala.
    if (_vyrizene.contains(klic)) await _smazZTelefonu(fotka);
    return fotka;
  }

  /// Uloží fotku nebo video do telefonu. Když to nejde (plný telefon),
  /// vrátí `null` a nahraje se aspoň z paměti nebo z dočasné složky.
  Future<UlozenaFotka?> _uloz(
    String klic,
    KategorieFotky kategorie,
    String majitel, {
    Uint8List? jpeg,
    NatoceneVideo? video,
    bool potvrzena = false,
  }) async {
    try {
      return await ref
          .read(ulozisteFotekProvider)
          .uloz(
            UlozenaFotka(
              klic: klic,
              majitel: majitel,
              orderId: _orderId,
              kategorie: kategorie,
              jpeg: jpeg,
              video: video,
              potvrzena: potvrzena,
            ),
          );
    } catch (chyba, zasobnik) {
      _zapisChybuUloziste('fotka_neulozena', chyba, zasobnik);
      return null;
    }
  }

  Future<void> _smazZTelefonu(NahravanaFotka fotka) async {
    if (fotka.video case final video?) {
      return _smazVideo(fotka.klic, video, ulozene: fotka.ulozena);
    }
    if (!fotka.ulozena) return;
    try {
      await ref.read(ulozisteFotekProvider).smaz(fotka.klic);
    } catch (chyba, zasobnik) {
      _zapisChybuUloziste('fotka_nesmazana', chyba, zasobnik);
    }
  }

  /// Neuložené video leží v dočasné složce - smaže se i odtud.
  Future<void> _smazVideo(
    String klic,
    NatoceneVideo video, {
    required bool ulozene,
  }) async {
    try {
      if (ulozene) return await ref.read(ulozisteFotekProvider).smaz(klic);
      final soubor = File(video.cesta);
      if (await soubor.exists()) await soubor.delete();
    } catch (chyba, zasobnik) {
      _zapisChybuUloziste('fotka_nesmazana', chyba, zasobnik);
    }
  }

  void _zapisChybuUloziste(String nazev, Object chyba, StackTrace zasobnik) =>
      ref
          .read(logUdalostiProvider)
          .chyba(nazev, chyba, zasobnik: zasobnik, zakazka: _orderId);

  /// Je fotka pořád v telefonu? Když se autor odhlásil a zase přihlásil
  /// během nahrávání, je ve frontě dvakrát - podruhé už tam není.
  Future<bool> _cekaNaNahrani(NahravanaFotka fotka) async {
    if (!fotka.ulozena) return true;
    try {
      return await ref.read(ulozisteFotekProvider).existuje(fotka.klic);
    } catch (_) {
      return true;
    }
  }

  Future<void> _nahraj(NahravanaFotka fotka) async {
    if (await _posli(fotka) case final NahraniSelhalo chyba) {
      nechNaPozdeji({fotka.klic: chyba});
    }
  }

  Future<VysledekNahrani> _posli(
    NahravanaFotka fotka, {
    void Function(int odeslano)? onPrubeh,
    Future<void>? preruseni,
  }) async {
    // Mezitím se přihlásil někdo jiný - pod ním se nahrát nesmí.
    if (_vyrizene.contains(fotka.klic) || !_patriPrihlasenemu(fotka)) {
      return const NahraniOdpadlo();
    }
    final ceka = await _cekaNaNahrani(fotka);
    if (!_patriPrihlasenemu(fotka)) return const NahraniOdpadlo();
    if (!ceka) {
      _odeber(fotka.klic);
      return const NahraniHotovo();
    }
    var video = fotka.video;
    if (video != null && video.prevest) {
      video = await _preved(fotka.klic, video);
      if (_vyrizene.contains(fotka.klic) || !_patriPrihlasenemu(fotka)) {
        return const NahraniOdpadlo();
      }
      if (video == null) {
        return const NahraniSelhalo(
          'Video se nepodařilo převést do formátu, který přehraje počítač.',
        );
      }
    }
    final zdroj = ref.read(fotkyDataSourceProvider);
    // Pobočka se bere v okamžiku nahrání - i „Zkusit znovu" po opravě volby
    // v nastavení tak jde už do správné složky.
    final pobocka = ref.read(nastaveniProvider).slozkaFotek;
    try {
      await (video == null
          ? zdroj.nahrajFotku(
              _orderId,
              fotka.kategorie,
              fotka.jpeg!,
              pobocka: pobocka,
              klic: fotka.klic,
              onPrubeh: onPrubeh,
              preruseni: preruseni,
            )
          : zdroj.nahrajVideo(
              _orderId,
              fotka.kategorie,
              video.cesta,
              pobocka: pobocka,
              klic: fotka.klic,
              onPrubeh: onPrubeh,
              preruseni: preruseni,
            ));
    } on NahravaniPreruseno {
      return const NahraniZastaveno();
    } on FileSystemException {
      return const NahraniSelhalo('Video se v zařízení nepodařilo přečíst.');
    } catch (chyba, zasobnik) {
      final zprava = chyba is ServiceOrderException
          ? chyba.message
          : '${fotka.jeVideo ? 'Video' : 'Fotku'} se nepodařilo nahrát.';
      if (_zapsane.add('${fotka.klic} $zprava')) {
        ref
            .read(logUdalostiProvider)
            .chyba(
              'fotka_nenahrana',
              zprava,
              zasobnik: chyba is ServiceOrderException ? null : zasobnik,
              detail: fotka.kategorie.klic,
              zakazka: _orderId,
            );
      }
      if (!_patriPrihlasenemu(fotka)) return const NahraniOdpadlo();
      // Jiná chyba než ze služby je taky spojení - třeba se bez sítě
      // neobnovilo přihlášení.
      return chyba is ServiceOrderException
          ? NahraniSelhalo(
              zprava,
              docasna: chyba.docasna,
              bezSpojeni: chyba.kod == ServiceOrderException.bezSpojeni,
            )
          : NahraniSelhalo(zprava, docasna: true, bezSpojeni: true);
    }
    _vyrizene.add(fotka.klic);
    await _smazZTelefonu(fotka);
    if (!_patriPrihlasenemu(fotka)) return const NahraniOdpadlo();
    _odeber(fotka.klic);
    ref.invalidate(fotkyZakazkyProvider(_orderId));
    return const NahraniHotovo();
  }

  NahravanaFotka? get _keZkouseni =>
      state.where((f) => f.selhala && f.docasna).firstOrNull;

  void _naplanujOpakovani() {
    if (_zruseno || _zkousi || _keZkouseni == null) return;
    _opakovani ??= Timer(intervalOpakovani, () => unawaited(zkusSama()));
  }

  /// Zkusí nahrát fotky, které nešly kvůli spojení nebo serveru. Když
  /// nejde první, ostatní počkají na další kolo.
  Future<void> zkusSama() async {
    if (_zkousi) return;
    _opakovani?.cancel();
    _opakovani = null;
    _zkousi = true;
    try {
      while (!_zruseno) {
        final fotka = _keZkouseni;
        if (fotka == null) break;
        await znovu(fotka.klic);
        if (_zruseno) return;
        if (state.any((f) => f.klic == fotka.klic && f.docasna)) break;
      }
    } finally {
      _zkousi = false;
    }
    _naplanujOpakovani();
  }

  /// Nahraje znovu fotku, která nešla.
  Future<void> znovu(String klic) {
    final fotka = state.where((f) => f.klic == klic).firstOrNull;
    if (fotka == null || !fotka.selhala) return _fronta;
    final cekajici = fotka.sChybou(null);
    _nahrad(klic, (_) => cekajici);
    return _fronta = _fronta.then((_) => _nahraj(cekajici));
  }

  /// Zahodí nepovedenou fotku, nebo tu, která nešla nahrát - i z telefonu.
  Future<void> zahod(String klic) async {
    final fotka = state.where((f) => f.klic == klic).firstOrNull;
    if (fotka == null) return;
    _vyrizene.add(klic);
    _odeber(klic);
    await _smazZTelefonu(fotka);
  }
}
