/// Rozbor textu závady z Heliosu pro nový detail zakázky (návrh 1. 12.
/// 2026). Text chodí jako prostý text s oddělovači z pomlček a řádky
/// „Klíč: hodnota“. Stejně jako na webu (`rozeberTextHeliosu` v
/// zakazky/heliosText.ts). Původní text se vždy nabízí celý („Celý text
/// z Heliosu“) - kdyby rozbor něco pokazil.
library;

/// Část textu po rozboru.
sealed class CastTextuHeliosu {
  const CastTextuHeliosu();
}

/// Řádek jen z pomlček - čára.
final class OddelovacHeliosu extends CastTextuHeliosu {
  const OddelovacHeliosu();

  @override
  bool operator ==(Object other) => other is OddelovacHeliosu;

  @override
  int get hashCode => 0;
}

/// „Klíč: hodnota“ - klíč tučně.
final class ParHeliosu extends CastTextuHeliosu {
  const ParHeliosu(this.klic, this.hodnota);
  final String klic;
  final String hodnota;

  @override
  bool operator ==(Object other) =>
      other is ParHeliosu && other.klic == klic && other.hodnota == hodnota;

  @override
  int get hashCode => Object.hash(klic, hodnota);

  @override
  String toString() => 'Par($klic: $hodnota)';
}

/// Ostatní řádky - odstavec.
final class OdstavecHeliosu extends CastTextuHeliosu {
  const OdstavecHeliosu(this.text);
  final String text;

  @override
  bool operator ==(Object other) =>
      other is OdstavecHeliosu && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'Odstavec($text)';
}

/// Řádek z pomlček (aspoň tří), případně s mezerami.
final _oddelovac = RegExp(r'^[-–—\s]{3,}$');

/// „Klíč: hodnota“ - klíč začíná písmenem, má nejvýš 40 znaků a nesmí
/// vypadat jako čas (10:30) ani adresa (https://…).
final _par = RegExp(
  r'^(\p{L}[^:/]{0,39})(?<!\d):(?!\d|//)\s*(.*)$',
  unicode: true,
);

/// Hodnota, která nic neříká - skrýt.
bool _prazdna(String hodnota) => RegExp(r'^[-–—.\s]*$').hasMatch(hodnota);

/// Rozebere text závady: řádky z pomlček na oddělovače (víc za sebou jeden,
/// na začátku a na konci žádný), „Klíč: hodnota“ na páry (prázdné hodnoty
/// se skryjí), ostatní řádky na odstavce. Prázdné řádky se vynechají.
List<CastTextuHeliosu> rozeberTextHeliosu(String text) {
  final casti = <CastTextuHeliosu>[];
  for (final surovy in text.replaceAll('\r\n', '\n').split('\n')) {
    final radek = surovy.trim();
    if (radek.isEmpty) continue;
    if (_oddelovac.hasMatch(radek) && radek.contains('-')) {
      if (casti.isNotEmpty && casti.last is! OddelovacHeliosu) {
        casti.add(const OddelovacHeliosu());
      }
      continue;
    }
    final par = _par.firstMatch(radek);
    if (par != null) {
      final hodnota = par.group(2)!.trim();
      if (_prazdna(hodnota)) continue;
      casti.add(ParHeliosu(par.group(1)!.trim(), hodnota));
      continue;
    }
    casti.add(OdstavecHeliosu(radek));
  }
  while (casti.isNotEmpty && casti.last is OddelovacHeliosu) {
    casti.removeLast();
  }
  return casti;
}
