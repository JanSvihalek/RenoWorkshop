import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_typography.dart';
import '../../orders/presentation/novy_detail/barvy_noveho_detailu.dart';
import '../../orders/presentation/novy_detail/info_panel.dart';
import 'material_karta.dart';

/// Náhradní díly v hlavičce nového detailu, pod vozem na telefonu, iPadu
/// i webu (Jan 11. 12. 2026): kolik dílů se čeká, pruh jako v Materiálu
/// a klepnutí otevře záložku Materiál. Bez dílů se neukazuje, BETA je jen
/// v záložce. Vypadá jako ostatní údaje panelu - bez rámečku, popisek
/// s ikonou, pod ním stav, vpravo šipka, nad ním čára (Jan 11. 12. 2026).
/// Na webu `DilyVHlavicce.tsx`.
class DilyVHlavicce extends ConsumerWidget {
  const DilyVHlavicce({
    super.key,
    required this.orderId,
    required this.onTap,
    this.ted,
  });

  final String orderId;
  final VoidCallback? onTap;
  final DateTime? ted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(materialZakazkyProvider(orderId)).valueOrNull;
    final souhrn = souhrnDilu(m, ted: ted);
    if (m == null || souhrn == null) return const SizedBox.shrink();
    final b = BarvyNovehoDetailu.of(context);
    final tlumene = AppTextStyles.metaSmall.copyWith(color: b.panelTextTlumeny);
    // Hodnota stejně jako u ostatních údajů, barva podle stavu.
    final nadpisStyl = AppTextStyles.cardBody.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      // Zelená pro tmavý podklad - panel je tmavý vždy.
      color: souhrn.vse ? BarvyNovehoDetailu.tmave.zelena : b.panelJantar,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Divider(height: 1, thickness: 1, color: b.panelLinka),
        ),
        Semantics(
          button: true,
          label: 'Náhradní díly: ${souhrn.nadpis}. Otevřít Materiál',
          excludeSemantics: true,
          child: InkWell(
            key: const Key('nd-dily'),
            borderRadius: BorderRadius.circular(
              RozmeryNovehoDetailu.zaobleniTlacitka,
            ),
            onTap: onTap,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const PopisekPanelu(
                        ikona: Icons.inventory_2_outlined,
                        text: 'Náhradní díly',
                      ),
                      const SizedBox(height: 2),
                      Text(
                        souhrn.nadpis,
                        key: const Key('nd-dily-nadpis'),
                        style: nadpisStyl,
                      ),
                      const SizedBox(height: 6),
                      PruhMaterialu(
                        material: m,
                        tmava: true,
                        vyska: 6,
                        klic: 'nd-dily-pruh',
                      ),
                      if (souhrn.radek.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          souhrn.radek,
                          key: const Key('nd-dily-radek'),
                          style: tlumene,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: b.panelTextTlumeny,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
