import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/dimens.dart';
import '../../../core/utils/date_formats.dart';
import '../../orders/domain/repositories/service_order_repository.dart';
import '../../orders/presentation/controllers/orders_providers.dart';
import '../domain/reporty.dart';
import 'reporty_providers.dart';

/// Od jaké šířky je obsah zúžený na střed - na tabletu by řádky byly
/// zbytečně dlouhé.
const _maxSirka = 900.0;

/// Barva stavu, který pořád běží - jako „probíhá" na webu.
Color _barvaProbiha(BuildContext context) =>
    context.isDarkMode ? const Color(0xFFE8A93A) : const Color(0xFFB8740A);

/// Reporty pro vedoucí (záložka Reporty) - stejné jako stránka Reporty na
/// webu. Doby dílenských stavů za období, klepnutím na stav jednotlivé
/// zakázky. Vidí admin a vedoucí, kterým admin povolil Reporty u pořadače.
class ReportyScreen extends ConsumerWidget {
  const ReportyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final dotaz = ref.watch(dotazReportuProvider);
    final report = ref.watch(dobyStavuProvider(dotaz));
    final smi = ref.watch(mojePravaProvider).valueOrNull?.vidiReporty ?? true;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        title: Text(
          'Reporty',
          style: AppTextStyles.sectionTitle.copyWith(color: palette.text),
        ),
      ),
      body: !smi
          ? const _BezPrava()
          : RefreshIndicator.adaptive(
              onRefresh: () => ref.refresh(dobyStavuProvider(dotaz).future),
              child: ListView(
                key: const Key('reporty'),
                padding: const EdgeInsets.fromLTRB(
                  Insets.lg,
                  Insets.sm,
                  Insets.lg,
                  Insets.giant,
                ),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: _maxSirka),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Filtr(
                            dotaz: dotaz,
                            poradace: report.valueOrNull?.poradace ?? const [],
                          ),
                          const SizedBox(height: Insets.base),
                          _KartaDobStavu(dotaz: dotaz, report: report),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _BezPrava extends StatelessWidget {
  const _BezPrava();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Insets.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline, size: 40, color: palette.muted),
            const SizedBox(height: Insets.md),
            Text(
              'Reporty vidí vedoucí',
              style: AppTextStyles.cardBody.copyWith(
                color: palette.text,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: Insets.xs),
            Text(
              'Přístup k reportům vám u pořadače nastaví admin.',
              textAlign: TextAlign.center,
              style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Období (rychlá volba nebo vlastní od–do) a pořadač.
class _Filtr extends ConsumerWidget {
  const _Filtr({required this.dotaz, required this.poradace});

  final DotazReportu dotaz;
  final List<({String kod, String nazev})> poradace;

  void _zmen(WidgetRef ref, DotazReportu novy) =>
      ref.read(dotazReportuProvider.notifier).state = novy;

  Future<void> _vlastni(BuildContext context, WidgetRef ref) async {
    final dnes = DateTime.now();
    final vybrane = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2026),
      lastDate: DateTime(dnes.year, dnes.month, dnes.day),
      initialDateRange: DateTimeRange(start: dotaz.od, end: dotaz.do_),
      helpText: 'Období reportu',
      saveText: 'Použít',
    );
    if (vybrane == null) return;
    _zmen(ref, dotaz.copyWith(od: vybrane.start, do_: vybrane.end));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final rychla = dotaz.rychlaVolba();
    final popisObdobi =
        '${AppDateFormat.date(dotaz.od)} – ${AppDateFormat.date(dotaz.do_)}';
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Insets.lg,
      runSpacing: Insets.sm,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Insets.sm,
          runSpacing: Insets.xs,
          children: [
            SegmentedButton<int>(
              key: const Key('reporty-obdobi'),
              showSelectedIcon: false,
              emptySelectionAllowed: true,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                for (final o in obdobiReportu)
                  ButtonSegment(value: o.dni, label: Text(o.popisek)),
              ],
              selected: {?rychla},
              onSelectionChanged: (v) {
                if (v.isEmpty) return;
                _zmen(
                  ref,
                  DotazReportu.poslednich(v.first, poradac: dotaz.poradac),
                );
              },
            ),
            TextButton.icon(
              key: const Key('reporty-vlastni-obdobi'),
              onPressed: () => _vlastni(context, ref),
              icon: const Icon(Icons.date_range, size: 18),
              label: Text(
                popisObdobi,
                style: AppTextStyles.metaSmall.copyWith(
                  color: rychla == null ? AppColors.accent : palette.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        if (poradace.length > 1)
          DropdownButton<String?>(
            key: const Key('reporty-poradac'),
            value: poradace.any((p) => p.kod == dotaz.poradac)
                ? dotaz.poradac
                : null,
            underline: const SizedBox.shrink(),
            style: AppTextStyles.cardBody.copyWith(color: palette.text),
            items: [
              const DropdownMenuItem(
                value: null,
                child: Text('Všechny pořadače'),
              ),
              for (final p in poradace)
                DropdownMenuItem(value: p.kod, child: Text(p.nazev)),
            ],
            onChanged: (kod) => _zmen(ref, dotaz.copyWith(poradac: () => kod)),
          ),
      ],
    );
  }
}

class _KartaDobStavu extends StatelessWidget {
  const _KartaDobStavu({required this.dotaz, required this.report});

  final DotazReportu dotaz;
  final AsyncValue<ReportDobStavu> report;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final male = AppTextStyles.metaSmall.copyWith(color: palette.muted);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        Insets.xl,
        Insets.lg,
        Insets.xl,
        Insets.lg,
      ),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.hairline),
        boxShadow: palette.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Doby stavů',
            style: AppTextStyles.cardBody.copyWith(
              color: palette.text,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Od zahájení stavu do zahájení dalšího stavu na zakázce (bez '
            'dalšího do Dokončit). Kalendářní čas včetně nocí a víkendů, '
            'zrušené stavy se nepočítají. Stavy zahájené v období, jen ty, '
            'které má pořadač zakázky teď v nabídce. '
            'Klepnutím na stav uvidíte zakázky.',
            style: male,
          ),
          const SizedBox(height: Insets.base),
          ...report.when(
            skipLoadingOnReload: true,
            loading: () => const [
              Padding(
                padding: EdgeInsets.all(Insets.xl),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
            error: (chyba, _) => [
              Text(
                chyba is ServiceOrderException
                    ? chyba.message
                    : 'Report se nepodařilo načíst.',
                style: male,
              ),
            ],
            data: (r) => r.stavy.isEmpty
                ? [
                    Text(
                      'V tomto období nebyl zahájený žádný stav.',
                      style: male,
                    ),
                  ]
                : [
                    for (final (i, s) in r.stavy.indexed) ...[
                      if (i > 0) Divider(height: 1, color: palette.hairline),
                      _RadekStavu(
                        stav: s,
                        maxPrumer: r.maxPrumer,
                        dotaz: dotaz,
                      ),
                    ],
                  ],
          ),
        ],
      ),
    );
  }
}

