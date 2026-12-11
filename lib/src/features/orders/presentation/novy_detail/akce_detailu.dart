import 'package:flutter/foundation.dart';

import '../../domain/entities/dilensky_stav.dart';

/// Akce detailu zakázky - stejné pro původní i nový vzhled. Skládá je
/// `_DetailBody` (práva, okna, zápisy); vzhled je jen zobrazí. `null` =
/// akce tu není (jen čtení, ukončená zakázka, chybí údaj).
@immutable
class AkceDetailu {
  const AkceDetailu({
    this.onBack,
    this.onPrijem,
    this.onPrevzit,
    this.onKartaVozu,
    this.onZpracovatel,
    this.onSkupina,
    this.onZadatMisto,
    this.onPriraditObalku,
    this.onUvolnitObalku,
    this.onOdkazZakaznika,
    this.onUpravitStav,
    this.onZrusitStav,
    this.jenCteni = false,
  });

  /// Zpět na seznam - v rozděleném zobrazení není kam.
  final VoidCallback? onBack;

  /// Průvodce příjmem.
  final VoidCallback? onPrijem;

  /// Převzít zakázku - chybí, když ji přihlášený už zpracovává.
  final VoidCallback? onPrevzit;

  /// Karta vozu - majitel a všechny zakázky.
  final VoidCallback? onKartaVozu;

  /// Výběr zpracovatele (převzít, přiřadit, uvolnit).
  final VoidCallback? onZpracovatel;

  /// Výběr skupiny (Příjem, Dílna).
  final VoidCallback? onSkupina;

  /// Zadání místa, kde vůz stojí - jen místo, bez stavu do průběhu.
  final VoidCallback? onZadatMisto;

  final VoidCallback? onPriraditObalku;
  final VoidCallback? onUvolnitObalku;

  /// Odkaz pro zákazníka na průběh zakázky - jen u rozdělané.
  final VoidCallback? onOdkazZakaznika;

  /// Úprava a zrušení zapsaného stavu (nabídka ⋯ u kroku).
  final void Function(DilenskyStav stav)? onUpravitStav;
  final void Function(DilenskyStav stav)? onZrusitStav;

  /// Právo jen ke čtení - štítek „Jen čtení“.
  final bool jenCteni;
}
