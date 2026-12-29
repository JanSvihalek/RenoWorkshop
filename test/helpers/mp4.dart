import 'dart:typed_data';

/// Nejmenší MP4, na kterém jde poznat kódování obrazu a délka.
Uint8List mp4({
  String kodek = 'avc1',
  Duration delka = const Duration(seconds: 18),
  int obraz = 64,
  bool popis = true,
}) {
  final data = BytesBuilder()
    ..add(_box('ftyp', 'isom'.codeUnits))
    ..add(_box('mdat', Uint8List(obraz)));
  if (popis) {
    data.add(
      _box('moov', [
        ..._box('mvhd', [
          ..._cislo(0),
          ..._cislo(0),
          ..._cislo(0),
          ..._cislo(1000),
          ..._cislo(delka.inMilliseconds),
        ]),
        ..._stopa('soun', 'mp4a'),
        ..._stopa('vide', kodek),
      ]),
    );
  }
  return data.toBytes();
}

List<int> _stopa(String druh, String kodek) => _box(
  'trak',
  _box('mdia', [
    ..._box('hdlr', [..._cislo(0), ..._cislo(0), ...druh.codeUnits]),
    ..._box(
      'minf',
      _box(
        'stbl',
        _box('stsd', [..._cislo(0), ..._cislo(1), ..._box(kodek, const [])]),
      ),
    ),
  ]),
);

List<int> _cislo(int n) => (ByteData(4)..setUint32(0, n)).buffer.asUint8List();

List<int> _box(String typ, List<int> obsah) => [
  ..._cislo(obsah.length + 8),
  ...typ.codeUnits,
  ...obsah,
];