class _RadekStavu extends StatelessWidget {
  const _RadekStavu({
    required this.stav,
    required this.maxPrumer,
    required this.dotaz,
  });

  final DobaStavu stav;
  final int maxPrumer;
  final DotazReportu dotaz;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final male = AppTextStyles.metaSmall.copyWith(color: palette.muted);
    final podil = stav.prumer == null || maxPrumer <= 0
        ? 0.0
        : (stav.prumer! / maxPrumer).clamp(0.02, 1.0);
    return InkWell(
      key: Key('report-stav-${stav.kod}'),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => VyskytyStavuScreen(dotaz: dotaz, stav: stav),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Insets.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    stav.nazev,
                    style: AppTextStyles.cardBody.copyWith(
                      color: palette.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  // Ø = průměr.
                  'Ø ${formatDoby(stav.prumer)}',
                  style: AppTextStyles.cardBody.copyWith(
                    color: palette.text,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: Insets.xs),
                Icon(Icons.chevron_right, size: 18, color: palette.muted),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: podil,
                minHeight: 6,
                backgroundColor: palette.hairline,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                style: male,
                children: [
                  TextSpan(
                    text:
                        'medián ${formatDoby(stav.median)} · nejkratší '
                        '${formatDoby(stav.min)} · nejdelší '
                        '${formatDoby(stav.max)} · ${stav.pocet}× skončeno',
                  ),
                  if (stav.probiha > 0)
                    TextSpan(
                      text: ' · ${stav.probiha}× probíhá',
                      style: TextStyle(
                        color: _barvaProbiha(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Jednotlivé zakázky se stavem - nejdelší nahoře, běžící na konci.
/// Klepnutím detail zakázky.
class VyskytyStavuScreen extends ConsumerWidget {
  const VyskytyStavuScreen({
    super.key,
    required this.dotaz,
    required this.stav,
  });

  final DotazReportu dotaz;
  final DobaStavu stav;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final klic = (dotaz: dotaz, stav: stav.kod);
    final vyskyty = ref.watch(vyskytyStavuProvider(klic));
    final male = AppTextStyles.metaSmall.copyWith(color: palette.muted);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              stav.nazev,
              style: AppTextStyles.sectionTitle.copyWith(color: palette.text),
            ),
            Text(
              'Průměr ${formatDoby(stav.prumer)} · medián '
              '${formatDoby(stav.median)} · ${stav.pocet}× skončeno'
              '${stav.probiha > 0 ? ', ${stav.probiha}× probíhá' : ''}',
              style: male,
            ),
          ],
        ),
      ),
      body: vyskyty.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (chyba, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(Insets.xl),
            child: Text(
              chyba is ServiceOrderException
                  ? chyba.message
                  : 'Zakázky se nepodařilo načíst.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (r) => r.vyskyty.isEmpty
            ? Center(child: Text('Žádné zakázky.', style: male))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _maxSirka),
                  child: ListView.separated(
                    key: const Key('reporty-vyskyty'),
                    padding: const EdgeInsets.only(bottom: Insets.giant),
                    itemCount: r.vyskyty.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: palette.hairline),
                    itemBuilder: (context, i) =>
                        _RadekVyskytu(vyskyt: r.vyskyty[i]),
                  ),
                ),
              ),
      ),
    );
  }
}

