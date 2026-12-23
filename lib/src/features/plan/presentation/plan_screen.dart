import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/layout/rozlozeni.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/dimens.dart';
import '../../../core/utils/date_formats.dart';
import '../../akce/presentation/akce_providers.dart';
import '../../orders/domain/entities/order_filter.dart';
import '../../orders/domain/entities/service_order.dart';
import '../../orders/domain/repositories/service_order_repository.dart';
import '../../orders/presentation/controllers/orders_providers.dart';
import '../../orders/presentation/widgets/filtr_lista.dart' show FiltrVyberVice;
import '../../orders/presentation/widgets/plate_chip.dart' show SpzRamecek;
import '../../orders/presentation/widgets/pridat_stav_sheet.dart';
import '../../orders/presentation/widgets/stitek_stavu.dart';
import '../domain/denni_plan.dart';
import '../domain/prehled_planu.dart';
import '../../orders/domain/entities/plan_klempirny.dart';
import 'kapacita_screen.dart';
import 'okno_planu.dart';
import 'okno_prace.dart';
import 'plan_karta.dart';
import 'plan_providers.dart';
import '../../../core/chyby/zobrazeni_chyby.dart';
import '../../../core/widgets/hlaska_chyby.dart';
import '../../../core/widgets/menu_uzivatele.dart';
import '../../auth/presentation/controllers/auth_controller.dart';
import '../../../app/log_udalosti_provider.dart';
import 'ram_planovace.dart';

part 'den_dilny.dart';
part 'osa_zakazky.dart';
part 'plan_tabletu.dart';
part 'plan_telefonu.dart';

const _dnyTydne = ['Po', 'Út', 'St', 'Čt', 'Pá', 'So', 'Ne'];

/// Plánovač na telefonu: na výšku pod 600 px šířky jako na tabletu, jen
/// s lištou dole ([_PlanTelefonu]), na šířku nízká obrazovka
/// ([RozlozeniContext.jeTelefonNaSirku]) s hlavičkou v jednom řádku. Tablet
/// má rozložení jako web ([_PlanTabletu]).
enum _Telefon { ne, naVysku, naSirku }

_Telefon _telefon(BuildContext context) => context.jeTelefonNaSirku
    ? _Telefon.naSirku
    : MediaQuery.sizeOf(context).width < 600
    ? _Telefon.naVysku
    : _Telefon.ne;

/// „Po 12. 10."
String denSNazvem(DateTime d) =>
    '${_dnyTydne[d.weekday - 1]} ${AppDateFormat.dayMonth(d)}';

/// Cesta plánovače v appce - otevírá ho přepínač aplikací a karta
/// Klempírna / lakovna v detailu zakázky.
const cestaPlanovace = '/planovac';

/// Cesta záložky Den do logu událostí - v routeru je plánovač jedna
/// obrazovka a záložky přepíná sám.
const cestaDnePlanovace = '$cestaPlanovace/den';

/// Plánovač klempírny a lakovny jako portál plánu na webu: záložka Plán
/// ([_Plan]) a Den ([_DenDilny]) ve společném rámu s navigací.
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({
    super.key,
    required this.onBack,
    required this.onOpenOrder,
    required this.onOpenSettings,
  });

  final VoidCallback onBack;
  final ValueChanged<String> onOpenOrder;
  final VoidCallback onOpenSettings;

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  /// `null` = nikdo nepřepnul.
  SekcePlanovace? _sekce;

  void _prepni(SekcePlanovace sekce) {
    setState(() => _sekce = sekce);
    ref
        .read(logUdalostiProvider)
        .obrazovka(
          sekce == SekcePlanovace.den ? cestaDnePlanovace : cestaPlanovace,
        );
  }

  @override
  Widget build(BuildContext context) {
    // Kdo má jen denní plán a plánovač ne, začíná na něm (jako na webu).
    final jenDen =
        ref.watch(vidiDenniPlanProvider) && !ref.watch(vidiPlanovacProvider);
    final sekce = _sekce ?? (jenDen ? SekcePlanovace.den : SekcePlanovace.plan);
    return RamPlanovace(
      sekce: sekce,
      onSekce: _prepni,
      onNastaveni: widget.onOpenSettings,
      child: switch (sekce) {
        SekcePlanovace.plan => _Plan(
          onBack: widget.onBack,
          onOpenOrder: widget.onOpenOrder,
        ),
        SekcePlanovace.den => _DenDilny(
          onBack: widget.onBack,
          onOpenOrder: widget.onOpenOrder,
        ),
      },
    );
  }
}

/// Plán po pracovních dnech jako časová osa. Řádek je zakázka s průběhem na
/// dílně (dílenský stav), pruhy její úkony od-do, překrývající se pod
/// sebou. Klepnutí na pruh úkon upraví, na den přidá nový, na zakázku
/// otevře detail, na stav zapíše nový.
class _Plan extends ConsumerWidget {
  const _Plan({required this.onBack, required this.onOpenOrder});

  final VoidCallback onBack;
  final ValueChanged<String> onOpenOrder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prehled = ref.watch(planKlempirnyProvider);
    final zacatek = ref.watch(planZacatekProvider);
    final tydnu = ref.watch(planTydnuProvider);
    final dny = dnyOsy(zacatek, tydnu);

    // Stav načtení místo mřížky - stejný na telefonu i tabletu.
    Widget obsah(Widget Function(PrehledPlanu prehled) data) =>
        !ref.watch(vidiPlanovacProvider)
        ? const _Chyba(
            key: Key('plan-bez-pristupu'),
            text:
                'Plánovač vám není přístupný.\n'
                'Přístup k plánovači klempírny vám nastaví admin.',
          )
        : prehled.when(
            skipLoadingOnReload: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (chyba, _) => _Chyba(
              text: chyba is ServiceOrderException
                  ? chyba.message
                  : 'Plán se nepodařilo načíst.',
              zobrazeni: zobrazeniChyby(chyba),
              onZnovu: () => ref.invalidate(planKlempirnyProvider),
            ),
            data: data,
          );

    final telefon = _telefon(context);
    if (telefon == _Telefon.naVysku) {
      return _PlanTelefonu(
        prehled: prehled.valueOrNull,
        dny: dny,
        obsah: obsah,
        onBack: onBack,
        onOpenOrder: onOpenOrder,
      );
    }
    if (telefon == _Telefon.ne) {
      return _PlanTabletu(
        prehled: prehled.valueOrNull,
        dny: dny,
        obsah: obsah,
        onBack: onBack,
        onOpenOrder: onOpenOrder,
      );
    }

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Ovladani(
            dny: dny,
            pobocky: prehled.valueOrNull?.pobocky,
            polozky: prehled.valueOrNull?.polozky ?? const [],
            onBack: onBack,
          ),
          Expanded(
            child: obsah(
              (p) => _Obsah(prehled: p, dny: dny, onOpenOrder: onOpenOrder),
            ),
          ),
        ],
      ),
    );
  }
}

/// Posun zobrazeného období o celé týdny.
void _posunPlan(WidgetRef ref, int tydny) {
  final z = ref.read(planZacatekProvider);
  ref.read(planZacatekProvider.notifier).state = DateTime(
    z.year,
    z.month,
    z.day + tydny * 7,
  );
}

/// Kolikrát se stisklo Dnes - na telefonu posune mřížku na dnešek, i když
/// se dnešní týden už ukazuje.
final _stisknutoDnesProvider = StateProvider<int>((ref) => 0);

/// Na dnešní týden.
void _naDnesek(WidgetRef ref) {
  ref.read(planZacatekProvider.notifier).state = pondeli(
    ref.read(dnesProvider),
  );
  ref.read(_stisknutoDnesProvider.notifier).state++;
}

/// Kapacita dílen pobočky - otevírá ji jen mistr a vedoucí.
void _otevriKapacitu(
  BuildContext context,
  String pobocka,
  List<PobockaPlanu>? pobocky,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => KapacitaScreen(
      pobocka: pobocka,
      nazev:
          pobocky?.where((p) => p.kod == pobocka).firstOrNull?.nazev ?? pobocka,
    ),
  ),
);

/// Hlavička na telefonu na šířku: nadpis, pobočka, týden / 14 dní a posun.
class _Ovladani extends ConsumerWidget {
  const _Ovladani({
    required this.dny,
    required this.pobocky,
    required this.onBack,
    this.polozky = const [],
  });

  final List<DateTime> dny;
  final List<PobockaPlanu>? pobocky;
  final VoidCallback onBack;

  /// Všechny zakázky plánu - nabídka filtrů na telefonu.
  final List<PolozkaPlanu> polozky;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pobocka = vybranaPobocka(ref, pobocky);
    return _OvladaniTelefonu(
      dny: dny,
      pobocky: pobocky,
      pobocka: pobocka,
      polozky: [
        for (final p in polozky)
          if (pobocka == null || p.pobockaKod == pobocka) p,
      ],
      onBack: onBack,
      onPosun: (tydny) => _posunPlan(ref, tydny),
    );
  }
}

/// Vybraná hustota řádků, bez volby na telefonu Kompaktní, jinak Standardní.
HustotaPlanu aktualniHustota(BuildContext context, WidgetRef ref) =>
    ref.watch(planHustotaProvider) ??
    HustotaPlanu.vychozi(MediaQuery.sizeOf(context).width);

/// Kód vybrané pobočky - bez volby první z nabídky.
String? vybranaPobocka(WidgetRef ref, List<PobockaPlanu>? pobocky) {
  final vybrana = ref.watch(planPobockaProvider);
  if (pobocky == null || pobocky.isEmpty) return vybrana;
  return pobocky.any((p) => p.kod == vybrana) ? vybrana : pobocky.first.kod;
}

/// Co z plánu se ukazuje: zakázky vybrané pobočky po filtru, souhrn,
/// společné kódy a vytížení. Stejné na telefonu i tabletu.
({
  String? pobocka,
  List<PolozkaPlanu> vsechny,
  List<PolozkaPlanu> polozky,
  List<SpolecnyKod> kody,
  String souhrn,
  Map<DateTime, Map<Dilna, double>> zatez,
  Map<DateTime, Map<Dilna, KapacitaDne>> kapacity,
})
_vyberPlanu(WidgetRef ref, PrehledPlanu prehled, List<DateTime> dny) {
  final pobocka = vybranaPobocka(ref, prehled.pobocky);
  final vsechny = [
    for (final p in prehled.polozky)
      if (pobocka == null || p.pobockaKod == pobocka) p,
  ];
  final polozky = filtrujPlan(
    vsechny,
    filtr: ref.watch(planFiltrProvider),
    kodLaku: ref.watch(planKodLakuProvider),
    stavPlanu: ref.watch(planStavPlanuProvider),
  );
  // Jen na počty v souhrnu - pořadí řeší osa.
  final casti = rozdelPolozky(
    polozky,
    dny.first,
    dny.last,
    dnes: ref.watch(tedProvider),
  );
  return (
    pobocka: pobocka,
    vsechny: vsechny,
    polozky: polozky,
    kody: spolecneKody(polozky, dny.first, dny.last),
    // Tři čísla dávají dohromady počet zakázek - jako skupiny pod sebou.
    souhrn: [
      polozky.length == vsechny.length
          ? _pocetZakazek(polozky.length)
          : '${polozky.length} z ${vsechny.length} zakázek',
      '${dny.length > 7 ? 'v období' : 'v tomto týdnu'} '
          '${casti.vObdobi.length}',
      'jindy ${casti.jindy.length}',
      'bez plánu ${casti.bezPlanu.length}',
    ].join(' · '),
    // Z celé pobočky - vytížení dílny na filtru nezávisí.
    zatez: vytizeniDilen(vsechny),
    kapacity:
        prehled.kapacity[pobocka] ??
        const <DateTime, Map<Dilna, KapacitaDne>>{},
  );
}

/// Plán na telefonu na šířku.
class _Obsah extends ConsumerWidget {
  const _Obsah({
    required this.prehled,
    required this.dny,
    required this.onOpenOrder,
  });

  final PrehledPlanu prehled;
  final List<DateTime> dny;
  final ValueChanged<String> onOpenOrder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final vyber = _vyberPlanu(ref, prehled, dny);
    final kody = vyber.kody;
    final pocet = Text(
      vyber.souhrn,
      key: const Key('plan-pocet'),
      style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
    );
    final osa = _Osa(
      polozky: vyber.polozky,
      dny: dny,
      zatez: vyber.zatez,
      kapacity: vyber.kapacity,
      onOpenOrder: onOpenOrder,
    );

