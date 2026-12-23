import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formats.dart';
import '../../../core/widgets/stranka_webu.dart';
import '../../orders/presentation/controllers/orders_providers.dart';
import '../domain/reporty.dart';
import 'reporty_providers.dart';

const _tucne = TextStyle(fontWeight: FontWeight.w700);

/// Reporty pro vedoucí (záložka Reporty) - vypadá stejně jako stránka
/// Reporty na webu (`ReportyStranka.tsx`). Doby dílenských stavů za období,
/// klepnutím na stav jednotlivé zakázky. Vidí admin a vedoucí, kterým admin
/// povolil Reporty u pořadače.
class ReportyScreen extends ConsumerWidget {
  const ReportyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final smi = ref.watch(mojePravaProvider).valueOrNull?.vidiReporty ?? true;
    if (!smi) {
      return ColoredBox(
        color: context.palette.background,
        child: const Center(
          child: PrazdnoStranky(
            ikona: Icons.lock_outline,
            nadpis: 'Reporty vidí vedoucí',
            text: 'Přístup k reportům vám u pořadače nastaví admin.',
          ),
        ),
      );
    }

    final dotaz = ref.watch(dotazReportuProvider);
    final report = ref.watch(dobyStavuProvider(dotaz));
    final r = report.valueOrNull;
    void zmen(DotazReportu novy) =>
        ref.read(dotazReportuProvider.notifier).state = novy;

    return StrankaWebu(
      klicPosunu: const Key('reporty'),
      onObnovit: () => ref.refresh(dobyStavuProvider(dotaz).future),
      hlavicka: HlavickaStranky(
        nadpis: 'Reporty',
        popis:
            'Doby dílenských stavů · '
            '${r == null ? 'načítám…' : '${AppDateFormat.date(r.od)} – ${AppDateFormat.date(r.do_)}'}',
        ovladani: OvladaniStranky(
          volba: PilulkyVolby<int>(
            key: const Key('reporty-obdobi'),
            volby: [for (final o in obdobiReportu) (o.dni, o.popisek)],
            vybrana: dotaz.rychlaVolba(),
            onVyber: (dni) =>
                zmen(DotazReportu.poslednich(dni, poradac: dotaz.poradac)),
          ),
          onObnovit: report.isLoading
              ? null
              : () => ref.invalidate(dobyStavuProvider(dotaz)),
        ),
      ),
      children: [
        _Filtr(dotaz: dotaz, onZmena: zmen),
        _KartaDobStavu(dotaz: dotaz, report: report),
      ],
    );
  }
}

/// Vlastní období od–do a pořadač.
class _Filtr extends ConsumerStatefulWidget {
  const _Filtr({required this.dotaz, required this.onZmena});

  final DotazReportu dotaz;
  final ValueChanged<DotazReportu> onZmena;

  @override
  ConsumerState<_Filtr> createState() => _FiltrState();
}

class _FiltrState extends ConsumerState<_Filtr> {
  /// Pořadače z poslední odpovědi - při načítání jiného období výběr
  /// nesmí zmizet a poskočit s ním celá stránka.
  List<({String kod, String nazev})> _poradace = const [];

  @override
  Widget build(BuildContext context) {
    final dotaz = widget.dotaz;
    _poradace =
        ref.watch(dobyStavuProvider(dotaz)).valueOrNull?.poradace ?? _poradace;
    final ted = DateTime.now();
    final dnes = DateTime(ted.year, ted.month, ted.day);
    return MrizkaFiltru(
      children: [
        PoleFiltru(
          popisek: 'Od',
          child: PoleData(
            key: const Key('reporty-od'),
            hodnota: dotaz.od,
            od: DateTime(2026),
            do_: dotaz.do_,
            onZmena: (den) => widget.onZmena(dotaz.copyWith(od: den)),
          ),
        ),
        PoleFiltru(
          popisek: 'Do',
          child: PoleData(
            key: const Key('reporty-do'),
            hodnota: dotaz.do_,
            od: dotaz.od,
            do_: dnes,
            onZmena: (den) => widget.onZmena(dotaz.copyWith(do_: den)),
          ),
        ),
        if (_poradace.length > 1)
          PoleFiltru(
            popisek: 'Pořadač',
            child: PoleVyberu<String?>(
              key: const Key('reporty-poradac'),
              hodnota: dotaz.poradac,
              volby: [
                (null, 'Všechny'),
                for (final p in _poradace) (p.kod, p.nazev),
              ],
              onZmena: (kod) =>
                  widget.onZmena(dotaz.copyWith(poradac: () => kod)),
            ),
          ),
      ],
    );
  }
}

const _sloupceStavu = [
  SloupecTabulky('Stav', min: 96, podil: 143),
  SloupecTabulky('Počet', min: 60, podil: 1, vpravo: true),
  SloupecTabulky('Průměr', min: 160, podil: 91),
  SloupecTabulky('Medián', min: 90, podil: 41, vpravo: true),
  SloupecTabulky('Nejkratší', min: 88, podil: 22, vpravo: true),
  SloupecTabulky('Nejdelší', min: 88, podil: 14, vpravo: true),
  SloupecTabulky('Probíhá', min: 72, podil: 27, vpravo: true),
];

