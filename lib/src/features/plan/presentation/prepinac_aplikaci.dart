import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart' show AppRoutes;
import '../../../core/layout/rozlozeni.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/dimens.dart';
import '../../orders/presentation/controllers/orders_providers.dart';

/// Aplikace RenoWorkshopu v přepínači - stejné jako na webu
/// (`rozlozeni/aplikace.ts`).
enum AplikaceRenoWorkshopu {
  zakazky(
    'Zakázky',
    'Zakázky na dílně - stavy, fotky, dokumenty, obálky',
    Icons.build_rounded,
    AppRoutes.orders,
  ),
  plan(
    'Plán klempírny',
    'Plánování klempírny a lakovny a průběh na dílně',
    Icons.calendar_month_rounded,
    AppRoutes.planovac,
  ),
  admin(
    'Admin',
    'Uživatelé a práva, monitoring, logy a zařízení',
    Icons.admin_panel_settings,
    AppRoutes.admin,
  );

  const AplikaceRenoWorkshopu(this.nazev, this.popis, this.ikona, this.cesta);

  final String nazev;
  final String popis;
  final IconData ikona;
  final String cesta;
}

/// Přepínač aplikací RenoWorkshopu (jako mřížka na webu): Zakázky, Plán
/// klempírny a pro admina Admin - jsou to obrazovky appky, přihlášení se
/// neopakuje.
/// Otevírá ho položka Aplikace v navigaci: vedle svislého pruhu se panel
/// vysune zleva, nad lištou dole (telefon na výšku) zespodu jako na webu.
///
/// [aktualni] - odkud se otevřel: má „Jste zde“ a nikam nevede.
Future<void> zobrazPrepinacAplikaci(
  BuildContext context,
  WidgetRef ref, {
  AplikaceRenoWorkshopu aktualni = AplikaceRenoWorkshopu.zakazky,
}) {
  void otevri(BuildContext panel, AplikaceRenoWorkshopu kam) {
    Navigator.of(panel).pop();
    if (kam == AplikaceRenoWorkshopu.zakazky) {
      context.go(kam.cesta);
    } else if (aktualni == AplikaceRenoWorkshopu.zakazky) {
      context.push(kam.cesta);
    } else {
      // Mezi plánovačem a Adminem se vymění - zpět vede do zakázek, ne
      // přes všechny aplikace, kterými člověk prošel.
      context.pushReplacement(kam.cesta);
    }
  }

  final palette = context.palette;
  // Plánovač s úrovní „nevidí" se nenabízí - má ale i denní plán dílny,
  // a ten má práva zvlášť.
  final planovac =
      ref.read(vidiPlanovacProvider) || ref.read(vidiDenniPlanProvider);
  final admin = ref.read(mojePravaProvider).valueOrNull?.jeAdmin ?? false;
  final nabidka = [
    for (final a in AplikaceRenoWorkshopu.values)
      if (a == aktualni ||
          switch (a) {
            AplikaceRenoWorkshopu.zakazky => true,
            AplikaceRenoWorkshopu.plan => planovac,
            AplikaceRenoWorkshopu.admin => admin,
          })
        a,
  ];

  Widget obsah(BuildContext panel) => Padding(
    padding: const EdgeInsets.all(Insets.base),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Insets.sm,
            0,
            Insets.sm,
            Insets.sm,
          ),
          child: Text(
            'APLIKACE RENOWORKSHOP',
            style: AppTextStyles.overline.copyWith(
              color: panel.palette.muted,
              letterSpacing: 1,
            ),
          ),
        ),
        for (final a in nabidka) ...[
          if (a != nabidka.first) const SizedBox(height: Insets.xs),
          _Dlazdice(
            key: Key('aplikace-${a.name}'),
            ikona: a.ikona,
            nazev: a.nazev,
            popis: a.popis,
            aktualni: a == aktualni,
            onTap: a == aktualni ? null : () => otevri(panel, a),
          ),
        ],
      ],
    ),
  );

  if (!context.maBocniNavigaci) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: palette.card,
      builder: (panel) => SafeArea(
        child: SingleChildScrollView(
          key: const Key('panel-aplikaci'),
          child: obsah(panel),
        ),
      ),
    );
  }

  // Vysune se zleva a zastaví vedle svislého pruhu.
  final vlevo = context.sirkaNavigace + Insets.sm;
  final sirka = (MediaQuery.sizeOf(context).width - vlevo - Insets.md).clamp(
    0.0,
    380.0,
  );

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Zavřít',
    barrierColor: Colors.black26,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (panel, _, _) => SafeArea(
      child: Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: EdgeInsets.only(left: vlevo, top: Insets.base),
          child: Material(
            key: const Key('panel-aplikaci'),
            color: palette.card,
            elevation: 8,
            borderRadius: BorderRadius.circular(Radii.card),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: sirka,
              child: SingleChildScrollView(child: obsah(panel)),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (_, animace, _, dite) {
      final krivka = CurvedAnimation(
        parent: animace,
        curve: Curves.easeOutCubic,
      );
      return SlideTransition(
        position: Tween(
          begin: const Offset(-1, 0),
          end: Offset.zero,
        ).animate(krivka),
        child: dite,
      );
    },
  );
}

/// Jedna aplikace v přepínači - aktuální podbarvená se štítkem
/// „Jste zde", ostatní se otevřou klepnutím.
class _Dlazdice extends StatelessWidget {
  const _Dlazdice({
    super.key,
    required this.ikona,
    required this.nazev,
    required this.popis,
    this.aktualni = false,
    this.onTap,
  });

  final IconData ikona;
  final String nazev;
  final String popis;
  final bool aktualni;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: aktualni ? palette.background : Colors.transparent,
      borderRadius: BorderRadius.circular(Radii.card),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.card),
        child: Padding(
          padding: const EdgeInsets.all(Insets.md),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(ikona, color: Colors.white, size: 22),
              ),
              const SizedBox(width: Insets.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nazev,
                      style: AppTextStyles.cardBody.copyWith(
                        color: palette.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      popis,
                      style: AppTextStyles.metaSmall.copyWith(
                        color: palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Insets.sm),
              if (aktualni)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Insets.sm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Jste zde',
                    style: AppTextStyles.metaSmall.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: palette.muted,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