    // Hledání a filtry v hlavičce, legenda pevně dole, mřížka v kartě až
    // k legendě.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: RefreshIndicator.adaptive(
            onRefresh: () => ref.refresh(planKlempirnyProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                Insets.xl,
                Insets.md,
                Insets.xl,
                0,
              ),
              children: [
                pocet,
                if (kody.isNotEmpty) ...[
                  const SizedBox(height: Insets.sm),
                  _SpolecneKody(kody: kody),
                ],
                const SizedBox(height: Insets.md),
                Container(
                  decoration: BoxDecoration(
                    color: palette.card,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(Radii.card),
                    ),
                    border: Border.all(color: palette.hairline),
                    boxShadow: palette.cardShadow,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: osa,
                ),
              ],
            ),
          ),
        ),
        Container(
          key: const Key('plan-legenda-dole'),
          padding: const EdgeInsets.fromLTRB(
            Insets.xl,
            Insets.sm,
            Insets.xl,
            Insets.sm,
          ),
          decoration: BoxDecoration(
            color: palette.card,
            border: Border(top: BorderSide(color: palette.hairline)),
          ),
          child: const SafeArea(
            top: false,
            child: _Legenda(jednimRadkem: true),
          ),
        ),
      ],
    );
  }
}

/// Kódy laku, které se v období opakují - jdou lakovat v jedné várce.
class _SpolecneKody extends StatelessWidget {
  const _SpolecneKody({required this.kody});

  final List<SpolecnyKod> kody;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      key: const Key('plan-spolecne-kody'),
      padding: const EdgeInsets.all(Insets.lg),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: palette.hairline),
      ),
      child: Wrap(
        spacing: Insets.md,
        runSpacing: Insets.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.palette_outlined, size: 20, color: palette.text),
              const SizedBox(width: Insets.sm),
              Text(
                'Společné kódy laku',
                style: AppTextStyles.cardBody.copyWith(
                  fontWeight: FontWeight.w700,
                  color: palette.text,
                ),
              ),
            ],
          ),
          for (final k in kody)
            Container(
              key: Key('plan-kod-${k.kod}'),
              padding: const EdgeInsets.symmetric(
                horizontal: Insets.md,
                vertical: Insets.xs,
              ),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.accent.withValues(alpha: 0.35),
                ),
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: k.kod,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    TextSpan(
                      text:
                          '  ${k.polozky.length}× · '
                          '${k.polozky.map((p) => p.spz.isEmpty ? p.zakazkaId : p.spz).join(', ')}',
                    ),
                  ],
                ),
                style: AppTextStyles.metaSmall.copyWith(color: palette.text),
              ),
            ),
        ],
      ),
    );
  }
}

/// Skupiny řádků pod sebou: v období, naplánované jindy, bez plánu.
List<(String?, List<PolozkaPlanu>)> _skupinyPlanu(
  WidgetRef ref,
  List<PolozkaPlanu> polozky,
  List<DateTime> dny,
) {
  final radky = rozdelPolozky(
    polozky,
    dny.first,
    dny.last,
    razeni: ref.watch(planRazeniProvider),
    // Pořadí dílenských stavů pro řazení - výchozí číselník, kroky
    // klempírny v něm jdou za sebou.
    poradiStavu: ref.watch(nabidkaStavuProvider(null)).valueOrNull ?? const [],
    dnes: ref.watch(tedProvider),
  );
  return [
    for (final (nadpis, sekce) in [
      (null, radky.vObdobi),
      ('NAPLÁNOVANÉ JINDY', radky.jindy),
      ('BEZ PLÁNU', radky.bezPlanu),
    ])
      if (sekce.isNotEmpty)
        (nadpis == null ? null : '$nadpis · ${sekce.length}', sekce),
  ];
}

/// Časová osa na telefonu na šířku: záhlaví dnů, pod ním řádek na zakázku. Když se
/// dny do šířky nevejdou, osa se posouvá do stran.
class _Osa extends ConsumerWidget {
  const _Osa({
    required this.polozky,
    required this.dny,
    required this.zatez,
    required this.kapacity,
    required this.onOpenOrder,
  });

  final List<PolozkaPlanu> polozky;
  final List<DateTime> dny;
  final Map<DateTime, Map<Dilna, double>> zatez;
  final Map<DateTime, Map<Dilna, KapacitaDne>> kapacity;
  final ValueChanged<String> onOpenOrder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skupiny = _skupinyPlanu(ref, polozky, dny);
    return LayoutBuilder(
      builder: (context, constraints) {
        // V Kompaktní bez myši (tablet, telefon) je ikona osy vidět
        // a zabírá místo - úzký sloupec se o ni rozšíří, ať SPZ nezmizí.
        final ikonaVKompaktni =
            aktualniHustota(context, ref) == HustotaPlanu.compact &&
            !RendererBinding.instance.mouseTracker.mouseIsConnected;
        final levy = constraints.maxWidth >= 900
            ? 250.0
            : ikonaVKompaktni
            ? 186.0
            : 150.0;
        // Den 132 px, ať je vidět Po–Pá.
        final sirky = sirkySloupcu(
          dny,
          constraints.maxWidth - levy,
          minDen: 132,
        );
        final sirka = sirky.fold(levy, (soucet, s) => soucet + s);
        final mrizka = SizedBox(
          width: sirka,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ZahlaviDnu(
                dny: dny,
                levy: levy,
                sirky: sirky,
                zatez: zatez,
                kapacity: kapacity,
                telefon: _Telefon.naSirku,
              ),
              if (polozky.isEmpty) const _Prazdno(),
              for (final (nadpis, sekce) in skupiny) ...[
                if (nadpis != null) _NadpisSekce(text: nadpis),
                for (final p in sekce)
                  _Radek(
                    polozka: p,
                    dny: dny,
                    levy: levy,
                    sirky: sirky,
                    onOpenOrder: onOpenOrder,
                  ),
              ],
            ],
          ),
        );
        return sirka > constraints.maxWidth + 0.5
            ? SingleChildScrollView(
                key: const Key('plan-osa-posun'),
                scrollDirection: Axis.horizontal,
                child: mrizka,
              )
            : mrizka;
      },
    );
  }
}

class _ZahlaviDnu extends ConsumerWidget {
  const _ZahlaviDnu({
    required this.dny,
    required this.levy,
    required this.sirky,
    required this.zatez,
    required this.kapacity,
    this.telefon = _Telefon.ne,
    this.posun,
  });

  /// Tablet a telefon na výšku: vodorovný posun mřížky - levá buňka zůstává
  /// na místě.
  final ScrollController? posun;

  final List<DateTime> dny;
  final double levy;
  final List<double> sirky;
  final Map<DateTime, Map<Dilna, double>> zatez;
  final Map<DateTime, Map<Dilna, KapacitaDne>> kapacity;
  final _Telefon telefon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final naSirku = telefon == _Telefon.naSirku;
    final naVysku = telefon == _Telefon.naVysku;
    final dnes = ref.watch(dnesProvider);
    final ted = ref.watch(tedProvider);
    final xTed = dny.any((d) => _jeDnes(d, ted))
        ? levy + _xCasuVOse(dny, sirky, ted)
        : null;
    final styl = AppTextStyles.metaSmall.copyWith(
      fontWeight: FontWeight.w700,
      color: palette.text,
    );

    // Na užším sloupci (tablet na výšku) řazení pod „Zakázka“ a bez
    // vysvětlivky - do 60 px se vejdou dva řádky.
    final siroky = !naSirku && levy >= 280;
    final leva = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: Insets.base,
        vertical: naSirku ? Insets.base : 0,
      ),
      child: Column(
        mainAxisAlignment: naSirku
            ? MainAxisAlignment.end
            : MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _RazeniVHlavicce(styl: styl, dvaRadky: !siroky),
          if (siroky)
            Text(
              'Vytížení K · M · L · celkem',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
            ),
        ],
      ),
    );
    final dnyRadku = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: levy, child: naSirku ? leva : null),
        for (final (i, d) in dny.indexed)
          _HlavickaDne(
            key: Key('plan-hlavicka-${d.day}'),
            den: d,
            dny: dny,
            sirka: sirky[i],
            dnes: _jeDnes(d, dnes),
            novyTyden: i > 0 && i % 7 == 0,
            vytizeni: vytizeniDne(zatez[d], kapacity[d]),
            jednimRadkem: naSirku,
            tablet: !naSirku,
            naTelefonu: naVysku,
          ),
      ],
    );
    return Container(
      height: naSirku
          ? null
          : naVysku
          ? 64
          : 60,
      decoration: BoxDecoration(
        color: naSirku ? null : _podkladMrizky(context),
        border: Border(
          bottom: BorderSide(
            color: naSirku ? palette.hairline : palette.hairline2,
          ),
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (naSirku)
            IntrinsicHeight(child: dnyRadku)
          else
            Positioned.fill(child: dnyRadku),
          if (xTed != null) ...[
            // Čára „teď“ navazuje na čáru v řádcích, štítek dole.
            // Na telefonu jen štítek - čára by šla přes datum.
            if (!naVysku)
              Positioned(
                left: xTed - 0.75,
                width: 1.5,
                top: 0,
                bottom: 0,
                child: IgnorePointer(child: ColoredBox(color: palette.text)),
              ),
            Positioned(
              left: xTed - 14,
              width: 28,
              // Na telefonu níž, ať nezakryje procento.
              bottom: naVysku ? 0 : 3,
              child: IgnorePointer(
                child: Container(
                  key: const Key('plan-ted'),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 1),
                  decoration: BoxDecoration(
                    color: palette.text,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    'teď',
                    textScaler: naVysku ? TextScaler.noScaling : null,
                    style: AppTextStyles.metaSmall.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: palette.card,
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (posun case final posun?)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: levy,
              child: _Prilepeny(
                posun: posun,
                child: _LevySloupec(child: leva),
              ),
            ),
        ],
      ),
    );
  }
}

/// Hlavička „Zakázka": klepnutím nabídka Řadit podle. Řadí se uvnitř
/// skupin, druhé klepnutí na vybranou volbu otočí směr.
class _RazeniVHlavicce extends ConsumerWidget {
  const _RazeniVHlavicce({required this.styl, this.dvaRadky = false});

  final TextStyle styl;

  /// Telefon: „Zakázka“ a pod ní řazení („Termín dokončení ↓“).
  final bool dvaRadky;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final razeni = ref.watch(planRazeniProvider);
    final sipka = razeni.sestupne ? '↓' : '↑';
    return PopupMenuButton<KlicRazeni>(
      key: const Key('plan-razeni'),
      tooltip: 'Řadit podle',
      position: PopupMenuPosition.under,
      onSelected: (k) =>
          ref.read(planRazeniProvider.notifier).update((r) => r.po(k)),
      itemBuilder: (context) => [
        PopupMenuItem<KlicRazeni>(
          enabled: false,
          height: 32,
          child: Text(
            'ŘADIT PODLE',
            style: AppTextStyles.overline.copyWith(color: palette.muted),
          ),
        ),
        for (final k in KlicRazeni.values)
          PopupMenuItem<KlicRazeni>(
            key: Key('plan-razeni-${k.name}'),
            value: k,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    k.popisek,
                    style: k == razeni.klic
                        ? const TextStyle(fontWeight: FontWeight.w700)
                        : null,
                  ),
                ),
                if (k == razeni.klic)
                  Text(
                    razeni.sestupne ? '↓ sestupně' : '↑ vzestupně',
                    style: AppTextStyles.metaSmall.copyWith(
                      color: AppColors.accent,
                    ),
                  ),
              ],
            ),
          ),
        PopupMenuItem<KlicRazeni>(
          enabled: false,
          height: 36,
          child: Text(
            'Druhé klepnutí na stejnou volbu otočí směr.',
            style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
          ),
        ),
      ],
      child: dvaRadky
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Zakázka', style: styl),
                Text(
                  '${razeni.klic.popisek} $sipka',
                  key: const Key('plan-razeni-aktivni'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.metaSmall.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accent,
                  ),
                ),
              ],
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Zakázka', style: styl),
                const SizedBox(width: Insets.xs),
                Flexible(
                  child: Text(
                    '${razeni.klic.popisek} $sipka',
                    key: const Key('plan-razeni-aktivni'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.metaSmall.copyWith(
                      color: AppColors.accent,
                    ),
                  ),
                ),
                Icon(Icons.expand_more_rounded, size: 16, color: palette.muted),
              ],
            ),
    );
  }
}

