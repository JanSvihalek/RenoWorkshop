import '../../orders/domain/entities/plan_klempirny.dart';
import '../../orders/domain/repositories/service_order_repository.dart';
import '../domain/denni_plan.dart';
import '../domain/kapacita.dart';
import '../domain/prehled_planu.dart';
import 'denni_plan_data_source.dart';
import 'kapacita_v_pameti.dart';

/// Denní plán bez serveru - ukázková data a testy. Lidé jsou stejní jako
/// v kapacitě, překryv a nepřítomnost se hlídají jako ve službě.
mixin DenniPlanVPameti on KapacitaVPameti implements DenniPlanDataSource {
  /// Naplánovaná práce po pobočkách a dnech.
  final Map<(String, DateTime), List<PraceDne>> denniPrace = {};

  /// Smí přihlášený plánovat? Test může vypnout.
  bool smiDenniPlan = true;

  List<PobockaPlanu> get pobockyDennihoPlanu;

  DateTime get dnesDennihoPlanu;

  /// Rozdělané zakázky plánovače pobočky.
  Future<List<ZakazkaKPrirazeni>> zakazkyDennihoPlanu(String pobocka);

  int _dalsiPrace = 1;

  @override
  Future<DenniPlan> nactiDenniPlan({String? pobocka, DateTime? den}) async {
    final pobocky = pobockyDennihoPlanu;
    final vybrana = pobocky.firstWhere(
      (p) => p.kod == pobocka,
      orElse: () => pobocky.first,
    );
    final datum = den ?? dnesDennihoPlanu;
    final lide = [
      for (final c in lideKapacity[vybrana.kod] ?? const <ClovekKapacity>[])
        if (c.dilna case final dilna?)
          ClovekDne(
            id: c.id,
            jmeno: c.jmeno,
            kratce: _kratce(c.popisek),
            inicialy: _inicialy(c.popisek),
            dilna: dilna,
            nepritomen: c.nepritomnosti.any(
              (n) => !n.od.isAfter(datum) && !n.do_.isBefore(datum),
            ),
          ),
    ];
    return DenniPlan(
      den: datum,
      dnes: dnesDennihoPlanu,
      pobocka: vybrana,
      lide: [
        for (final dilna in Dilna.values)
          for (final c in lide)
            if (c.dilna == dilna) c,
      ],
      prace: [...?denniPrace[(vybrana.kod, datum)]],
      pobocky: pobocky,
      smiPlanovat: smiDenniPlan,
    );
  }

  static String _kratce(String jmeno) => switch (jmeno.split(' ')) {
    [final prijmeni, final krestni, ...] => '$prijmeni ${krestni[0]}.',
    _ => jmeno,
  };

  static String _inicialy(String jmeno) =>
      jmeno.split(' ').take(2).map((c) => c[0]).join().toUpperCase();

  @override
  Future<List<ZakazkaKPrirazeni>> nactiZakazkyKPrirazeni(String pobocka) =>
      zakazkyDennihoPlanu(pobocka);

  void _over(List<PraceDne> prace, VstupPrace v, {int? ignorovat}) {
    final jinde = prekryva(
      [
        for (final p in prace)
          if (p.clovekId == v.clovekId) p,
      ],
      (od: v.od, do_: v.do_),
      ignorovat: ignorovat,
    );
    if (jinde != null) {
      throw ServiceOrderException(
        'V tu dobu už má práci (${casText(jinde.od)}-${casText(jinde.do_)}).',
        kod: 'overlap',
      );
    }
  }

  @override
  Future<void> pridejPraci({
    required String pobocka,
    required DateTime den,
    required String zakazkaId,
    required VstupPrace vstup,
    UkolKPrirazeni? ukol,
  }) async {
    final prace = denniPrace[(pobocka, den)] ??= [];
    _over(prace, vstup);
    final zakazka = (await zakazkyDennihoPlanu(
      pobocka,
    )).firstWhere((z) => z.id == zakazkaId);
    prace.add(
      PraceDne(
        id: _dalsiPrace++,
        zakazkaId: zakazkaId,
        clovekId: vstup.clovekId,
        od: vstup.od,
        do_: vstup.do_,
        poznamka: vstup.poznamka,
        spz: zakazka.spz,
        model: zakazka.model,
        kdo: 'Dílna',
        ukol: ukol == null
            ? null
            : (druh: ukol.druh, id: ukol.id, nazev: ukol.nazev),
        prubeh: ukol == null ? null : PrubehUkolu(stav: ukol.stav),
      ),
    );
  }

  @override
  Future<void> upravPraci(int id, VstupPrace vstup) async {
    for (final prace in denniPrace.values) {
      final i = prace.indexWhere((p) => p.id == id);
      if (i == -1) continue;
      _over(prace, vstup, ignorovat: id);
      final p = prace[i];
      prace[i] = PraceDne(
        id: id,
        zakazkaId: p.zakazkaId,
        clovekId: vstup.clovekId,
        od: vstup.od,
        do_: vstup.do_,
        poznamka: vstup.poznamka,
        spz: p.spz,
        model: p.model,
        kdo: p.kdo,
        ukol: p.ukol,
        prubeh: p.prubeh,
      );
    }
  }

  @override
  Future<void> zrusPraci(int id) async {
    for (final prace in denniPrace.values) {
      prace.removeWhere((p) => p.id == id);
    }
  }
}

/// Zakázka do nabídky denního plánu z údajů zakázky a jejího plánu.
ZakazkaKPrirazeni zakazkaKPrirazeni({
  required String id,
  required String spz,
  required String model,
  required String zakaznik,
  DateTime? termin,
  PlanKlempirny? plan,
  List<({int id, String nazev})> zavady = const [],
}) => ZakazkaKPrirazeni(
  id: id,
  spz: spz,
  model: model,
  zakaznik: zakaznik,
  termin: termin,
  ukoly: [
    for (final u in plan?.ukony ?? const <UkonPlanu>[])
      UkolKPrirazeni(
        druh: DruhUkolu.ukon,
        id: u.id,
        nazev: u.typ.nazev,
        stav: u.hotovo ? StavUkolu.hotovo : StavUkolu.planovano,
        dilna: u.dilna,
        aw: u.aw,
        od: u.od,
        do_: u.do_,
      ),
    for (final z in zavady)
      UkolKPrirazeni(druh: DruhUkolu.zavada, id: z.id, nazev: z.nazev),
  ],
);