class _KartaDobStavu extends StatelessWidget {
  const _KartaDobStavu({required this.dotaz, required this.report});

  final DotazReportu dotaz;
  final AsyncValue<ReportDobStavu> report;

  @override
  Widget build(BuildContext context) {
    return KartaStranky(
      nadpis: 'Doby stavů',
      popis:
          'Od zahájení stavu do zahájení dalšího stavu na zakázce (bez '
          'dalšího do Dokončit). Kalendářní čas včetně nocí a víkendů, '
          'zrušené stavy se nepočítají. Stavy zahájené v období, jen ty, '
          'které má pořadač zakázky teď v nabídce. Klepnutím na řádek '
          'uvidíte zakázky.',
      child: report.when(
        skipLoadingOnReload: true,
        loading: () => const NacitaniStranky('Počítám doby stavů…'),
        error: (chyba, _) =>
            ChybaStranky(chyba, nahradni: 'Report se nepodařilo načíst.'),
        data: (r) => r.stavy.isEmpty
            ? Text(
                'V tomto období nebyl zahájený žádný stav.',
                style: malyText(context),
              )
            : TabulkaStranky(
                sloupce: _sloupceStavu,
                radky: [
                  for (final s in r.stavy)
                    RadekTabulky(
                      key: Key('report-stav-${s.kod}'),
                      onTap: () => ukazOkno<void>(
                        context,
                        (_) => OknoVyskytu(dotaz: dotaz, stav: s),
                      ),
                      bunky: [
                        Text(s.nazev, style: _tucne),
                        Text('${s.pocet}'),
                        _Prumer(minut: s.prumer, nejvic: r.maxPrumer),
                        NezalomenyText(formatDoby(s.median)),
                        NezalomenyText(formatDoby(s.min)),
                        NezalomenyText(formatDoby(s.max)),
                        Text(s.probiha > 0 ? '${s.probiha}' : '–'),
                      ],
                    ),
                ],
              ),
      ),
    );
  }
}

/// Průměr a pod ním pruh vůči nejdelšímu průměru.
class _Prumer extends StatelessWidget {
  const _Prumer({required this.minut, required this.nejvic});

  final int? minut;
  final int nejvic;

  @override
  Widget build(BuildContext context) {
    final minut = this.minut ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NezalomenyText(formatDoby(this.minut)),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: ColoredBox(
            color: context.palette.hairline,
            child: SizedBox(
              height: 6,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: minut <= 0 || nejvic <= 0
                    ? 0
                    : (minut / nejvic).clamp(0.02, 1.0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

const _sloupceVyskytu = [
  SloupecTabulky('Zakázka', min: 130, podil: 153),
  SloupecTabulky('Zahájeno', min: 146, podil: 42),
  SloupecTabulky('Skončeno', min: 146, podil: 42),
  SloupecTabulky('Doba', min: 96, podil: 17, vpravo: true),
];

/// Jednotlivé zakázky se stavem - nejdelší nahoře, běžící na konci.
/// Klepnutím na SPZ detail zakázky; po návratu je okno pořád otevřené.
class OknoVyskytu extends ConsumerWidget {
  const OknoVyskytu({super.key, required this.dotaz, required this.stav});

  final DotazReportu dotaz;
  final DobaStavu stav;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vyskyty = ref.watch(
      vyskytyStavuProvider((dotaz: dotaz, stav: stav.kod)),
    );
    return OknoStranky(
      nadpis: stav.nazev,
      podnadpis:
          'Průměr ${formatDoby(stav.prumer)} · medián '
          '${formatDoby(stav.median)} · ${stav.pocet}× skončeno'
          '${stav.probiha > 0 ? ', ${stav.probiha}× probíhá' : ''}',
      sirka: 820,
      child: vyskyty.when(
        loading: () => const NacitaniStranky('Načítám zakázky…'),
        error: (chyba, _) =>
            ChybaStranky(chyba, nahradni: 'Zakázky se nepodařilo načíst.'),
        data: (r) => r.vyskyty.isEmpty
            ? Text('Žádné zakázky.', style: malyText(context))
            : TabulkaStranky(
                sloupce: _sloupceVyskytu,
                radky: [
                  for (final v in r.vyskyty)
                    RadekTabulky(bunky: _bunky(context, v)),
                ],
              ),
      ),
    );
  }

  List<Widget> _bunky(BuildContext context, VyskytStavu v) => [
    DvaRadky(
      OdkazTabulky(
        v.spz ?? v.zakazka,
        onTap: () => context.push(AppRoutes.orderDetail(v.zakazka)),
      ),
      [if (v.spz != null) v.zakazka, ?v.model].join(' · '),
    ),
    NezalomenyText(AppDateFormat.dateTime(v.zahajeno)),
    if (v.skonceno case final skonceno?)
      DvaRadky(
        NezalomenyText(AppDateFormat.dateTime(skonceno)),
        v.konec == KonecStavu.dokonceno
            ? 'Dokončeno'
            : '→ ${v.dalsi ?? 'další stav'}',
      )
    else
      Text(
        'probíhá',
        style: TextStyle(
          color: BarvyWebu.of(context).oranzova,
          fontWeight: FontWeight.w600,
        ),
      ),
    NezalomenyText(formatDoby(v.minut), style: _tucne),
  ];
}
