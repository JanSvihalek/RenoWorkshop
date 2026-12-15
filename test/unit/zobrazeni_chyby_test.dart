import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/core/chyby/zobrazeni_chyby.dart';

/// Formátovaná hláška ze služby (`error.display`, 15. 12. 2026).
void main() {
  test('tučně jsou úseky mezi **', () {
    expect(castiTextu('Tato verze už nefunguje.\n**Aktualizujte.**'), [
      (text: 'Tato verze už nefunguje.\n', tucne: false),
      (text: 'Aktualizujte.', tucne: true),
    ]);
    expect(castiTextu('a **b** c'), [
      (text: 'a ', tucne: false),
      (text: 'b', tucne: true),
      (text: ' c', tucne: false),
    ]);
  });

  test('neuzavřené ** se neformátuje, jen vynechá', () {
    expect(castiTextu('a **b c'), [(text: 'a b c', tucne: false)]);
  });

  test('z JSON: neznámý tón je červený, bez textu nic', () {
    final z = ZobrazeniChyby.zJson({
      'tone': 'warning',
      'icon': 'warning',
      'title': 'Stav nebyl uložen',
      'text': 'Vyberte stav znovu.',
    })!;
    expect(z.ton, TonChyby.warning);
    expect(z.ikona, 'warning');
    expect(z.nadpis, 'Stav nebyl uložen');

    expect(
      ZobrazeniChyby.zJson({'tone': 'fialova', 'text': 'x'})!.ton,
      TonChyby.danger,
    );
    expect(ZobrazeniChyby.zJson({'tone': 'info'}), isNull);
    expect(ZobrazeniChyby.zJson('text'), isNull);
    expect(ZobrazeniChyby.zJson(null), isNull);
  });
}
