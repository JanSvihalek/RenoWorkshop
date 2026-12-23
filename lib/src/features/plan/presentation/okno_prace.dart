import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/dimens.dart';
import '../../../core/utils/date_formats.dart';
import '../../auth/presentation/controllers/auth_controller.dart';
import '../../orders/domain/repositories/service_order_repository.dart';
import '../../orders/presentation/widgets/okno_zapisu.dart';
import '../data/denni_plan_data_source.dart';
import '../domain/denni_plan.dart';
import '../domain/prehled_planu.dart' show hodinyText;
import 'plan_providers.dart';

/// Podrobnosti úkolu v nabídce: „Lakovna · 2,5 h · v plánovači 20. 10. ·
/// probíhá“.
String podrobnostiUkolu(UkolKPrirazeni u, DateTime den) => [
  if (u.druh == DruhUkolu.zavada) 'závada',
  ?u.dilna?.nazev,
  if (u.aw case final aw?) '${hodinyText(aw / 12)} h',
  if (u.od case final od? when u.jindyNez(den))
    'v plánovači ${AppDateFormat.dayMonth(od)}',
  ...switch (u.stav) {
    StavUkolu.probiha => const ['probíhá'],
    StavUkolu.hotovo => const ['hotovo'],
    StavUkolu.planovano => const <String>[],
  },
].join(' · ');

/// Přiřazení zakázky člověku ([noveKam]), nebo úprava stávající práce
/// ([prace]) - kdo, od-do, poznámka, odebrání z plánu. Kdo plánovat nesmí,
/// si práci jen prohlédne.
Future<void> otevriOknoPrace(
  BuildContext context, {
  required DenniPlan plan,
  required ValueChanged<String> onOpenOrder,
  PraceDne? prace,
  ({int clovekId, Usek usek})? noveKam,
  int? ted,
}) => showDialog<void>(
  context: context,
  builder: (_) => prace != null && !plan.smiPlanovat
      ? _NahledPrace(
          plan: plan,
          prace: prace,
          ted: ted,
          onOpenOrder: onOpenOrder,
        )
      : _OknoPrace(
          plan: plan,
          prace: prace,
          noveKam: noveKam,
          ted: ted,
          onOpenOrder: onOpenOrder,
        ),
);

/// Úkol a jeho stav, u celé zakázky jen to.
String _popisUkolu(PraceDne p, int? ted) {
  final stav = stavBloku(p, ted);
  return [
    switch (p.ukol) {
      final u? => '${u.druh.popisek}: ${u.nazev}',
      null => 'Celá zakázka',
    },
    ?stav.text,
    ?stav.zpozdeni?.text,
  ].join(' · ');
}

class _NahledPrace extends StatelessWidget {
  const _NahledPrace({
    required this.plan,
    required this.prace,
    required this.ted,
    required this.onOpenOrder,
  });

  final DenniPlan plan;
  final PraceDne prace;
  final int? ted;
  final ValueChanged<String> onOpenOrder;

  @override
  Widget build(BuildContext context) {
    final clovek = plan.lide.where((c) => c.id == prace.clovekId).firstOrNull;
    return AlertDialog(
      key: const Key('den-nahled'),
      title: Text('${prace.oznaceni} · ${prace.zakazkaId}'),
      content: Text(
        [
          ?prace.model,
          '${clovek?.jmeno ?? clovek?.kratce ?? '?'} · '
              '${casText(prace.od)}–${casText(prace.do_)}',
          _popisUkolu(prace, ted),
          if (prace.poznamka.isNotEmpty) prace.poznamka,
          if (prace.kdo case final kdo?) 'Naplánoval $kdo',
        ].join('\n'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Zavřít'),
        ),
        TextButton(
          key: const Key('den-otevrit-zakazku'),
          onPressed: () {
            Navigator.of(context).pop();
            onOpenOrder(prace.zakazkaId);
          },
          child: const Text('Otevřít zakázku'),
        ),
      ],
    );
  }
}

class _OknoPrace extends ConsumerStatefulWidget {
  const _OknoPrace({
    required this.plan,
    required this.prace,
    required this.noveKam,
    required this.ted,
    required this.onOpenOrder,
  });

  final DenniPlan plan;
  final PraceDne? prace;
  final ({int clovekId, Usek usek})? noveKam;
  final int? ted;
  final ValueChanged<String> onOpenOrder;

  @override
  ConsumerState<_OknoPrace> createState() => _OknoPraceState();
}

class _OknoPraceState extends ConsumerState<_OknoPrace> {
  late int? _clovekId = widget.prace?.clovekId ?? widget.noveKam?.clovekId;
  late Usek _usek =
      widget.prace?.usek ??
      widget.noveKam?.usek ??
      polozeni(widget.plan.hodiny.od, 60, widget.plan.hodiny);
  late final _poznamka = TextEditingController(
    text: widget.prace?.poznamka ?? '',
  );
  final _hledani = TextEditingController();
  ZakazkaKPrirazeni? _zakazka;
  UkolKPrirazeni? _ukol;
  bool _uklada = false;
  String? _chyba;