/// Barvy pásma vytížení - jediný zdroj pro ukazatel, detail i legendu.
({Color segment, Color text, Color pozadi, Color naPozadi}) _barvyVytizeni(
  BuildContext context,
  UrovenVytizeni? uroven,
) {
  final palette = context.palette;
  final tmava = context.isDarkMode;
  return switch (uroven) {
    UrovenVytizeni.pres => (
      segment: tmava ? const Color(0xFFFF7A7A) : const Color(0xFFC62828),
      text: tmava ? const Color(0xFFFF7A7A) : const Color(0xFFB71C1C),
      pozadi: tmava ? const Color(0x29FF7A7A) : const Color(0xFFFDE3E3),
      naPozadi: tmava ? const Color(0xFFFF7A7A) : const Color(0xFFB71C1C),
    ),
    UrovenVytizeni.plno => (
      segment: tmava ? const Color(0xFFE8A93A) : const Color(0xFFE0A100),
      text: tmava ? const Color(0xFFE8A93A) : const Color(0xFF8A5A00),
      pozadi: tmava ? const Color(0x29E8A93A) : const Color(0xFFFFF1D6),
      naPozadi: tmava ? const Color(0xFFE8A93A) : const Color(0xFF8A5A00),
    ),
    UrovenVytizeni.ok => (
      segment: AppColors.accent,
      text: tmava ? const Color(0xFF8CC0FF) : const Color(0xFF1F4F8F),
      pozadi: tmava ? const Color(0x294599FE) : const Color(0xFFEAF2FC),
      naPozadi: tmava ? const Color(0xFF8CC0FF) : const Color(0xFF1F4F8F),
    ),
    UrovenVytizeni.nizke => (
      segment: tmava ? const Color(0xFF5FD38D) : const Color(0xFF2E9E5B),
      text: tmava ? const Color(0xFF5FD38D) : const Color(0xFF1B6E3C),
      pozadi: tmava ? const Color(0x295FD38D) : const Color(0xFFE3F5EA),
      naPozadi: tmava ? const Color(0xFF5FD38D) : const Color(0xFF1B6E3C),
    ),
    _ => (
      segment: tmava ? const Color(0x3DFFFFFF) : const Color(0xFFC9D6DE),
      text: palette.muted2,
      pozadi: tmava ? const Color(0x14FFFFFF) : const Color(0xFFF1F4F6),
      naPozadi: palette.muted,
    ),
  };
}

/// Hlavička dne: datum a tři segmenty K/M/L s celkovým procentem. Klepnutím se
/// otevře rozpad po dílnách. Víkend ukazatel nemá a klepnout na něj nejde.
class _HlavickaDne extends StatefulWidget {
  const _HlavickaDne({
    super.key,
    required this.den,
    required this.dny,
    required this.sirka,
    required this.dnes,
    required this.novyTyden,
    required this.vytizeni,
    this.jednimRadkem = false,
    this.tablet = false,
    this.naTelefonu = false,
  });

  /// Telefon na výšku: datum, pod ním čtverečky dílen a procento
  /// ([_ObsahDneTelefonu]).
  final bool naTelefonu;

  /// Tablet: hlavička 60 px jako na webu - datum s vytížením, pod nimi
  /// proužky dílen ([_ObsahDneTabletu]).
  final bool tablet;

  final DateTime den;
  final List<DateTime> dny;
  final double sirka;
  final bool dnes;
  final bool novyTyden;

  /// Telefon na šířku: „Po 14. 12.“ na jednom řádku, hlavička 62 px.
  final bool jednimRadkem;
  final ({List<(Dilna, RadekVytizeni)> dilny, RadekVytizeni celkem}) vytizeni;

  @override
  State<_HlavickaDne> createState() => _HlavickaDneState();
}

class _HlavickaDneState extends State<_HlavickaDne> {
  bool _otevreno = false;

  /// Klepnutí mimo detail ho jen zavře - úkon se tím omylem nezaloží.
  Future<void> _otevriDetail() async {
    final box = context.findRenderObject()! as RenderBox;
    final kotva = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _otevreno = true);
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Zavřít',
      barrierColor: Colors.transparent,
      transitionDuration: Duration.zero,
      pageBuilder: (context, _, _) => _DetailVytizeni(
        den: widget.den,
        kotva: kotva,
        vytizeni: widget.vytizeni,
      ),
    );
    if (mounted) setState(() => _otevreno = false);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final d = widget.den;
    final vikend = jeVikend(d);
    final kompaktni = widget.dny.length > 7;
    final tmava = context.isDarkMode;
    final barvaDatumu = widget.dnes
        ? (tmava ? AppColors.accent : const Color(0xFF1F6FE0))
        : null;

    return Container(
      width: widget.sirka,
      height: widget.jednimRadkem ? 62 : null,
      decoration: BoxDecoration(
        color: _otevreno
            ? (tmava ? const Color(0x474599FE) : const Color(0xFFDCEBFF))
            : widget.dnes
            ? (tmava ? const Color(0x244599FE) : const Color(0xFFEEF5FF))
            : vikend
            ? palette.background
            : null,
        border: Border(
          left: BorderSide(
            color: widget.novyTyden ? palette.hairline2 : palette.hairline,
            width: widget.novyTyden ? 2 : 1,
          ),
          bottom: widget.dnes
              ? const BorderSide(color: AppColors.accent, width: 2)
              : BorderSide.none,
        ),
      ),
      child: InkWell(
        onTap: vikend ? null : _otevriDetail,
        child: Padding(
          // Úzký víkend s menším okrajem, ať se číslo dne vejde.
          padding: widget.tablet
              ? EdgeInsets.fromLTRB(
                  vikend ? 2 : 10,
                  widget.naTelefonu ? 9 : 0,
                  vikend ? 2 : 10,
                  // Místo pro štítek teď.
                  widget.naTelefonu && !vikend ? 13 : 0,
                )
              : kompaktni || vikend
              ? const EdgeInsets.all(Insets.sm)
              : widget.jednimRadkem
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
              : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: widget.naTelefonu && !vikend
              ? _ObsahDneTelefonu(
                  den: d,
                  vytizeni: widget.vytizeni,
                  barvaDatumu: barvaDatumu,
                )
              : widget.tablet && !vikend
              ? _ObsahDneTabletu(
                  den: d,
                  sirka: widget.sirka - 21,
                  vytizeni: widget.vytizeni,
                  barvaDatumu: barvaDatumu,
                )
              : Column(
                  crossAxisAlignment: widget.tablet
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.stretch,
                  mainAxisAlignment: widget.naTelefonu
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    if (widget.jednimRadkem && !jeUzkyDen(d))
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${_dnyTydne[d.weekday - 1]} ',
                              style: AppTextStyles.metaSmall.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: barvaDatumu ?? palette.muted,
                              ),
                            ),
                            TextSpan(
                              text: AppDateFormat.dayMonth(d),
                              style: AppTextStyles.cardBody.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color:
                                    barvaDatumu ??
                                    (vikend ? palette.muted : palette.text),
                              ),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        softWrap: false,
                      )
                    else ...[
                      Text(
                        _dnyTydne[d.weekday - 1],
                        style: AppTextStyles.metaSmall.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: barvaDatumu ?? palette.muted,
                        ),
                      ),
                      Text(
                        jeUzkyDen(d) ? '${d.day}.' : AppDateFormat.dayMonth(d),
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        softWrap: false,
                        style: AppTextStyles.cardBody.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color:
                              barvaDatumu ??
                              (vikend ? palette.muted : palette.text),
                        ),
                      ),
                    ],
                    if (!vikend) ...[
                      SizedBox(height: widget.jednimRadkem ? 4 : 6),
                      _MiniUkazatel(
                        den: d,
                        vytizeni: widget.vytizeni,
                        kompaktni: kompaktni,
                        // Na šířku jen procenta - hodiny jsou v detailu dne.
                        bezHodin: widget.jednimRadkem,
                        maxSirkaCelkem:
                            (widget.sirka - (kompaktni ? 2 * Insets.sm : 24)) *
                            0.65,
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

/// Tři segmenty K/M/L a celkem. Barvu nese celý segment, délka je stálá.
class _MiniUkazatel extends StatelessWidget {
  const _MiniUkazatel({
    required this.den,
    required this.vytizeni,
    required this.kompaktni,
    required this.maxSirkaCelkem,
    this.bezHodin = false,
  });

  final bool bezHodin;

  final DateTime den;
  final ({List<(Dilna, RadekVytizeni)> dilny, RadekVytizeni celkem}) vytizeni;
  final bool kompaktni;

  /// Aspoň zbytek šířky zůstane segmentům. Hlavička má vlastní výšku podle
  /// obsahu (IntrinsicHeight), takže šířku počítá ona, ne LayoutBuilder.
  final double maxSirkaCelkem;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final celkem = vytizeni.celkem;
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              for (final (i, (dilna, radek)) in vytizeni.dilny.indexed) ...[
                if (i > 0) const SizedBox(width: 3),
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        key: Key('plan-segment-${den.day}-${dilna.kod}'),
                        height: kompaktni ? 6 : 8,
                        decoration: BoxDecoration(
                          color: _barvyVytizeni(context, radek.uroven).segment,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      if (!kompaktni)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            dilna.nazev[0],
                            style: AppTextStyles.monoLabel.copyWith(
                              fontSize: 10.5,
                              letterSpacing: 0,
                              fontWeight: FontWeight.w600,
                              color: palette.muted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 6),
        // Dlouhé hodiny se raději zmenší, než aby segmenty zmizely.
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxSirkaCelkem),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  celkem.procentText,
                  key: Key('plan-mini-${den.day}'),
                  style: AppTextStyles.monoLabel.copyWith(
                    fontSize: 12,
                    letterSpacing: 0,
                    fontWeight: FontWeight.w600,
                    color: _barvyVytizeni(context, celkem.uroven).text,
                  ),
                ),
                if (!kompaktni && !bezHodin)
                  Text(
                    celkem.hodinyZKapacity,
                    key: Key('plan-mini-hodiny-${den.day}'),
                    style: AppTextStyles.monoLabel.copyWith(
                      fontSize: 10.5,
                      letterSpacing: 0,
                      color: palette.muted,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Rozpad vytížení dne po dílnách pod hlavičkou dne.
class _DetailVytizeni extends StatelessWidget {
  const _DetailVytizeni({
    required this.den,
    required this.kotva,
    required this.vytizeni,
  });

  static const _sirka = 230.0;

  final DateTime den;
  final Rect kotva;
  final ({List<(Dilna, RadekVytizeni)> dilny, RadekVytizeni celkem}) vytizeni;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final obrazovka = MediaQuery.sizeOf(context);
    // U posledních sloupců doprava, ať nepřeteče.
    final doprava = kotva.left + 4 + _sirka > obrazovka.width - Insets.sm
        ? kotva.right - _sirka - 4
        : kotva.left + 4;
    // Hlavička může být za okrajem posunuté osy - detail zůstane na obrazovce.
    final vlevo = math.min(doprava, obrazovka.width - _sirka - Insets.sm);
    final celkem = vytizeni.celkem;
    return Stack(
      children: [
        Positioned(
          left: math.max(Insets.sm, vlevo),
          top: kotva.bottom + 6,
          width: _sirka,
          child: Material(
            type: MaterialType.transparency,
            child: Container(
              key: const Key('plan-detail-vytizeni'),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.hairline2),
                boxShadow: [
                  BoxShadow(
                    color:
                        (context.isDarkMode ? Colors.black : AppColors.primary)
                            .withValues(alpha: context.isDarkMode ? 0.5 : 0.18),
                    blurRadius: 30,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${denSNazvem(den)} · vytížení',
                      style: AppTextStyles.metaSmall.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: palette.text,
                      ),
                    ),
                    for (final (dilna, radek) in vytizeni.dilny)
                      _RadekDetailu(
                        key: Key('plan-vytizeni-${dilna.kod}'),
                        radek: radek,
                      ),
                    const SizedBox(height: Insets.sm),
                    Divider(height: 1, color: palette.hairline),
                    const SizedBox(height: 6),
                    Row(
                      key: const Key('plan-vytizeni-celkem'),
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          celkem.nazev,
                          style: AppTextStyles.metaSmall.copyWith(
                            fontWeight: FontWeight.w700,
                            color: palette.text,
                          ),
                        ),
                        const SizedBox(width: Insets.sm),
                        // Dlouhá čísla se raději zmenší, než aby přetekla.
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${celkem.hodinyZKapacity} · ${celkem.procentText}',
                              style: AppTextStyles.monoLabel.copyWith(
                                fontSize: 11.5,
                                letterSpacing: 0,
                                fontWeight: FontWeight.w700,
                                color: palette.text,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Dílna v detailu: pruh je oříznutý na 100 %, text ukazuje skutečné procento.
class _RadekDetailu extends StatelessWidget {
  const _RadekDetailu({super.key, required this.radek});

  final RadekVytizeni radek;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final barvy = _barvyVytizeni(context, radek.uroven);
    final vypln = radek.kapacita == 0 && radek.hodin > 0
        ? 1.0
        : math.min(radek.procent ?? 0, 100) / 100;
    final zvyraznit =
        radek.uroven == UrovenVytizeni.pres ||
        radek.uroven == UrovenVytizeni.plno;
    return Padding(
      padding: const EdgeInsets.only(top: Insets.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                radek.nazev,
                style: AppTextStyles.metaSmall.copyWith(
                  fontWeight: FontWeight.w600,
                  color: palette.muted2,
                ),
              ),
              const SizedBox(width: Insets.sm),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${hodinyText(radek.hodin)} h · ${radek.procentText}',
                    style: AppTextStyles.monoLabel.copyWith(
                      fontSize: 11.5,
                      letterSpacing: 0,
                      fontWeight: FontWeight.w600,
                      color: zvyraznit ? barvy.text : palette.muted,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: vypln,
              backgroundColor: palette.background,
              color: barvy.segment,
            ),
          ),
        ],
      ),
    );
  }
}

/// Barvy pruhů podle stavu úkonu (návrh 15. 12. 2026) - [sraf] = linky
/// šrafy na čase mimo plán, [ikona] = tečka. Stejné má web (plan.css).
({Color pozadi, Color okraj, Color text, Color ikona, Color sraf}) _barvyPruhu(
  BuildContext context,
  StavPruhu stav,
) {
  final palette = context.palette;
  final tmava = context.isDarkMode;
  return switch (stav) {
    StavPruhu.planovano => (
      pozadi: tmava ? const Color(0xFF132A38) : Colors.white,
      okraj: tmava ? const Color(0x3DFFFFFF) : const Color(0xFFC5CDD6),
      text: palette.text,
      ikona: const Color(0xFF8A96A3),
      sraf: tmava ? const Color(0x33C8D4E0) : const Color(0x3D5B6675),
    ),
    StavPruhu.probiha => (
      pozadi: tmava ? const Color(0xFF16314D) : const Color(0xFFEEF5FE),
      okraj: tmava ? const Color(0xFF3A6EA8) : const Color(0xFF9DBDE8),
      text: tmava ? const Color(0xFFB5D3F7) : const Color(0xFF174F96),
      ikona: tmava ? const Color(0xFF4599FE) : const Color(0xFF1F6FD1),
      sraf: tmava ? const Color(0x4278AFF5) : const Color(0x381F6FD1),
    ),
    StavPruhu.hotovo => (
      pozadi: tmava ? const Color(0xFF17372A) : const Color(0xFFDDF3E5),
      okraj: tmava ? const Color(0xFF3D7A55) : const Color(0xFF8CC7A1),
      text: tmava ? const Color(0xFF9FDCB5) : const Color(0xFF1E6B3C),
      ikona: tmava ? const Color(0xFF9FDCB5) : const Color(0xFF1E6B3C),
      sraf: tmava ? const Color(0x3D8CD2A5) : const Color(0x3D1E6B3C),
    ),
  };
}

/// Šedý úsek před pozdním začátkem a ryska na hranici plánu.
({Color pozadi, Color sraf, Color hranice}) _barvyMimoPlan(
  BuildContext context,
) => context.isDarkMode
    ? (
        pozadi: const Color(0xFF172B37),
        sraf: const Color(0x2EC8D4E0),
        hranice: const Color(0x73E6F0FA),
      )
    : (
        pozadi: const Color(0xFFF7F9FB),
        sraf: const Color(0x385B6675),
        hranice: const Color(0x520E1B2C),
      );

/// Tenké linky 135° (1,5 px, rozestup 7 px) přes podklad - čas mimo plán.
class _Srafa extends CustomPainter {
  const _Srafa({required this.barva, this.pozadi});

  final Color barva;
  final Color? pozadi;

  @override
  void paint(Canvas canvas, Size size) {
    final obdelnik = Offset.zero & size;
    if (pozadi case final p?) canvas.drawRect(obdelnik, Paint()..color = p);
    canvas.save();
    canvas.clipRect(obdelnik);
    final cara = Paint()
      ..color = barva
      ..strokeWidth = 1.5;
    // Kolmo 8,5 px mezi středy čar = vodorovně 8,5 · √2.
    const krok = 8.5 * math.sqrt2;
    for (var x = -size.height; x < size.width; x += krok) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), cara);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Srafa old) => old.barva != barva || old.pozadi != pozadi;
}

/// Co která barva pruhu znamená.
class _Legenda extends StatelessWidget {
  const _Legenda({this.jednimRadkem = false});

  /// Telefon na šířku: jeden řádek písmem 11 s kratšími popisky pásem, co
  /// se nevejde, posune se do strany.
  final bool jednimRadkem;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textStyl = AppTextStyles.metaSmall.copyWith(
      color: palette.text,
      fontSize: jednimRadkem ? 11 : 12.5,
    );
    final vytizeni = Wrap(
      key: const Key('plan-legenda-vytizeni'),
      spacing: Insets.xs,
      runSpacing: Insets.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Vytížení', style: textStyl),
        for (final (uroven, popisek) in [
          (UrovenVytizeni.nizke, jednimRadkem ? '< 50 %' : 'pod 50 %'),
          (UrovenVytizeni.ok, '50–84'),
          (UrovenVytizeni.plno, '85–100'),
          (UrovenVytizeni.pres, jednimRadkem ? '> 100' : 'nad 100'),
        ])
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              color: _barvyVytizeni(context, uroven).pozadi,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              popisek,
              style:
                  (jednimRadkem
                          ? AppTextStyles.monoLabel
                          : AppTextStyles.metaSmall)
                      .copyWith(
                        fontSize: jednimRadkem ? 10.5 : 11.5,
                        letterSpacing: 0,
                        fontWeight: FontWeight.w600,
                        color: _barvyVytizeni(context, uroven).naPozadi,
                      ),
            ),
          ),
      ],
    );
    final polozky = <Widget>[
      for (final (stav, nazev) in const [
        (StavPruhu.planovano, 'Plánováno'),
        (StavPruhu.probiha, 'Probíhá'),
        (StavPruhu.hotovo, 'Hotovo'),
      ])
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 20,
              height: 11,
              decoration: BoxDecoration(
                color: _barvyPruhu(context, stav).pozadi,
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: _barvyPruhu(context, stav).okraj),
              ),
            ),
            const SizedBox(width: Insets.xs),
            Text(nazev, style: textStyl),
          ],
        ),
      Row(
        key: const Key('plan-legenda-mimo-plan'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 20,
            height: 11,
            decoration: BoxDecoration(
              color: _barvyPruhu(context, StavPruhu.probiha).pozadi,
              borderRadius: BorderRadius.circular(3),
              border: Border.all(
                color: _barvyPruhu(context, StavPruhu.probiha).okraj,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: CustomPaint(
                painter: _Srafa(
                  barva: _barvyPruhu(context, StavPruhu.probiha).sraf,
                ),
              ),
            ),
          ),
          const SizedBox(width: Insets.xs),
          Text('Mimo plán', style: textStyl),
        ],
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 2,
            height: 13,
            decoration: BoxDecoration(
              color: _barvyMimoPlan(context).hranice,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
          const SizedBox(width: Insets.xs),
          Text('Hranice plánu', style: textStyl),
        ],
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 1.5, height: 13, color: palette.text),
          const SizedBox(width: Insets.xs),
          Text('Teď', style: textStyl),
        ],
      ),
      vytizeni,
    ];
    if (jednimRadkem) {
      return SingleChildScrollView(
        key: const Key('plan-legenda'),
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (i, p) in polozky.indexed) ...[
              if (i > 0) const SizedBox(width: Insets.base),
              p,
            ],
          ],
        ),
      );
    }
    return Wrap(
      key: const Key('plan-legenda'),
      spacing: Insets.md,
      runSpacing: Insets.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: polozky,
    );
  }
}

