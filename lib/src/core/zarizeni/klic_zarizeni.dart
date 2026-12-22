import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';

/// Podle čeho služba pozná telefon nebo iPad (Admin › Zařízení): náhodný
/// klíč, který si aplikace vytvoří při prvním spuštění. Po odinstalování
/// vznikne nový a zařízení je pro službu nové.
const klicZarizeniVUlozisti = 'zarizeni_klic';

final _tvar = RegExp(r'^[0-9a-f]{64}$');

/// Uložený klíč, nebo nový. `null`, když se nepodaří uložit - jinak by
/// po každém spuštění vzniklo další zařízení.
Future<String?> klicZarizeni(SharedPreferences prefs) async {
  final ulozeny = prefs.getString(klicZarizeniVUlozisti);
  if (ulozeny != null && _tvar.hasMatch(ulozeny)) return ulozeny;
  final nahoda = Random.secure();
  final novy = [
    for (var i = 0; i < 32; i++)
      nahoda.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  try {
    return await prefs.setString(klicZarizeniVUlozisti, novy) ? novy : null;
  } on Exception {
    return null;
  }
}

/// „iPad, iOS 18.1", „Telefon Android, UP1A.231005" - ať admin v seznamu
/// zařízení pozná. Jde do hlavičky, proto bez diakritiky a jen běžné znaky.
String popisZarizeniProSluzbu({
  required String system,
  required String verze,
  required bool tablet,
}) {
  final popis = switch (system) {
    'ios' =>
      '${tablet ? 'iPad' : 'iPhone'}, iOS '
          '${RegExp(r'\d+(\.\d+)*').stringMatch(verze) ?? ''}',
    'android' => '${tablet ? 'Tablet' : 'Telefon'} Android, $verze',
    _ => '$system $verze',
  };
  final cisty = popis.replaceAll(RegExp(r'[^\w.+(),;:/ -]'), '').trim();
  return cisty.length > 100 ? cisty.substring(0, 100) : cisty;
}

/// Popis tohohle zařízení. Zjišťuje se až při požadavku - hned po startu
/// ještě velikost displeje známá být nemusí.
String popisTohotoZarizeni() {
  final displej = PlatformDispatcher.instance.implicitView?.display;
  return popisZarizeniProSluzbu(
    system: Platform.operatingSystem,
    verze: Platform.operatingSystemVersion,
    tablet:
        displej != null &&
        displej.size.shortestSide / displej.devicePixelRatio >= 600,
  );
}