  @override
  void dispose() {
    _poznamka.dispose();
    _hledani.dispose();
    super.dispose();
  }

  /// Uloží nebo odebere; chyba (překryv, nepřítomnost) zůstane v okně.
  Future<void> _proved(
    Future<void> Function(DenniPlanDataSource zdroj) akce,
  ) async {
    if (_uklada) return;
    setState(() {
      _uklada = true;
      _chyba = null;
    });
    try {
      await akce(ref.read(denniPlanDataSourceProvider));
      ref.invalidate(denniPlanProvider);
      if (mounted) Navigator.of(context).pop();
    } on ServiceOrderException catch (chyba) {
      if (!mounted) return;
      setState(() {
        _uklada = false;
        _chyba = chyba.message;
      });
    }
  }

  void _uloz(int clovekId) => _proved((zdroj) {
    final vstup = VstupPrace(
      clovekId: clovekId,
      od: _usek.od,
      do_: _usek.do_,
      poznamka: _poznamka.text.trim(),
    );
    return switch (widget.prace) {
      final p? => zdroj.upravPraci(p.id, vstup),
      null => zdroj.pridejPraci(
        pobocka: widget.plan.pobocka.kod,
        den: widget.plan.den,
        zakazkaId: _zakazka!.id,
        vstup: vstup,
        ukol: _ukol,
      ),
    };
  });

  /// Úkon plánovače nastaví délku podle AW, jako při přetažení.
  void _vyberUkol(UkolKPrirazeni? ukol) => setState(() {
    _ukol = ukol;
    if (ukol?.aw != null) {
      final hodiny = widget.plan.hodiny;
      _usek = polozeni(_usek.od, vychoziDelka(ukol, hodiny), hodiny);
    }
  });

