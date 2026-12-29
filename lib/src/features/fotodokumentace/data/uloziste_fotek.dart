import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/entities/fotka.dart';
import '../domain/entities/natocene_video.dart';
import 'popis_mp4.dart';

/// Fotka nebo video, které ještě není na serveru, uložené v telefonu.
@immutable
class UlozenaFotka {
  const UlozenaFotka({
    required this.klic,
    required this.majitel,
    required this.orderId,
    required this.kategorie,
    this.jpeg,
    this.video,
    this.potvrzena = true,
  }) : assert((jpeg == null) != (video == null), 'Buď fotka, nebo video.');

  /// Jedinečný v telefonu, zároveň jméno souboru. Začíná časem, takže se
  /// podle něj i řadí.
  final String klic;

  /// E-mail toho, kdo ji vyfotil - nahraje se jen pod ním.
  final String majitel;
  final String orderId;
  final KategorieFotky kategorie;
  final Uint8List? jpeg;
  final NatoceneVideo? video;

  /// Technik ji zkontroloval a poslal na server. Nepotvrzená se po
  /// zavření aplikace sama nenahraje, čeká na kontrolu.
  final bool potvrzena;
}

/// Nenahrané fotky ve vnitřní složce aplikace.
///
/// Fotka je tam od vyfocení do nahrání, takže ji neztratí zavřená aplikace
/// ani hala bez signálu. Do galerie telefonu se neukládá: jsou na ní vozy
/// a doklady zákazníků a galerie se u soukromého telefonu kopíruje na
/// iCloud nebo Google. Vlastní rozhraní, ať testy nepotřebují telefon.
abstract interface class UlozisteFotek {
  /// Video se do složky přesune, vrátí se tedy s novou cestou.
  Future<UlozenaFotka> uloz(UlozenaFotka fotka);

  /// Fotky, které vyfotil [majitel], nejstarší první.
  Future<List<UlozenaFotka>> nacti(String majitel);

  Future<bool> existuje(String klic);

  /// Změní, jestli je fotka potvrzená k nahrání ([UlozenaFotka.potvrzena]).
  Future<void> potvrd(String klic, bool potvrzena);

  Future<void> smaz(String klic);
}

/// Každá fotka má dva soubory: `<klic>.jpg` (video `<klic>.mp4`)
/// a `<klic>.json` s tím, kam patří. Popis se píše až po obrázku - fotka
/// bez popisu je nedopsaná.
class SouboryFotek implements UlozisteFotek {
  SouboryFotek({Future<Directory> Function()? zaklad})
    : _zaklad = zaklad ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _zaklad;
  Future<Directory>? _slozka;

  static const _nativni = MethodChannel('renoworkshop/soubory');

  Future<Directory> _otevri() async {
    try {
      return await (_slozka ??= _zaloz());
    } catch (_) {
      // Příště to zkusit znovu, ne vracet pořád stejnou chybu.
      _slozka = null;
      rethrow;
    }
  }

  Future<Directory> _zaloz() async {
    final slozka = Directory('${(await _zaklad()).path}/nenahrane_fotky');
    await slozka.create(recursive: true);
    if (Platform.isIOS) {
      // Ani v záloze telefonu na iCloud. Na Androidu se data aplikace
      // nezálohují vůbec (AndroidManifest.xml).
      try {
        await _nativni.invokeMethod<void>('nezalohovat', slozka.path);
      } on Exception {
        // Kvůli záloze se fotka neztratí - uloží se i tak.
      }
    }
    return slozka;
  }

