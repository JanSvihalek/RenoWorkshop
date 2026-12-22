/// Zařízení uživatelů (jen admin) - telefony, iPady a prohlížeče, ze
/// kterých se do RenoWorkshopu chodí. Stejná data jako Admin › Zařízení
/// na webu (`GET /devices`, `PATCH /devices/{id}`).
library;

enum StavZarizeni {
  povoleno('allowed', 'Povoleno'),
  ceka('pending', 'Čeká na povolení'),
  blokovano('blocked', 'Zablokováno');

  const StavZarizeni(this.kod, this.popis);
  final String kod;
  final String popis;
}

class Zarizeni {
  const Zarizeni({
    required this.id,
    required this.stav,
    this.nazev,
    this.klient,
    this.verze,
    this.popis,
    this.pocitac,
    this.ip,
    this.prvniKdo,
    this.poprve,
    this.posledniKdo,
    this.naposledy,
    this.rozhodl,
    this.rozhodnuto,
    this.toto = false,
  });

  final int id;
  final StavZarizeni stav;

  /// Název od admina; bez něj se ukazuje [pocitac] nebo [popis].
  final String? nazev;

  /// `aplikace`, `web` nebo `plan`.
  final String? klient;
  final String? verze;

  /// „iPad, iOS 18.1" - posílá zařízení samo.
  final String? popis;

  /// Název počítače z firemního DNS - jen web na počítači.
  final String? pocitac;

  /// Adresa, ze které se ozvalo naposledy.
  final String? ip;
  final String? prvniKdo;
  final DateTime? poprve;
  final String? posledniKdo;
  final DateTime? naposledy;
  final String? rozhodl;
  final DateTime? rozhodnuto;

  /// Zařízení, na kterém admin právě je - zablokovat nejde.
  final bool toto;

  String get popisek => nazev ?? pocitac ?? popis ?? 'Zařízení č. $id';

  Zarizeni zmena({StavZarizeni? stav, String? Function()? nazev}) => Zarizeni(
    id: id,
    stav: stav ?? this.stav,
    nazev: nazev == null ? this.nazev : nazev(),
    klient: klient,
    verze: verze,
    popis: popis,
    pocitac: pocitac,
    ip: ip,
    prvniKdo: prvniKdo,
    poprve: poprve,
    posledniKdo: posledniKdo,
    naposledy: naposledy,
    rozhodl: rozhodl,
    rozhodnuto: rozhodnuto,
    toto: toto,
  );

  factory Zarizeni.fromJson(Map<String, dynamic> json) => Zarizeni(
    id: json['id'] as int,
    // Neznámý stav radši jako nepovolené.
    stav: StavZarizeni.values.firstWhere(
      (s) => s.kod == json['status'],
      orElse: () => StavZarizeni.ceka,
    ),
    nazev: json['name'] as String?,
    klient: json['client'] as String?,
    verze: json['version'] as String?,
    popis: json['description'] as String?,
    pocitac: json['computer'] as String?,
    ip: json['ip'] as String?,
    prvniKdo: _kdo(json['firstUser']),
    poprve: _cas(json['firstSeenAt']),
    posledniKdo: _kdo(json['lastUser']),
    naposledy: _cas(json['lastSeenAt']),
    rozhodl: json['decidedBy'] as String?,
    rozhodnuto: _cas(json['decidedAt']),
    toto: json['current'] == true,
  );
}

String? _kdo(Object? json) => json is Map<String, dynamic>
    ? json['name'] as String? ?? json['email'] as String?
    : null;

DateTime? _cas(Object? json) => DateTime.tryParse(json as String? ?? '');

class PrehledZarizeni {
  const PrehledZarizeni({required this.vynucovat, required this.zarizeni});

  /// Nové zařízení musí povolit admin; jinak se povolí samo.
  final bool vynucovat;
  final List<Zarizeni> zarizeni;

  factory PrehledZarizeni.fromJson(Map<String, dynamic> json) =>
      PrehledZarizeni(
        vynucovat: json['enforced'] == true,
        zarizeni: [
          for (final z in json['devices'] as List? ?? const [])
            Zarizeni.fromJson(z as Map<String, dynamic>),
        ],
      );
}
