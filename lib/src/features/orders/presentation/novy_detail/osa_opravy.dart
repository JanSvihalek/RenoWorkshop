import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/date_formats.dart';
import '../../../akce/presentation/akce_providers.dart';
import '../../../plan/domain/prehled_planu.dart';
import '../../../plan/presentation/okno_planu.dart';
import '../../../plan/presentation/osa_prubehu.dart';
import '../../../plan/presentation/plan_karta.dart';
import '../../domain/entities/plan_klempirny.dart';
import '../../domain/entities/service_order.dart';
import '../controllers/orders_providers.dart';
import '../widgets/pridat_stav_sheet.dart';
import '../widgets/zmena_zablesk.dart';
import 'akce_detailu.dart';
import 'animace_osy.dart';
import 'barvy_noveho_detailu.dart';

/// Průběh opravy v novém detailu (návrh 1. 12. 2026): časová osa Přijato →
/// kroky → nezaplánovaný úsek (Zaplánovat). Na širší kartě
/// vodorovně, na úzké (telefon) svisle obráceně - nahoře nejnovější, dole
/// Přijato. Hotové plný modrý bod s fajfkou, probíhající modrý kroužek,
/// plánované šedý, nezaplánované čárkovaný; spojnice modrá do probíhajícího
/// kroku ([bodyOsy]). Každý skutečný krok má ⋯ se stejnými akcemi jako
/// původní osa ([akceKroku]). Na webu `OsaOpravy.tsx`.
class KartaPrubehu extends ConsumerWidget {
  const KartaPrubehu({super.key, required this.order, required this.akce});

  final ServiceOrder order;
  final AkceDetailu akce;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = BarvyNovehoDetailu.of(context);
    final plan = order.planKlempirny;
    final sPlanem = order.lzePlanovatKlempirnu || plan != null;
    final smiPlan = ref.watch(smiPlanovatProvider(order.branch?.code));
    final smiStav =
        smiPlan || ref.watch(smiZapisovatProvider(order.poradac?.kod));
    final dnes = ref.watch(dnesProvider);
    final osa = osaPrubehu(
      plan,
      order.historieStavu,
      order.zruseneStavy,
      order.zruseneUkonyPlanu,
    );
    final (:body, :modraDo) = bodyOsy(
      osa,
      prijato: order.receivedAt,
      dokonceni: order.dueAt,
      sPlanem: sPlanem,
    );
    final zaplanovat = sPlanem && smiPlan && order.jeAktivni
        ? () => naplanovatKlempirnu(
            context,
            ref,
            zakazkaId: order.id,
            spz: order.licensePlate,
            plan: plan,
            barva: order.barvaVozu,
          )
        : null;

    final odkazy = [
      if (smiStav && order.jeAktivni)
        _Odkaz(
          key: const Key('nd-pridat-stav-odkaz'),
          text: '+ Přidat stav',
          onTap: () => pridatStavZakazce(context, ref, order),
        ),
      if (zaplanovat != null)
        _Odkaz(
          key: const Key('nd-zaplanovat-odkaz'),
          text: '+ Zaplánovat',
          onTap: zaplanovat,
        ),
      if (sPlanem && ref.watch(vidiPlanovacProvider))
        _Odkaz(
          key: const Key('nd-otevrit-planovac'),
          text: 'Otevřít plánovač',
          onTap: () => otevritPlanovacZakazky(context, ref, order),
        ),
    ];
    final doTerminu = _doTerminu(order.dueAt, dnes);
    final kod = plan == null ? null : kodLakuZakazky(plan, order.barvaVozu);