  List<Widget> _vyberZakazky(AppPalette palette) {
    final nacteni = ref.watch(
      zakazkyKPrirazeniProvider(widget.plan.pobocka.kod),
    );
    final vybrana = _zakazka;
    if (vybrana != null) {
      return [
        const PopisekPole('ZAKÁZKA'),
        Container(
          key: const Key('den-vybrana-zakazka'),
          padding: const EdgeInsets.only(left: Insets.lg),
          decoration: vzhledRamecku(context),
          child: Row(
            children: [
              Expanded(child: _radekZakazky(vybrana, palette)),
              TextButton(
                key: const Key('den-zmenit-zakazku'),
                onPressed: () => setState(() {
                  _zakazka = null;
                  _ukol = null;
                }),
                child: const Text('Změnit'),
              ),
            ],
          ),
        ),
      ];
    }
    final nalezene = hledejZakazky(
      nacteni.valueOrNull ?? const [],
      _hledani.text,
    );
    return [
      const PopisekPole('ZAKÁZKA'),
      PoleZapisu(
        poleKey: const Key('den-hledat-zakazku'),
        controller: _hledani,
        napoveda: 'SPZ, zakázka, zákazník…',
        maxDelka: 60,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: Insets.xs),
      if (nacteni.hasError)
        Row(
          children: [
            const Expanded(child: Text('Zakázky se nepodařilo načíst.')),
            TextButton(
              onPressed: () => ref.invalidate(
                zakazkyKPrirazeniProvider(widget.plan.pobocka.kod),
              ),
              child: const Text('Zkusit znovu'),
            ),
          ],
        )
      else if (nacteni.isLoading)
        const Padding(
          padding: EdgeInsets.all(Insets.base),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (nalezene.isEmpty)
        Text(
          _hledani.text.trim().isEmpty
              ? 'V plánovači pobočky teď nejsou žádné zakázky.'
              : 'Nic takového.',
          style: AppTextStyles.meta.copyWith(color: palette.muted),
        )
      else
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220),
          child: Material(
            type: MaterialType.transparency,
            child: ListView.builder(
              key: const Key('den-seznam-zakazek'),
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: nalezene.length,
              itemBuilder: (_, i) => InkWell(
                key: Key('den-vybrat-${nalezene[i].id}'),
                borderRadius: BorderRadius.circular(Radii.button),
                onTap: () => setState(() => _zakazka = nalezene[i]),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
                  child: _radekZakazky(nalezene[i], palette),
                ),
              ),
            ),
          ),
        ),
    ];
  }

  Widget _radekZakazky(ZakazkaKPrirazeni z, AppPalette palette) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Insets.sm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          [z.oznaceni, ?z.model].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.cardBody.copyWith(
            fontWeight: FontWeight.w600,
            color: palette.text,
          ),
        ),
        Text(
          [z.id, ?z.zakaznik].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.metaSmall.copyWith(color: palette.muted),
        ),
      ],
    ),
  );

  /// Rozbalovací pole v rámečku jako v ostatních oknech zápisu.
  Widget _pole<T>(
    String klic,
    T hodnota,
    List<(T, String)> volby,
    ValueChanged<T> onZmena,
  ) => KeyedSubtree(
    key: Key(klic),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
      decoration: vzhledRamecku(context),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: hodnota,
          isExpanded: true,
          borderRadius: BorderRadius.circular(Radii.input),
          dropdownColor: context.palette.card,
          style: AppTextStyles.cardBody.copyWith(
            fontSize: 15,
            color: context.palette.text,
          ),
          items: [
            for (final (v, popisek) in volby)
              DropdownMenuItem(
                value: v,
                child: Text(
                  popisek,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) => onZmena(v as T),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final plan = widget.plan;
    final hodiny = plan.hodiny;
    final p = widget.prace;
    final cervena = context.isDarkMode
        ? const Color(0xFFFF7A7A)
        : AppColors.danger;
    // Nepřítomnému se nepřiřazuje; stávající práce svého člověka ukáže.
    final lide = [
      for (final c in plan.lide)
        if (!c.nepritomen || c.id == _clovekId) c,
    ];
    final clovekId = lide.any((c) => c.id == _clovekId) ? _clovekId : null;
    final ukoly = _zakazka?.ukolyProDen(plan.den) ?? const <UkolKPrirazeni>[];

    return OknoZapisu(
      nadpis: p == null ? 'Přiřadit zakázku' : 'Upravit práci',
      kam: '${plan.pobocka.nazev} · ${AppDateFormat.date(plan.den)}',
      spz: p?.oznaceni,
      cisloZakazky: p?.zakazkaId,
      autor: ref.watch(currentEmployeeProvider)?.displayName ?? 'Dílna',
      potvrdit: p == null ? 'Přiřadit' : 'Uložit',
      potvrditKey: const Key('den-ulozit'),
      onPotvrdit: _uklada || clovekId == null || (p == null && _zakazka == null)
          ? null
          : () => _uloz(clovekId),
      akceVlevo: p == null
          ? null
          : TextButton.icon(
              key: const Key('den-odebrat'),
              onPressed: _uklada
                  ? null
                  : () => _proved((zdroj) => zdroj.zrusPraci(p.id)),
              style: TextButton.styleFrom(foregroundColor: cervena),
              icon: const Icon(Icons.event_busy_outlined, size: 20),
              label: const Text('Odebrat z plánu'),
            ),
      dalsiAkce: p == null
          ? const []
          : [
              OutlinedButton(
                key: const Key('den-otevrit-zakazku'),
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onOpenOrder(p.zakazkaId);
                },
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                child: const Text('Otevřít zakázku'),
              ),
            ],
      obsah: [
        if (p == null)
          ..._vyberZakazky(palette)
        else ...[
          const PopisekPole('ÚKOL'),
          Text(
            _popisUkolu(p, widget.ted),
            style: AppTextStyles.cardBody.copyWith(color: palette.text),
          ),
          if (p.kdo case final kdo?)
            Text(
              'Naplánoval $kdo',
              style: AppTextStyles.meta.copyWith(color: palette.muted),
            ),
        ],
        const SizedBox(height: Insets.base),
        if (ukoly.isNotEmpty) ...[
          const PopisekPole('ÚKOL'),
          _pole<UkolKPrirazeni?>('den-ukol', _ukol, [
            (null, 'Celá zakázka'),
            for (final u in ukoly)
              (
                u,
                [
                  u.nazev,
                  podrobnostiUkolu(u, plan.den),
                ].where((t) => t.isNotEmpty).join(' · '),
              ),
          ], _vyberUkol),
          const SizedBox(height: Insets.base),
        ],
        const PopisekPole('KDO'),
        _pole<int?>('den-kdo', clovekId, [
          for (final c in lide) (c.id, '${c.kratce} · ${c.dilna.nazev}'),
        ], (v) => setState(() => _clovekId = v)),
        const SizedBox(height: Insets.base),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PopisekPole('OD'),
                  // Délka zůstane, jako při přetažení.
                  _pole<int>(
                    'den-od',
                    _usek.od,
                    [for (final m in hodiny.policka) (m, casText(m))],
                    (v) => setState(
                      () => _usek = polozeni(v, _usek.do_ - _usek.od, hodiny),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Insets.base),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PopisekPole('DO'),
                  _pole<int>(
                    'den-do',
                    _usek.do_,
                    [
                      for (final m in hodiny.policka)
                        if (m + hodiny.krok > _usek.od)
                          (m + hodiny.krok, casText(m + hodiny.krok)),
                    ],
                    (v) => setState(() => _usek = (od: _usek.od, do_: v)),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: Insets.xs),
        Text(
          '${hodinyText((_usek.do_ - _usek.od) / 60)} h',
          key: const Key('den-delka'),
          style: AppTextStyles.meta.copyWith(color: palette.muted),
        ),
        const SizedBox(height: Insets.base),
        const PopisekPole('POZNÁMKA'),
        PoleZapisu(
          poleKey: const Key('den-poznamka'),
          controller: _poznamka,
          napoveda: 'Co přesně - rovnání dveří, lak nárazníku…',
          maxDelka: 200,
        ),
        if (_chyba case final chyba?) ...[
          const SizedBox(height: Insets.sm),
          Text(
            chyba,
            key: const Key('den-chyba'),
            style: AppTextStyles.metaSmall.copyWith(color: cervena),
          ),
        ],
      ],
    );
  }
}
