import '../../domain/entities/branch.dart';
import '../../domain/entities/dilensky_stav.dart';
import '../../domain/entities/kampan_vozidla.dart';
import '../../domain/entities/nova_zmena.dart';
import '../../domain/entities/plan_klempirny.dart';
import '../../domain/entities/order_note.dart';
import '../../domain/entities/poradac.dart';
import '../../domain/entities/prani_zakaznika.dart';
import '../../domain/entities/service_order.dart';
import '../../domain/entities/typ_zakazky.dart';
import '../../domain/entities/work_item.dart';
import '../../domain/entities/zavada.dart';
import '../../domain/entities/obalka_klice.dart';
import '../../domain/entities/zpracovatel.dart';

/// Přenosový model zakázky.
///
/// Odděluje tvar dat (dnes mock JSON, zítra REST payload) od doménové entity.
/// Až se změní API, mění se jen tenhle soubor - `ServiceOrder` ani UI ne.
class ServiceOrderDto {
  const ServiceOrderDto({
    required this.id,
    required this.licensePlate,
    required this.model,
    required this.customerName,
    this.customerIco,
    this.repairSubject,
    this.insurer,
    this.insuranceClaimNumber,
    this.status,
    this.statusCode,
    this.statusHistory = const [],
    this.cancelledStatuses = const [],
    this.heliosStatus,
    required this.branch,
    required this.department,
    this.orderType,
    this.folder,
    required this.receivedAt,
    required this.dueAt,
    required this.vin,
    required this.mechanicName,
    this.assignee,
    this.group,
    this.keyEnvelope,
    this.keyEnvelopeBranch,
    required this.serviceAdvisorName,
    required this.bay,
    this.bayAt,
    this.bayBy,
    required this.notes,
    required this.workItems,
    this.defects = const [],
    this.manualTasks = const [],
    this.technicalCampaigns = const [],
    this.firstRegisteredAt,
    this.vehicleId,
    this.isActive = true,
    this.handoverContact,
    this.customerWishes,
    this.ageCampaigns = const [],
    this.vehicleColor,
    this.bodyshopPlan,
    this.cancelledPlanBlocks = const [],
    this.canPlanBodyshop = false,
    this.bodyshopBranch,
    this.unseenChange,
  });

  final String id;
  final String licensePlate;
  final String model;
  final String customerName;

  /// IČO zákazníka, pokud ho organizace má.
  final String? customerIco;

  /// Předmět opravy, zapsaný ručně na dílně. `null` = nezadáno.
  final String? repairSubject;

  /// `{"id": 60001, "name": "Kooperativa"}` - pojišťovna z Heliosu,
  /// nebo `null`, když zakázka pojistnou událostí není.
  final Map<String, dynamic>? insurer;

  /// Číslo pojistné události (uživatelsky definovaný atribut v Heliosu).
  final String? insuranceClaimNumber;

  /// Text aktuálního dílenského stavu, `null` u zakázky bez stavu.
  final String? status;

  /// Kód stavu z číselníku; `null` u ručně zapsaného i u chybějícího.
  final String? statusCode;

  /// Historie stavů, nejnovější první. Jen platné - zrušené jsou zvlášť.
  final List<Map<String, dynamic>> statusHistory;

  /// Zrušené stavy - v postupu se štítkem Zrušeno.
  final List<Map<String, dynamic>> cancelledStatuses;

  /// Stav z Heliosu, už přeložený číselníkem („Zpracováváno"). Vede ho
  /// ERP, aplikace ho jen zobrazuje.
  final String? heliosStatus;

  /// `{"code": "2", "label": "Čestlice"}`, nebo `null` u zakázky bez útvaru.
  final Map<String, dynamic>? branch;

  /// `{"code": "12211", "label": "..."}`, nebo `null`.
  final Map<String, dynamic>? department;

  /// `{"code": "K", "label": "Klempířská"}`. Chybí u starších zakázek
  /// a dokud pohled nad Heliosem typ nedotahuje.
  final Map<String, dynamic>? orderType;