    return Container(
      key: const Key('nd-prubeh'),
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 16),
      decoration: BoxDecoration(
        color: b.karta,
        borderRadius: BorderRadius.circular(
          RozmeryNovehoDetailu.zaobleniKartyTablet,
        ),
        border: Border.all(color: b.okrajKarty),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final vodorovne = constraints.maxWidth >= 560;
          final nadpis = Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                sPlanem ? 'Průběh opravy' : 'Postup zakázky',
                style: AppTextStyles.cardBody.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: b.text,
                ),
              ),
              if (plan != null)
                Text(
                  '${kratkeObdobiPlanu(plan.od, plan.do_)} ${plan.do_.year}',
                  style: AppTextStyles.metaSmall.copyWith(
                    color: b.textSekundarni,
                  ),
                ),
              ?(kod == null ? null : KodLaku(kod: kod)),
            ],
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (vodorovne)
                Row(
                  children: [
                    Expanded(child: nadpis),
                    ...odkazy,
                  ],
                )
              else ...[
                Row(
                  children: [
                    Expanded(child: nadpis),
                    if (doTerminu != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          doTerminu,
                          key: const Key('nd-do-terminu'),
                          style: AppTextStyles.metaSmall.copyWith(
                            fontWeight: FontWeight.w600,
                            color: b.text,
                          ),
                        ),
                      ),
                  ],
                ),
                if (odkazy.isNotEmpty) Wrap(spacing: 4, children: odkazy),
              ],
              // Vodorovná osa má místo nad body sama (pro pulz).
              SizedBox(height: vodorovne && body.isNotEmpty ? 0 : 12),
              if (body.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8, right: 8),
                  child: Text(
                    'Zakázka zatím nemá žádný dílenský stav.',
                    style: AppTextStyles.cardBody.copyWith(
                      color: b.textSekundarni,
                    ),
                  ),
                )
              else if (vodorovne)
                _Vodorovne(
                  order: order,
                  akce: akce,
                  body: body,
                  modraDo: modraDo,
                  sirka: constraints.maxWidth - 8,
                  onZaplanovat: zaplanovat,
                )
              else
                _Svisle(
                  order: order,
                  akce: akce,
                  body: body,
                  modraDo: modraDo,
                  onZaplanovat: zaplanovat,
                ),
            ],
          );
        },
      ),
    );
  }
}

/// „22 dní do 22. 12.“, po termínu „Po termínu (15. 11.)“.
String? _doTerminu(DateTime? termin, DateTime dnes) {
  if (termin == null) return null;
  final dny = DateTime(
    termin.year,
    termin.month,
    termin.day,
  ).difference(DateTime(dnes.year, dnes.month, dnes.day)).inDays;
  final kdy = AppDateFormat.dayMonth(termin);
  if (dny < 0) return 'Po termínu ($kdy)';
  if (dny == 0) return 'Dokončení dnes';
  final slovo = dny == 1
      ? 'den'
      : dny <= 4
      ? 'dny'
      : 'dní';
  return '$dny $slovo do $kdy';
}

/// Odkaz v záhlaví karty - textový, dotykový cíl aspoň 44 px.
class _Odkaz extends StatelessWidget {
  const _Odkaz({super.key, required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = BarvyNovehoDetailu.of(context);
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: b.primarniText,
        minimumSize: const Size(0, RozmeryNovehoDetailu.dotyk),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        textStyle: AppTextStyles.metaSmall.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Text(text),
    );
  }
}

/// Evidence kroku - kdo co udělal, jako v původním Průběhu opravy. [kdo]
/// se připíše pod datum (zahájil, dokončil, zrušil), [upravil] je štítek
/// u upraveného stavu, [bublina] celá evidence (podržení / najetí myší).
/// Na webu `evidenceKroku` v plan/logika.ts.
({String? kdo, String? upravil, String? bublina}) evidenceKroku(PolozkaOsy p) {
  final z = p.zaznam;
  final zruseno = p.stav == StavPolozky.zruseno;
  String? radek(String popisek, DateTime? kdy, String? kdo) {
    final co = [if (kdy != null) AppDateFormat.dateTime(kdy), ?kdo].join(' · ');
    return co.isEmpty ? null : '$popisek: $co';
  }

  final upraveno = zruseno ? null : z?.upraveno;
  final radky = [
    if (p.ukon case final ukon?) ?bublinaUkonu(ukon),
    if (z != null) ?radek('Zadal', z.zadano, z.autor),
    if (p.stav == StavPolozky.hotovo) ?radek('Dokončil', p.kdy, p.kdo),
    if (zruseno) ?radek('Zrušil', p.kdy, p.kdo),
    if (upraveno != null) ?radek('Upravil', upraveno, z?.upravil),
    if (p.poznamka case final poznamka?) 'Poznámka: $poznamka',
  ];
  return (
    kdo:
        p.stav == StavPolozky.probiha || p.stav == StavPolozky.hotovo || zruseno
        ? p.kdo
        : null,
    upravil: upraveno == null
        ? null
        : z?.upravil == null
        ? 'upraveno'
        : 'upravil ${z!.upravil}',
    bublina: radky.isEmpty ? null : radky.join('\n'),
  );
}

