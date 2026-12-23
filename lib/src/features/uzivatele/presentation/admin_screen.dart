import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/log_udalosti_provider.dart';
import '../../../core/layout/rozlozeni.dart';
import '../../../core/widgets/ram_aplikace.dart';
import '../../../core/widgets/stranka_webu.dart';
import '../../../core/widgets/ukazkova_data_pruh.dart';
import '../../monitoring/presentation/logy_screen.dart';
import '../../monitoring/presentation/monitoring_screen.dart';
import '../../orders/presentation/controllers/orders_providers.dart';
import '../../plan/presentation/prepinac_aplikaci.dart';
import '../../zarizeni/presentation/zarizeni_screen.dart';
import 'uzivatele_screen.dart';

/// Cesta Adminu v appce - otevírá ho jen přepínač aplikací.
const cestaAdminu = '/admin';

/// Záložky Adminu. [cesta] jde do logu událostí - v routeru je Admin jedna
/// obrazovka a záložky přepíná sám. Stejné cesty má log webu.
enum _Sekce {
  uzivatele('Uživatelé', Icons.group_outlined, Icons.group, cestaAdminu),
  monitoring(
    'Monitoring',
    Icons.insert_chart_outlined,
    Icons.insert_chart,
    '$cestaAdminu/monitoring',
  ),
  logy(
    'Logy',
    Icons.receipt_long_outlined,
    Icons.receipt_long,
    '$cestaAdminu/logy',
  ),
  zarizeni(
    'Zařízení',
    Icons.devices_outlined,
    Icons.devices,
    '$cestaAdminu/zarizeni',
  );

  const _Sekce(this.popisek, this.ikona, this.ikonaAktivni, this.cesta);

  final String popisek;
  final IconData ikona;
  final IconData ikonaAktivni;
  final String cesta;
}

/// Admin - samostatná aplikace v přepínači vedle Zakázek a Plánu klempírny
/// (Jan 23. 12. 2026), jen pro admina: Uživatelé a práva, Monitoring, Logy
/// a Zařízení ve vlastní navigaci, stejně jako Admin na webu.
class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends ConsumerState<AdminScreen> {
  _Sekce _sekce = _Sekce.uzivatele;

  void _prepni(_Sekce sekce) {
    setState(() => _sekce = sekce);
    ref.read(logUdalostiProvider).obrazovka(sekce.cesta);
  }

  @override
  Widget build(BuildContext context) {
    final zpet = widget.onBack;
    // Data stejně vydá služba jen adminovi; tohle je pro toho, komu se
    // role změnila za běhu.
    final prava = ref.watch(mojePravaProvider).valueOrNull;
    final admin = prava?.jeAdmin ?? true;

    return RamAplikace(
      znak: AplikaceRenoWorkshopu.admin.znak,
      onAplikace: () => zobrazPrepinacAplikaci(
        context,
        ref,
        aktualni: AplikaceRenoWorkshopu.admin,
      ),
      polozky: [
        if (admin)
          for (final s in _Sekce.values)
            (
              klic: 'admin-${s.name}',
              popisek: s.popisek,
              ikona: s.ikona,
              ikonaAktivni: s.ikonaAktivni,
              vybrana: s == _sekce,
              onTap: () => _prepni(s),
            ),
      ],
      child: Column(
        children: [
          Expanded(
            child: !admin
                ? SafeArea(
                    bottom: false,
                    child: ListView(
                      padding: okrajeStranky(context),
                      children: [
                        HlavickaStranky(nadpis: 'Admin', onZpet: zpet),
                        const PrazdnoStranky(
                          key: Key('admin-bez-pristupu'),
                          ikona: Icons.lock_outline,
                          nadpis: 'Admin vidí jen správce RenoWorkshopu',
                        ),
                      ],
                    ),
                  )
                : switch (_sekce) {
                    _Sekce.uzivatele => UzivateleScreen(onZpet: zpet),
                    _Sekce.monitoring => MonitoringScreen(onZpet: zpet),
                    _Sekce.logy => LogyScreen(onZpet: zpet),
                    _Sekce.zarizeni => ZarizeniScreen(onZpet: zpet),
                  },
          ),
          // Nad lištou dole drží spodní okraj obrazovky lišta.
          UkazkovaDataPruh(dolniOkraj: context.maBocniNavigaci),
        ],
      ),
    );
  }
}
