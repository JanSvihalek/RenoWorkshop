import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Úklid souborů, které po aplikaci zůstávají v dočasné složce telefonu:
/// otevřené dokumenty, snímky z fotoaparátu a kopie vybraných souborů.
/// Systém je jednou smaže sám, ale nikdo neví kdy, a jsou v nich údaje
/// zákazníků.
///
/// Volá se při spuštění a po odhlášení. Hned po použití ne - dokument má
/// otevřený jiný program a nejde poznat, kdy ho zavřel.
Future<void> uklidDocasneSoubory() async {
  // Jinde (testy, vývoj na PC) je dočasná složka společná pro celý systém.
  if (!_telefon) return;
  try {
    await uklidSlozku(await getTemporaryDirectory());
    // iPad má na snímky z fotoaparátu a galerie druhou složku.
    if (Platform.isIOS) await uklidSlozku(Directory.systemTemp);
  } catch (_) {
    // Úklid nesmí nikoho zdržet; zkusí se zas při dalším spuštění.
  }
}

/// Smaže snímek, který je už přečtený do paměti. Fotoaparát i výběr
/// z galerie dávají aplikaci vlastní kopii, originál v galerii zůstává.
Future<void> smazSnimek(String cesta) async {
  if (!_telefon) return;
  await _smaz(File(cesta));
}

bool get _telefon => Platform.isAndroid || Platform.isIOS;

/// Video z fotoaparátu má na Androidu jméno `REC….mp4` přímo v dočasné
/// složce, na iPhonu leží v `camera`.
///
/// Naše složky (`dokumenty`), pluginů pro fotoaparát (`camera`), soubory
/// (`file_picker`) a galerii (složka pojmenovaná UUID).
final _slozky = RegExp(
  r'^(dokumenty|camera|file_picker|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$',
  caseSensitive: false,
);
final _soubory = RegExp(
  r'^(pruvodce\.mp4|rec.+\.mp4|.+\.(jpe?g|png|heic))$',
  caseSensitive: false,
);

/// Jen známé soubory a složky - v téže složce mají mezipaměť i systémové
/// součásti, které ji za běhu používají.
@visibleForTesting
Future<void> uklidSlozku(Directory slozka) async {
  if (!await slozka.exists()) return;
  await for (final polozka in slozka.list(followLinks: false)) {
    final nazev = polozka.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
    final nase = switch (polozka) {
      Directory() => _slozky.hasMatch(nazev),
      File() => _soubory.hasMatch(nazev),
      _ => false,
    };
    if (nase) await _smaz(polozka);
  }
}

/// Soubor, který nejde smazat, úklid ostatních nezastaví.
Future<void> _smaz(FileSystemEntity polozka) async {
  try {
    await polozka.delete(recursive: true);
  } on FileSystemException {
    // Už tam není, nebo ho někdo drží.
  }
}
