import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/date_formats.dart';
import '../../../akce/presentation/akce_providers.dart';
import '../../../plan/domain/prehled_planu.dart';
import '../../../plan/presentation/okno_planu.dart';
import '../../../plan/presentation/osa_prubehu.dart';
import '../../../plan/presentation/plan_karta.dart';
import '../../domain/entities/service_order.dart';
import '../controllers/order_actions_controller.dart';
import '../controllers/orders_providers.dart';
import '../widgets/pridat_stav_sheet.dart';
import '../widgets/zmena_zablesk.dart';
import 'akce_detailu.dart';
import 'animace_osy.dart';
import 'barvy_noveho_detailu.dart';
import 'osa_opravy.dart' show RadekZmeny, ZnackaKroku;

/// Karta probíhajícího kroku - nejdůležitější prvek nového detailu: co se
/// na voze právě děje a hned u toho jediné plné tlačítko (Dokončit). Krok
/// „na řadě“ se ukáže, až když nic neběží ([kartaKroku]). Akce jsou stejné
/// jako v ose průběhu ([akceKroku]). Na webu `KartaKroku.tsx`.
///
///   běží          Právě probíhá · název · od kdy, kdo · ⋯ · Dokončit
///   na řadě       ✓ předchozí dokončen · Teď nic neprobíhá · na řadě ·
///                 název · termín · Zahájit {krok}
///   nic           Další krok není naplánovaný · + Zaplánovat další krok
///                 (bez plánovače + Přidat stav)
///
/// Výměna obsahu po akci je animovaná (prolnutí a posun o 10 px), bez
/// animací v systému hned.
class KartaKroku extends ConsumerWidget {
  const KartaKroku({super.key, required this.order, required this.akce});

  final ServiceOrder order;
  final AkceDetailu akce;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = BarvyNovehoDetailu.of(context);
    final osa = osaPrubehu(
      order.planKlempirny,
      order.historieStavu,
      order.zruseneStavy,
      order.zruseneUkonyPlanu,
    );
    final stav = kartaKroku(osa);
    final bezAnimaci = MediaQuery.of(context).disableAnimations;

    final (klic, obsah) = switch (stav) {
      KrokBezi(:final krok) => (
        'bezi-${krok.zaznam?.id ?? krok.nazev}',
        _Bezi(order: order, akce: akce, krok: krok),
      ),
      KrokNaRade(:final dalsi, :final dokonceny) => (
        'na-rade-${dalsi.ukon?.id ?? dalsi.nazev}',
        _NaRade(order: order, akce: akce, dalsi: dalsi, dokonceny: dokonceny),
      ),
      NicNaRade(:final dokonceny) => (
        'nic-${dokonceny?.zaznam?.id}',
        _Nic(order: order, dokonceny: dokonceny),
      ),
    };

    return Container(
      key: const Key('nd-karta-kroku'),
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: b.kartaKrokuPozadi,
        borderRadius: BorderRadius.circular(
          RozmeryNovehoDetailu.zaobleniKartyTablet,
        ),
        border: Border.all(color: b.kartaKrokuOkraj),
      ),
      // Rozsvítí se se změnou stavu od kolegy - jako čip Dílna dřív.
      child: ZmenaZablesk(
        klic: 'dilna',
        child: AnimatedSwitcher(
          duration: bezAnimaci
              ? Duration.zero
              : const Duration(milliseconds: 380),
          switchInCurve: Curves.easeOutCubic,
          layoutBuilder: (aktualni, predchozi) => Stack(
            alignment: Alignment.topLeft,
            children: [...predchozi, ?aktualni],
          ),
          transitionBuilder: (child, animace) => FadeTransition(
            opacity: animace,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(animace),
              child: child,
            ),
          ),
          child: KeyedSubtree(key: ValueKey(klic), child: obsah),
        ),
      ),
    );
  }
}

/// Dokončit / Zahájit / Zaplánovat - jediné plné tlačítko na obrazovce.
class TlacitkoKroku extends StatelessWidget {
  const TlacitkoKroku({
    super.key,
    required this.text,
    required this.onTap,
    this.ikona,
    this.naSirku = false,
  });

  final String text;
  final VoidCallback? onTap;
  final IconData? ikona;

  /// Na telefonu přes celou šířku.
  final bool naSirku;

