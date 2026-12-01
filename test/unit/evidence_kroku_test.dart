import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/dilensky_stav.dart';
import 'package:renoworkshop/src/features/orders/presentation/novy_detail/osa_opravy.dart';
import 'package:renoworkshop/src/features/plan/domain/prehled_planu.dart';

/// Evidence kroku v ose nového detailu - jako na webu (`evidenceKroku`).
void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  test('kdo zadal, dokončil, upravil, poznámka', () {
    final osa = osaPrubehu(null, [
      DilenskyStav(
        id: 's2',
        kod: 'klempirna',
        nazev: 'Klempířské práce',
        autor: 'Jan',
        zadano: DateTime(2026, 11, 4, 15, 17),
        upraveno: DateTime(2026, 11, 4, 16),
        upravil: 'Eva',
        poznamka: 'Zvedák 2',
      ),
      DilenskyStav(
        id: 's1',
        kod: 'demontaz',
        nazev: 'Demontáž',
        autor: 'Jan',
        zadano: DateTime(2026, 11, 2, 8),
        dokonceno: DateTime(2026, 11, 3, 10, 5),
        dokoncil: 'Petr',
      ),
    ]);
    final demontaz = evidenceKroku(
      osa.firstWhere((p) => p.nazev == 'Demontáž'),
    );
    expect(demontaz.kdo, 'Petr');
    expect(demontaz.upravil, isNull);
    expect(
      demontaz.bublina,
      'Zadal: 2. 11. 2026, 8:00 · Jan\nDokončil: 3. 11. 2026, 10:05 · Petr',
    );
    final klemp = evidenceKroku(
      osa.firstWhere((p) => p.nazev == 'Klempířské práce'),
    );
    expect(klemp.kdo, 'Jan');
    expect(klemp.upravil, 'upravil Eva');
    expect(klemp.bublina, contains('Upravil: 4. 11. 2026, 16:00 · Eva'));
    expect(klemp.bublina, contains('Poznámka: Zvedák 2'));
  });

  test('zrušený: kdo zrušil, úprava jako štítek ne', () {
    final osa = osaPrubehu(null, const [], [
      DilenskyStav(
        id: 's3',
        nazev: 'Omyl',
        autor: 'Jan',
        zadano: DateTime(2026, 11, 5, 9),
        upraveno: DateTime(2026, 11, 5, 9, 10),
        zruseno: DateTime(2026, 11, 5, 9, 30),
        zrusil: 'Eva',
      ),
    ]);
    final e = evidenceKroku(
      osa.firstWhere((p) => p.stav == StavPolozky.zruseno),
    );
    expect(e.kdo, 'Eva');
    expect(e.upravil, isNull);
    expect(
      e.bublina,
      'Zadal: 5. 11. 2026, 9:00 · Jan\nZrušil: 5. 11. 2026, 9:30 · Eva',
    );
  });
}