  @override
  Future<UlozenaFotka> uloz(UlozenaFotka fotka) async {
    final cesta = '${(await _otevri()).path}/${fotka.klic}';
    final video = fotka.video;
    if (video == null) {
      await File('$cesta.jpg').writeAsBytes(fotka.jpeg!, flush: true);
    } else {
      await _presun(video.cesta, '$cesta.mp4');
    }
    try {
      await _zapisPopis(cesta, {
        'majitel': fotka.majitel,
        'zakazka': fotka.orderId,
        'kategorie': fotka.kategorie.klic,
        'potvrzena': fotka.potvrzena,
      });
    } catch (_) {
      // Volající video dál hledá tam, kde bylo.
      if (video != null) await _presun('$cesta.mp4', video.cesta);
      rethrow;
    }
    if (video == null) return fotka;
    return UlozenaFotka(
      klic: fotka.klic,
      majitel: fotka.majitel,
      orderId: fotka.orderId,
      kategorie: fotka.kategorie,
      video: video.naCeste('$cesta.mp4'),
      potvrzena: fotka.potvrzena,
    );
  }

  /// Přesun nepotřebuje volné místo, dvouminutové video se tak uloží
  /// i do skoro plného telefonu.
  Future<void> _presun(String odkud, String kam) async {
    try {
      await File(odkud).rename(kam);
    } on FileSystemException {
      // Jiný oddíl úložiště.
      await File(odkud).copy(kam);
      await File(odkud).delete();
    }
  }

  Future<void> _zapisPopis(String cesta, Map<String, Object?> popis) async {
    final docasny = File('$cesta.tmp');
    await docasny.writeAsString(jsonEncode(popis), flush: true);
    await docasny.rename('$cesta.json');
  }

  @override
  Future<void> potvrd(String klic, bool potvrzena) async {
    final cesta = '${(await _otevri()).path}/$klic';
    final soubor = File('$cesta.json');
    // Mezitím nahraná nebo zahozená.
    if (!await soubor.exists()) return;
    final popis = jsonDecode(await soubor.readAsString());
    if (popis is! Map<String, Object?>) return;
    await _zapisPopis(cesta, {...popis, 'potvrzena': potvrzena});
  }

  @override
  Future<List<UlozenaFotka>> nacti(String majitel) async {
    final fotky = <UlozenaFotka>[];
    await for (final soubor in (await _otevri()).list(followLinks: false)) {
      if (soubor is! File || !soubor.path.endsWith('.json')) continue;
      final cesta = soubor.path.substring(0, soubor.path.length - 5);
      try {
        final popis = jsonDecode(await soubor.readAsString());
        if (popis case {
          'majitel': final String ci,
          'zakazka': final String zakazka,
          'kategorie': final String kategorie,
        } when ci == majitel) {
          final jeVideo = await File('$cesta.mp4').exists();
          final video = jeVideo ? await prectiVideo('$cesta.mp4') : null;
          if (jeVideo && video == null) continue;
          fotky.add(
            UlozenaFotka(
              klic: Uri.file(cesta).pathSegments.last,
              majitel: ci,
              orderId: zakazka,
              kategorie:
                  KategorieFotky.zKlice(kategorie) ?? KategorieFotky.ostatni,
              jpeg: jeVideo ? null : await File('$cesta.jpg').readAsBytes(),
              video: video,
              // Bez údaje jen fotky z 2.13.12 a starší - ta potvrzení
              // neznala a nahrávala vždycky sama.
              potvrzena: popis['potvrzena'] != false,
            ),
          );
        }
      } on Exception {
        // Jeden poškozený soubor nesmí zastavit ostatní fotky.
      }
    }
    return fotky..sort((a, b) => a.klic.compareTo(b.klic));
  }

  @override
  Future<bool> existuje(String klic) async =>
      File('${(await _otevri()).path}/$klic.json').exists();

  @override
  Future<void> smaz(String klic) async {
    final slozka = await _otevri();
    // Popis první: kdyby se mazání přerušilo, fotka se už znovu nenahraje.
    for (final pripona in const ['json', 'jpg', 'mp4', 'prevod.mp4']) {
      final soubor = File('${slozka.path}/$klic.$pripona');
      if (await soubor.exists()) await soubor.delete();
    }
  }
}
