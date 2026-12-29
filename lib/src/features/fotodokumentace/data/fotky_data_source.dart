import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../domain/entities/dokument.dart';
import '../domain/entities/fotka.dart';

/// Nahrávání technik zastavil. Fotka zůstala v telefonu.
class NahravaniPreruseno implements Exception {
  const NahravaniPreruseno();
}

/// Zdroj fotodokumentace. Plní ho tentýž zdroj jako zakázky - fotky vrací
/// a přijímá stejná služba na RENDCAPPu.
abstract interface class FotkyDataSource {
  /// `GET /orders/{id}/photos` - fotky a videa zakázky, nejnovější první.
  Future<List<Fotka>> fotkyZakazky(String orderId);

  /// `POST /orders/{id}/photos?category=...&branch=...` - JPEG tělo.
  ///
  /// [pobocka] je složka pobočky zvolená v nastavení; bez ní rozhodne
  /// server podle pořadače zakázky.
  ///
  /// [klic] je stálé id fotky z telefonu: když se ztratila jen odpověď
  /// a fotka se pošle podruhé, server vrátí tu první a nevytvoří další.
  /// [onPrubeh] hlásí, kolik bajtů už odešlo. Dokončením [preruseni] se
  /// odesílání utne a volání skončí [NahravaniPreruseno].
  Future<Fotka> nahrajFotku(
    String orderId,
    KategorieFotky kategorie,
    Uint8List jpeg, {
    String? pobocka,
    String? klic,
    void Function(int odeslano)? onPrubeh,
    Future<void>? preruseni,
  });

  /// Totéž pro video ve formátu MP4. Posílá se rovnou ze souboru na
  /// [cesta], do paměti se celé nenačte.
  Future<Fotka> nahrajVideo(
    String orderId,
    KategorieFotky kategorie,
    String cesta, {
    String? pobocka,
    String? klic,
    void Function(int odeslano)? onPrubeh,
    Future<void>? preruseni,
  });

  /// `GET /photos/{id}/link` - adresa, ze které přehrávač video čte po
  /// částech. Platí jen chvíli, před každým přehráním se bere nová.
  Future<Uri> odkazNaVideo(String id);

  /// `GET /photos/branches` - složky poboček ve Foto-doc.
  Future<List<String>> slozkyPobocek();

  /// `GET /photos/{id}` - bajty fotky. Přes službu a s přihlášením, ne
  /// přímou adresou: telefon na sdílenou složku nesahá.
  Future<Uint8List> stahniFotku(String id);

  /// `GET /photos/{id}/thumbnail` - zmenšený náhled (desítky kB) pro
  /// mřížky. Celá fotka se stahuje až v prohlížení.
  Future<Uint8List> stahniNahled(String id);

  /// `DELETE /photos/{id}`.
  Future<void> smazFotku(String id);

  /// `GET /orders/{id}/documents` - dokumenty ze složky zakázky,
  /// nejnovější první. I ty, které tam kolega vložil ručně.
  Future<List<Dokument>> dokumentyZakazky(String orderId);

  /// `POST /orders/{id}/documents?name=...&branch=...` - holé tělo souboru.
  /// Server ho uloží do `<zakázka>\Dokumenty`; stejné jméno dostane číslo.
  Future<Dokument> nahrajDokument(
    String orderId,
    String nazev,
    Uint8List data, {
    String? pobocka,
  });

  /// `GET /orders/{id}/documents/{docId}` - bajty dokumentu. I dokumentu
  /// z Heliosu (id `helios-…`).
  Future<Uint8List> stahniDokument(String orderId, String id);

  /// `GET /orders/{id}/documents/{docId}/thumbnail` - zmenšený náhled
  /// obrázku ze složky zakázky (`Dokument.jeObrazek`). [velky] = velký
  /// náhled pro prohlížení (`?size=large`, 2000 px JPEG - i z HEIC).
  Future<Uint8List> stahniNahledDokumentu(
    String orderId,
    String id, {
    bool velky = false,
  });

  /// `GET /orders/{id}/helios-documents` - dokumenty zakázky z EDM Heliosu
  /// (zakázkový list...), nejnovější první. Jen ke čtení.
  Future<List<Dokument>> dokumentyHeliosu(String orderId);

  /// `POST /orders/{id}/protocol` - vytvoří (přepíše) PDF protokol zakázky
  /// ve složce zakázky a vrátí ho jako dokument ke stažení.
  Future<Dokument> vytvorProtokol(String orderId);
}

/// Nejdelší strana fotky po zmenšení. Na přečtení VINu i posouzení
/// škrábance stačí, a fotka má kolem půl megabajtu místo deseti.
const nejdelsiStranaFotky = 2000;

/// Fotka z fotoaparátu nebo galerie připravená k nahrání: srovnaná podle
/// EXIFu, zmenšená a jako JPEG. `null`, když se obrázek nedá přečíst.
///
/// Srovnání otočení je nutné - telefon fotku často neotočí, jen si otočení
/// poznamená, a kolega na počítači by pak na sdílené složce viděl VIN
/// vzhůru nohama. Galerie navíc umí vrátit PNG; server přijímá jen JPEG.
///
/// Běží mimo hlavní isolate (volá se přes `Isolate.run`), dekódování velké
/// fotky by jinak zadrhlo obrazovku.
Uint8List? pripravFotku(Uint8List data) {
  final img.Image? nactena;
  try {
    nactena = img.decodeImage(data);
  } catch (_) {
    // Knihovna na poškozených datech nevrací null, ale vyhodí výjimku.
    return null;
  }
  if (nactena == null) return null;

  var fotka = img.bakeOrientation(nactena);
  final delsi = fotka.width > fotka.height ? fotka.width : fotka.height;
  if (delsi > nejdelsiStranaFotky) {
    fotka = fotka.width >= fotka.height
        ? img.copyResize(fotka, width: nejdelsiStranaFotky)
        : img.copyResize(fotka, height: nejdelsiStranaFotky);
  }
  return img.encodeJpg(fotka, quality: 85);
}