bool _jeDnes(DateTime d, DateTime dnes) =>
    d.year == dnes.year && d.month == dnes.month && d.day == dnes.day;

/// Řádek zakázky: vlevo vůz a zákazník, vpravo pruhy úkonů přes dny plánu.
class _Radek extends ConsumerWidget {
  const _Radek({
    required this.polozka,
    required this.dny,
    required this.levy,
    required this.sirky,
    required this.onOpenOrder,
    this.posun,
  });

  /// Tablet a telefon na výšku: vodorovný posun mřížky - levá buňka zůstává
  /// na místě.
  final ScrollController? posun;

  final PolozkaPlanu polozka;
  final List<DateTime> dny;
  final double levy;
  final List<double> sirky;
  final ValueChanged<String> onOpenOrder;

  /// Šířka sloupců od [od] do [do_] (bez něj).
  double _delka(int od, int do_) =>
      sirky.sublist(od, do_).fold(0.0, (soucet, s) => soucet + s);

  /// Na užším pruhu by se kód laku a název úkonu nevešly.
  static const _sirkaProKod = 130.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final dnes = ref.watch(dnesProvider);
    final ted = ref.watch(tedProvider);
    final plan = polozka.plan;
    // Skutečnost proti plánu - čas mimo plán a štítky (skutecnostUkonu).
    final skutecnost = {
      for (final u in plan?.ukony ?? const <UkonPlanu>[])
        u.id: skutecnostUkonu(polozka, u, ted),
    };
    final (:pruhy, :linek) = pruhyVOse(
      plan?.ukony ?? const [],
      dny,
      zacatek: (u) => skutecnost[u.id]!.prvniDen,
      konec: (u) => skutecnost[u.id]!.posledniDen,
    );
    double xCasu(DateTime t) => _xCasuVOse(dny, sirky, t);
    // Plán i dílenský stav mění, kdo u pobočky v plánovači plánuje. Detail
    // zakázky jen s právem k jejímu pořadači.
    final smi = ref.watch(smiPlanovatProvider(polozka.pobockaKod));
    final detail = ref.watch(smiCistProvider(polozka.zakazka?.poradac?.kod));
    final termin = polozka.terminDokonceni(dnes);
    final barvaTerminu = _barvaTerminu(context, termin?.stav);
    final hustota = aktualniHustota(context, ref);
    final podrobna = hustota == HustotaPlanu.detailed;
    final naVysku = _telefon(context) == _Telefon.naVysku;
    final rozvrh = rozvrhRadku(hustota, linek, telefon: naVysku);
    // Telefon na šířku ve Standardní: SPZ s kódem laku, zakázka · zákazník,
    // stav a krátký termín - tři řádky v úzkém sloupci.
    final naTelefonu = _telefon(context) != _Telefon.ne;
    final telefonStandard =
        naTelefonu && !naVysku && hustota == HustotaPlanu.standard;
    // Otevřená časová osa této zakázky - řádek podbarvený.
    final osaOtevrena = ref.watch(osaOtevrenaProvider) == polozka.zakazkaId;
    final vuz = [
      if (polozka.spz.isNotEmpty) polozka.spz,
      if (polozka.model.isNotEmpty) polozka.model,
    ].join(' · ');
    // Kód barvy vozu z Heliosu - nezkracuje se.
    final barva = switch (polozka.barva) {
      final barva? => [
        const SizedBox(width: Insets.sm),
        Tooltip(
          message: barva.popis,
          child: KodLaku(
            key: Key('plan-barva-${polozka.zakazkaId}'),
            kod: barva.kod,
            // Na telefonu bez „KÓD“ - úzký sloupec s ikonou osy.
            kratky: naTelefonu,
          ),
        ),
      ],
      null => const <Widget>[],
    };
    final terminText = termin == null
        ? null
        : _TerminVPlanu(
            key: Key('plan-termin-${polozka.zakazkaId}'),
            termin: termin,
            barva: barvaTerminu,
          );
    // Celá časová osa zakázky v panelu - jen se zaplánovanými úkony.
    final VoidCallback? osa = plan == null
        ? null
        : () => otevritOsuZakazky(
            context,
            zakazkaId: polozka.zakazkaId,
            onOpenOrder: onOpenOrder,
          );
    // Klepnutí na den přidá úkon s tím dnem předvyplněným.
    void pridej(DateTime den) => naplanovatKlempirnu(
      context,
      ref,
      zakazkaId: polozka.zakazkaId,
      spz: polozka.spz,
      plan: plan,
      barva: polozka.barva,
      den: den,
    );

