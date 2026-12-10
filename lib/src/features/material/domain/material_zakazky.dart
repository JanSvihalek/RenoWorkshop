import 'package:flutter/foundation.dart';

/// Materiál zakázky - díly skladnické objednávky z Heliosu
/// (`GET /orders/{id}/material`, Jan 10. 12. 2026).
///
/// Počty jsou díly (řádky), ne kusy. Každý díl je právě v jedné skupině:
/// nevyřízeno + objednáno + v rezervaci + vydáno = požádáno celkem.
@immutable
class MaterialZakazky {
  const MaterialZakazky({
    required this.pozadano,
    required this.nevyrizeno,
    required this.objednano,
    required this.vRezervaci,
    required this.vydano,
    this.nevyrizenoSkladem = 0,
    int? kDispozici,
    this.cekaOd,
    this.objednanoUDodavatele = 0,
    this.dodanoOdDodavatele = 0,
    this.dodanoPosledni,
    this.aktualizovano,
  }) : _kDispozici = kDispozici;

  final int pozadano;
  final int nevyrizeno;
  final int objednano;
  final int vRezervaci;
  final int vydano;

  /// Z nevyřízených ty, které leží volné na skladě.
  final int nevyrizenoSkladem;

  /// K dispozici pro zakázku (Jan 10. 12.): v rezervaci + vydané +
  /// nevyřízené, které leží volné na skladě. Spočítá služba; starší
  /// služba ho neposílá - pak jen rezervace a vydané.
  int get kDispozici => _kDispozici ?? vRezervaci + vydano + nevyrizenoSkladem;
  final int? _kDispozici;

  /// Od kdy se čeká - nejstarší odeslaná objednávka dodavateli
  /// s nedodaným dílem.
  final DateTime? cekaOd;

  /// Řádky objednávek dodavateli (bez neodeslaných) a z nich dodané.
  final int objednanoUDodavatele;
  final int dodanoOdDodavatele;

  /// Poslední naskladnění objednaných dílů.
  final DateTime? dodanoPosledni;

  /// Kdy služba souhrn naposledy načetla z Heliosu.
  final DateTime? aktualizovano;

  factory MaterialZakazky.fromJson(Map<String, dynamic> json) =>
      MaterialZakazky(
        pozadano: _pocet(json['requested']),
        nevyrizeno: _pocet(json['pending']),
        objednano: _pocet(json['ordered']),
        vRezervaci: _pocet(json['reserved']),
        vydano: _pocet(json['issued']),
        nevyrizenoSkladem: _pocet(json['pendingInStock']),
        kDispozici: json['available'] is num
            ? (json['available'] as num).toInt()
            : null,
        cekaOd: _cas(json['waitingSince']),
        objednanoUDodavatele: _pocet(json['supplierOrdered']),
        dodanoOdDodavatele: _pocet(json['supplierDelivered']),
        dodanoPosledni: _cas(json['lastDeliveredAt']),
        aktualizovano: _cas(json['updatedAt']),
      );

  static int _pocet(Object? hodnota) => hodnota is num ? hodnota.toInt() : 0;

  static DateTime? _cas(Object? hodnota) =>
      hodnota is String ? DateTime.tryParse(hodnota) : null;
}
