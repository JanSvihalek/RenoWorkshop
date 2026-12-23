import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/log_udalosti_provider.dart';
import '../../../core/layout/rozlozeni.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/dimens.dart';
import '../../../core/widgets/ram_aplikace.dart';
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
  uzivatele(
    'Uživatelé',
    'Uživatelé a práva',
    Icons.group_outlined,
    Icons.group,
    cestaAdminu,
  ),
  monitoring(
    'Monitoring',
    'Monitoring',
    Icons.insert_chart_outlined,
    Icons.insert_chart,
    '$cestaAdminu/monitoring',
  ),
  logy(
    'Logy',
    'Logy',
    Icons.receipt_long_outlined,
    Icons.receipt_long,
    '$cestaAdminu/logy',
  ),
  zarizeni(
    'Zařízení',
    'Zařízení',
    Icons.devices_outlined,
    Icons.devices,
    '$cestaAdminu/zarizeni',
  );

  const _Sekce(
    this.popisek,
    this.nadpis,
    this.ikona,
    this.ikonaAktivni,
    this.cesta,
  );

  final String popisek;
  final String nadpis;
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
    final palette = context.palette;
    // Data stejně vydá služba jen adminovi; tohle je pro toho, komu se
    // role změnila za běhu.
    final prava = ref.watch(mojePravaProvider).valueOrNull;
    final admin = prava?.jeAdmin ?? true;

    return RamAplikace(
      ikona: AplikaceRenoWorkshopu.admin.ikona,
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
            child: Scaffold(
              backgroundColor: palette.background,
              appBar: AppBar(
                backgroundColor: palette.background,
                surfaceTintColor: Colors.transparent,
                leading: IconButton(
                  key: const Key('admin-zpet'),
                  onPressed: widget.onBack,
                  tooltip: 'Zpět',
                  icon: const Icon(Icons.arrow_back_rounded),
                  color: palette.text,
                ),
                title: Text(
                  admin ? _sekce.nadpis : 'Admin',
                  style: AppTextStyles.sectionTitle.copyWith(
                    color: palette.text,
                  ),
                ),
              ),
              body: !admin
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(Insets.xxl),
                        child: Text(
                          'Admin vidí jen správce RenoWorkshopu.',
                          key: const Key('admin-bez-pristupu'),
                          textAlign: TextAlign.center,
                          style: AppTextStyles.cardBody.copyWith(
                            color: palette.muted,
                          ),
                        ),
                      ),
                    )
                  : switch (_sekce) {
                      _Sekce.uzivatele => const UzivateleScreen(vnorena: true),
                      _Sekce.monitoring => const MonitoringScreen(),
                      _Sekce.logy => const LogyScreen(),
                      _Sekce.zarizeni => const ZarizeniScreen(),
                    },
            ),
          ),
          // Nad lištou dole drží spodní okraj obrazovky lišta.
          UkazkovaDataPruh(dolniOkraj: context.maBocniNavigaci),
        ],
      ),
    );
  }
}
