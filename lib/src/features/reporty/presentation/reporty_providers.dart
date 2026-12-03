import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../orders/presentation/controllers/orders_providers.dart';
import '../domain/reporty.dart';

/// Reporty obsluhuje tatáž služba jako zakázky.
final reportyDataSourceProvider = Provider<ReportyDataSource>((ref) {
  final zdroj = ref.watch(serviceOrderDataSourceProvider);
  if (zdroj is ReportyDataSource) return zdroj as ReportyDataSource;
  throw StateError('Zdroj dat ${zdroj.runtimeType} neumí reporty.');
});

/// Vybrané období a pořadač - výchozí poslední 3 měsíce, všechny pořadače.
final dotazReportuProvider = StateProvider<DotazReportu>(
  (ref) => DotazReportu.poslednich(90),
);

/// Doby stavů za období - jen admin a vedoucí s právem (služba jinak odmítne).
final dobyStavuProvider = FutureProvider.family<ReportDobStavu, DotazReportu>(
  (ref, dotaz) => ref.watch(reportyDataSourceProvider).nactiDobyStavu(dotaz),
);

/// Jednotlivé výskyty jednoho stavu - rozkliknutý řádek.
final vyskytyStavuProvider =
    FutureProvider.family<ReportDobStavu, ({DotazReportu dotaz, String stav})>(
      (ref, k) => ref
          .watch(reportyDataSourceProvider)
          .nactiDobyStavu(k.dotaz, stav: k.stav),
    );
