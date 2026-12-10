import '../domain/material_zakazky.dart';

/// Materiál zakázky - implementuje ho stejná služba jako zakázky.
abstract interface class MaterialDataSource {
  /// `GET /orders/{id}/material` - díly skladnické objednávky; `null`,
  /// dokud k zakázce souhrn z Heliosu není.
  Future<MaterialZakazky?> materialZakazky(String orderId);
}
