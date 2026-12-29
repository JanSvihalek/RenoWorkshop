import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/dimens.dart';
import '../../../fotodokumentace/domain/entities/fotka.dart';
import '../../../fotodokumentace/presentation/controllers/fotky_providers.dart';
import '../../../fotodokumentace/presentation/widgets/prohlizeni_fotek.dart';

/// Fotka místa, ale jen ta pořízená po posledním zápisu místa - starší by
/// ukazovala kout haly, kde už vůz nestojí. Fotky jsou od nejnovější.
/// Na webu `fotkaMista` v zakazky/novyDetail/InfoPanel.tsx.
Fotka? fotkaMista(List<Fotka> fotky, DateTime? od) {
  for (final fotka in fotky) {
    if (fotka.kategorie != KategorieFotky.umisteni) continue;
    // Video náhled nemá.
    if (fotka.jeVideo) continue;
    if (od != null && fotka.nahranoAt.isBefore(od)) continue;
    return fotka;
  }
  return null;
}

/// Náhled fotky místa (44 px) s mezerou vpravo, nebo nic. Klepnutím se
/// otevře přes celou obrazovku. Původní detail (Kde stojí v průběhu) i nový
/// (Kde stojí v panelu).
class FotkaMista extends ConsumerWidget {
  const FotkaMista({
    super.key,
    required this.orderId,
    required this.od,
    this.mezera = Insets.base,
  });

  final String orderId;

  /// Odkdy vůz na místě stojí.
  final DateTime? od;
  final double mezera;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fotka = fotkaMista(
      ref.watch(fotkyZakazkyProvider(orderId)).valueOrNull ?? const [],
      od,
    );
    if (fotka == null) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(right: mezera),
      child: _Miniatura(orderId: orderId, fotka: fotka),
    );
  }
}

class _Miniatura extends ConsumerWidget {
  const _Miniatura({required this.orderId, required this.fotka});

  final String orderId;
  final Fotka fotka;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final obrazek = ref.watch(nahledFotkyProvider(fotka.id));

    return Semantics(
      button: true,
      label: 'Fotka místa',
      child: GestureDetector(
        key: const Key('fotka-mista'),
        onTap: () =>
            otevriProhlizeniFotky(context, orderId: orderId, fotka: fotka),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.input),
          child: Container(
            width: 44,
            height: 44,
            color: palette.plate,
            child: obrazek.when(
              data: (bajty) =>
                  Image.memory(bajty, fit: BoxFit.cover, cacheWidth: 132),
              loading: () => const Center(
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              error: (_, _) =>
                  Icon(Icons.broken_image_outlined, color: palette.muted),
            ),
          ),
        ),
      ),
    );
  }
}
