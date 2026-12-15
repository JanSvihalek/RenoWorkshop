import 'package:flutter/widgets.dart';

/// Kdy se aplikace chová jako tablet.
///
/// Na dílně jsou dvě různá zařízení: telefon v ruce u auta a tablet
/// u stání. Tablet má místo na to, aby ukázal seznam i detail zároveň,
/// takže mechanik nemusí mezi nimi přepínat.
///
/// Hranice je na šířce, ne na typu zařízení: rozhoduje, kolik místa
/// aplikace dostane. Telefon na šířku zůstává telefonem — 840 bodů
/// nepřekročí ani ten největší.
abstract final class Rozlozeni {
  /// Od téhle šířky se vedle sebe vejde seznam i detail.
  static const double tabletOd = 840;

  /// Šířka seznamu zakázek v rozděleném zobrazení.
  ///
  /// Pevná, ne poměrová: seznam drží pořád stejné údaje, kdežto detail
  /// unese tím víc, čím je širší.
  static const double sirkaSeznamu = 380;

  /// Šířka svislého navigačního pruhu.
  static const double sirkaNavigace = 92;

  /// Telefon na šířku: výška pod touto hranicí (typicky 844 × 390). Výšky
  /// je tak málo, že hlavička s hledáním a filtry nesmí zabrat půl
  /// obrazovky - navigace jde vlevo (užší), hlavička do jednoho řádku
  /// a karty zakázek do dvou sloupců. Tablet na šířku má výšky dost.
  static const double nizkaDo = 500;

  /// Šířka navigačního pruhu na telefonu na šířku.
  static const double sirkaNavigaceNaSirku = 72;
}

extension RozlozeniContext on BuildContext {
  /// Vejde se vedle sebe seznam i detail?
  bool get jeTablet => MediaQuery.sizeOf(this).width >= Rozlozeni.tabletOd;

  /// Telefon otočený na šířku - nízká obrazovka ([Rozlozeni.nizkaDo]).
  bool get jeTelefonNaSirku {
    final velikost = MediaQuery.sizeOf(this);
    return velikost.height < Rozlozeni.nizkaDo &&
        velikost.width > velikost.height;
  }

  /// Navigace je svislý pruh vlevo (tablet, telefon na šířku), ne lišta
  /// dole - ta by na šířku ukrajovala z výšky, které je nejméně.
  bool get maBocniNavigaci => jeTablet || jeTelefonNaSirku;

  /// Šířka bočního navigačního pruhu i s okrajem displeje vlevo - výřez
  /// (notch) iPhonu na šířku by jinak pruh zmáčkl na pár pixelů.
  double get sirkaNavigace =>
      (jeTelefonNaSirku
          ? Rozlozeni.sirkaNavigaceNaSirku
          : Rozlozeni.sirkaNavigace) +
      MediaQuery.paddingOf(this).left;
}