/// Název bodu a řádek pod ním (datum, u kroku i kdo).
({String nazev, String? pod}) _texty(BodOsy bod) {
  final (:nazev, :pod) = _zakladTextu(bod);
  final kdo = bod.krok == null ? null : evidenceKroku(bod.krok!).kdo;
  final spojeno = [?pod, ?kdo].join(' · ');
  return (nazev: nazev, pod: spojeno.isEmpty ? null : spojeno);
}

({String nazev, String? pod}) _zakladTextu(BodOsy bod) => switch (bod.druh) {
  DruhBodu.prijato => (
    nazev: 'Přijato',
    pod: bod.od == null ? null : AppDateFormat.dayMonth(bod.od!),
  ),
  DruhBodu.zaplanovat => (
    nazev: 'Zaplánovat',
    pod: bod.od == null || bod.do_ == null
        ? null
        : kratkeObdobiPlanu(bod.od!, bod.do_!),
  ),
  DruhBodu.krok => switch (bod.krok!.stav) {
    StavPolozky.probiha => (nazev: bod.krok!.nazev, pod: 'probíhá'),
    StavPolozky.zruseno => (nazev: bod.krok!.nazev, pod: 'zrušeno'),
    StavPolozky.hotovo => (
      nazev: bod.krok!.nazev,
      pod: bod.krok!.kdy == null
          ? 'hotovo'
          : AppDateFormat.dayMonth(bod.krok!.kdy!),
    ),
    _ => (
      nazev: bod.krok!.nazev,
      pod: bod.krok!.do_ == null
          ? AppDateFormat.dayMonth(bod.krok!.od)
          : kratkeObdobiPlanu(bod.krok!.od, bod.krok!.do_!),
    ),
  },
};

/// Akce kroku pro ⋯ (jen skutečné kroky).
AkceKroku? _akce(
  BuildContext context,
  WidgetRef ref,
  ServiceOrder order,
  AkceDetailu akce,
  BodOsy bod,
) => bod.krok == null
    ? null
    : akceKroku(
        context,
        ref,
        order,
        bod.krok!,
        onUpravit: akce.onUpravitStav,
        onZrusit: akce.onZrusitStav,
      );

/// Úkon, který měl začít a nezačal - štítek jako v plánovači.
bool _nezahajeny(BodOsy bod, ServiceOrder order, DateTime dnes) {
  final k = bod.krok;
  return k != null &&
      k.ukon != null &&
      (k.stav == StavPolozky.ceka || k.stav == StavPolozky.dalsi) &&
      jeNezahajeny(k.od, dnes, aktivni: order.jeAktivni);
}

/// Místo nad vodorovnou osou pro pulz probíhajícího bodu (místo mezery
/// pod nadpisem karty).
const _mistoProPulz = 12.0;

/// Vodorovná osa - na širší kartě. Když se kroky nevejdou, posouvá se.
class _Vodorovne extends ConsumerWidget {
  const _Vodorovne({
    required this.order,
    required this.akce,
    required this.body,
    required this.modraDo,
    required this.sirka,
    required this.onZaplanovat,
  });

  final ServiceOrder order;
  final AkceDetailu akce;
  final List<BodOsy> body;
  final int modraDo;
  final double sirka;
  final VoidCallback? onZaplanovat;

