import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/core/soubory/docasne_soubory.dart';

void main() {
  late Directory slozka;

  setUp(() async {
    slozka = await Directory.systemTemp.createTemp('uklid');
  });
  tearDown(() => slozka.delete(recursive: true));

  Future<void> vytvor(String cesta) async {
    final soubor = File('${slozka.path}/$cesta');
    await soubor.parent.create(recursive: true);
    await soubor.writeAsString('x');
  }

  test('smaže dokumenty a snímky, cizí mezipaměť nechá', () async {
    const pryc = [
      'dokumenty/1766400000/Protokol Z1212607793.pdf',
      'camera/pictures/snimek.jpg',
      'file_picker/170/smlouva.pdf',
      '0f8fad5b-d9cb-469f-a165-70867728950e/IMG_1.heic',
      'CAP123.jpg',
      'scaled_foto.PNG',
      'pruvodce.mp4',
      'REC8675309.mp4',
      'camera/videos/REC_1.mp4',
    ];
    const zustane = [
      'com.google.mlkit/model.bin',
      'cache.db',
      'http/a.jpg',
      'jine.mp4',
    ];
    for (final cesta in [...pryc, ...zustane]) {
      await vytvor(cesta);
    }

    await uklidSlozku(slozka);

    final zbylo = [
      await for (final p in slozka.list(recursive: true))
        if (p is File)
          p.path.substring(slozka.path.length + 1).replaceAll(r'\', '/'),
    ]..sort();
    expect(zbylo, [...zustane]..sort());
  });

  test('chybějící složka nevadí', () async {
    await uklidSlozku(Directory('${slozka.path}/neni'));
  });

  test('mimo telefon na soubory nesahá', () async {
    await vytvor('original.jpg');
    await smazSnimek('${slozka.path}/original.jpg');
    expect(File('${slozka.path}/original.jpg').existsSync(), isTrue);
  });
}
