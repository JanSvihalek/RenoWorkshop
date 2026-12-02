import 'branch.dart';
import 'dilensky_stav.dart';
import 'kampan_vozidla.dart';
import 'nova_zmena.dart';
import 'plan_klempirny.dart';
import 'order_note.dart';
import 'poradac.dart';
import 'prani_zakaznika.dart';
import 'typ_zakazky.dart';
import 'work_item.dart';
import 'zavada.dart';
import 'obalka_klice.dart';
import 'zpracovatel.dart';

/// Servisní zakázka na dílně - hlavní entita fáze 1.
///
/// Čistý Dart bez závislosti na Flutteru ani na formátu API. Mapování z/na
/// JSON řeší `ServiceOrderDto` v datové vrstvě.
/// Kdo vůz přebírá - kontaktní osoba z Heliosu (`hlv.prebirajici`).
class Prebirajici {
  const Prebirajici({required this.jmeno, this.telefon, this.email});

  factory Prebirajici.zJson(Map<String, dynamic> json) => Prebirajici(
    jmeno: json['name'] as String? ?? '',
    telefon: json['phone'] as String?,
    email: json['email'] as String?,
  );

  final String jmeno;
  final String? telefon;
  final String? email;
}

class ServiceOrder {
  const ServiceOrder({
    required this.id,
    required this.licensePlate,
    required this.model,
    required this.customerName,
    this.ico,
    this.predmetOpravy,
    this.pojistovna,
    this.cisloPojistneUdalosti,
    this.stav,
    this.historieStavu = const [],
    this.zruseneStavy = const [],
    this.heliosStatus,
    this.branch,
    this.department,
    this.typZakazky,
    this.poradac,
    this.receivedAt,
    this.dueAt,
    required this.vin,
    this.mechanicName,
    this.zpracovatel,
    this.skupina,
    this.obalka,
    this.pobockaObalek,
    this.serviceAdvisorName,
    this.bay,
    this.bayAt,
    this.bayBy,
    this.notes = const [],
    this.workItems = const [],
    this.zavady = const [],
    this.rucniUkony = const [],
    this.technickeKampane = const [],
    this.prvniRegistrace,
    this.vozidloId,
    this.jeAktivni = true,
    this.prebirajici,
    this.prani,
    this.kampanePodleStari = const [],
    this.barvaVozu,
    this.planKlempirny,
    this.zruseneUkonyPlanu = const [],
    this.lzePlanovatKlempirnu = false,
    this.pobockaPlanu,
    this.novaZmena,
  });

  /// Číslo zakázky, např. "ZK-26-0418".
  final String id;
  final String licensePlate;
  final String model;
  final String customerName;

  /// IČO zákazníka, pokud ho organizace má.
  final String? ico;

  /// Co se na voze opravuje. Zapisuje dílna ručně (dřív do Excelu),
  /// Helios to nezná. `null` = zatím nezadáno.
  final String? predmetOpravy;

  /// Název pojišťovny u pojistné události (z Heliosu). `null` = zakázka
  /// pojistnou událostí není.
  final String? pojistovna;

  /// Číslo pojistné události, jak ho vede Helios. Podle něj se dílna
  /// s pojišťovnou dorozumívá. `null` = nezadáno.
  final String? cisloPojistneUdalosti;

  /// Pojišťovna a číslo události na jeden řádek - „Kooperativa · PU 42012".
  /// `null`, když zakázka nemá ani jedno.
  String? get pojisteniPopisek {
    final casti = [
      ?pojistovna,
      if (cisloPojistneUdalosti case final cislo?) 'PU $cislo',
    ];
    return casti.isEmpty ? null : casti.join(' · ');
  }

  /// Aktuální dílenský stav = poslední záznam v historii. `null` u zakázky,
  /// které stav ještě nikdo nedal - z Heliosu se neodvozuje.
  final DilenskyStav? stav;

  /// Historie dílenských stavů, nejnovější první. U opravy, která běží
  /// měsíce, je to hlavní přehled o tom, co se dělo.
  final List<DilenskyStav> historieStavu;

  /// Zrušené stavy - jen se ukazují v postupu se štítkem Zrušeno, do
  /// průběhu se nepočítají.
  final List<DilenskyStav> zruseneStavy;

  /// Stav z Heliosu. Vede ho ERP a aplikace ho nemění - je to druhý,
  /// nezávislý pohled na tutéž zakázku.
  final String? heliosStatus;

  /// Pobočka odvozená z útvaru. `null` = útvar chybí nebo se nedal zařadit.
  final Branch? branch;

  /// Útvar z Heliosu. `null` u zakázky bez vyplněného zpracovatele.
  final Department? department;

  /// Typ zakázky - běžná, interní, klempířská. `null`, dokud ho pohled
  /// nad Heliosem nedotahuje nebo když ho zakázka nemá vyplněný.
  final TypZakazky? typZakazky;

  /// Pořadač v Heliosu (značka a pobočka zpracování). `null` = neznámý.
  final Poradac? poradac;

