import '../domain/zarizeni.dart';

/// Správa zařízení - stejná služba jako zakázky, jen pro admina.
abstract interface class ZarizeniDataSource {
  Future<PrehledZarizeni> nactiZarizeni();

  /// Povolí ([StavZarizeni.povoleno]), nebo zablokuje.
  Future<void> nastavStavZarizeni(int id, StavZarizeni stav);

  /// `null` nebo prázdný název = zpět na popis zařízení.
  Future<void> pojmenujZarizeni(int id, String? nazev);
}

/// Zařízení jen v paměti - ukázková data a testy.
mixin ZarizeniVPameti implements ZarizeniDataSource {
  late final List<Zarizeni> zarizeni = [
    Zarizeni(
      id: 4,
      stav: StavZarizeni.ceka,
      klient: 'web',
      popis: 'Chrome 131, Windows',
      pocitac: 'PC-BRNO-12',
      ip: '10.0.0.25',
      prvniKdo: 'Petr Kučera',
      poprve: DateTime(2026, 12, 22, 9, 5),
      posledniKdo: 'Petr Kučera',
      naposledy: DateTime(2026, 12, 22, 9, 5),
    ),
    Zarizeni(
      id: 1,
      stav: StavZarizeni.povoleno,
      nazev: 'iPad příjem Brno',
      klient: 'aplikace',
      verze: '2.12.25 (1)',
      popis: 'iPad, iOS 18.1',
      prvniKdo: 'Dílna',
      poprve: DateTime(2026, 12, 21, 7, 30),
      posledniKdo: 'Dílna',
      naposledy: DateTime(2026, 12, 22, 10, 15),
      toto: true,
    ),
    Zarizeni(
      id: 2,
      stav: StavZarizeni.povoleno,
      klient: 'aplikace',
      verze: '2.12.25 (1)',
      popis: 'iPhone, iOS 18.1',
      prvniKdo: 'Jan Dvořák',
      poprve: DateTime(2026, 12, 21, 8),
      posledniKdo: 'Jan Dvořák',
      naposledy: DateTime(2026, 12, 21, 16, 40),
    ),
  ];

  void _zmen(int id, Zarizeni Function(Zarizeni z) zmena) {
    final i = zarizeni.indexWhere((z) => z.id == id);
    if (i >= 0) zarizeni[i] = zmena(zarizeni[i]);
  }

  @override
  Future<PrehledZarizeni> nactiZarizeni() async =>
      PrehledZarizeni(vynucovat: true, zarizeni: [...zarizeni]);

  @override
  Future<void> nastavStavZarizeni(int id, StavZarizeni stav) async =>
      _zmen(id, (z) => z.zmena(stav: stav));

  @override
  Future<void> pojmenujZarizeni(int id, String? nazev) async => _zmen(
    id,
    (z) => z.zmena(nazev: () => nazev?.trim().isEmpty ?? true ? null : nazev),
  );
}
