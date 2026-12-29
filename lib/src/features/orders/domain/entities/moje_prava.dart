import 'branch.dart';

/// Práva přihlášeného - role, pořadače a pobočky plánovače (`GET /me`).
///
/// Jen aby appka neukazovala, co uživatel nesmí; hlídá to služba (zápis
/// bez práva odmítne s hláškou). Admin smí všechno. User má u pořadače
/// `W` (čtení i zápis), `R` (jen čtení), nebo nic - zakázky pořadače bez
/// práva mu služba vůbec nepošle.
///
/// Plánovač klempírny má práva úplně zvlášť, po pobočkách ([planovac]):
/// `W` plánovat (plán i dílenský stav v plánovači), `R` prohlížet, nebo
/// nic. Pořadače do plánovače nemluví. Kapacitu dílen smí upravovat jen ten,
/// komu to u pobočky povolil admin ([kapacita]). Reporty vidí vedoucí,
/// kterým je admin povolil u pořadače ([reporty]).
class MojePrava {
  const MojePrava({
    required this.role,
    required this.poradace,
    this.planovac = const {},
    this.kapacita = const {},
    this.nazvyPlanovacu = const {},
    this.reporty = const {},
    this.denniPlan = const {},
    this.zarazeni,
    this.videa = false,
  });

  /// Bez omezení - ukázková data a starší služba bez `/me`.
  static const vse = MojePrava(role: 'admin', poradace: {}, videa: true);

  /// `admin` nebo `user`.
  final String role;

  /// Kód pořadače (`10026`) -> `R` nebo `W`.
  final Map<String, String> poradace;

  /// Kód pobočky plánovače (`1`) -> `W` plánovat, `R` prohlížet. Chybí =
  /// pobočku v plánovači nevidí.
  final Map<String, String> planovac;

  /// Pobočky, u kterých smí upravovat kapacitu dílen.
  final Set<String> kapacita;

  /// Pořadače, jejichž reporty vidí.
  final Set<String> reporty;

  /// Kód pobočky denního plánu dílny -> `W` plánuje, `R` prohlíží. Práva
  /// jsou zvlášť od plánovače, chybí = nevidí.
  final Map<String, String> denniPlan;

  /// Názvy poboček plánovače, které vidí (`2` -> `Nupaky`) - pro výběr
  /// plánovače u zakázky.
  final Map<String, String> nazvyPlanovacu;

  /// Plánovače, do kterých smí zakázku zaplánovat (W), v pořadí z `/me`.
  List<Branch> get planovaceKZapisu => [
    for (final MapEntry(:key, :value) in nazvyPlanovacu.entries)
      if (smiPlanovat(key)) Branch(code: key, label: value),
  ];

  /// Pobočka a útvar přihlášeného z Heliosu („Čestlice · Klempírna"),
  /// `null`, když je služba nezná.
  final String? zarazeni;

  /// Služba umí uložit video. Bez toho se natáčení nenabízí - video by
  /// z telefonu nemělo kam odejít.
  final bool videa;

  bool get jeAdmin => role == 'admin';

  /// Vidí plánovač vůbec - má v něm aspoň jednu pobočku?
  bool get vidiPlanovac => jeAdmin || planovac.isNotEmpty;

  /// Vidí Reporty - admin, nebo vedoucí s právem aspoň u jednoho pořadače.
  bool get vidiReporty => jeAdmin || reporty.isNotEmpty;

  /// Vidí denní plán dílny (záložka Den v plánovači)?
  bool get vidiDenniPlan => jeAdmin || denniPlan.isNotEmpty;

  /// Uživatel zatím nemá žádný pořadač - nemá co vidět.
  bool get bezPristupu => !jeAdmin && poradace.isEmpty;

  /// Vidí zakázky pořadače [kod] - jde otevřít detail?
  bool smiCist(String? kod) =>
      jeAdmin || (kod != null && poradace.containsKey(kod));

  /// Smí u zakázky z pořadače [kod] zapisovat (stav, poznámka…)?
  bool smiZapisovat(String? kod) =>
      jeAdmin || (kod != null && poradace[kod] == 'W');

  /// Smí v plánovači u pobočky [pobocka] plánovat - plán i dílenský stav?
  bool smiPlanovat(String? pobocka) =>
      jeAdmin || (pobocka != null && planovac[pobocka] == 'W');

  /// Smí u pobočky [pobocka] upravovat kapacitu dílen?
  bool smiKapacitu(String? pobocka) =>
      jeAdmin || (pobocka != null && kapacita.contains(pobocka));

  factory MojePrava.fromJson(Map<String, dynamic> json) => MojePrava(
    role: json['role'] == 'admin' ? 'admin' : 'user',
    poradace: _prava(json['folders']),
    planovac: _prava(json['planner']),
    denniPlan: _prava(json['dayPlan']),
    zarazeni: _zarazeni(json['department']),
    videa: json['videos'] == true,
    kapacita: {
      if (json['planner'] case final List<dynamic> pobocky)
        for (final p in pobocky)
          if (p is Map<String, dynamic> &&
              p['code'] is String &&
              p['capacity'] == true)
            p['code'] as String,
    },
    nazvyPlanovacu: {
      if (json['planner'] case final List<dynamic> pobocky)
        for (final p in pobocky)
          if (p case {'code': final String kod, 'label': final String nazev})
            kod: nazev,
    },
    reporty: {
      if (json['folders'] case final List<dynamic> poradace)
        for (final p in poradace)
          if (p case {'code': final String kod, 'reports': true}) kod,
    },
  );

  /// `{branch, label}` -> „Čestlice · Klempírna"; co chybí, se vynechá.
  static String? _zarazeni(Object? utvar) {
    if (utvar is! Map<String, dynamic>) return null;
    final casti = [
      for (final klic in const ['branch', 'label'])
        if (utvar[klic] case final String text when text.trim().isNotEmpty)
          text.trim(),
    ];
    return casti.isEmpty ? null : casti.join(' · ');
  }

  /// `[{code, access}]` -> kód -> `R`/`W`.
  static Map<String, String> _prava(Object? seznam) => {
    if (seznam is List<dynamic>)
      for (final f in seznam)
        if (f is Map<String, dynamic> && f['code'] is String)
          f['code'] as String: f['access'] == 'W' ? 'W' : 'R',
  };
}
