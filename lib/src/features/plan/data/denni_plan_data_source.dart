import '../domain/denni_plan.dart';

/// Denní plán dílny. Implementuje ho stejná služba jako zakázky - viz
/// `denniPlanDataSourceProvider`.
abstract interface class DenniPlanDataSource {
  /// `GET /day-plan?branch=&date=` - bez pobočky první dostupná, bez dne
  /// dnešek podle služby.
  Future<DenniPlan> nactiDenniPlan({String? pobocka, DateTime? den});

  /// `GET /day-plan/orders?branch=` - jen s právem plánovat.
  Future<List<ZakazkaKPrirazeni>> nactiZakazkyKPrirazeni(String pobocka);

  /// Přiřadí zakázku, nebo jen její [ukol], člověku na část dne.
  Future<void> pridejPraci({
    required String pobocka,
    required DateTime den,
    required String zakazkaId,
    required VstupPrace vstup,
    UkolKPrirazeni? ukol,
  });

  Future<void> upravPraci(int id, VstupPrace vstup);

  Future<void> zrusPraci(int id);
}