  static const _nejmensi = 120.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = BarvyNovehoDetailu.of(context);
    final dnes = ref.watch(dnesProvider);
    final sloupec = (sirka / body.length).clamp(_nejmensi, 220.0);
    final radek = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, bod) in body.indexed)
          SizedBox(
            width: sloupec,
            child: Builder(
              builder: (context) {
                final (:nazev, :pod) = _texty(bod);
                final akceK = _akce(context, ref, order, akce, bod);
                final menu = akceK == null
                    ? null
                    : MenuKroku(akce: akceK, barva: b.textSekundarni);
                final probiha = bod.krok?.stav == StavPolozky.probiha;
                final sloupecBodu = Column(
                  key: Key('nd-bod-$i'),
                  children: [
                    SizedBox(
                      height: 28,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: CaraOsy(
                                  smer: Axis.horizontal,
                                  zadna: i == 0,
                                  modra: i <= modraDo,
                                ),
                              ),
                              Expanded(
                                child: CaraOsy(
                                  smer: Axis.horizontal,
                                  zadna: i == body.length - 1,
                                  modra: i < modraDo,
                                ),
                              ),
                            ],
                          ),
                          _AnimovanyBod(bod: bod),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (bod.druh == DruhBodu.zaplanovat && onZaplanovat != null)
                      _Odkaz(
                        key: const Key('nd-bod-zaplanovat'),
                        text: 'Zaplánovat',
                        onTap: onZaplanovat!,
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          nazev,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.metaSmall.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: bod.krok?.stav == StavPolozky.zruseno
                                ? b.textSekundarni
                                : probiha
                                ? b.primarniText
                                : b.text,
                            decoration: bod.krok?.stav == StavPolozky.zruseno
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                    if (pod != null)
                      Text(
                        pod,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.metaSmall.copyWith(
                          color: probiha ? b.primarniText : b.textSekundarni,
                        ),
                      ),
                    if (bod.krok?.mimoPlan ?? false)
                      Text(
                        'mimo plán',
                        style: AppTextStyles.metaSmall.copyWith(
                          fontSize: 11,
                          color: b.mimoPlanText,
                        ),
                      ),
                    if (bod.krok case final krok?)
                      if (evidenceKroku(krok).upravil case final upravil?)
                        Text(
                          upravil,
                          key: const Key('nd-osa-upraveno'),
                          textAlign: TextAlign.center,
                          style: AppTextStyles.metaSmall.copyWith(
                            fontSize: 11,
                            fontStyle: FontStyle.italic,
                            color: b.textSekundarni,
                          ),
                        ),
                    if (_nezahajeny(bod, order, dnes))
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: StitekNezahajen(key: Key('osa-nezahajen')),
                      ),
                    if (menu != null && !menu.prazdne)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Container(
                          key: Key('nd-menu-kroku-$i'),
                          width: 36,
                          height: 30,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: b.okrajKarty),
                          ),
                          child: menu,
                        ),
                      ),
                  ],
                );
                final bublina = bod.krok == null
                    ? null
                    : evidenceKroku(bod.krok!).bublina;
                return ZmenaZablesk(
                  klic: bod.krok?.zaznam?.id == null
                      ? null
                      : 'status:${bod.krok!.zaznam!.id}',
                  child: bublina == null
                      ? sloupecBodu
                      : Tooltip(message: bublina, child: sloupecBodu),
                );
              },
            ),
          ),
      ],
    );
    // Nahoře místo pro pulz probíhajícího bodu - posuvná osa by ho jinak
    // ořízla. Mezeru pod nadpisem karta u vodorovné osy vynechá.
    final sMistem = Padding(
      padding: const EdgeInsets.only(top: _mistoProPulz),
      child: radek,
    );
    return sloupec * body.length > sirka
        ? _PosunKBodu(
            index: modraDo < 0 ? 0 : modraDo,
            sloupec: sloupec,
            child: sMistem,
          )
        : sMistem;
  }
}

/// Vodorovný posun osy, která se nevejde: po otevření (a když se posune
/// probíhající krok) skočí tak, aby byl bod [index] uprostřed - probíhající
/// krok, jinak poslední hotový. Jinak by byl schovaný za okrajem. Na webu
/// stejně v OsaOpravy.tsx.
class _PosunKBodu extends StatefulWidget {
  const _PosunKBodu({
    required this.index,
    required this.sloupec,
    required this.child,
  });

  final int index;
  final double sloupec;
  final Widget child;

  @override
  State<_PosunKBodu> createState() => _PosunKBoduState();
}