  /// `{"code": "10026", "label": "BMW BSL"}` - pořadač zakázky,
  /// nebo `null`. Chybí u starší verze API.
  final Map<String, dynamic>? folder;

  /// Datum přijetí a předpokládaný termín. Obojí smí chybět: Helios je
  /// nemá vyplněné u každé zakázky a termín se často doplní až později.
  final String? receivedAt;
  final String? dueAt;
  final String vin;
  final String? mechanicName;

  /// Zpracovatel - `{"id", "name", "email", "since", "assignedBy"}`,
  /// `null` = nikdo. Starší API ho neposílá.
  final Map<String, dynamic>? assignee;

  /// Skupina - `{"code", "label", "since", "assignedBy"}`, `null` = žádná.
  /// Starší API ji neposílá.
  final Map<String, dynamic>? group;

  /// Obálka s klíčem - `{"code", "branch", "branchName", "assignedAt",
  /// "assignedBy"}`, `null` = žádná. Starší API ji neposílá.
  final Map<String, dynamic>? keyEnvelope;

  /// Pobočka obálek podle pořadače (`BSL`), `null` = neznámá.
  final String? keyEnvelopeBranch;
  final String? serviceAdvisorName;
  final String? bay;

  /// Odkdy tam vůz stojí a kdo ho tam zapsal.
  final String? bayAt;
  final String? bayBy;
  final List<OrderNoteDto> notes;
  final List<WorkItemDto> workItems;

  /// Závady z Heliosu. Chybí u starší verze API - pak prázdné.
  final List<Zavada> defects;

  /// Úkony zapsané dílnou mimo Helios. Starší API neposílá.
  final List<RucniUkon> manualTasks;

  /// Technické kampaně k VINu. Starší API je neposílá - pak prázdné.
  final List<KampanVozidla> technicalCampaigns;

  /// Vůz v evidenci. Starší API ho neposílá.
  final int? vehicleId;

  /// `false` = ukončená zakázka. Starší API neposílá - pak aktivní.
  final bool isActive;

  /// Kdo vůz přebírá. Starší API neposílá.
  final Map<String, dynamic>? handoverContact;

  /// Přání zákazníka `{wash, washProgram, returnParts, operatingFluids}`,
  /// `null` = nevyplněno. Starší API neposílá.
  final Map<String, dynamic>? customerWishes;

  /// `YYYY-MM-DD` první registrace vozu, `null` = neznámá.
  final String? firstRegisteredAt;

  /// Kampaně podle stáří vozu (FitServis+). Starší API je neposílá.
  final List<KampanVozidla> ageCampaigns;

  /// Barva vozu z Heliosu `{code, name}`, `null` = neznámá. Starší API ji
  /// neposílá.
  final Map<String, dynamic>? vehicleColor;

  /// Plán klempírny `{from, to, paintCode, note, status, plannedBy,
  /// plannedAt}`, `null` = nenaplánovaná. Starší API ho neposílá.
  final Map<String, dynamic>? bodyshopPlan;

  /// Zrušené úkony plánu - do plánu se nepočítají, v průběhu se ukazují.
  final List<Map<String, dynamic>> cancelledPlanBlocks;

  /// Jde zakázku zaplánovat na klempírnu (klempířský útvar)?
  final bool canPlanBodyshop;

  /// Plánovač, do kterého zakázka patří `{code, label}` - pobočka útvaru,
  /// nebo vybraná jiná. Starší API neposílá (pak platí `branch`).
  final Map<String, dynamic>? bodyshopBranch;

  /// Nová změna od ostatních `{kind, label, by, at, count}`, kterou
  /// přihlášený ještě neviděl. `null` = nic nového; starší API neposílá.
  final Map<String, dynamic>? unseenChange;

