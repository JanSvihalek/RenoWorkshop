import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../orders/presentation/controllers/orders_providers.dart';
import '../data/zarizeni_data_source.dart';
import '../domain/zarizeni.dart';

/// Zařízení obsluhuje tatáž služba jako zakázky.
final zarizeniDataSourceProvider = Provider<ZarizeniDataSource>((ref) {
  final zdroj = ref.watch(serviceOrderDataSourceProvider);
  if (zdroj is ZarizeniDataSource) return zdroj as ZarizeniDataSource;
  throw StateError('Zdroj dat ${zdroj.runtimeType} neumí zařízení.');
});

/// Při každém otevření znovu - čekající zařízení přibývají průběžně.
final prehledZarizeniProvider = FutureProvider.autoDispose<PrehledZarizeni>(
  (ref) => ref.watch(zarizeniDataSourceProvider).nactiZarizeni(),
);