  /// Kdy vozidlo přijelo na příjem.
  final DateTime? receivedAt;

  /// Předpokládaný termín dokončení.
  final DateTime? dueAt;
  final String vin;

  /// Kdo za zakázku zodpovídá. Vede to Helios, aplikace to nemění.
  /// `null` = v Heliosu není vyplněno.
  final String? mechanicName;

  /// Kdo má vůz právě na starosti. Vede dílna v aplikaci, na rozdíl od
  /// [mechanicName] z Heliosu. `null` = nikdo.
  final Zpracovatel? zpracovatel;

  /// Skupina, která zakázku zpracovává (Příjem, Dílna) - nezávislá na
  /// [zpracovatel]. `null` = žádná.
  final SkupinaZakazky? skupina;

  /// Obálka, ve které je klíč od vozu. `null` = klíč v žádné obálce není
  /// (zakázka bez příjmu v aplikaci, nebo obálka uvolněná).
  final ObalkaKlice? obalka;

  /// Pobočka obálek zakázky podle pořadače (`BSL`). K ručně napsanému
  /// číslu obálky se podle ní doplní předpona. `null` = neznámá.
  final String? pobockaObalek;

  /// Servisní poradce, který zakázku vede.
  final String? serviceAdvisorName;

  /// Stání / box na dílně, např. "Stání 4".
  final String? bay;

  /// Odkdy tam vůz stojí a kdo ho tam zapsal - místo bez času stárne
  /// a nikdo neví, jestli mu má věřit.
  final DateTime? bayAt;
  final String? bayBy;

  final List<OrderNote> notes;
  final List<WorkItem> workItems;

  /// Závady z Heliosu, v pořadí, v jakém je poradce zapsal. Jen ke čtení.
  final List<Zavada> zavady;

  /// Úkony zapsané dílnou mimo Helios, v pořadí přidání.
  final List<RucniUkon> rucniUkony;

  /// Technické kampaně BMW (svolávací akce), které se vozu týkají -
  /// dohledá je server podle VINu.
  final List<KampanVozidla> technickeKampane;

  /// Vůz v evidenci - podle něj se otevírá karta vozu. `null` = zakázka
  /// vůz v evidenci nemá, nebo ho starší služba neposílá.
  final int? vozidloId;

  /// `false` = zakázka je ukončená (archiv).
  final bool jeAktivni;

  /// Kdo vůz přebírá - kontakt pro zavolání nebo e-mail.
  final Prebirajici? prebirajici;

  /// Mytí, vrácení dílů a kapaliny. `null` = v Heliosu nevyplněno.
  final PraniZakaznika? prani;

  /// První registrace vozu (`prodej_datum` z Heliosu). `null` = Helios
  /// ji nemá.
  final DateTime? prvniRegistrace;

  /// Kampaně podle stáří vozu (FitServis+), které se vozu týkají -
  /// vyhodnotí je server podle [prvniRegistrace].
  final List<KampanVozidla> kampanePodleStari;

  /// Barva vozu z Heliosu - kód laku pro lakovnu. `null` = neznámá.
  final BarvaVozu? barvaVozu;

  /// Plán na klempírně/lakovně. `null` = nenaplánovaná.
  final PlanKlempirny? planKlempirny;

  /// Zrušené úkony plánu - jen v průběhu zakázky se štítkem Zrušeno.
  final List<UkonPlanu> zruseneUkonyPlanu;

  /// Jde zakázku zaplánovat na klempírnu? Jen klempířské útvary - seznam
  /// vede server.
  final bool lzePlanovatKlempirnu;

  /// Plánovač, do kterého zakázka patří - pobočka útvaru, nebo vybraná
  /// jiná, když vznikla jinde, než se opravuje. Podle něj jsou práva
  /// k plánu i dílenský stav s plánovačem; [branch] zůstává pro pořadač
  /// a filtr. `null` = neznámá pobočka.
  final Branch? pobockaPlanu;

  /// Změna stavu nebo poznámka od někoho jiného, kterou přihlášený ještě
  /// neviděl - štítek v seznamu. `null` = nic nového (nebo starší služba).
  final NovaZmena? novaZmena;

  /// Zakázka je po termínu.
  ///
  /// Neváže se na dílenský stav: ten je nově volný text z číselníku, takže
  /// z něj nejde poznat, že je hotovo. Hotová zakázka ze seznamu stejně
  /// zmizí sama, jakmile ji Helios uzavře.
  bool isOverdue({DateTime? now}) {
    // Bez termínu není co hlídat - zakázka není po termínu, jen ho nemá.
    final termin = dueAt;
    if (termin == null) return false;
    final reference = now ?? DateTime.now();
    final today = DateTime(reference.year, reference.month, reference.day);
    final due = DateTime(termin.year, termin.month, termin.day);
    return due.isBefore(today);
  }

  /// Jméno mechanika pro UI, včetně stavu bez přiřazení.
  String get mechanicLabel => mechanicName ?? 'Nepřiřazeno';