  factory ServiceOrderDto.fromJson(Map<String, dynamic> json) {
    return ServiceOrderDto(
      id: json['id'] as String,
      licensePlate: json['licensePlate'] as String,
      model: json['model'] as String,
      customerName: json['customerName'] as String,
      customerIco: json['customerIco'] as String?,
      repairSubject: json['repairSubject'] as String?,
      insurer: json['insurer'] as Map<String, dynamic>?,
      insuranceClaimNumber: json['insuranceClaimNumber'] as String?,
      status: json['status'] as String?,
      statusCode: json['statusCode'] as String?,
      statusHistory: (json['statusHistory'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>(),
      cancelledStatuses:
          (json['cancelledStatuses'] as List<dynamic>? ?? const [])
              .cast<Map<String, dynamic>>(),
      heliosStatus: json['heliosStatus'] as String?,
      branch: json['branch'] as Map<String, dynamic>?,
      department: json['department'] as Map<String, dynamic>?,
      orderType: json['orderType'] as Map<String, dynamic>?,
      folder: json['folder'] as Map<String, dynamic>?,
      receivedAt: json['receivedAt'] as String?,
      dueAt: json['dueAt'] as String?,
      vin: json['vin'] as String,
      mechanicName: json['mechanicName'] as String?,
      assignee: json['assignee'] as Map<String, dynamic>?,
      group: json['group'] as Map<String, dynamic>?,
      keyEnvelope: json['keyEnvelope'] as Map<String, dynamic>?,
      keyEnvelopeBranch: json['keyEnvelopeBranch'] as String?,
      serviceAdvisorName: json['serviceAdvisorName'] as String?,
      bay: json['bay'] as String?,
      bayAt: json['bayAt'] as String?,
      bayBy: json['bayBy'] as String?,
      notes: (json['notes'] as List<dynamic>? ?? const [])
          .map((item) => OrderNoteDto.fromJson(item as Map<String, dynamic>))
          .toList(),
      workItems: (json['workItems'] as List<dynamic>? ?? const [])
          .map((item) => WorkItemDto.fromJson(item as Map<String, dynamic>))
          .toList(),
      defects: (json['defects'] as List<dynamic>? ?? const [])
          .map((item) => Zavada.fromJson(item as Map<String, dynamic>))
          .toList(),
      manualTasks: (json['manualTasks'] as List<dynamic>? ?? const [])
          .map((item) => RucniUkon.fromJson(item as Map<String, dynamic>))
          .toList(),
      technicalCampaigns:
          (json['technicalCampaigns'] as List<dynamic>? ?? const [])
              .map(
                (item) => KampanVozidla.fromJson(item as Map<String, dynamic>),
              )
              .toList(),
      firstRegisteredAt: json['firstRegisteredAt'] as String?,
      vehicleId: (json['vehicleId'] as num?)?.toInt(),
      isActive: json['isActive'] as bool? ?? true,
      handoverContact: json['handoverContact'] as Map<String, dynamic>?,
      customerWishes: json['customerWishes'] as Map<String, dynamic>?,
      ageCampaigns: (json['ageCampaigns'] as List<dynamic>? ?? const [])
          .map((item) => KampanVozidla.fromJson(item as Map<String, dynamic>))
          .toList(),
      vehicleColor: json['vehicleColor'] as Map<String, dynamic>?,
      bodyshopPlan: json['bodyshopPlan'] as Map<String, dynamic>?,
      cancelledPlanBlocks:
          (json['cancelledPlanBlocks'] as List<dynamic>? ?? const [])
              .cast<Map<String, dynamic>>(),
      canPlanBodyshop: json['canPlanBodyshop'] as bool? ?? false,
      bodyshopBranch: json['bodyshopBranch'] as Map<String, dynamic>?,
      unseenChange: json['unseenChange'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'licensePlate': licensePlate,
    'model': model,
    'customerName': customerName,
    'customerIco': customerIco,
    'repairSubject': repairSubject,
    'insurer': insurer,
    'insuranceClaimNumber': insuranceClaimNumber,
    'status': status,
    'statusCode': statusCode,
    'statusHistory': statusHistory,
    'cancelledStatuses': cancelledStatuses,
    'heliosStatus': heliosStatus,
    'branch': branch,
    'department': department,
    'orderType': orderType,
    'folder': folder,
    'receivedAt': receivedAt,
    'dueAt': dueAt,
    'vin': vin,
    'mechanicName': mechanicName,
    'assignee': assignee,
    'group': group,
    'keyEnvelope': keyEnvelope,
    'keyEnvelopeBranch': keyEnvelopeBranch,
    'serviceAdvisorName': serviceAdvisorName,
    'bay': bay,
    'bayAt': bayAt,
    'bayBy': bayBy,
    'notes': notes.map((note) => note.toJson()).toList(),
    'workItems': workItems.map((item) => item.toJson()).toList(),
    'defects': defects.map((zavada) => zavada.toJson()).toList(),
    'manualTasks': manualTasks.map((ukon) => ukon.toJson()).toList(),
    'technicalCampaigns': technicalCampaigns.map((k) => k.toJson()).toList(),
    'firstRegisteredAt': firstRegisteredAt,
    'vehicleId': vehicleId,
    'isActive': isActive,
    'handoverContact': handoverContact,
    'customerWishes': customerWishes,
    'ageCampaigns': ageCampaigns.map((k) => k.toJson()).toList(),
    'vehicleColor': vehicleColor,
    'bodyshopPlan': bodyshopPlan,
    'cancelledPlanBlocks': cancelledPlanBlocks,
    'canPlanBodyshop': canPlanBodyshop,
    'bodyshopBranch': bodyshopBranch,
    'unseenChange': unseenChange,
  };

  ServiceOrder toDomain() => ServiceOrder(
    id: id,
    licensePlate: licensePlate,
    model: model,
    customerName: customerName,
    ico: customerIco,
    predmetOpravy: repairSubject,
    pojistovna: _nazevPojistovny(insurer),
    cisloPojistneUdalosti: insuranceClaimNumber?.trim().isEmpty ?? true
        ? null
        : insuranceClaimNumber!.trim(),
    // Aktuální stav je první záznam historie; `status` je jen jeho text,
    // takže z historie se vezme i kdo a kdy ho zapsal.
    stav: statusHistory.isNotEmpty
        ? DilenskyStav.fromJson(statusHistory.first)
        : (status == null
              ? null
              : DilenskyStav(nazev: status!, kod: statusCode)),
    historieStavu: statusHistory.map(DilenskyStav.fromJson).toList(),
    zruseneStavy: cancelledStatuses.map(DilenskyStav.fromJson).toList(),
    heliosStatus: heliosStatus,
    branch: branch == null ? null : Branch.fromJson(branch!),
    department: department == null ? null : Department.fromJson(department!),
    typZakazky: orderType == null ? null : TypZakazky.fromJson(orderType!),
    poradac: folder == null ? null : Poradac.fromJson(folder!),
    // tryParse, ne parse: nesmyslné datum ze serveru nesmí shodit celý
    // seznam - zakázka se ukáže bez termínu.
    receivedAt: receivedAt == null ? null : DateTime.tryParse(receivedAt!),
    dueAt: dueAt == null ? null : DateTime.tryParse(dueAt!),
    vin: vin,
    mechanicName: mechanicName,
    zpracovatel: assignee == null ? null : Zpracovatel.fromJson(assignee!),
    skupina: group == null ? null : SkupinaZakazky.fromJson(group!),
    obalka: keyEnvelope == null ? null : ObalkaKlice.fromJson(keyEnvelope!),
    pobockaObalek: keyEnvelopeBranch,
    serviceAdvisorName: serviceAdvisorName,
    bay: bay,
    bayAt: bayAt == null ? null : DateTime.tryParse(bayAt!),
    bayBy: bayBy,
    notes: notes.map((note) => note.toDomain()).toList(),
    workItems: workItems.map((item) => item.toDomain()).toList(),
    zavady: defects,
    rucniUkony: manualTasks,
    technickeKampane: technicalCampaigns,
    prvniRegistrace: firstRegisteredAt == null
        ? null
        : DateTime.tryParse(firstRegisteredAt!),
    vozidloId: vehicleId,
    jeAktivni: isActive,
    prebirajici: handoverContact == null
        ? null
        : Prebirajici.zJson(handoverContact!),
    prani: customerWishes == null
        ? null
        : PraniZakaznika.zJson(customerWishes!),
    kampanePodleStari: ageCampaigns,
    barvaVozu: BarvaVozu.zJson(vehicleColor),
    planKlempirny: bodyshopPlan == null
        ? null
        : PlanKlempirny.fromJson(bodyshopPlan!),
    zruseneUkonyPlanu: cancelledPlanBlocks.map(UkonPlanu.fromJson).toList(),
    lzePlanovatKlempirnu: canPlanBodyshop,
    pobockaPlanu: bodyshopBranch == null
        ? (branch == null ? null : Branch.fromJson(branch!))
        : Branch.fromJson(bodyshopBranch!),
    novaZmena: NovaZmena.zJson(unseenChange),
  );

  ServiceOrderDto copyWith({
    String? repairSubject,

    /// Smazaný předmět opravy - `??` by jinak nechalo původní.
    bool vymazatPredmet = false,
    String? status,
    String? statusCode,
    List<Map<String, dynamic>>? statusHistory,
    List<Map<String, dynamic>>? cancelledStatuses,
    String? heliosStatus,
    String? bay,
    String? bayAt,

    /// Smazané místo - `??` by jinak nechalo původní.
    bool vymazatMisto = false,
    List<OrderNoteDto>? notes,
    List<WorkItemDto>? workItems,
    Map<String, dynamic>? assignee,

    /// Uvolněná zakázka - `??` by jinak nechalo původního zpracovatele.
    bool vymazatZpracovatele = false,
    Map<String, dynamic>? group,

    /// Zrušená skupina - `??` by jinak nechalo původní.
    bool vymazatSkupinu = false,
    Map<String, dynamic>? keyEnvelope,

    /// Uvolněná obálka - `??` by jinak nechalo původní.
    bool vymazatObalku = false,
    List<KampanVozidla>? technicalCampaigns,
    String? firstRegisteredAt,
    int? vehicleId,
    Map<String, dynamic>? handoverContact,
    Map<String, dynamic>? customerWishes,
    List<RucniUkon>? manualTasks,
    List<KampanVozidla>? ageCampaigns,
    Map<String, dynamic>? vehicleColor,
    Map<String, dynamic>? bodyshopPlan,
    List<Map<String, dynamic>>? cancelledPlanBlocks,

    /// Zrušený plán - `??` by jinak nechalo původní.
    bool vymazatPlan = false,
    bool? canPlanBodyshop,
    Map<String, dynamic>? bodyshopBranch,

    /// Po smazání posledního záznamu zakázka žádný stav nemá - bez tohohle
    /// by `??` nechalo ten původní.
    bool vymazatStav = false,

    Map<String, dynamic>? unseenChange,

    /// Zakázku viděl - nová změna zmizí.
    bool vymazatZmenu = false,
  }) {
    return ServiceOrderDto(
      id: id,
      licensePlate: licensePlate,
      model: model,
      customerName: customerName,
      customerIco: customerIco,
      insurer: insurer,
      insuranceClaimNumber: insuranceClaimNumber,
      repairSubject: vymazatPredmet
          ? null
          : (repairSubject ?? this.repairSubject),
      status: vymazatStav ? null : (status ?? this.status),
      statusCode: vymazatStav ? null : (statusCode ?? this.statusCode),
      statusHistory: statusHistory ?? this.statusHistory,
      cancelledStatuses: cancelledStatuses ?? this.cancelledStatuses,
      heliosStatus: heliosStatus ?? this.heliosStatus,
      branch: branch,
      department: department,
      orderType: orderType,
      folder: folder,
      receivedAt: receivedAt,
      dueAt: dueAt,
      vin: vin,
      mechanicName: mechanicName,
      assignee: vymazatZpracovatele ? null : (assignee ?? this.assignee),
      group: vymazatSkupinu ? null : (group ?? this.group),
      keyEnvelope: vymazatObalku ? null : (keyEnvelope ?? this.keyEnvelope),
      keyEnvelopeBranch: keyEnvelopeBranch,
      serviceAdvisorName: serviceAdvisorName,
      bay: vymazatMisto ? null : (bay ?? this.bay),
      bayAt: vymazatMisto ? null : (bayAt ?? this.bayAt),
      bayBy: bayBy,
      notes: notes ?? this.notes,
      workItems: workItems ?? this.workItems,
      defects: defects,
      manualTasks: manualTasks ?? this.manualTasks,
      technicalCampaigns: technicalCampaigns ?? this.technicalCampaigns,
      firstRegisteredAt: firstRegisteredAt ?? this.firstRegisteredAt,
      vehicleId: vehicleId ?? this.vehicleId,
      isActive: isActive,
      handoverContact: handoverContact ?? this.handoverContact,
      customerWishes: customerWishes ?? this.customerWishes,
      ageCampaigns: ageCampaigns ?? this.ageCampaigns,
      vehicleColor: vehicleColor ?? this.vehicleColor,
      bodyshopPlan: vymazatPlan ? null : (bodyshopPlan ?? this.bodyshopPlan),
      cancelledPlanBlocks: cancelledPlanBlocks ?? this.cancelledPlanBlocks,
      canPlanBodyshop: canPlanBodyshop ?? this.canPlanBodyshop,
      bodyshopBranch: bodyshopBranch ?? this.bodyshopBranch,
      unseenChange: vymazatZmenu ? null : (unseenChange ?? this.unseenChange),
    );
  }
}

/// Název pojišťovny pro UI. Když ho server nezná (organizace se ještě
/// nedotáhla), ukáže se aspoň číslo - pojistná událost to pořád je.
String? _nazevPojistovny(Map<String, dynamic>? insurer) {
  if (insurer == null) return null;
  final nazev = (insurer['name'] as String?)?.trim() ?? '';
  return nazev.isNotEmpty ? nazev : 'Pojišťovna č. ${insurer['id']}';
}

class OrderNoteDto {
  const OrderNoteDto({
    required this.id,
    required this.text,
    required this.author,
    required this.createdAt,
    this.highlighted = false,
  });

  final String id;
  final String text;
  final String author;
  final String createdAt;

  /// Starší služba neposílá - pak není zvýrazněná.
  final bool highlighted;

  factory OrderNoteDto.fromJson(Map<String, dynamic> json) => OrderNoteDto(
    id: json['id'] as String,
    text: json['text'] as String,
    author: json['author'] as String,
    createdAt: json['createdAt'] as String,
    highlighted: json['highlighted'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'author': author,
    'createdAt': createdAt,
    'highlighted': highlighted,
  };

  OrderNoteDto copyWith({bool? highlighted}) => OrderNoteDto(
    id: id,
    text: text,
    author: author,
    createdAt: createdAt,
    highlighted: highlighted ?? this.highlighted,
  );

  OrderNote toDomain() => OrderNote(
    id: id,
    text: text,
    author: author,
    createdAt: DateTime.parse(createdAt),
    zvyraznena: highlighted,
  );
}

class WorkItemDto {
  const WorkItemDto({
    required this.id,
    required this.title,
    required this.isDone,
    required this.estimatedHours,
  });

  final String id;
  final String title;
  final bool isDone;
  final double? estimatedHours;

  factory WorkItemDto.fromJson(Map<String, dynamic> json) => WorkItemDto(
    id: json['id'] as String,
    title: json['title'] as String,
    isDone: json['isDone'] as bool? ?? false,
    estimatedHours: (json['estimatedHours'] as num?)?.toDouble(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'isDone': isDone,
    'estimatedHours': estimatedHours,
  };

  WorkItem toDomain() => WorkItem(
    id: id,
    title: title,
    isDone: isDone,
    estimatedHours: estimatedHours,
  );

  WorkItemDto copyWith({bool? isDone}) => WorkItemDto(
    id: id,
    title: title,
    isDone: isDone ?? this.isDone,
    estimatedHours: estimatedHours,
  );
}
