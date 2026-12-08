import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/features/orders/data/prubezne_cteni.dart';
import 'package:renoworkshop/src/features/orders/data/skener_kodu.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/kod_vozidla.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/qr_zakazky.dart';

/// QR pro kolegu - text v kódu a jeho rozpoznání skenerem.
void main() {
  group('QR zakázky', () {
    test('tam a zpátky', () {
      expect(qrZakazky('Z2212610259'), 'RENOWORKSHOP:ZAKAZKA:Z2212610259');
      expect(zakazkaZQr(qrZakazky('Z2212610259')), 'Z2212610259');
    });

    test('předpona bez ohledu na velikost písmen a mezery', () {
      expect(zakazkaZQr(' renoworkshop:zakazka:Z22 '), 'Z22');
    });

    test('jiné texty zakázka nejsou', () {
      expect(zakazkaZQr('Z2212610259'), isNull);
      expect(zakazkaZQr('RENOWORKSHOP:ZAKAZKA:'), isNull);
      expect(zakazkaZQr('RENOWORKSHOP:ZAKAZKA:<script>'), isNull);
      expect(zakazkaZQr('https://renoworkshop/zakazka/Z22'), isNull);
    });
  });

  group('kód ze skeneru', () {
    test('QR zakázky i obálky', () {
      final zakazka = kodZQr(qrZakazky('Z22'));
      expect(zakazka?.druh, DruhKodu.zakazka);
      expect(zakazka?.hodnota, 'Z22');
      final obalka = kodZQr('KBSL-023');
      expect(obalka?.druh, DruhKodu.obalka);
      expect(kodZQr('nesmysl'), isNull);
    });

    test('QR zakázky se nečeká na druhé přečtení', () {
      const kod = KodVozidla(druh: DruhKodu.zakazka, hodnota: 'Z22');
      expect(PotvrzeniSpz().pridej([kod]), kod);
    });
  });
}