  /// Popisek role u jména - v Heliosu je to „zodpovídá", ne mechanik,
  /// který na voze zrovna dělá.
  static const String rolePopisek = 'Zodpovídá';

  /// Iniciály do avataru; "?" u nepřiřazené zakázky.
  String get mechanicInitials {
    final name = mechanicName;
    if (name == null || name.trim().isEmpty) return '?';
    return name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase())
        .take(2)
        .join();
  }

  String get bayLabel => bay ?? '-';

  /// Název pobočky pro UI, včetně zakázek, které ji nemají.
  String get branchLabel => branch?.label ?? 'Bez pobočky';

  /// Útvar se v appce ukazuje **kódem** (`11211`), ne názvem z Heliosu.
  /// Na dílně se s kódy pracuje běžně, jsou krátké a jednoznačné, kdežto
  /// názvy typu `RAS BSL AFS auta Servis` se do řádku nevejdou. Název
  /// z API dál chodí, jen se nezobrazuje.
  String get departmentLabel => department?.code ?? 'Bez útvaru';

  /// Fulltext přes SPZ, zákazníka, číslo zakázky, model, předmět opravy,
  /// pojišťovnu a číslo pojistné události.
  bool matchesQuery(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return true;
    final haystack = [
      licensePlate,
      customerName,
      id,
      model,
      mechanicName ?? '',
      zpracovatel?.jmeno ?? '',
      // Napsaný kód obálky („KBSL-023") najde zakázku i bez skeneru.
      obalka?.kod ?? '',
      vin,
      predmetOpravy ?? '',
      pojistovna ?? '',
      cisloPojistneUdalosti ?? '',
    ].join(' ').toLowerCase();
    return haystack.contains(needle);
  }

  ServiceOrder copyWith({
    String? predmetOpravy,
    DilenskyStav? stav,
    List<DilenskyStav>? historieStavu,
    List<DilenskyStav>? zruseneStavy,
    String? mechanicName,
    String? bay,
    DateTime? bayAt,
    String? bayBy,
    List<OrderNote>? notes,
    List<WorkItem>? workItems,

    /// Zakázku viděl - štítek nové změny zmizí.
    bool bezNoveZmeny = false,
  }) {
    return ServiceOrder(
      id: id,
      licensePlate: licensePlate,
      model: model,
      customerName: customerName,
      ico: ico,
      predmetOpravy: predmetOpravy ?? this.predmetOpravy,
      pojistovna: pojistovna,
      cisloPojistneUdalosti: cisloPojistneUdalosti,
      stav: stav ?? this.stav,
      historieStavu: historieStavu ?? this.historieStavu,
      zruseneStavy: zruseneStavy ?? this.zruseneStavy,
      heliosStatus: heliosStatus,
      branch: branch,
      department: department,
      typZakazky: typZakazky,
      poradac: poradac,
      receivedAt: receivedAt,
      dueAt: dueAt,
      vin: vin,
      mechanicName: mechanicName ?? this.mechanicName,
      zpracovatel: zpracovatel,
      skupina: skupina,
      obalka: obalka,
      pobockaObalek: pobockaObalek,
      serviceAdvisorName: serviceAdvisorName,
      bay: bay ?? this.bay,
      bayAt: bayAt ?? this.bayAt,
      bayBy: bayBy ?? this.bayBy,
      notes: notes ?? this.notes,
      workItems: workItems ?? this.workItems,
      zavady: zavady,
      rucniUkony: rucniUkony,
      technickeKampane: technickeKampane,
      prvniRegistrace: prvniRegistrace,
      vozidloId: vozidloId,
      jeAktivni: jeAktivni,
      prebirajici: prebirajici,
      prani: prani,
      kampanePodleStari: kampanePodleStari,
      barvaVozu: barvaVozu,
      planKlempirny: planKlempirny,
      zruseneUkonyPlanu: zruseneUkonyPlanu,
      lzePlanovatKlempirnu: lzePlanovatKlempirnu,
      pobockaPlanu: pobockaPlanu,
      novaZmena: bezNoveZmeny ? null : novaZmena,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ServiceOrder &&
          other.id == id &&
          // Předmět opravy je obsah zakázky jako stav - dvě verze lišící se
          // jen v něm nejsou tatáž zakázka.
          other.predmetOpravy == predmetOpravy &&
          other.stav == stav &&
          other.zpracovatel == zpracovatel &&
          other.skupina == skupina &&
          other.obalka == obalka &&
          other.notes.length == notes.length &&
          other.rucniUkony.length == rucniUkony.length &&
          other.workItems == workItems &&
          // Štítek nové změny se po otevření musí z karty ztratit.
          other.novaZmena == novaZmena);

  @override
  int get hashCode => Object.hash(
    id,
    predmetOpravy,
    stav,
    zpracovatel,
    skupina,
    obalka,
    notes.length,
    rucniUkony.length,
    workItems.length,
    novaZmena,
  );
}
