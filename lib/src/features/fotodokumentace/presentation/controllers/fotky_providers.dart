import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../orders/domain/repositories/service_order_repository.dart';
import '../../../orders/presentation/controllers/orders_providers.dart';
import '../../../settings/presentation/controllers/nastaveni_controller.dart';
import '../../data/fotky_data_source.dart';
import '../../data/uloziste_fotek.dart';
import '../../domain/entities/dokument.dart';
import '../../domain/entities/fotka.dart';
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

/// Po přihlášení nahraje fotky, které zbyly z minula - appka se zavřela
/// dřív, než se odeslaly. Sleduje ho kořen appky.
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

/// Fotka, která se nahrává nebo nahrát nešla.
@immutable
class NahravanaFotka {
  const NahravanaFotka({
    required this.klic,
    required this.kategorie,
    required this.jpeg,
    this.majitel,
    this.ulozena = false,
    this.rozfocena = false,
    this.chyba,
    this.docasna = false,
  });

  /// Místní identifikátor - fotka ještě nemá id ze serveru.
  final String klic;
  final KategorieFotky kategorie;

  /// Připravený JPEG - náhled i data pro „Zkusit znovu".
  final Uint8List jpeg;

  /// Kdo ji vyfotil ([majitelFotekProvider]).
  final String? majitel;

  /// Je i v telefonu ([UlozisteFotek]), takže přežije zavření appky.
  final bool ulozena;

  /// Z právě probíhajícího focení - neodesílá se, dokud neskončí, a jde
  /// zahodit.
  final bool rozfocena;

  /// `null` = nahrává se; text = nahrát nešla.
  final String? chyba;

  /// Nešla kvůli spojení nebo serveru - zkouší se znovu sama.
  final bool docasna;

  bool get selhala => chyba != null;

  NahravanaFotka sChybou(String? chyba, {bool docasna = false}) =>
      NahravanaFotka(
        klic: klic,
        kategorie: kategorie,
        jpeg: jpeg,
        majitel: majitel,
        ulozena: ulozena,
        rozfocena: rozfocena,
        chyba: chyba,
        docasna: docasna,
      );

  NahravanaFotka jakoRozfocena(bool rozfocena) => NahravanaFotka(
    klic: klic,
    kategorie: kategorie,
    jpeg: jpeg,
    majitel: majitel,
    ulozena: ulozena,
    rozfocena: rozfocena,
    chyba: chyba,
    docasna: docasna,
  );
}

/// Fotky zakázky, které ještě nejsou na serveru.
///
/// Nahrávají se po jedné za sebou: sériové focení umí vyrobit deset fotek
/// za chvíli a deset souběžných uploadů po dílenské wi-fi by spadlo spíš
/// než jeden po druhém. Stav přežije odchod z obrazovky - fotky se
/// dohrají, i když se technik mezitím vrátí na seznam. Zavření appky
/// přežijí v telefonu ([UlozisteFotek]) a po přihlášení se nahrají samy
/// ([obnovaFotekProvider]).
final nahravaniFotekProvider =
    NotifierProvider.family<NahravaniFotek, List<NahravanaFotka>, String>(
      NahravaniFotek.new,
    );

/// Fotky z právě probíhajícího focení jedné kategorie (zakázka, kategorie).
final rozfoceneFotkyProvider = Provider.autoDispose
    .family<List<NahravanaFotka>, (String, KategorieFotky)>(
      (ref, klic) => [
        for (final f in ref.watch(nahravaniFotekProvider(klic.$1)))
          if (f.rozfocena && f.kategorie == klic.$2) f,
      ],
    );

class NahravaniFotek extends FamilyNotifier<List<NahravanaFotka>, String> {
  /// Příprava a uložení do telefonu běží zvlášť, nečeká na nahrávání: bez
  /// signálu trvá jeden pokus i minutu a další fotky by do té doby byly
  /// jen v paměti.
  Future<void> _priprava = Future.value();
  Future<void> _fronta = Future.value();
  static int _citac = 0;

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

