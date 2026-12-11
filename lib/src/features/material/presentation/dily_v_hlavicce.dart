import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_typography.dart';
import '../../orders/presentation/novy_detail/barvy_noveho_detailu.dart';
import '../../orders/presentation/novy_detail/info_panel.dart';
import 'material_karta.dart';

/// Náhradní díly v hlavičce nového detailu, pod vozem na telefonu, iPadu
/// i webu (Jan 11. 12. 2026): kolik dílů se čeká, pruh jako v Materiálu
/// a klepnutí otevře záložku Materiál. Bez dílů se neukazuje, BETA je jen
/// v záložce. Na telefonu kompaktně: stav v řádku s nadpisem a šipka
/// (Jan 11. 12. 2026). Na webu `DilyVHlavicce.tsx`.
class DilyVHlavicce extends ConsumerWidget {
  const DilyVHlavicce({
    super.key,
    required this.orderId,
    required this.onTap,
    this.ted,
    this.odsazeni = EdgeInsets.zero,
    this.kompaktni = false,
  });

  final String orderId;
  final VoidCallback? onTap;
  final DateTime? ted;

  /// Okraj kolem - bez dílů se nekreslí ani ten.
  final EdgeInsets odsazeni;

  /// Telefon: „Náhradní díly … čeká se na 3 ze 6 ›“ v jednom řádku.
  final bool kompaktni;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(materialZakazkyProvider(orderId)).valueOrNull;
    final souhrn = souhrnDilu(m, ted: ted);
    if (m == null || souhrn == null) return const SizedBox.shrink();
    final b = BarvyNovehoDetailu.of(context);
    final tlumene = AppTextStyles.metaSmall.copyWith(color: b.panelTextTlumeny);
    const popisek = PopisekPanelu(
      ikona: Icons.inventory_2_outlined,
      text: 'Náhradní díly',
    );
    final nadpisStyl = AppTextStyles.cardBody.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      // Zelená pro tmavý podklad - panel je tmavý vždy.
      color: souhrn.vse ? BarvyNovehoDetailu.tmave.zelena : b.panelJantar,
    );
    final zaobleni = BorderRadius.circular(
      RozmeryNovehoDetailu.zaobleniTlacitka,
    );
    final prvek = Semantics(
      button: true,
      label: 'Náhradní díly: ${souhrn.nadpis}. Otevřít Materiál',
      excludeSemantics: true,
      child: Material(
        color: b.panelTlacitko,
        shape: RoundedRectangleBorder(
          borderRadius: zaobleni,
          side: BorderSide(color: b.panelLinka),
        ),
        child: InkWell(
          key: const Key('nd-dily'),
          borderRadius: zaobleni,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (kompaktni)
                  Row(
                    children: [
                      const Flexible(child: popisek),
                      const SizedBox(width: 8),
                      Expanded(
                        // Vždy na jeden řádek (Jan 11. 12. 2026 - „Všechny
                        // 2 díly k dispozici“ se zalamovalo); u všech
                        // k dispozici krátce, počet je v řádku pod pruhem.
                        child: Text(
                          souhrn.vse ? 'Vše k dispozici' : souhrn.nadpis,
                          key: const Key('nd-dily-nadpis'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: nadpisStyl.copyWith(fontSize: 13.5),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: b.panelAkcent,
                      ),
                    ],
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(child: popisek),
                      Text(
                        'Materiál ›',
                        style: AppTextStyles.metaSmall.copyWith(
                          color: b.panelAkcent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    souhrn.nadpis,
                    key: const Key('nd-dily-nadpis'),
                    style: nadpisStyl,
                  ),
                ],
                const SizedBox(height: 6),
                PruhMaterialu(
                  material: m,
                  tmava: true,
                  vyska: 8,
                  klic: 'nd-dily-pruh',
                ),
                if (souhrn.radek.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    souhrn.radek,
                    key: const Key('nd-dily-radek'),
                    style: tlumene,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return Padding(padding: odsazeni, child: prvek);
  }
}