    final podbarveni = osaOtevrena
        ? (context.isDarkMode
              ? const Color(0x244599FE)
              : const Color(0xFFEEF5FE))
        : null;
    final leva = Container(
      width: levy,
      // Blížící se termín oranžově, prošlý červeně - okraj vlevo.
      foregroundDecoration: barvaTerminu == null
          ? null
          : BoxDecoration(
              border: Border(
                left: BorderSide(color: barvaTerminu.text, width: 4),
              ),
            ),
      child: _BunkaSOsou(
        zakazkaId: polozka.zakazkaId,
        kompaktni: hustota == HustotaPlanu.compact,
        naTelefonu: naTelefonu,
        naVysku: naVysku,
        onOsa: osa,
        child: InkWell(
          key: Key('plan-zakazka-${polozka.zakazkaId}'),
          onTap: detail ? () => onOpenOrder(polozka.zakazkaId) : null,
          // V Kompaktní je ikona osy jen pod myší - na dotyk podržení.
          onLongPress: hustota == HustotaPlanu.compact ? osa : null,
          child: Padding(
            padding: EdgeInsets.only(
              left: Insets.base,
              right: naVysku
                  ? Insets.xs
                  : telefonStandard
                  ? 0
                  : Insets.base,
            ),
            child: naVysku
                ? _BunkaNaVysku(
                    polozka: polozka,
                    hustota: hustota,
                    termin: termin,
                    barvaTerminu: barvaTerminu,
                    smi: smi,
                    sOsou: osa != null,
                  )
                : telefonStandard
                ? _BunkaTelefonu(
                    polozka: polozka,
                    termin: termin,
                    barvaTerminu: barvaTerminu,
                    smi: smi,
                  )
                : hustota == HustotaPlanu.compact
                // Jeden řádek: SPZ · model · kód laku · termín zkráceně.
                ? Row(
                    children: [
                      Expanded(
                        child: Text(
                          vuz,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.metaSmall.copyWith(
                            fontWeight: FontWeight.w700,
                            color: palette.text,
                          ),
                        ),
                      ),
                      ...barva,
                      if (termin != null) ...[
                        const SizedBox(width: Insets.sm),
                        Tooltip(
                          message:
                              'Předpokládaný termín dokončení '
                              '${AppDateFormat.date(termin.termin)}',
                          child: Text(
                            kratkyTermin(termin),
                            key: Key('plan-termin-${polozka.zakazkaId}'),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.clip,
                            style: AppTextStyles.metaSmall.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: barvaTerminu?.text ?? palette.muted,
                            ),
                          ),
                        ),
                      ],
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              vuz,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.cardBody.copyWith(
                                fontWeight: FontWeight.w700,
                                color: palette.text,
                              ),
                            ),
                          ),
                          ...barva,
                        ],
                      ),
                      Text(
                        '${polozka.zakazkaId} · ${polozka.zakaznik}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.metaSmall.copyWith(
                          color: palette.muted,
                        ),
                      ),
                      if (polozka.zakazka case final zakazka?
                          when podrobna) ...[
                        // VIN a kdo zodpovídá - jeden řádek, co se nevejde,
                        // je v detailu zakázky.
                        if (_vozARuce(zakazka) case final text?)
                          Text(
                            text,
                            key: Key('plan-vuz-${polozka.zakazkaId}'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.metaSmall.copyWith(
                              fontSize: 11,
                              color: palette.muted,
                            ),
                          ),
                      ],
                      if (podrobna) ...[
                        if (terminText != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: terminText,
                          ),
                        if (polozka.zakazka case final zakazka?) ...[
                          const SizedBox(height: 4),
                          _StavDilny(zakazka: zakazka, smi: smi),
                        ],
                      ] else ...[
                        // Standardní: štítek dílenského stavu a termín vedle sebe.
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (polozka.zakazka case final zakazka?)
                              Flexible(
                                flex: 5,
                                child: _StavDilny(
                                  zakazka: zakazka,
                                  smi: smi,
                                  jenZnacka: true,
                                  tesne: true,
                                ),
                              ),
                            if (terminText != null) ...[
                              const SizedBox(width: Insets.sm),
                              Flexible(flex: 7, child: terminText),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
    // Čára „teď“ přes celý řádek.
    final caraTed = [
      if (dny.any((d) => _jeDnes(d, ted)))
        Positioned(
          left: xCasu(ted) - 0.75,
          width: 1.5,
          top: 0,
          bottom: 0,
          child: IgnorePointer(
            child: ColoredBox(
              key: Key('plan-ted-${polozka.zakazkaId}'),
              color: palette.text,
            ),
          ),
        ),
    ];
    final osaDnu = SizedBox(
      width: _delka(0, dny.length),
      child: Stack(
        children: [
          Row(
            children: [
              for (final (i, d) in dny.indexed)
                Container(
                  width: sirky[i],
                  decoration: _dekoraceDne(context, d, i, dnes),
                  child: InkWell(
                    key: Key('plan-den-${polozka.zakazkaId}-${d.day}'),
                    // V sobotu a v neděli je zavřeno, úkon tam nezačíná.
                    onTap: smi && !jeVikend(d) ? () => pridej(d) : null,
                    child: smi && !jeVikend(d)
                        ? Align(
                            // V Podrobné s plánem dole v pásu pod pruhy.
                            alignment: plan == null || !podrobna
                                ? Alignment.center
                                : Alignment.bottomCenter,
                            child: Icon(
                              Icons.add_rounded,
                              size: 18,
                              color: palette.muted.withValues(alpha: 0.45),
                            ),
                          )
                        : null,
                  ),
                ),
            ],
          ),
          // Plán mimo zobrazené dny - aspoň kdy je.
          if (plan != null && pruhy.isEmpty)
            Positioned.fill(
              child: IgnorePointer(
                child: Builder(
                  builder: (context) {
                    final kdy = Text(
                      '${plan.hotovo ? 'Hotovo' : 'Naplánováno'} '
                      '${obdobiPlanu(plan.od, plan.do_)}',
                      key: Key('plan-jindy-${polozka.zakazkaId}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.metaSmall.copyWith(
                        color: palette.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                    final posun = this.posun;
                    if (!naVysku || posun == null) return Center(child: kdy);
                    // Na telefonu by střed osy byl mimo obrazovku.
                    return _Prilepeny(
                      posun: posun,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          color: _podkladMrizky(context),
                          child: kdy,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          // Na telefonu vede pod pruhy, ne přes jejich text.
          if (naVysku) ...caraTed,
          for (final p in pruhy)
            Builder(
              builder: (context) {
                final s = skutecnost[p.ukon.id]!;
                final konecOsy = DateTime(
                  dny.last.year,
                  dny.last.month,
                  dny.last.day + 1,
                );
                final useknutyZleva = s.zacatek.isBefore(dny[p.prvni]);
                final useknutyZprava = s.konec.isAfter(konecOsy);
                // Konec v půlnoci (konec plánu) - mezera jako mezi
                // dny; konec teď / při dokončení přesně na čase.
                // Useknutý zleva rovně u kraje, levý okraj za ním.
                final vPulnoc = s.konec.hour == 0 && s.konec.minute == 0;
                final vlevo = useknutyZleva ? -1.0 : xCasu(s.zacatek) + 4;
                final vpravo =
                    xCasu(s.konec) - (vPulnoc || useknutyZprava ? 4 : 0);
                final sirka = math.max(vpravo - vlevo, 8.0);
                // Úseky v pruhu (od jeho levého kraje), jen viditelné.
                double vPruhu(DateTime t) =>
                    (xCasu(t) - vlevo).clamp(0.0, sirka);
                final srafy = [
                  for (final u in s.srafy)
                    if (vPruhu(u.do_) - vPruhu(u.od) > 1.5)
                      (
                        od: vPruhu(u.od),
                        do_: u.do_.isBefore(s.konec) ? vPruhu(u.do_) : sirka,
                        predStartem: u.predStartem,
                      ),
                ];
                final hranice = [
                  for (final h in s.hranice)
                    if (h.isAfter(dny.first) && h.isBefore(konecOsy)) vPruhu(h),
                ];
                return Positioned(
                  left: vlevo,
                  width: sirka,
                  top: rozvrh.odsazeni + p.linka * rozvrh.krok,
                  height: rozvrh.pruh,
                  child: _Pruh(
                    polozka: polozka,
                    smi: smi,
                    ukon: p.ukon,
                    stav: stavPruhu(polozka, p.ukon),
                    stitek: s.stitek,
                    cip: s.cip,
                    srafy: srafy,
                    hranice: hranice,
                    podrobna: podrobna,
                    sKodem: podrobna && sirka >= _sirkaProKod,
                    useknutyZleva: useknutyZleva,
                    useknutyZprava: useknutyZprava,
                    naVysku: switch (posun) {
                      final posun? when naVysku => (
                        posun: posun,
                        vlevo: vlevo,
                        sirka: sirka,
                      ),
                      _ => null,
                    },
                  ),
                );
              },
            ),
          if (!naVysku) ...caraTed,
        ],
      ),
    );

    return Container(
      key: Key('plan-radek-${polozka.zakazkaId}'),
      height: rozvrh.vyska,
      decoration: BoxDecoration(
        color: podbarveni,
        border: Border(bottom: BorderSide(color: palette.hairline)),
      ),
      child: switch (posun) {
        null => Row(children: [leva, osaDnu]),
        final posun => Stack(
          children: [
            Positioned(left: levy, top: 0, bottom: 0, child: osaDnu),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: _Prilepeny(
                posun: posun,
                child: _LevySloupec(podbarveni: podbarveni, child: leva),
              ),
            ),
          ],
        ),
      },
    );
  }
}

/// Pozadí sloupce dne: dnešek přes celou mřížku (světlejší než hlavička),
/// víkend šedě, silnější čára na začátku druhého týdne.
BoxDecoration _dekoraceDne(
  BuildContext context,
  DateTime d,
  int i,
  DateTime dnes,
) {
  final palette = context.palette;
  return BoxDecoration(
    color: _jeDnes(d, dnes)
        ? (context.isDarkMode
              ? const Color(0x144599FE)
              : const Color(0xFFF4F8FF))
        : jeVikend(d)
        ? palette.background
        : null,
    border: Border(
      left: i > 0 && i % 7 == 0
          ? BorderSide(color: palette.hairline2, width: 2)
          : BorderSide(color: palette.hairline),
    ),
  );
}

/// Vodorovná poloha okamžiku [t] na ose dnů (bez levého sloupce) - den
/// podle sloupce, hodina poměrně v něm (0-24 h). Mimo zobrazené dny na
/// kraji.
double _xCasuVOse(List<DateTime> dny, List<double> sirky, DateTime t) {
  double delka(int od, int do_) =>
      sirky.sublist(od, do_).fold(0.0, (soucet, s) => soucet + s);
  final den = DateTime(t.year, t.month, t.day);
  if (den.isBefore(dny.first)) return 0;
  final i = dny.indexWhere((d) => _jeDnes(d, den));
  if (i == -1) return delka(0, dny.length);
  final podil = (t.difference(den).inMinutes / (24 * 60)).clamp(0.0, 1.0);
  return delka(0, i) + sirky[i] * podil;
}

/// Úkon na ose v barvě podle stavu, se štítkem, kde skutečnost s plánem
/// nesedí ([skutecnostUkonu]).
class _Pruh extends ConsumerWidget {
  const _Pruh({
    required this.polozka,
    required this.ukon,
    required this.stav,
    required this.sKodem,
    required this.useknutyZleva,
    required this.useknutyZprava,
    this.stitek,
    this.cip,
    this.srafy = const [],
    this.hranice = const [],
    this.smi = true,
    this.podrobna = true,
    this.naVysku,
  });

  /// Telefon na výšku: posun mřížky a poloha pruhu v ní - název se štítky
  /// drží pohromadě a při posunu zůstává vidět u sloupce zakázek.
  final ({ScrollController posun, double vlevo, double sirka})? naVysku;

  final PolozkaPlanu polozka;
  final UkonPlanu ukon;
  final StavPruhu stav;

  /// Šrafované úseky v pixelech od levého kraje pruhu.
  final List<({double od, double do_, bool predStartem})> srafy;

  /// Hranice plánu v pixelech od levého kraje pruhu - ryska.
  final List<double> hranice;

  /// Podrobná hustota: kód laku a poznámka v pruhu, jinak typ a hodiny.
  final bool podrobna;

  /// Štítek kroku z průběhu opravy - do bubliny.
  final StitekKroku? stitek;

  /// Čip na pruhu (přes plán, nezahájeno, začalo později, po plánu).
  final StitekKroku? cip;

  /// Kód laku se na pruh vejde (a jde o lakovnu - viz build).
  final bool sKodem;

  /// Jen čtení - klepnutím se úkon neotevře k úpravě.
  final bool smi;
  final bool useknutyZleva;
  final bool useknutyZprava;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final barvy = _barvyPruhu(context, stav);
    final mimoPlan = _barvyMimoPlan(context);
    const r = Radius.circular(6);
    final tvar = BorderRadius.horizontal(
      left: useknutyZleva ? Radius.zero : r,
      right: useknutyZprava ? Radius.zero : r,
    );
    final klicCipu = switch ((stav, cip?.text)) {
      (StavPruhu.planovano, final t?) when t.startsWith('nezahájeno') =>
        'plan-nezahajeno-${ukon.id}',
      (StavPruhu.probiha, final t?) when t.startsWith('přes plán') =>
        'plan-pres-plan-${ukon.id}',
      _ => 'plan-cip-${ukon.id}',
    };
    final obsah = switch (naVysku) {
      null => _obsah(context, barvy, klicCipu),
      final p => AnimatedBuilder(
        animation: p.posun,
        builder: (context, _) {
          final zakryto = p.posun.hasClients ? p.posun.offset - p.vlevo : 0.0;
          final odsazeni = math.min(
            math.max(0.0, zakryto),
            math.max(0.0, p.sirka - 32),
          );
          return Padding(
            padding: EdgeInsets.only(left: odsazeni),
            child: _obsahTelefonu(context, barvy, klicCipu, p.sirka - odsazeni),
          );
        },
      ),
    };

    final pruh = Material(
      color: barvy.pozadi,
      shape: RoundedRectangleBorder(
        borderRadius: tvar,
        side: BorderSide(color: barvy.okraj),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('plan-pruh-${polozka.zakazkaId}-${ukon.id}'),
        onTap: smi
            ? () => naplanovatKlempirnu(
                context,
                ref,
                zakazkaId: polozka.zakazkaId,
                spz: polozka.spz,
                plan: polozka.plan,
                ukon: ukon,
                barva: polozka.barva,
                zakazka: polozka.zakazka,
              )
            : null,
        child: Stack(
          children: [
            // Čas mimo plán šrafovaně, pod textem.
            for (final (i, u) in srafy.indexed)
              Positioned(
                key: Key(
                  'plan-sraf-${ukon.id}-${u.predStartem ? 'pred' : 'mimo'}-$i',
                ),
                left: u.od,
                width: u.do_ - u.od,
                top: 0,
                bottom: 0,
                child: CustomPaint(
                  painter: u.predStartem
                      ? _Srafa(barva: mimoPlan.sraf, pozadi: mimoPlan.pozadi)
                      : _Srafa(barva: barvy.sraf),
                ),
              ),
            for (final (i, x) in hranice.indexed)
              Positioned(
                key: Key('plan-hranice-${ukon.id}-$i'),
                left: x - 1,
                width: 2,
                top: 4,
                bottom: 4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: mimoPlan.hranice,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
            Positioned.fill(child: obsah),
          ],
        ),
      ),
    );
    final bublina = switch (stitek) {
      null => null,
      final s =>
        '${s.text[0].toUpperCase()}${s.text.substring(1)}\n'
            'Plán ${denSNazvem(ukon.od)} – ${denSNazvem(ukon.do_)}',
    };
    return bublina == null
        ? pruh
        : Tooltip(
            message: bublina,
            // Kdo jen prohlíží, okno úkonu neotevře - popis klepnutím.
            triggerMode: smi ? null : TooltipTriggerMode.tap,
            child: pruh,
          );
  }

  /// Telefon na výšku: název a za ním hned štítky v krátkém znění, celé jsou
  /// v bublině a v okně úkonu. [sirka] - viditelná šířka pruhu.
  Widget _obsahTelefonu(
    BuildContext context,
    ({Color pozadi, Color okraj, Color text, Color ikona, Color sraf}) barvy,
    String klicCipu,
    double sirka,
  ) {
    if (sirka < 32) return const SizedBox.shrink();
    final hotovo = stav == StavPruhu.hotovo;
    final ikona = _ikona(barvy);
    if (sirka < 64) return Center(child: ikona);
    final poznamka = ukon.poznamka.trim();
    // Na název a štítky - bez okrajů, ikony a mezer.
    final misto = sirka - 46;
    Widget stitek(double podil, Widget child) => Padding(
      padding: const EdgeInsets.only(left: 5),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: misto * podil),
        child: FittedBox(fit: BoxFit.scaleDown, child: child),
      ),
    );
    // Přes text nejde šrafa ani ryska.
    Widget naPodkladu(Widget child) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: barvy.pozadi,
        borderRadius: BorderRadius.circular(3),
      ),
      child: child,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7),
      child: Row(
        children: [
          ikona,
          const SizedBox(width: 2),
          Flexible(
            child: naPodkladu(
              Text(
                poznamka.isEmpty || !podrobna
                    ? ukon.typ.nazev
                    : '${ukon.typ.nazev} · $poznamka',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.metaSmall.copyWith(
                  fontSize: 12.5,
                  color: barvy.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (cip case final c?)
            stitek(
              0.55,
              _CipPruhu(
                key: Key(klicCipu),
                // Do krátkého pruhu se vejde jen vykřičník v barvě štítku.
                text: misto < 110 ? '!' : c.text.split(' · ').first,
                uroven: c.uroven,
              ),
            )
          else if (ukon.aw case final aw? when !podrobna && misto >= 110)
            stitek(
              0.3,
              naPodkladu(
                Text(
                  '${hodinyText(aw / awZaHodinu)} h',
                  key: Key('plan-delka-${ukon.id}'),
                  style: AppTextStyles.metaSmall.copyWith(
                    fontSize: 11,
                    color: context.palette.muted,
                  ),
                ),
              ),
            ),
          if (ukon.aw == null && !hotovo)
            stitek(
              0.3,
              Container(
                key: Key('plan-bez-aw-${ukon.id}'),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: barvy.pozadi,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0x8CC98200)),
                ),
                child: Text(
                  'AW',
                  style: AppTextStyles.metaSmall.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFFC98200),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Fajfka u hotového, plné kolečko u probíhajícího, jinak prázdné.
  Widget _ikona(
    ({Color pozadi, Color okraj, Color text, Color ikona, Color sraf}) barvy,
  ) => stav == StavPruhu.hotovo
      ? Icon(Icons.check_rounded, size: 15, color: barvy.ikona)
      : Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: stav == StavPruhu.probiha ? barvy.ikona : null,
            border: Border.all(color: barvy.ikona, width: 1.5),
          ),
        );

  /// Ikona, název, hodiny a štítky v řádku.
  Widget _obsah(
    BuildContext context,
    ({Color pozadi, Color okraj, Color text, Color ikona, Color sraf}) barvy,
    String klicCipu,
  ) {
    final poznamka = ukon.poznamka.trim();
    final hotovo = stav == StavPruhu.hotovo;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Insets.sm),
      child: Row(
        children: [
          _ikona(barvy),
          const SizedBox(width: Insets.xs),
          // Kód laku jen na lakovně - jinde by překážel názvu úkonu.
          if (polozka.kodLaku case final kod?
              when sKodem && ukon.typ.jeLakovna) ...[
            // Na krátkém pruhu se raději zmenší, než aby přetekl.
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: KodLaku(kod: kod, naPruhu: true),
              ),
            ),
            const SizedBox(width: Insets.sm),
          ],
          // Pod názvem barva pruhu, ať přes něj nejde šrafa.
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: EdgeInsets.only(right: srafy.isEmpty ? 0 : 4),
                color: srafy.isEmpty ? null : barvy.pozadi,
                child: Text(
                  poznamka.isEmpty || !podrobna
                      ? ukon.typ.nazev
                      : '${ukon.typ.nazev} · $poznamka',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.metaSmall.copyWith(
                    fontSize: podrobna ? null : 11.5,
                    color: barvy.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          if (ukon.aw case final aw? when !podrobna) ...[
            const SizedBox(width: Insets.xs),
            Text(
              '${hodinyText(aw / awZaHodinu)} h',
              key: Key('plan-delka-${ukon.id}'),
              style: AppTextStyles.metaSmall.copyWith(
                fontSize: 10.5,
                color: context.isDarkMode
                    ? const Color(0xFF9AA7B5)
                    : const Color(0xFF5B6675),
              ),
            ),
          ],
          if (cip case final c?) ...[
            const SizedBox(width: Insets.xs),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: _CipPruhu(
                  key: Key(klicCipu),
                  text: c.text,
                  uroven: c.uroven,
                ),
              ),
            ),
          ],
          if (ukon.aw == null && !hotovo) ...[
            const SizedBox(width: Insets.xs),
            // Na krátkém pruhu se raději zkrátí.
            Flexible(
              child: Text(
                'doplnit AW',
                key: Key('plan-bez-aw-${ukon.id}'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.metaSmall.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFFC98200),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Čip na pruhu - červeně jen nad 1 den („přes plán +4 dny“, „nezahájeno
/// · 2 dny po plánu“), jantarově nezahájeno do 1 dne, jinak šedě („přes
/// plán +6 h“, „začalo o 1 den později“, „+3 h“). Stejně jako web.
class _CipPruhu extends StatelessWidget {
  const _CipPruhu({super.key, required this.text, required this.uroven});

  final String text;
  final UrovenStitku uroven;

  @override
  Widget build(BuildContext context) {
    final tmavy = context.isDarkMode;
    final (pozadi, barva) = switch (uroven) {
      UrovenStitku.cervena =>
        tmavy
            ? (const Color(0xFF4A1C1C), const Color(0xFFFFB4AB))
            : (const Color(0xFFFDE8E8), const Color(0xFFB42318)),
      UrovenStitku.jantarova =>
        tmavy
            ? (const Color(0xFF4A3A14), const Color(0xFFFFE7BA))
            : (const Color(0xFFFFE7BA), const Color(0xFF6B4300)),
      UrovenStitku.seda =>
        tmavy
            ? (const Color(0xFF26343F), const Color(0xFFC9D3DC))
            : (const Color(0xFFEDF0F3), const Color(0xFF3A4655)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: pozadi,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        maxLines: 1,
        style: AppTextStyles.metaSmall.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: barva,
        ),
      ),
    );
  }
}

/// Oddělovač skupiny řádků - naplánované jindy, bez plánu.
class _NadpisSekce extends StatelessWidget {
  const _NadpisSekce({required this.text, this.posun});

  final String text;

  /// Tablet: při posunu mřížky do strany nadpis zůstává vlevo.
  final ScrollController? posun;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final nadpis = Text(
      text,
      style: AppTextStyles.overline.copyWith(color: palette.muted),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(
        Insets.base,
        Insets.md,
        Insets.base,
        Insets.xs,
      ),
      decoration: BoxDecoration(
        color: palette.background,
        border: Border(bottom: BorderSide(color: palette.hairline)),
      ),
      child: switch (posun) {
        null => nadpis,
        final posun => _Prilepeny(posun: posun, child: nadpis),
      },
    );
  }
}

class _Prazdno extends StatelessWidget {
  const _Prazdno();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      key: const Key('plan-prazdny'),
      padding: const EdgeInsets.all(Insets.xxl),
      child: Column(
        children: [
          Icon(Icons.event_available_outlined, size: 36, color: palette.muted),
          const SizedBox(height: Insets.sm),
          Text(
            'Klempírna pobočky teď nemá žádné zakázky.',
            textAlign: TextAlign.center,
            style: AppTextStyles.cardBody.copyWith(color: palette.text),
          ),
          const SizedBox(height: Insets.xxs),
          Text(
            'V plánu jsou rozdělané zakázky klempířských středisek '
            'a vše, co je v tomto období naplánované.',
            textAlign: TextAlign.center,
            style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
          ),
        ],
      ),
    );
  }
}

class _Chyba extends StatelessWidget {
  const _Chyba({super.key, required this.text, this.onZnovu, this.zobrazeni});

  final String text;

  /// Formátovaná hláška ze služby - místo šedého [text].
  final ZobrazeniChyby? zobrazeni;

  /// Bez něj tlačítko Zkusit znovu chybí (plánovač bez přístupu).
  final VoidCallback? onZnovu;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Insets.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (zobrazeni case final z?)
              HlaskaChyby(z)
            else
              Text(
                text,
                textAlign: TextAlign.center,
                style: AppTextStyles.cardBody.copyWith(color: palette.muted),
              ),
            if (onZnovu != null)
              TextButton(onPressed: onZnovu, child: const Text('Zkusit znovu')),
          ],
        ),
      ),
    );
  }
}

/// Řádky plánu po filtru: jako seznam zakázek ([OrderFilter]) a navíc kód
/// laku a stav plánu. Řádek bez celé zakázky (starší API) filtr zakázek
/// nezahodí.
List<PolozkaPlanu> filtrujPlan(
  List<PolozkaPlanu> polozky, {
  required OrderFilter filtr,
  Set<String> kodLaku = const {},
  Set<StavPlanuFiltr> stavPlanu = const {},
}) => [
  for (final p in polozky)
    if ((p.zakazka == null || filtr.matches(p.zakazka!)) &&
        (kodLaku.isEmpty || kodLaku.contains(p.kodLaku)) &&
        (stavPlanu.isEmpty || stavPlanu.any((s) => s.sedi(p.plan))))
      p,
];

/// Průběh na dílně pod zakázkou: poslední dílenský stav, poznámka (co se
/// právě dělá) a kdy. Klepnutím se zapíše nový - stejné okno jako v detailu.
/// Levý sloupec řádku na telefonu na šířku (Standardní): SPZ mono s kódem laku,
/// „zakázka · zákazník“, dílenský stav a „do 19. 12.“ - oranžově 3 dny
/// před termínem, červeně po něm. Model vozu je v časové ose a v detailu.
class _BunkaTelefonu extends StatelessWidget {
  const _BunkaTelefonu({
    required this.polozka,
    required this.termin,
    required this.barvaTerminu,
    required this.smi,
  });

  final PolozkaPlanu polozka;
  final TerminDokonceni? termin;
  final ({Color text, Color pozadi})? barvaTerminu;
  final bool smi;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final termin = this.termin;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                polozka.spz.isNotEmpty ? polozka.spz : polozka.model,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppFonts.mono,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: palette.text,
                ),
              ),
            ),
            if (polozka.barva case final barva?) ...[
              const SizedBox(width: Insets.xs),
              Tooltip(
                message: barva.popis,
                child: KodLaku(
                  key: Key('plan-barva-${polozka.zakazkaId}'),
                  kod: barva.kod,
                  kratky: true,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '${polozka.zakazkaId} · ${polozka.zakaznik}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.metaSmall.copyWith(
            fontSize: 11,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            if (polozka.zakazka case final zakazka?)
              Flexible(
                child: _StavDilny(zakazka: zakazka, smi: smi, jenZnacka: true),
              ),
            if (termin != null) ...[
              const SizedBox(width: Insets.xs),
              Flexible(
                child: Tooltip(
                  message:
                      'Předpokládaný termín dokončení '
                      '${AppDateFormat.date(termin.termin)}',
                  child: Text(
                    'do ${termin.termin.day}. ${termin.termin.month}.',
                    key: Key('plan-termin-${polozka.zakazkaId}'),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.metaSmall.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: barvaTerminu?.text ?? palette.muted,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _StavDilny extends ConsumerWidget {
  const _StavDilny({
    required this.zakazka,
    this.smi = true,
    this.jenZnacka = false,
    this.tesne = false,
  });

  final ServiceOrder zakazka;

  /// Tablet: jen šířka štítku - termín je hned vedle něj.
  final bool tesne;

  /// Standardní hustota: jen štítek, bez poznámky a času.
  final bool jenZnacka;

  /// Jen čtení - stav ukáže, nový nezapíše.
  final bool smi;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final stav = zakazka.stav;
    final dnes = ref.watch(dnesProvider);
    final kdy = stav?.zadano;
    final cas = kdy == null
        ? null
        : _jeDnes(kdy, dnes)
        ? AppDateFormat.time(kdy)
        : AppDateFormat.dayMonth(kdy);

    return GestureDetector(
      key: Key('plan-stav-${zakazka.id}'),
      onTap: smi ? () => pridatStavZakazce(context, ref, zakazka) : null,
      behavior: HitTestBehavior.opaque,
      // V úzkém sloupci (telefon) se zkracuje štítek i poznámka, čas zůstává.
      child: Row(
        mainAxisSize: tesne ? MainAxisSize.min : MainAxisSize.max,
        children: [
          Flexible(
            child: StitekStavu(
              zakazka: zakazka,
              fontSize: 10.5,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            ),
          ),
          if (stav?.poznamka case final poznamka? when !jenZnacka) ...[
            const SizedBox(width: Insets.xs),
            Flexible(
              child: Text(
                poznamka,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.metaSmall.copyWith(
                  color: palette.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          if (cas != null && !jenZnacka) ...[
            const SizedBox(width: Insets.xs),
            Text(
              cas,
              style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
            ),
          ],
        ],
      ),
    );
  }
}

/// Barva blížícího se (oranžová) a prošlého (červená) termínu dokončení.
/// `null` = termín v pořádku, bez zvýraznění.
({Color text, Color pozadi})? _barvaTerminu(
  BuildContext context,
  StavTerminu? stav,
) {
  final tmava = Theme.of(context).brightness == Brightness.dark;
  return switch (stav) {
    StavTerminu.blizi => (
      text: tmava ? const Color(0xFFE8A93A) : const Color(0xFFB8740A),
      pozadi: tmava ? const Color(0x29E8A93A) : const Color(0xFFFFF1D6),
    ),
    StavTerminu.poTerminu => (
      text: tmava ? const Color(0xFFFF7A7A) : AppColors.danger,
      pozadi: tmava ? const Color(0x1FFF7A7A) : const Color(0x1AEE0405),
    ),
    _ => null,
  };
}

/// Předpokládaný termín dokončení z Heliosu v levém sloupci plánu.
class _TerminVPlanu extends StatelessWidget {
  const _TerminVPlanu({super.key, required this.termin, this.barva});

  final TerminDokonceni termin;
  final ({Color text, Color pozadi})? barva;

  @override
  Widget build(BuildContext context) {
    final kdy = AppDateFormat.dayMonth(termin.termin);
    final zbyva = termin.zbyva;
    final text = switch (termin.stav) {
      StavTerminu.poTerminu => 'Po termínu · $kdy',
      StavTerminu.blizi =>
        'Dokončení $kdy · ${zbyva == 0
            ? 'dnes'
            : zbyva == 1
            ? 'zítra'
            : 'za $zbyva dny'}',
      StavTerminu.vPoradku => 'Dokončení $kdy',
    };
    final styl = AppTextStyles.metaSmall.copyWith(fontSize: 11);
    final barva = this.barva;
    return Tooltip(
      message:
          'Předpokládaný termín dokončení ${AppDateFormat.date(termin.termin)}',
      child: barva == null
          ? Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: styl.copyWith(color: context.palette.muted),
            )
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: barva.pozadi,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: styl.copyWith(
                  color: barva.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
    );
  }
}

/// Hledání v plánu (SPZ, VIN, zakázka, zákazník). Text drží
/// [planFiltrProvider] - po Zrušit filtry se pole vyprázdní samo.
class _HledaniPlanu extends ConsumerStatefulWidget {
  const _HledaniPlanu({this.vyska, this.autofocus = false});

  /// Telefon: 40 px, zaoblení 12. Bez výšky výchozí pole.
  final double? vyska;
  final bool autofocus;

  @override
  ConsumerState<_HledaniPlanu> createState() => _HledaniPlanuState();
}

class _HledaniPlanuState extends ConsumerState<_HledaniPlanu> {
  late final _hledani = TextEditingController(
    text: ref.read(planFiltrProvider).query,
  );

  @override
  void dispose() {
    _hledani.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    ref.listen(planFiltrProvider.select((f) => f.query), (_, query) {
      if (_hledani.text != query) _hledani.text = query;
    });
    final vyska = widget.vyska;
    final zaobleni = vyska == null ? Radii.input : 12.0;
    final okraj = OutlineInputBorder(
      borderRadius: BorderRadius.circular(zaobleni),
      borderSide: BorderSide(color: palette.hairline2),
    );
    final pole = TextField(
      key: const Key('plan-hledani'),
      controller: _hledani,
      autofocus: widget.autofocus,
      onChanged: (text) => ref
          .read(planFiltrProvider.notifier)
          .update((f) => f.copyWith(query: text)),
      textAlignVertical: TextAlignVertical.center,
      decoration: InputDecoration(
        isDense: true,
        prefixIcon: const Icon(Icons.search_rounded),
        hintText: 'SPZ, VIN, zakázka, zákazník…',
        filled: true,
        fillColor: palette.card,
        contentPadding: vyska == null
            ? null
            : const EdgeInsets.symmetric(horizontal: 12),
        border: okraj,
        enabledBorder: okraj,
      ),
    );
    return vyska == null ? pole : SizedBox(height: vyska, child: pole);
  }
}

/// Výběry filtrů plánu - stejné jako lišta seznamu zakázek, navíc kód laku
/// a stav plánu. Nabídka jen z hodnot, které v plánu jsou. [vZalomeni] - pod sebou se zalomením (spodní list
/// na telefonu), jinak v řádku, který se posouvá do strany.
class _VyberyPlanu extends ConsumerWidget {
  const _VyberyPlanu({required this.polozky, this.vZalomeni = false});

  final List<PolozkaPlanu> polozky;
  final bool vZalomeni;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filtr = ref.watch(planFiltrProvider);
    final kodLaku = ref.watch(planKodLakuProvider);
    final stavPlanu = ref.watch(planStavPlanuProvider);
    void zmen(OrderFilter Function(OrderFilter f) zmena) =>
        ref.read(planFiltrProvider.notifier).update(zmena);

    final zakazky = [for (final p in polozky) ?p.zakazka];
    Map<K, String> serad<K>(Map<K, String> m) => Map.fromEntries(
      m.entries.toList()..sort((a, b) => a.value.compareTo(b.value)),
    );
    final utvary = serad({
      for (final z in zakazky)
        if (z.department case final u?) u.code: u.code,
    });
    final poradace = serad({
      for (final z in zakazky)
        if (z.poradac case final p?) p.kod: p.nazev,
    });
    final helios = serad({
      for (final s in zakazky.map((z) => z.heliosStatus).nonNulls) s: s,
    });
    final stavy = serad({
      for (final z in zakazky)
        if (z.stav case final s? when s.kod != null) s.kod!: s.nazev,
    });
    final lide = serad({
      for (final m in zakazky.map((z) => z.mechanicName).nonNulls) m: m,
    });
    final zpracovatele = <int, String>{
      ...volbyZpracovatele,
      ...serad({
        for (final z in zakazky)
          if (z.zpracovatel case final k?) k.id: k.jmeno,
      }),
    };
    final kody = serad({
      for (final k in polozky.map((p) => p.kodLaku).nonNulls) k: k,
    });
    final aktivni =
        filtr.isActive || kodLaku.isNotEmpty || stavPlanu.isNotEmpty;

    final vybery = <Widget>[
      FiltrVyberVice<String>(
        popisek: 'Útvar',
        hodnoty: filtr.departmentCodes,
        moznosti: utvary,
        onZmena: (v) => zmen((f) => f.copyWith(departmentCodes: v)),
      ),
      FiltrVyberVice<String>(
        popisek: 'Pořadač',
        hodnoty: filtr.poradacKody,
        moznosti: poradace,
        onZmena: (v) => zmen((f) => f.copyWith(poradacKody: v)),
      ),
      FiltrVyberVice<String>(
        popisek: 'Stav Helios',
        hodnoty: filtr.heliosStavy,
        moznosti: helios,
        onZmena: (v) => zmen((f) => f.copyWith(heliosStavy: v)),
      ),
      FiltrVyberVice<String>(
        key: const Key('plan-filtr-stav'),
        popisek: 'Stav dílna',
        hodnoty: filtr.statusCodes,
        moznosti: moznostiStavu(stavy),
        onZmena: (v) => zmen((f) => f.copyWith(statusCodes: v)),
      ),
      FiltrVyberVice<String>(
        popisek: 'Zodpovídá',
        hodnoty: filtr.mechanicNames,
        moznosti: moznostiZodpovida(lide.keys),
        onZmena: (v) => zmen((f) => f.copyWith(mechanicNames: v)),
      ),
      FiltrVyberVice<String>(
        key: const Key('plan-filtr-skupina'),
        popisek: 'Skupina',
        hodnoty: filtr.skupinyKody,
        moznosti: moznostiSkupin(
          ref.watch(nabidkaSkupinProvider).valueOrNull ?? const [],
          zakazky,
          filtr.skupinyKody,
        ),
        onZmena: (v) => zmen((f) => f.copyWith(skupinyKody: v)),
      ),
      FiltrVyberVice<int>(
        popisek: 'Zpracovává',
        hodnoty: filtr.zpracovatelIds,
        moznosti: zpracovatele,
        onZmena: (v) => zmen((f) => f.copyWith(zpracovatelIds: v)),
      ),
      FiltrVyberVice<String>(
        key: const Key('plan-filtr-kod'),
        popisek: 'Kód laku',
        hodnoty: kodLaku,
        moznosti: kody,
        onZmena: (v) => ref.read(planKodLakuProvider.notifier).state = v,
      ),
      FiltrVyberVice<StavPlanuFiltr>(
        key: const Key('plan-filtr-stav-planu'),
        popisek: 'Stav plánu',
        hodnoty: stavPlanu,
        moznosti: {for (final s in StavPlanuFiltr.values) s: s.label},
        onZmena: (v) => ref.read(planStavPlanuProvider.notifier).state = v,
      ),
      if (aktivni)
        TextButton(
          key: const Key('plan-zrusit-filtry'),
          onPressed: () {
            final filtr = ref.read(planFiltrProvider.notifier);
            filtr.state = OrderFilter(mujEmail: filtr.state.mujEmail);
            ref.read(planKodLakuProvider.notifier).state = const {};
            ref.read(planStavPlanuProvider.notifier).state = const {};
          },
          child: const Text('Zrušit filtry'),
        ),
    ];

    if (vZalomeni) {
      return Wrap(
        spacing: Insets.sm,
        runSpacing: Insets.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: vybery,
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: Insets.xxl,
        vertical: Insets.base,
      ),
      child: Row(
        children: [
          for (final (i, v) in vybery.indexed) ...[
            if (i > 0) const SizedBox(width: Insets.sm),
            v,
          ],
        ],
      ),
    );
  }
}

/// Počet zapnutých filtrů (bez hledání - to je vidět v poli).
int _pocetFiltru(WidgetRef ref) {
  final filtr = ref.watch(planFiltrProvider);
  return filtr.activeCount -
      (filtr.query.trim().isNotEmpty ? 1 : 0) +
      (ref.watch(planKodLakuProvider).isNotEmpty ? 1 : 0) +
      (ref.watch(planStavPlanuProvider).isNotEmpty ? 1 : 0);
}

String _pocetZakazek(int pocet) => switch (pocet) {
  1 => '1 zakázka',
  2 || 3 || 4 => '$pocet zakázky',
  _ => '$pocet zakázek',
};

/// Spodní list s výběry filtrů (telefon).
Future<void> _otevritFiltry(BuildContext context, List<PolozkaPlanu> polozky) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.palette.card,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        key: const Key('plan-filtry-list'),
        padding: const EdgeInsets.fromLTRB(Insets.xl, 0, Insets.xl, Insets.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Filtry',
              style: AppTextStyles.sectionTitle.copyWith(
                fontWeight: FontWeight.w700,
                color: context.palette.text,
              ),
            ),
            const SizedBox(height: Insets.base),
            _VyberyPlanu(polozky: polozky, vZalomeni: true),
            const SizedBox(height: Insets.xl),
            Consumer(
              builder: (context, ref, _) => FilledButton(
                key: const Key('plan-filtry-hotovo'),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'Hotovo · ${_pocetZakazek(filtrujPlan(polozky, filtr: ref.watch(planFiltrProvider), kodLaku: ref.watch(planKodLakuProvider), stavPlanu: ref.watch(planStavPlanuProvider)).length)}',
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Odznak s počtem vpravo nahoře (Filtry na telefonu).
class _SOdznakem extends StatelessWidget {
  const _SOdznakem({required this.pocet, required this.child});

  final int pocet;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (pocet == 0) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          right: -4,
          top: -4,
          child: IgnorePointer(
            child: Container(
              key: const Key('plan-filtry-pocet'),
              constraints: const BoxConstraints(minWidth: 18),
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF1F6FD1),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: context.palette.card, width: 1.5),
              ),
              child: Text(
                '$pocet',
                style: const TextStyle(
                  fontFamily: AppFonts.sans,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Hlavička plánovače na telefonu na šířku (návrh 15. 12. 2026) - jeden
/// řádek 56 px:
/// pobočka jako nabídka, ovládání uprostřed (posune se, když se nevejde),
/// vpravo ikony Hledat, Filtry a Kapacita; hledání se rozbalí přes celou
/// hlavičku. Nastavení a Admin jsou v liště vlevo ([RamPlanovace]).
class _OvladaniTelefonu extends ConsumerStatefulWidget {
  const _OvladaniTelefonu({
    required this.dny,
    required this.pobocky,
    required this.pobocka,
    required this.polozky,
    required this.onBack,
    required this.onPosun,
  });

  final List<DateTime> dny;
  final List<PobockaPlanu>? pobocky;
  final String? pobocka;
  final List<PolozkaPlanu> polozky;
  final VoidCallback onBack;
  final ValueChanged<int> onPosun;

  @override
  ConsumerState<_OvladaniTelefonu> createState() => _OvladaniTelefonuState();
}

class _OvladaniTelefonuState extends ConsumerState<_OvladaniTelefonu> {
  /// Hledání rozbalené přes hlavičku.
  var _hledani = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tydnu = ref.watch(planTydnuProvider);
    final pobocka = widget.pobocka;
    final pobocky = widget.pobocky;
    const velikostIkony = BoxConstraints.tightFor(width: 34, height: 40);

    Widget ikona({
      required Key key,
      required String tooltip,
      required IconData icon,
      required VoidCallback onPressed,
    }) => IconButton(
      key: key,
      tooltip: tooltip,
      constraints: velikostIkony,
      padding: EdgeInsets.zero,
      iconSize: 22,
      color: palette.text,
      onPressed: onPressed,
      icon: Icon(icon),
    );

    final ikony = [
      // Kapacitu dílen upravuje jen mistr a vedoucí, nastavuje admin.
      if (pobocka != null && ref.watch(smiKapacituProvider(pobocka)))
        ikona(
          key: const Key('plan-kapacita'),
          tooltip: 'Lidé a kapacity',
          icon: Icons.groups_outlined,
          onPressed: () => _otevriKapacitu(context, pobocka, pobocky),
        ),
    ];
    final zpet = IconButton(
      key: const Key('plan-zpet-do-zakazek'),
      tooltip: 'Zpět',
      constraints: const BoxConstraints.tightFor(width: 40, height: 40),
      padding: EdgeInsets.zero,
      onPressed: widget.onBack,
      icon: const Icon(Icons.arrow_back_rounded),
    );
    final pocetFiltru = _pocetFiltru(ref);
    void filtry() => _otevritFiltry(context, widget.polozky);

    const vyskaTlacitka = 34.0;
    final rozsah = _Segmenty<int>(
      key: const Key('plan-rozsah'),
      vyska: vyskaTlacitka,
      volby: const [(1, 'Týden', null), (2, '14 dní', null)],
      vybrana: tydnu,
      onVyber: (v) => ref.read(planTydnuProvider.notifier).state = v,
    );
    final hustoty = _Segmenty<HustotaPlanu>(
      key: const Key('plan-hustota'),
      vyska: vyskaTlacitka,
      volby: [for (final h in HustotaPlanu.values) (h, h.zkratka, h.popisek)],
      vybrana: aktualniHustota(context, ref),
      onVyber: (v) => ref.read(planHustotaProvider.notifier).state = v,
    );
    final tvarTlacitka = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
    );
    final dnes = SizedBox(
      height: vyskaTlacitka,
      child: OutlinedButton(
        key: const Key('plan-dnes'),
        style: OutlinedButton.styleFrom(
          shape: tvarTlacitka,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(0, vyskaTlacitka),
        ),
        onPressed: () => _naDnesek(ref),
        child: const Text('Dnes'),
      ),
    );
    Widget sipka(Key key, String tooltip, IconData icon, int smer) =>
        IconButton.outlined(
          key: key,
          tooltip: tooltip,
          constraints: const BoxConstraints.tightFor(
            width: vyskaTlacitka,
            height: vyskaTlacitka,
          ),
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(shape: tvarTlacitka),
          onPressed: () => widget.onPosun(smer * tydnu),
          icon: Icon(icon),
        );
    final obdobi = Text(
      kratkeObdobiPlanu(widget.dny.first, widget.dny.last),
      key: const Key('plan-obdobi-text'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: AppTextStyles.cardBody.copyWith(
        fontWeight: FontWeight.w700,
        color: palette.text,
      ),
    );
    final viceVoleb = pobocky != null && pobocky.length > 1;
    final okraj = BoxDecoration(
      color: palette.card,
      border: Border(bottom: BorderSide(color: palette.hairline)),
    );

    final hledaniAktivni = ref.watch(
      planFiltrProvider.select((f) => f.query.trim().isNotEmpty),
    );
    return Container(
      height: 57,
      padding: const EdgeInsets.symmetric(horizontal: Insets.sm),
      decoration: okraj,
      child: _hledani
          ? Row(
              children: [
                const Expanded(
                  child: _HledaniPlanu(vyska: 40, autofocus: true),
                ),
                IconButton(
                  key: const Key('plan-hledat-zavrit'),
                  tooltip: 'Zavřít hledání',
                  onPressed: () => setState(() => _hledani = false),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            )
          : Row(
              children: [
                zpet,
                const SizedBox(width: Insets.xxs),
                SizedBox(
                  width: 100,
                  child: Text(
                    'Plán klempírny\na lakovny',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.cardBody.copyWith(
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                ),
                if (viceVoleb) ...[
                  const SizedBox(width: Insets.sm),
                  _PobockaVNabidce(pobocky: pobocky, pobocka: pobocka),
                ],
                const SizedBox(width: Insets.sm),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        // Posun po týdnech první - na užším telefonu
                        // se přepínače odsunou do strany, ne období.
                        dnes,
                        const SizedBox(width: Insets.xs),
                        sipka(
                          const Key('plan-zpet'),
                          'Předchozí',
                          Icons.chevron_left_rounded,
                          -1,
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Insets.xs,
                          ),
                          child: obdobi,
                        ),
                        sipka(
                          const Key('plan-dal'),
                          'Další',
                          Icons.chevron_right_rounded,
                          1,
                        ),
                        const SizedBox(width: Insets.sm),
                        rozsah,
                        const SizedBox(width: Insets.xs),
                        hustoty,
                      ],
                    ),
                  ),
                ),
                Container(
                  width: 1,
                  height: 24,
                  margin: const EdgeInsets.symmetric(horizontal: Insets.xs),
                  color: palette.hairline2,
                ),
                _SOdznakem(
                  pocet: hledaniAktivni ? 1 : 0,
                  child: ikona(
                    key: const Key('plan-hledat'),
                    tooltip: 'Hledat',
                    icon: Icons.search_rounded,
                    onPressed: () => setState(() => _hledani = true),
                  ),
                ),
                _SOdznakem(
                  pocet: pocetFiltru,
                  child: ikona(
                    key: const Key('plan-filtry'),
                    tooltip: 'Filtry',
                    icon: Icons.tune_rounded,
                    onPressed: filtry,
                  ),
                ),
                ...ikony,
              ],
            ),
    );
  }
}

/// Přepínač z několika voleb (Týden / 14 dní, K / S / P) na telefonu na
/// šířku - nižší a užší než [SegmentedButton], ať se hlavička vejde.
class _Segmenty<T> extends StatelessWidget {
  const _Segmenty({
    super.key,
    required this.volby,
    required this.vybrana,
    required this.onVyber,
    required this.vyska,
  });

  /// Hodnota, popisek a bublina.
  final List<(T, String, String?)> volby;
  final T vybrana;
  final ValueChanged<T> onVyber;
  final double vyska;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tmava = context.isDarkMode;
    Widget volba((T, String, String?) v) {
      final (hodnota, popisek, bublina) = v;
      final vybrano = hodnota == vybrana;
      Widget obsah = Material(
        color: vybrano
            ? (tmava ? const Color(0x3D4599FE) : const Color(0xFFDCE7FA))
            : Colors.transparent,
        child: InkWell(
          onTap: vybrano ? null : () => onVyber(hodnota),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9),
            child: Center(
              child: Text(
                popisek,
                maxLines: 1,
                style: AppTextStyles.chip.copyWith(
                  fontSize: 13,
                  fontWeight: vybrano ? FontWeight.w700 : FontWeight.w600,
                  color: vybrano && !tmava
                      ? const Color(0xFF0E2D5C)
                      : palette.text,
                ),
              ),
            ),
          ),
        ),
      );
      if (bublina != null) obsah = Tooltip(message: bublina, child: obsah);
      return obsah;
    }

    return Container(
      height: vyska,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        border: Border.all(color: palette.hairline2),
        borderRadius: BorderRadius.circular(vyska / 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, v) in volby.indexed) ...[
            if (i > 0) Container(width: 1, color: palette.hairline2),
            volba(v),
          ],
        ],
      ),
    );
  }
}

/// Pobočka jako tlačítko s nabídkou („Nupaky ▾“) - telefon. Na šířku modrý
/// čip, na výšku ([vRamecku]) jako ostatní tlačítka nad mřížkou.
class _PobockaVNabidce extends ConsumerWidget {
  const _PobockaVNabidce({
    required this.pobocky,
    required this.pobocka,
    this.vRamecku = false,
  });

  final bool vRamecku;
  final List<PobockaPlanu> pobocky;
  final String? pobocka;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final barva = context.isDarkMode || vRamecku
        ? palette.text
        : const Color(0xFF174F96);
    final nazev =
        pobocky.where((p) => p.kod == pobocka).firstOrNull?.nazev ??
        pobocka ??
        '';
    return PopupMenuButton<String>(
      key: const Key('plan-pobocka-vyber'),
      tooltip: 'Pobočka',
      position: PopupMenuPosition.under,
      onSelected: (kod) => ref.read(planPobockaProvider.notifier).state = kod,
      itemBuilder: (context) => [
        for (final p in pobocky)
          CheckedPopupMenuItem<String>(
            key: Key('plan-pobocka-${p.kod}'),
            value: p.kod,
            checked: p.kod == pobocka,
            child: Text(p.nazev),
          ),
      ],
      child: Container(
        height: vRamecku ? 44 : 34,
        padding: const EdgeInsets.only(left: 12, right: 6),
        decoration: vRamecku
            ? BoxDecoration(
                color: palette.card,
                border: Border.all(color: palette.hairline2),
                borderRadius: BorderRadius.circular(12),
              )
            : BoxDecoration(
                color: const Color(0xFFEEF5FE),
                border: Border.all(color: const Color(0xFFC9DCF5)),
                borderRadius: BorderRadius.circular(Radii.chip),
              ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: vRamecku ? 72 : 110),
              child: Text(
                nazev,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.chip.copyWith(fontSize: 13, color: barva),
              ),
            ),
            Icon(Icons.arrow_drop_down_rounded, size: 20, color: barva),
          ],
        ),
      ),
    );
  }
}

/// „VIN G980042 · Zodpovídá: Jan Dvořák", nebo `null`, když není ani
/// jedno. VIN krátký (posledních 7 znaků, jak ho BMW používá) - celý by
/// v úzkém sloupci jméno vytlačil; celý je v detailu zakázky.
String? _vozARuce(ServiceOrder zakazka) {
  final vin = zakazka.vin;
  final casti = [
    if (vin.isNotEmpty)
      'VIN ${vin.length > 7 ? vin.substring(vin.length - 7) : vin}',
    if (zakazka.mechanicName case final kdo? when kdo.isNotEmpty)
      'Zodpovídá: $kdo',
  ];
  return casti.isEmpty ? null : casti.join(' · ');
}