  static String _novyKlic() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_citac++}';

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
  /// odešle ji až [odesli].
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
        rozfocena: true,
      ),
    ];
    _priprava = _priprava.then((_) async {
      if (_vyrizene.contains(klic)) return;
      final fotka = await _priprav(klic, kategorie, data, majitel);
      _nahrad(klic, (f) => fotka.jakoRozfocena(f.rozfocena));
    });
  }

  /// Konec focení: co technik nezahodil, jde na server.
  Future<void> odesli(KategorieFotky kategorie) {
    final klice = [
      for (final f in state)
        if (f.rozfocena && f.kategorie == kategorie) f.klic,
    ];
    if (klice.isEmpty) return _fronta;
    state = [
      for (final f in state)
        if (klice.contains(f.klic)) f.jakoRozfocena(false) else f,
    ];
    final pripraveno = _priprava;
    return _fronta = _fronta.then((_) async {
      await pripraveno;
      for (final klic in klice) {
        final fotka = state.where((f) => f.klic == klic).firstOrNull;
        if (fotka != null && !fotka.selhala) await _nahraj(fotka);
      }
    });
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

  /// Fotky z telefonu, které se minule nestihly nahrát.
  Future<void> obnov(List<UlozenaFotka> fotky) {
    for (final ulozena in fotky) {
      if (state.any((f) => f.klic == ulozena.klic)) continue;
      // Na serveru už je, jen ji minule nešlo z telefonu smazat.
      if (_vyrizene.contains(ulozena.klic)) continue;
      final fotka = NahravanaFotka(
        klic: ulozena.klic,
        kategorie: ulozena.kategorie,
        jpeg: ulozena.jpeg,
        majitel: ulozena.majitel,
        ulozena: true,
      );
      state = [...state, fotka];
      _fronta = _fronta.then((_) => _nahraj(fotka));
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
    String? majitel,
  ) async {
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
      ulozena: majitel != null && await _uloz(klic, kategorie, jpeg, majitel),
    );
    // Zahozená, zatímco se ukládala.
    if (_vyrizene.contains(klic)) await _smazZTelefonu(fotka);
    return fotka;
  }

  /// Uloží fotku do telefonu. Když to nejde (plný telefon), nahraje se
  /// aspoň z paměti jako dřív.
  Future<bool> _uloz(
    String klic,
    KategorieFotky kategorie,
    Uint8List jpeg,
    String majitel,
  ) async {
    try {
      await ref
          .read(ulozisteFotekProvider)
          .uloz(
            UlozenaFotka(
              klic: klic,
              majitel: majitel,
              orderId: _orderId,
              kategorie: kategorie,
              jpeg: jpeg,
            ),
          );
      return true;
    } catch (chyba, zasobnik) {
      _zapisChybuUloziste('fotka_neulozena', chyba, zasobnik);
      return false;
    }
  }

  Future<void> _smazZTelefonu(NahravanaFotka fotka) async {
    if (!fotka.ulozena) return;
    try {
      await ref.read(ulozisteFotekProvider).smaz(fotka.klic);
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
    // Mezitím se přihlásil někdo jiný - pod ním se nahrát nesmí.
    if (_vyrizene.contains(fotka.klic) || !_patriPrihlasenemu(fotka)) return;
    final ceka = await _cekaNaNahrani(fotka);
    if (!_patriPrihlasenemu(fotka)) return;
    if (!ceka) return _odeber(fotka.klic);
    try {
      await ref
          .read(fotkyDataSourceProvider)
          .nahrajFotku(
            _orderId,
            fotka.kategorie,
            fotka.jpeg,
            // Pobočka se bere v okamžiku nahrání - i „Zkusit znovu" po
            // opravě volby v nastavení tak jde už do správné složky.
            pobocka: ref.read(nastaveniProvider).slozkaFotek,
          );
    } catch (chyba, zasobnik) {
      final zprava = chyba is ServiceOrderException
          ? chyba.message
          : 'Fotku se nepodařilo nahrát.';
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
      if (!_patriPrihlasenemu(fotka)) return;
      // Jiná chyba než ze služby je taky spojení - třeba se bez sítě
      // neobnovilo přihlášení.
      final docasna = chyba is! ServiceOrderException || chyba.docasna;
      _nahrad(fotka.klic, (f) => f.sChybou(zprava, docasna: docasna));
      _naplanujOpakovani();
      return;
    }
    _vyrizene.add(fotka.klic);
    await _smazZTelefonu(fotka);
    if (!_patriPrihlasenemu(fotka)) return;
    _odeber(fotka.klic);
    ref.invalidate(fotkyZakazkyProvider(_orderId));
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
