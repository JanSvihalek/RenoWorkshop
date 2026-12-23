import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/ram_aplikace.dart';
import '../../orders/presentation/controllers/orders_providers.dart';
import 'prepinac_aplikaci.dart';

/// Záložky plánovače: plán po týdnech a denní plán dílny.
enum SekcePlanovace { plan, den }

/// Rám plánovače s navigací ([RamAplikace]).
///
/// Reporty tu nejsou, vedou se ze zakázek; Admin je samostatná aplikace
/// v přepínači (Jan 23. 12. 2026).
class RamPlanovace extends ConsumerWidget {
  const RamPlanovace({
    super.key,
    required this.sekce,
    required this.onSekce,
    required this.onNastaveni,
    required this.child,
  });

  final SekcePlanovace sekce;
  final ValueChanged<SekcePlanovace> onSekce;
  final VoidCallback onNastaveni;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RamAplikace(
      ikona: AplikaceRenoWorkshopu.plan.ikona,
      onAplikace: () => zobrazPrepinacAplikaci(
        context,
        ref,
        aktualni: AplikaceRenoWorkshopu.plan,
      ),
      // Plán i Den mají práva zvlášť - ukáže se jen to, co přihlášený vidí.
      // Otevřená záložka v liště nikdy nechybí.
      polozky: [
        if (sekce == SekcePlanovace.plan || ref.watch(vidiPlanovacProvider))
          (
            klic: 'plan-nav-plan',
            popisek: 'Plán',
            ikona: Icons.calendar_month_outlined,
            ikonaAktivni: Icons.calendar_month,
            vybrana: sekce == SekcePlanovace.plan,
            onTap: () => onSekce(SekcePlanovace.plan),
          ),
        if (sekce == SekcePlanovace.den || ref.watch(vidiDenniPlanProvider))
          (
            klic: 'plan-nav-den',
            popisek: 'Den',
            ikona: Icons.view_day_outlined,
            ikonaAktivni: Icons.view_day,
            vybrana: sekce == SekcePlanovace.den,
            onTap: () => onSekce(SekcePlanovace.den),
          ),
        (
          klic: 'plan-nastaveni',
          popisek: 'Nastavení',
          ikona: Icons.settings_outlined,
          ikonaAktivni: Icons.settings,
          vybrana: false,
          onTap: onNastaveni,
        ),
      ],
      child: child,
    );
  }
}
