import 'dart:io';
import 'dart:typed_data';

import '../domain/entities/natocene_video.dart';

/// Přečte z hlaviček MP4 délku a kódování obrazu. `null`, když soubor není
/// celé video - popis (`moov`) se zapisuje až při dokončení natáčení, takže
/// useknutý soubor ho nemá. Stejně to kontroluje služba (domain/video.ts).
Future<NatoceneVideo?> prectiVideo(String cesta) async {
  final soubor = File(cesta);
  RandomAccessFile? cteni;
  try {
    cteni = await soubor.open();
    final celkem = await cteni.length();
    var pozice = 0;
    Uint8List? moov;
    var obraz = false;
    while (pozice < celkem) {
      await cteni.setPosition(pozice);
      final box = _hlavicka(await cteni.read(16), celkem - pozice);
      if (box == null || (pozice == 0 && box.typ != 'ftyp')) return null;
      if (pozice + box.velikost > celkem) return null;
      if (box.typ == 'mdat') obraz = true;
      if (box.typ == 'moov') {
        // Popis dvouminutového videa má desítky kB.
        if (box.velikost > 32 * 1024 * 1024) return null;
        await cteni.setPosition(pozice + box.zacatek);
        moov = await cteni.read(box.velikost - box.zacatek);
      }
      pozice += box.velikost;
    }
    if (moov == null || !obraz) return null;
    final kodek = _kodek(moov);
    final delka = _delka(_box(moov, 'mvhd'));
    if (kodek == null || delka == null) return null;
    return NatoceneVideo(
      cesta: cesta,
      delka: delka,
      velikost: celkem,
      prevest: kodek != 'avc1' && kodek != 'avc3',
    );
  } on FileSystemException {
    return null;
  } finally {
    await cteni?.close();
  }
}

typedef _Box = ({String typ, int zacatek, int velikost});

_Box? _hlavicka(Uint8List data, int zbyva) {
  if (data.length < 8) return null;
  final cisla = ByteData.sublistView(data);
  final typ = String.fromCharCodes(data, 4, 8);
  final kratka = cisla.getUint32(0);
  if (kratka == 0) return (typ: typ, zacatek: 8, velikost: zbyva);
  if (kratka == 1) {
    if (data.length < 16) return null;
    final dlouha = cisla.getUint64(8);
    return dlouha < 16 ? null : (typ: typ, zacatek: 16, velikost: dlouha);
  }
  return kratka < 8 ? null : (typ: typ, zacatek: 8, velikost: kratka);
}

Iterable<Uint8List> _boxy(Uint8List data, String typ) sync* {
  var pozice = 0;
  while (pozice < data.length) {
    final zbytek = Uint8List.sublistView(data, pozice);
    final box = _hlavicka(zbytek, zbytek.length);
    if (box == null || box.velikost > zbytek.length) return;
    if (box.typ == typ) {
      yield Uint8List.sublistView(zbytek, box.zacatek, box.velikost);
    }
    pozice += box.velikost;
  }
}

Uint8List? _box(Uint8List? data, String typ) =>
    data == null ? null : _boxy(data, typ).firstOrNull;

String? _kodek(Uint8List moov) {
  for (final stopa in _boxy(moov, 'trak')) {
    final mdia = _box(stopa, 'mdia');
    final hdlr = _box(mdia, 'hdlr');
    if (hdlr == null || hdlr.length < 12) continue;
    if (String.fromCharCodes(hdlr, 8, 12) != 'vide') continue;
    final stsd = _box(_box(_box(mdia, 'minf'), 'stbl'), 'stsd');
    if (stsd == null || stsd.length < 16) return null;
    return String.fromCharCodes(stsd, 12, 16);
  }
  return null;
}

Duration? _delka(Uint8List? mvhd) {
  if (mvhd == null || mvhd.length < 20) return null;
  final cisla = ByteData.sublistView(mvhd);
  final dlouha = mvhd[0] == 1;
  if (dlouha && mvhd.length < 32) return null;
  final meritko = cisla.getUint32(dlouha ? 20 : 12);
  final trvani = dlouha ? cisla.getUint64(24) : cisla.getUint32(16);
  if (meritko == 0 || trvani <= 0) return null;
  final vterin = trvani / meritko;
  // Neznámá délka se píše samými jedničkami.
  if (vterin > 86400) return null;
  return Duration(milliseconds: (vterin * 1000).round());
}
