import 'package:flutter/material.dart';

import '../layout/rozlozeni.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/dimens.dart';
import 'workshop_bottom_nav.dart';
import 'workshop_side_nav.dart';

/// Položka navigace v [RamAplikace]. Vybraná se podbarví a klepnutí na ni
/// nic nedělá.
typedef PolozkaRamu = ({
  String klic,
  String popisek,
  IconData ikona,
  IconData ikonaAktivni,
  bool vybrana,
  VoidCallback onTap,
});

/// Rám samostatné aplikace z přepínače (Plán klempírny, Admin) - navigace
/// podle stejných pravidel jako v zakázkách (`WorkshopScaffold`): na
/// tabletu a na telefonu na šířku svislý pruh vlevo, jinak lišta dole.
/// Poslední je vždy Aplikace.
class RamAplikace extends StatelessWidget {
  const RamAplikace({
    super.key,
    required this.ikona,
    required this.polozky,
    required this.onAplikace,
    required this.child,
  });

  /// Stejná ikona jako v přepínači aplikací - logo svislého pruhu.
  final IconData ikona;
  final List<PolozkaRamu> polozky;

  /// Přepínač aplikací.
  final VoidCallback onAplikace;
  final Widget child;

  @override
  Widget build(BuildContext context) {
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
                ikonaAktivni: p.ikonaAktivni,
                jeAktivni: p.vybrana,
                onTap: p.vybrana ? null : p.onTap,
              ),
            PolozkaSpodniNavigace(
              key: const Key('nav-aplikace'),
              popisek: 'Aplikace',
              ikona: Icons.apps_rounded,
              jeAktivni: false,
              onTap: onAplikace,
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
            logo: Container(
              width: velikostLoga,
              height: velikostLoga,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(Radii.button),
              ),
              child: Icon(ikona, color: Colors.white, size: 24),
            ),
            onAplikace: onAplikace,
            polozky: [
              for (final p in polozky)
                PolozkaNavigace(
                  key: Key(p.klic),
                  popisek: p.popisek,
                  ikona: p.vybrana ? p.ikonaAktivni : p.ikona,
                  jeAktivni: p.vybrana,
                  onTap: p.vybrana ? () {} : p.onTap,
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
