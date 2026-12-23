import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/layout/rozlozeni.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/dimens.dart';
import '../../../core/widgets/workshop_bottom_nav.dart';
import '../../../core/widgets/workshop_side_nav.dart';
import '../../orders/presentation/controllers/orders_providers.dart';
import '../../uzivatele/presentation/admin_screen.dart';
import 'prepinac_aplikaci.dart';

/// Záložky plánovače: plán po týdnech a denní plán dílny.
enum SekcePlanovace { plan, den }

/// Rám plánovače s navigací - stejná pravidla jako v zakázkách
/// (`WorkshopScaffold`): na tabletu a na telefonu na šířku svislý pruh
/// vlevo, jinak lišta dole.
///
/// Reporty tu nejsou, vedou se ze zakázek (Jan 23. 12. 2026).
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
    // Plán i Den mají práva zvlášť - ukáže se jen to, co přihlášený vidí.
    // Otevřená záložka v liště nikdy nechybí.
    final polozky = [
      if (sekce == SekcePlanovace.plan || ref.watch(vidiPlanovacProvider))
        (
          klic: 'plan-nav-plan',
          popisek: 'Plán',
          ikona: Icons.calendar_month_outlined,
          aktivni: Icons.calendar_month,
          sekce: SekcePlanovace.plan,
          onTap: () => onSekce(SekcePlanovace.plan),
        ),
      if (sekce == SekcePlanovace.den || ref.watch(vidiDenniPlanProvider))
        (
          klic: 'plan-nav-den',
          popisek: 'Den',
          ikona: Icons.view_day_outlined,
          aktivni: Icons.view_day,
          sekce: SekcePlanovace.den,
          onTap: () => onSekce(SekcePlanovace.den),
        ),
      (
        klic: 'plan-nastaveni',
        popisek: 'Nastavení',
        ikona: Icons.settings_outlined,
        aktivni: Icons.settings,
        sekce: null,
        onTap: onNastaveni,
      ),
      if (ref.watch(mojePravaProvider).valueOrNull?.jeAdmin ?? false)
        (
          klic: 'plan-admin',
          popisek: 'Admin',
          ikona: Icons.admin_panel_settings_outlined,
          aktivni: Icons.admin_panel_settings,
          sekce: null,
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const AdminScreen())),
        ),
    ];
    void aplikace() => zobrazPrepinacAplikaci(context, ref, vPlanovaci: true);

    if (!context.maBocniNavigaci) {
      return Scaffold(
        backgroundColor: context.palette.background,
        body: child,
        bottomNavigationBar: RamSpodniNavigace(
          polozky: [
            for (final p in polozky)
              PolozkaSpodniNavigace(
                key: Key(p.klic),
                popisek: p.popisek,
                ikona: p.ikona,
                ikonaAktivni: p.aktivni,
                jeAktivni: p.sekce == sekce,
                onTap: p.sekce == sekce ? null : p.onTap,
              ),
            PolozkaSpodniNavigace(
              key: const Key('nav-aplikace'),
              popisek: 'Aplikace',
              ikona: Icons.apps_rounded,
              jeAktivni: false,
              onTap: aplikace,
            ),
          ],
        ),
      );
    }

    final kompaktni = context.jeTelefonNaSirku;
    final velikostLoga = kompaktni ? 36.0 : 40.0;
    return Scaffold(
      backgroundColor: context.palette.background,
      body: Row(
        children: [
          RamNavigace(
            kompaktni: kompaktni,
            // Stejná ikona jako u plánu v přepínači aplikací.
            logo: Container(
              width: velikostLoga,
              height: velikostLoga,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(Radii.button),
              ),
              child: const Icon(
                Icons.calendar_month_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),
            onAplikace: aplikace,
            polozky: [
              for (final p in polozky)
                PolozkaNavigace(
                  key: Key(p.klic),
                  popisek: p.popisek,
                  ikona: p.sekce == sekce ? p.aktivni : p.ikona,
                  jeAktivni: p.sekce == sekce,
                  onTap: p.sekce == sekce ? () {} : p.onTap,
                  kompaktni: kompaktni,
                ),
            ],
          ),
          // Okraj displeje vlevo (výřez) už odsadil pruh.
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeLeft: true,
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}
