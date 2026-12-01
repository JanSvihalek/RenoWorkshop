import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../settings/presentation/controllers/nastaveni_controller.dart';
import '../../domain/entities/service_order.dart';
import 'akce_detailu.dart';
import 'barvy_noveho_detailu.dart';

/// Menu ⋯ nového detailu: Odkaz pro zákazníka, Skrýt / Zobrazit údaje
/// (stejná volba jako v původním detailu) a přepínač vzhledu. Otevřít
/// plánovač je v kartě Průběh opravy. Na webu `MenuDetailu` v NovyDetail.tsx.
class MenuDetailu extends ConsumerWidget {
  const MenuDetailu({
    super.key,
    required this.order,
    required this.akce,
    required this.barva,
  });

  final ServiceOrder order;
  final AkceDetailu akce;
  final Color barva;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nastaveni = ref.watch(nastaveniProvider);
    final ovladani = ref.read(nastaveniProvider.notifier);
    return SizedBox.square(
      dimension: RozmeryNovehoDetailu.dotyk,
      child: PopupMenuButton<VoidCallback>(
        key: const Key('novy-detail-menu'),
        tooltip: 'Další akce',
        icon: Icon(Icons.more_horiz_rounded, color: barva),
        onSelected: (akce) => akce(),
        itemBuilder: (context) => [
          if (akce.onOdkazZakaznika case final odkaz?)
            PopupMenuItem<VoidCallback>(
              key: const Key('nd-menu-odkaz'),
              value: odkaz,
              child: const Text('Odkaz pro zákazníka'),
            ),
          PopupMenuItem<VoidCallback>(
            key: const Key('nd-menu-skryt'),
            value: () => ovladani.zmenSkrytUdaje(!nastaveni.skrytUdaje),
            child: Text(
              nastaveni.skrytUdaje ? 'Zobrazit údaje' : 'Skrýt údaje',
            ),
          ),
          const PopupMenuDivider(),
          CheckedPopupMenuItem<VoidCallback>(
            key: const Key('novy-detail-prepinac'),
            checked: nastaveni.novyDetail,
            value: () => ovladani.zmenNovyDetail(!nastaveni.novyDetail),
            child: const Text('Nový vzhled detailu'),
          ),
        ],
      ),
    );
  }
}