class _PosunKBoduState extends State<_PosunKBodu> {
  final _posun = ScrollController();

  @override
  void initState() {
    super.initState();
    _naBod();
  }

  @override
  void didUpdateWidget(_PosunKBodu stary) {
    super.didUpdateWidget(stary);
    if (stary.index != widget.index) _naBod();
  }

  void _naBod() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_posun.hasClients) return;
      final p = _posun.position;
      final cil =
          widget.sloupec * widget.index -
          (p.viewportDimension - widget.sloupec) / 2;
      _posun.jumpTo(cil.clamp(0.0, p.maxScrollExtent));
    });
  }

  @override
  void dispose() {
    _posun.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const Key('nd-osa-posun'),
    controller: _posun,
    scrollDirection: Axis.horizontal,
    child: widget.child,
  );
}

/// Svislá osa - na úzké kartě (telefon), obráceně: nahoře nejnovější, dole
/// Přijato. Řádky aspoň 44 px, u skutečných kroků vpravo ⋯.
class _Svisle extends ConsumerWidget {
  const _Svisle({
    required this.order,
    required this.akce,
    required this.body,
    required this.modraDo,
    required this.onZaplanovat,
  });

  final ServiceOrder order;
  final AkceDetailu akce;
  final List<BodOsy> body;
  final int modraDo;
  final VoidCallback? onZaplanovat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = BarvyNovehoDetailu.of(context);
    final dnes = ref.watch(dnesProvider);
    return Column(
      children: [
        for (var i = body.length - 1; i >= 0; i--)
          Builder(
            key: Key('nd-bod-$i'),
            builder: (context) {
              final bod = body[i];
              final (:nazev, :pod) = _texty(bod);
              final akceK = _akce(context, ref, order, akce, bod);
              final probiha = bod.krok?.stav == StavPolozky.probiha;
              final zruseno = bod.krok?.stav == StavPolozky.zruseno;
              final radek = ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: RozmeryNovehoDetailu.dotyk,
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 28,
                        child: Column(
                          children: [
                            // Čára nahoru k pozdějšímu bodu.
                            Expanded(
                              child: CaraOsy(
                                smer: Axis.vertical,
                                zadna: i == body.length - 1,
                                modra: i + 1 <= modraDo,
                              ),
                            ),
                            _AnimovanyBod(bod: bod),
                            // Čára dolů k dřívějšímu bodu.
                            Expanded(
                              child: CaraOsy(
                                smer: Axis.vertical,
                                zadna: i == 0,
                                modra: i <= modraDo,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (bod.druh == DruhBodu.zaplanovat &&
                                  onZaplanovat != null)
                                InkWell(
                                  key: const Key('nd-bod-zaplanovat'),
                                  onTap: onZaplanovat,
                                  child: Text(
                                    'Zaplánovat další krok',
                                    style: AppTextStyles.cardBody.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: b.primarniText,
                                    ),
                                  ),
                                )
                              else
                                Text(
                                  nazev,
                                  style: AppTextStyles.cardBody.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: zruseno
                                        ? b.textSekundarni
                                        : probiha
                                        ? b.primarniText
                                        : b.text,
                                    decoration: zruseno
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                              if (bod.krok?.mimoPlan ?? false)
                                Text(
                                  'mimo plán',
                                  style: AppTextStyles.metaSmall.copyWith(
                                    fontSize: 11,
                                    color: b.mimoPlanText,
                                  ),
                                ),
                              if (bod.krok case final krok?)
                                if (evidenceKroku(krok).upravil
                                    case final upravil?)
                                  Text(
                                    upravil,
                                    key: const Key('nd-osa-upraveno'),
                                    style: AppTextStyles.metaSmall.copyWith(
                                      fontSize: 11,
                                      fontStyle: FontStyle.italic,
                                      color: b.textSekundarni,
                                    ),
                                  ),
                              if (_nezahajeny(bod, order, dnes))
                                const Padding(
                                  padding: EdgeInsets.only(top: 2),
                                  child: StitekNezahajen(
                                    key: Key('osa-nezahajen'),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      // Datum · kdo - na úzkém telefonu se zalomí.
                      if (pod != null)
                        Flexible(
                          child: Center(
                            child: Text(
                              pod,
                              textAlign: TextAlign.end,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.metaSmall.copyWith(
                                color: probiha
                                    ? b.primarniText
                                    : b.textSekundarni,
                              ),
                            ),
                          ),
                        ),
                      SizedBox(
                        width: RozmeryNovehoDetailu.dotyk,
                        child: akceK == null
                            ? null
                            : Center(
                                child: MenuKroku(
                                  key: Key('nd-menu-kroku-$i'),
                                  akce: akceK,
                                  barva: b.textSekundarni,
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              );
              final bublina = bod.krok == null
                  ? null
                  : evidenceKroku(bod.krok!).bublina;
              return ZmenaZablesk(
                klic: bod.krok?.zaznam?.id == null
                    ? null
                    : 'status:${bod.krok!.zaznam!.id}',
                child: bublina == null
                    ? radek
                    : Tooltip(message: bublina, child: radek),
              );
            },
          ),
      ],
    );
  }
}

/// Bod osy, který při přechodu na hotovo / probíhá poskočí.
class _AnimovanyBod extends StatelessWidget {
  const _AnimovanyBod({required this.bod});

  final BodOsy bod;

  @override
  Widget build(BuildContext context) {
    final stav = bod.krok?.stav;
    return AnimovanyBod(
      stav: (bod.druh, stav),
      poskocit: stav == StavPolozky.hotovo || stav == StavPolozky.probiha,
      child: _Bod(bod: bod),
    );
  }
}

/// Bod osy podle stavu: hotovo plný s fajfkou, probíhá modrý kroužek
/// s prstencem, plánováno šedý kroužek, nezaplánováno čárkovaný, zrušeno
/// šedý s křížkem.
class _Bod extends StatelessWidget {
  const _Bod({required this.bod});

  final BodOsy bod;

  @override
  Widget build(BuildContext context) {
    final b = BarvyNovehoDetailu.of(context);
    final stav = bod.krok?.stav;
    Widget kruh({
      required Color okraj,
      Color? vypln,
      double sila = 2,
      Widget? uvnitr,
      List<BoxShadow>? stin,
    }) => Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: vypln ?? b.karta,
        border: Border.all(color: okraj, width: sila),
        boxShadow: stin,
      ),
      child: uvnitr,
    );
    final fajfka = const Icon(
      Icons.check_rounded,
      size: 12,
      color: Colors.white,
    );
    return switch (bod.druh) {
      DruhBodu.prijato => kruh(
        okraj: b.primarni,
        vypln: b.primarni,
        uvnitr: fajfka,
      ),
      DruhBodu.zaplanovat => CustomPaint(
        size: const Size(18, 18),
        painter: _CarkovanyKruh(b.textSekundarni),
      ),
      DruhBodu.krok => switch (stav) {
        StavPolozky.hotovo => kruh(
          okraj: b.primarni,
          vypln: b.primarni,
          uvnitr: fajfka,
        ),
        StavPolozky.probiha => PulzBodu(
          barva: b.primarni,
          child: kruh(
            okraj: b.primarni,
            sila: 4,
            stin: [BoxShadow(color: b.prstenec, spreadRadius: 4)],
          ),
        ),
        StavPolozky.zruseno => kruh(
          okraj: b.okrajTlacitka,
          uvnitr: Icon(Icons.close_rounded, size: 11, color: b.textSekundarni),
        ),
        _ => kruh(okraj: b.okrajTlacitka),
      },
    };
  }
}

/// Čárkovaný kroužek nezaplánovaného úseku.
class _CarkovanyKruh extends CustomPainter {
  _CarkovanyKruh(this.barva);

  final Color barva;

  @override
  void paint(Canvas canvas, Size size) {
    final pero = Paint()
      ..color = barva
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final r = Rect.fromLTWH(1, 1, size.width - 2, size.height - 2);
    const dilku = 10;
    for (var i = 0; i < dilku; i++) {
      canvas.drawArc(r, i * 2 * 3.14159 / dilku, 3.14159 / dilku, false, pero);
    }
  }

  @override
  bool shouldRepaint(_CarkovanyKruh stary) => stary.barva != barva;
}
