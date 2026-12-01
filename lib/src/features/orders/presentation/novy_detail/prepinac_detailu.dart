import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../settings/presentation/controllers/nastaveni_controller.dart';

/// Zaškrtávátko „Nový vzhled detailu“ v původním detailu (přechod od
/// 1. 12. 2026). Nese se s účtem - stejně na webu i v aplikaci. V novém
/// detailu je stejná volba v menu ⋯.
class PrepinacNovehoDetailu extends ConsumerWidget {
  const PrepinacNovehoDetailu({super.key, required this.barvaTextu});

  /// Na tmavé hlavičce světlý text.
  final Color barvaTextu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zapnuto = ref.watch(nastaveniProvider.select((n) => n.novyDetail));
    void prepni() =>
        ref.read(nastaveniProvider.notifier).zmenNovyDetail(!zapnuto);

    return InkWell(
      key: const Key('novy-detail-zaskrtnout'),
      onTap: prepni,
      borderRadius: BorderRadius.circular(6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 24,
            child: Checkbox(
              value: zapnuto,
              onChanged: (_) => prepni(),
              side: BorderSide(color: barvaTextu, width: 1.5),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          // V úzkém sloupci stavů se raději zkrátí, než aby přetekl.
          Flexible(
            child: Text(
              'Nový vzhled detailu',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.metaSmall.copyWith(color: barvaTextu),
            ),
          ),
        ],
      ),
    );
  }
}