class _RadekVyskytu extends StatelessWidget {
  const _RadekVyskytu({required this.vyskyt});

  final VyskytStavu vyskyt;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final v = vyskyt;
    final male = AppTextStyles.metaSmall.copyWith(color: palette.muted);
    final konec = switch (v.konec) {
      KonecStavu.dalsiStav => '→ ${v.dalsi ?? 'další stav'}',
      KonecStavu.dokonceno => 'Dokončeno',
      KonecStavu.probiha => 'probíhá',
    };
    return InkWell(
      onTap: () => context.push(AppRoutes.orderDetail(v.zakazka)),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Insets.lg,
          vertical: Insets.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    v.spz ?? v.zakazka,
                    style: AppTextStyles.cardBody.copyWith(
                      color: palette.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    [if (v.spz != null) v.zakazka, ?v.model].join(' · '),
                    style: male,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      style: male,
                      children: [
                        TextSpan(text: AppDateFormat.dateTime(v.zahajeno)),
                        if (v.skonceno case final skonceno?)
                          TextSpan(
                            text: ' – ${AppDateFormat.dateTime(skonceno)}',
                          ),
                        TextSpan(
                          text: ' · $konec',
                          style: v.konec == KonecStavu.probiha
                              ? TextStyle(
                                  color: _barvaProbiha(context),
                                  fontWeight: FontWeight.w600,
                                )
                              : null,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Insets.md),
            Text(
              formatDoby(v.minut),
              style: AppTextStyles.cardBody.copyWith(
                color: palette.text,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