  @override
  Widget build(BuildContext context) {
    final b = BarvyNovehoDetailu.of(context);
    return SizedBox(
      width: naSirku ? double.infinity : null,
      height: 52,
      child: FilledButton.icon(
        onPressed: onTap,
        icon: ikona == null ? null : Icon(ikona, size: 20),
        label: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
        style: FilledButton.styleFrom(
          backgroundColor: b.primarni,
          foregroundColor: Colors.white,
          // Motiv aplikace dává plným tlačítkům celou šířku - v řádku vedle
          // textu to nejde.
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 28),
          textStyle: AppTextStyles.cardBody.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}

/// Rozložení karty: texty vlevo, tlačítka vpravo; úzké tlačítka pod texty.
class _Rozlozeni extends StatelessWidget {
  const _Rozlozeni({required this.texty, required this.tlacitka});

  final List<Widget> texty;

  /// (menu ⋯, hlavní tlačítko)
  final (Widget?, Widget?) tlacitka;

  @override
  Widget build(BuildContext context) {
    final (menu, hlavni) = tlacitka;
    final sloupec = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: texty,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 460) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: sloupec),
              if (menu != null) ...[const SizedBox(width: 8), menu],
              if (hlavni != null) ...[const SizedBox(width: 12), hlavni],
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            sloupec,
            if (hlavni != null || menu != null) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  if (hlavni != null) Expanded(child: hlavni),
                  if (menu != null) ...[const SizedBox(width: 8), menu],
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Menu ⋯ kroku v bílém rámečku vedle hlavního tlačítka.
class _MenuVRamecku extends StatelessWidget {
  const _MenuVRamecku({required this.akce});

  final AkceKroku akce;

  @override
  Widget build(BuildContext context) {
    final b = BarvyNovehoDetailu.of(context);
    final menu = MenuKroku(akce: akce, barva: b.text, velikost: 22);
    if (menu.prazdne) return const SizedBox.shrink();
    return Container(
      key: const Key('nd-karta-menu'),
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: b.karta,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: b.okrajTlacitka),
      ),
      child: menu,
    );
  }
}

String _kdy(DateTime kdy, DateTime dnes) =>
    kdy.year == dnes.year && kdy.month == dnes.month && kdy.day == dnes.day
    ? AppDateFormat.time(kdy)
    : AppDateFormat.dateTime(kdy);

/// Krok běží: „Právě probíhá“ (+ Mimo plán), název, od kdy a kdo, Dokončit.
class _Bezi extends ConsumerWidget {
  const _Bezi({required this.order, required this.akce, required this.krok});

  final ServiceOrder order;
  final AkceDetailu akce;
  final PolozkaOsy krok;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = BarvyNovehoDetailu.of(context);
    final dnes = ref.watch(dnesProvider);
    final akceK = akceKroku(
      context,
      ref,
      order,
      krok,
      onUpravit: akce.onUpravitStav,
      onZrusit: akce.onZrusitStav,
    );
    final zaznamId = krok.zaznam?.id;
    // Dokončit se stejným oprávněním jako v ose, navíc hláška po zápisu.
    final dokoncit = akceK.dokoncit == null || zaznamId == null
        ? null
        : () async {
            final zpravy = ScaffoldMessenger.of(context);
            final hotovo = await ref
                .read(orderActionsProvider.notifier)
                .dokonciStav(order.id, zaznamId);
            if (!hotovo) return;
            // Vrácení dokončení služba nemá - hláška bez „Zpět“.
            zpravy
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text('${krok.nazev} dokončen')));
          };

    return _Rozlozeni(
      texty: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Pulzuje jako probíhající bod v ose.
                PulzBodu(
                  barva: b.primarni,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: b.primarni,
                      shape: BoxShape.circle,
                      border: Border.all(color: b.prstenec, width: 2),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'Právě probíhá',
                  style: AppTextStyles.metaSmall.copyWith(
                    color: b.primarniText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            if (krok.mimoPlan)
              Container(
                key: const Key('nd-mimo-plan'),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: b.mimoPlanPozadi,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Mimo plán',
                  style: AppTextStyles.metaSmall.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: b.mimoPlanText,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          krok.nazev,
          key: const Key('nd-krok-nazev'),
          style: TextStyle(
            fontFamily: AppFonts.sans,
            fontSize: 28,
            fontWeight: FontWeight.w700,
            height: 1.15,
            color: b.text,
          ),
        ),
        const SizedBox(height: 4),
        if (krok.kdy != null)
          Text(
            'od ${_kdy(krok.kdy!, dnes)}',
            style: AppTextStyles.metaSmall.copyWith(color: b.textSekundarni),
          ),
        if (stitekKroku(krok, dnes, aktivni: order.jeAktivni)
            case final stitek?)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: ZnackaKroku(stitek),
          ),
        // Kdo a kdy krok naposledy změnil - jako v ose.
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: RadekZmeny(krok),
        ),
        if (krok.poznamka case final poznamka? when poznamka.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              poznamka,
              style: AppTextStyles.cardBody.copyWith(color: b.textTerciarni),
            ),
          ),
      ],
      tlacitka: (
        _MenuVRamecku(akce: akceK),
        dokoncit == null
            ? null
            : TlacitkoKroku(
                key: const Key('nd-dokoncit'),
                text: 'Dokončit',
                onTap: dokoncit,
              ),
      ),
    );
  }
}

