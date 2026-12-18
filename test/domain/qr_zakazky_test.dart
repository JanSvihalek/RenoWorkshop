import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/features/orders/data/prubezne_cteni.dart';
import 'package:renoworkshop/src/features/orders/data/skener_kodu.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/kod_vozidla.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/qr_zakazky.dart';

/// QR pro kolegu - text v kódu a jeho rozpoznání skenerem.
void main() {
  group('QR zakázky', () {
    test('tam a zpátky', () {
      expect(
        qrZakazky('Z2212610259'),
        'https://renoworkshop.web.app/z/Z2212610259',
      );
      expect(zakazkaZQr(qrZakazky('Z2212610259')), 'Z2212610259');
    });

    test('lomítko v čísle se v odkazu zakóduje a zase přečte', () {
      expect(odkazZakazky('Z22/1'), 'https://renoworkshop.web.app/z/Z22%2F1');
      expect(zakazkaZQr(odkazZakazky('Z22/1')), 'Z22/1');
    });

    test('odkaz s lomítkem na konci, dotazem a velkými písmeny', () {
      expect(zakazkaZQr('https://renoworkshop.web.app/z/Z22/'), 'Z22');
      expect(zakazkaZQr('https://renoworkshop.web.app/z/Z22?x=1'), 'Z22');
      expect(zakazkaZQr(' HTTPS://RenoWorkshop.web.app/z/Z22 '), 'Z22');
    });

    test('dřívější QR jen s textem platí dál', () {
      expect(zakazkaZQr('RENOWORKSHOP:ZAKAZKA:Z2212610259'), 'Z2212610259');
      expect(zakazkaZQr(' renoworkshop:zakazka:Z22 '), 'Z22');
    });

    test('jiné texty zakázka nejsou', () {
      expect(zakazkaZQr('Z2212610259'), isNull);
      expect(zakazkaZQr('RENOWORKSHOP:ZAKAZKA:'), isNull);
      expect(zakazkaZQr('RENOWORKSHOP:ZAKAZKA:<script>'), isNull);
      expect(zakazkaZQr('https://renoworkshop/zakazka/Z22'), isNull);
      expect(zakazkaZQr('https://renoworkshop.web.app/z/'), isNull);
      expect(zakazkaZQr('https://renoworkshop.web.app/z/Z22/fotky'), isNull);
      expect(zakazkaZQr('https://jiny.web.app/z/Z22'), isNull);
      expect(zakazkaZQr('https://renoworkshop.web.app/z/%3Cscript%3E'), isNull);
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
