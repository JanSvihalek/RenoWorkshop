import '../domain/reporty.dart';

/// Ukázková data reportu Doby stavů - pro režim ukázkových dat a testy.
ReportDobStavu ukazkovyReport(DotazReportu dotaz, {String? stav}) {
  const stavy = [
    DobaStavu(
      kod: 'cekani_pojistovna',
      nazev: 'Čeká na pojišťovnu',
      pocet: 18,
      probiha: 3,
      prumer: 3 * 24 * 60 + 5 * 60,
      median: 2 * 24 * 60 + 20 * 60,
      min: 4 * 60,
      max: 9 * 24 * 60,
    ),
    DobaStavu(
      kod: 'odvoz_nupaky',
      nazev: 'Odvoz do Nupak',
      pocet: 22,
      prumer: 5 * 60 + 40,
      median: 3 * 60 + 15,
      min: 55,
      max: 26 * 60,
    ),
    DobaStavu(
      kod: 'lakovna',
      nazev: 'Lakovna',
      pocet: 20,
      probiha: 2,
      prumer: 30 * 60,
      median: 26 * 60,
      min: 6 * 60,
      max: 4 * 24 * 60,
    ),
    DobaStavu(
      kod: 'odvoz_cestlice',
      nazev: 'Odvoz do Čestlic',
      pocet: 19,
      probiha: 1,
      prumer: 4 * 60 + 10,
      median: 2 * 60 + 45,
      min: 50,
      max: 3 * 24 * 60 + 2 * 60,
    ),
  ];
  final dnes = dotaz.do_;
  DateTime den(int pred, int h, [int m = 0]) =>
      DateTime(dnes.year, dnes.month, dnes.day - pred, h, m);
  return ReportDobStavu(
    od: dotaz.od,
    do_: dotaz.do_,
    poradace: const [
      (kod: '16015', nazev: 'BMW CLI'),
      (kod: '10026', nazev: 'BMW BSL'),
    ],
    stavy: stavy,
    vyskyty: stav == null
        ? const []
        : [
            VyskytStavu(
              zakazka: 'ZK-2026-0412',
              spz: '8AZ 4512',
              model: 'BMW X5 xDrive30d',
              zahajeno: den(9, 14, 30),
              skonceno: den(6, 16, 30),
              konec: KonecStavu.dalsiStav,
              dalsi: 'Montáž',
              minut: 3 * 24 * 60 + 2 * 60,
            ),
            VyskytStavu(
              zakazka: 'ZK-2026-0398',
              spz: '1BV 2231',
              model: 'BMW 320d Touring',
              zahajeno: den(4, 9),
              skonceno: den(4, 11, 45),
              konec: KonecStavu.dalsiStav,
              dalsi: 'Montáž',
              minut: 2 * 60 + 45,
            ),
            VyskytStavu(
              zakazka: 'ZK-2026-0420',
              spz: '9AC 7788',
              model: 'MINI Countryman',
              zahajeno: den(2, 13),
              skonceno: den(2, 13, 50),
              konec: KonecStavu.dokonceno,
              minut: 50,
            ),
            VyskytStavu(
              zakazka: 'ZK-2026-0431',
              spz: '2BC 1190',
              model: 'BMW i4 eDrive40',
              zahajeno: den(0, 10, 15),
            ),
          ],
  );
}