/// Předchozí krok dokončen - zelená fajfka a kdy.
class _Dokonceny extends ConsumerWidget {
  const _Dokonceny({required this.krok});

  final PolozkaOsy krok;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = BarvyNovehoDetailu.of(context);
    final dnes = ref.watch(dnesProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(Icons.check_circle_rounded, size: 18, color: b.zelena),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '${krok.nazev} dokončen'
              '${krok.kdy == null ? '' : ' ${_kdy(krok.kdy!, dnes)}'}',
              key: const Key('nd-krok-dokonceny'),
              style: AppTextStyles.metaSmall.copyWith(
                color: b.zelena,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nic neběží, na řadě je další krok - Zahájit.
class _NaRade extends ConsumerWidget {
  const _NaRade({
    required this.order,
    required this.akce,
    required this.dalsi,
    this.dokonceny,
  });

  final ServiceOrder order;
  final AkceDetailu akce;
  final PolozkaOsy dalsi;
  final PolozkaOsy? dokonceny;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = BarvyNovehoDetailu.of(context);
    final dnes = ref.watch(dnesProvider);
    final akceK = akceKroku(
      context,
      ref,
      order,
      dalsi,
      onUpravit: akce.onUpravitStav,
      onZrusit: akce.onZrusitStav,
    );
    return _Rozlozeni(
      texty: [
        if (dokonceny case final hotovy?) _Dokonceny(krok: hotovy),
        Text(
          'Teď nic neprobíhá · na řadě',
          style: AppTextStyles.metaSmall.copyWith(color: b.textSekundarni),
        ),
        const SizedBox(height: 4),
        Text(
          dalsi.nazev,
          key: const Key('nd-krok-nazev'),
          style: TextStyle(
            fontFamily: AppFonts.sans,
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: b.text,
          ),
        ),
        if (dalsi.do_ case final konec?)
          Text(
            kratkeObdobiPlanu(dalsi.od, konec),
            style: AppTextStyles.metaSmall.copyWith(color: b.textSekundarni),
          ),
        // Typicky červené „nezahájeno · N dní po plánu“.
        if (stitekKroku(dalsi, dnes, aktivni: order.jeAktivni)
            case final stitek?)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: ZnackaKroku(stitek),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: RadekZmeny(dalsi),
        ),
      ],
      tlacitka: (
        _MenuVRamecku(akce: akceK),
        akceK.zahajit == null
            ? null
            : TlacitkoKroku(
                key: const Key('nd-zahajit'),
                text: 'Zahájit ${dalsi.nazev.toLowerCase()}',
                onTap: akceK.zahajit,
              ),
      ),
    );
  }
}

/// Nic neběží a nic není naplánované - Zaplánovat (klempírna), jinak
/// Přidat stav.
class _Nic extends ConsumerWidget {
  const _Nic({required this.order, this.dokonceny});

  final ServiceOrder order;
  final PolozkaOsy? dokonceny;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = BarvyNovehoDetailu.of(context);
    final sPlanem = order.lzePlanovatKlempirnu || order.planKlempirny != null;
    final smiPlan = ref.watch(smiPlanovatProvider(order.pobockaPlanu?.code));
    final smiStav =
        smiPlan || ref.watch(smiZapisovatProvider(order.poradac?.kod));
    final zaplanovat =
        sPlanem && smiZaplanovatZakazku(ref, order) && order.jeAktivni
        ? () => naplanovatZDetailu(context, ref, order)
        : null;
    final pridatStav = smiStav && order.jeAktivni
        ? () => pridatStavZakazce(context, ref, order)
        : null;
    return _Rozlozeni(
      texty: [
        if (dokonceny case final hotovy?) _Dokonceny(krok: hotovy),
        Text(
          dokonceny == null && order.historieStavu.isEmpty
              ? 'Na voze se zatím nepracuje'
              : 'Teď nic neprobíhá',
          style: AppTextStyles.metaSmall.copyWith(color: b.textSekundarni),
        ),
        const SizedBox(height: 4),
        Text(
          sPlanem ? 'Další krok není naplánovaný' : 'Žádný další krok',
          key: const Key('nd-krok-nazev'),
          style: TextStyle(
            fontFamily: AppFonts.sans,
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: b.text,
          ),
        ),
      ],
      tlacitka: (
        null,
        switch ((zaplanovat, pridatStav)) {
          (final z?, _) => TlacitkoKroku(
            key: const Key('nd-zaplanovat'),
            text: 'Zaplánovat další krok',
            ikona: Icons.add_rounded,
            onTap: z,
          ),
          (null, final p?) => TlacitkoKroku(
            key: const Key('nd-pridat-stav'),
            text: 'Přidat stav',
            ikona: Icons.add_rounded,
            onTap: p,
          ),
          _ => null,
        },
      ),
    );
  }
}
