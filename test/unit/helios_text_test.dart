import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/features/orders/domain/helios_text.dart';

void main() {
  test('oddělovače, páry a odstavce', () {
    const text = '''
------------------------------
Výměna: P nárazník, maska, LP mřížka
Lakování: P nárazník - barva 0C1M
------------------------------
------------------------------
Omezený výkon pohonu dle hlášení na klíči.
Kontrola kapoty.
------------------------------
''';
    expect(rozeberTextHeliosu(text), const [
      ParHeliosu('Výměna', 'P nárazník, maska, LP mřížka'),
      ParHeliosu('Lakování', 'P nárazník - barva 0C1M'),
      OddelovacHeliosu(),
      OdstavecHeliosu('Omezený výkon pohonu dle hlášení na klíči.'),
      OdstavecHeliosu('Kontrola kapoty.'),
    ]);
  });

  test('prázdné hodnoty se skryjí', () {
    expect(
      rozeberTextHeliosu('Výměna: -\nLakování:\nOprava: .\nPozn: ok'),
      const [ParHeliosu('Pozn', 'ok')],
    );
  });

  test('čas, adresa a dlouhý text s dvojtečkou nejsou páry', () {
    expect(
      rozeberTextHeliosu(
        'Přistaveno v 10:30\n'
        'https://helios.renocar.cz/x\n'
        'Zákazník volal a říkal, že to nejde nastartovat: prý baterie',
      ),
      const [
        OdstavecHeliosu('Přistaveno v 10:30'),
        OdstavecHeliosu('https://helios.renocar.cz/x'),
        OdstavecHeliosu(
          'Zákazník volal a říkal, že to nejde nastartovat: prý baterie',
        ),
      ],
    );
  });

  test('prázdný text, Windows konce řádků', () {
    expect(rozeberTextHeliosu(''), isEmpty);
    expect(rozeberTextHeliosu('   \n  '), isEmpty);
    expect(rozeberTextHeliosu('A: b\r\nc'), const [
      ParHeliosu('A', 'b'),
      OdstavecHeliosu('c'),
    ]);
  });
}
