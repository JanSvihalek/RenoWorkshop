import 'package:flutter/material.dart';

import '../../domain/entities/service_order.dart';
import 'akce_detailu.dart';
import 'barvy_noveho_detailu.dart';
import 'qr_kolegovi.dart';

/// Menu ⋯ nového detailu: Odkaz pro zákazníka, Odkaz pro kolegu (QR a odkaz). Skrýt / Zobrazit údaje je
/// tlačítko pod vozem v panelu, přepínač vzhledu v Nastavení. Otevřít
/// plánovač je v kartě Průběh opravy. Na webu `MenuDetailu` v NovyDetail.tsx.
class MenuDetailu extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: RozmeryNovehoDetailu.dotyk,
      child: PopupMenuButton<VoidCallback>(
        key: const Key('novy-detail-menu'),
        tooltip: 'Další akce',
        icon: Icon(Icons.more_horiz_rounded, color: barva),
        onSelected: (akce) => akce(),
        // Kontext detailu, ne nabídky - ta se po výběru zavře.
        itemBuilder: (_) => [
          if (akce.onOdkazZakaznika case final odkaz?)
            PopupMenuItem<VoidCallback>(
              key: const Key('nd-menu-odkaz'),
              value: odkaz,
              child: const Text('Odkaz pro zákazníka'),
            ),
          PopupMenuItem<VoidCallback>(
            key: const Key('nd-menu-qr'),
            value: () => zobrazQrKolegovi(context, order),
            child: const Text('Odkaz pro kolegu'),
          ),
        ],
      ),
    );
  }
}
