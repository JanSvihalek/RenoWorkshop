import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../akce/presentation/akce_providers.dart';
import '../../auth/presentation/controllers/auth_controller.dart';
import '../../orders/domain/entities/order_filter.dart';
import '../../orders/domain/entities/plan_klempirny.dart';
import '../../orders/presentation/controllers/orders_providers.dart';
import '../data/plan_data_source.dart';
import '../domain/kapacita.dart';
import '../domain/prehled_planu.dart';

/// Plán čte tatáž služba jako zakázky.
final planDataSourceProvider = Provider<PlanDataSource>((ref) {
  final zdroj = ref.watch(serviceOrderDataSourceProvider);
  if (zdroj is PlanDataSource) return zdroj as PlanDataSource;
  throw StateError(
    'Zdroj dat ${zdroj.runtimeType} neumí plán klempírny (PlanDataSource).',
  );
});

/// Typy úkonů do nabídky - mění se zřídka, načtou se jednou za běh.
final typyUkonuProvider = FutureProvider<List<TypUkonu>>(
  (ref) => ref.watch(planDataSourceProvider).nactiTypyUkonu(),
);

/// Lidé a ruční dny pobočky - jen s právem Kapacita (služba jinak odmítne).
final kapacitaProvider = FutureProvider.family<PrehledKapacity, String>(
  (ref, pobocka) => ref.watch(planDataSourceProvider).nactiKapacitu(pobocka),
);

/// Kolik týdnů plán ukazuje - týden, nebo 14 dní.
final planTydnuProvider = StateProvider<int>((ref) => 1);

/// Hustota řádků. `null` = nikdo nevybral, výchozí podle šířky obrazovky.
final planHustotaProvider = StateProvider<HustotaPlanu?>((ref) => null);

/// Řazení uvnitř skupin plánu.
final planRazeniProvider = StateProvider<RazeniPlanu>(
  (ref) => RazeniPlanu.vychozi,
);

/// Pondělí prvního zobrazeného týdne. Začíná se tímto týdnem.
final planZacatekProvider = StateProvider<DateTime>(
  (ref) => pondeli(ref.watch(dnesProvider)),
);

/// Vybraná pobočka (druhá číslice útvaru). `null` = první z nabídky.
final planPobockaProvider = StateProvider<String?>((ref) => null);

/// Filtr plánu - stejný jako u seznamu zakázek (hledání, útvar, pořadač,
/// stavy, zodpovídá, zpracovává). Pobočku vybírají čipy nahoře.
final planFiltrProvider = StateProvider<OrderFilter>(
  (ref) => OrderFilter(
    mujEmail: ref.watch(currentEmployeeProvider)?.email.trim().toLowerCase(),
  ),
);

/// Jen zakázky s těmito kódy laku (ručními i z barvy vozu). Prázdné = vše.
final planKodLakuProvider = StateProvider<Set<String>>((ref) => const {});

/// Naplánováno / Hotovo / Bez plánu. Prázdné = vše.
final planStavPlanuProvider = StateProvider<Set<StavPlanuFiltr>>(
  (ref) => const {},
);

/// Plán na zobrazené týdny, včetně víkendů - blok přes víkend se tak
/// neztratí.
final planKlempirnyProvider = FutureProvider<PrehledPlanu>((ref) {
  final zacatek = ref.watch(planZacatekProvider);
  final tydnu = ref.watch(planTydnuProvider);
  final konec = DateTime(
    zacatek.year,
    zacatek.month,
    zacatek.day + tydnu * 7 - 1,
  );
  return ref.watch(planDataSourceProvider).nactiPlan(zacatek, konec);
});

/// Zakázka, jejíž časová osa je právě otevřená - ikona v řádku je modrá
/// a řádek podbarvený, ať je u panelu vidět, ke které zakázce patří.
final osaOtevrenaProvider = StateProvider<String?>((ref) => null);
