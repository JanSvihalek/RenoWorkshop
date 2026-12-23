const _diakritika = 'áäčďéěëíňóöřšťúůüýž';
const _bezDiakritiky = 'aacdeeeinoorstuuuyz';

/// Text k porovnání při hledání - bez ohledu na diakritiku, velikost písmen
/// a mezery.
String proHledani(String text) => String.fromCharCodes(
  text.toLowerCase().runes.where((r) => r != 0x20).map((r) {
    final i = _diakritika.indexOf(String.fromCharCode(r));
    return i < 0 ? r : _bezDiakritiky.codeUnitAt(i);
  }),
);
