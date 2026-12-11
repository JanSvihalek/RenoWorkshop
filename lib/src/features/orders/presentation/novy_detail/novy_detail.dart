import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_typography.dart';
import '../../domain/entities/service_order.dart';
import '../widgets/sekce_detailu.dart';
import 'akce_detailu.dart';
import 'barvy_noveho_detailu.dart';
import 'info_panel.dart';
import 'karta_kroku.dart';
import 'menu_detailu.dart';
import 'osa_opravy.dart';

/// Nový vzhled detailu zakázky podle návrhu z Claude Design (1. 12. 2026).
/// Mění se jen prezentace - data a akce jsou stejné jako v původním
/// detailu ([AkceDetailu]). Přepíná se zaškrtávátkem (účet, `newDetail`),
/// původní zůstává do konce přechodu (novy-detail v paměti projektu).
///
///   od [RozmeryNovehoDetailu.sirkaTabletu] šířky detailu  vlevo tmavý
///       panel 300 px (posouvá se zvlášť), vpravo lišta se záložkami
///       a obsah - i vedle seznamu zakázek na běžném iPadu (Jan 1. 12.,
///       varianta A)
///   užší  tmavá hlavička roluje s obsahem; po odrolování zůstane nahoře
///       jen proužek se SPZ a zákazníkem; pod ní záložky
///
/// Záložka Závady/úkony začíná kartou probíhajícího kroku. Pod ní jsou
/// zatím původní karty (průběh, závady, poznámky) - další části je nahradí.
/// Otevírá se vždy na závadách (klíč podle zakázky).
class NovyDetail extends StatefulWidget {
  const NovyDetail({
    super.key,
    required this.order,
    required this.akce,
    required this.sekce,
    required this.prubeh,
  });

  final ServiceOrder order;
  final AkceDetailu akce;

  /// Obsah záložek - Příjem, Dokumenty a Uloženky jsou stejné jako
  /// v původním detailu.
  final Map<SekceDetailu, Widget> sekce;

  /// Poznámky (a předmět opravy) - v záložce Závady/úkony pod průběhem.
  final List<Widget> prubeh;

  @override
  State<NovyDetail> createState() => _NovyDetailState();
}

class _NovyDetailState extends State<NovyDetail> {
  SekceDetailu _vybrana = SekceDetailu.zavady;

  @override
  Widget build(BuildContext context) {
    final barvy = BarvyNovehoDetailu.of(context);
    final order = widget.order;
    final akce = widget.akce;
    final zalozky = ZalozkyDetailu(
      order: order,
      vybrana: _vybrana,
      onVyber: (s) => setState(() => _vybrana = s),
    );
    // Náhradní díly v hlavičce otevřou záložku Materiál.
    void naMaterial() => setState(() => _vybrana = SekceDetailu.material);

    return LayoutBuilder(
      builder: (context, constraints) {
        final tablet =
            constraints.maxWidth >= RozmeryNovehoDetailu.sirkaTabletu;
        final obsah = _ObsahZalozky(
          order: order,
          akce: akce,
          vybrana: _vybrana,
          sekce: widget.sekce,
          prubeh: widget.prubeh,
          okraj: tablet ? 20 : 16,
        );
        if (tablet) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: RozmeryNovehoDetailu.sirkaPanelu,
                child: ColoredBox(
                  key: const Key('novy-detail-panel'),
                  color: barvy.panel,
                  child: SafeArea(
                    right: false,
                    // Panel je skoro plný - když se nevejde, posouvá se.
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: InfoPanel(
                        order: order,
                        akce: akce,
                        onMaterial: naMaterial,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ColoredBox(
                  color: barvy.pozadi,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _HorniLista(order: order, akce: akce, zalozky: zalozky),
                      Expanded(child: obsah),
                    ],
                  ),
                ),
              ),
            ],
          );
        }
        return _Telefon(
          order: order,
          akce: akce,
          zalozky: zalozky,
          obsah: obsah,
          onMaterial: naMaterial,
        );
      },
    );
  }
}

/// Obsah vybrané záložky. Závady/úkony: karta probíhajícího kroku, průběh,
/// závady a pracovní list - rozvržení podle šířky jako na webu.
class _ObsahZalozky extends StatelessWidget {
  const _ObsahZalozky({
    required this.order,
    required this.akce,
    required this.vybrana,
    required this.sekce,
    required this.prubeh,
    required this.okraj,
  });

  final ServiceOrder order;
  final AkceDetailu akce;
  final SekceDetailu vybrana;
  final Map<SekceDetailu, Widget> sekce;
  final List<Widget> prubeh;
  final double okraj;

  /// Od této šířky obsahu jsou závady a pracovní list vedle sebe (web
  /// `.nd-mrizka-zavad` od 1060 px detailu).
  static const _sirkaDvouSloupcu = 760.0;

  /// Od této šířky obsahu je pracovní list pravý sloupec vedle kroku,
  /// průběhu i závad (web od 1240 px detailu, Jan 1. 12. 2026).
  static const _sirkaBocnihoSloupce = 940.0;
  static const _sirkaListu = 280.0;

  Widget _pod(List<Widget> karty) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, karta) in karty.indexed) ...[
        if (i > 0) const SizedBox(height: 16),
        karta,
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final zavady = sekce[SekceDetailu.zavady]!;
        final sirka = constraints.maxWidth - 2 * okraj;
        final dvaSloupce = sirka >= _sirkaDvouSloupcu;
        if (vybrana == SekceDetailu.zavady && sirka >= _sirkaBocnihoSloupce) {
          return _seznam(context, [
            Row(
              key: const Key('nd-bocni-list'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _pod([
                    KartaKroku(order: order, akce: akce),
                    KartaPrubehu(order: order, akce: akce),
                    zavady,
                  ]),
                ),
                const SizedBox(width: 16),
                SizedBox(width: _sirkaListu, child: _pod(prubeh)),
              ],
            ),
          ]);
        }
        final karty = vybrana == SekceDetailu.zavady
            ? [
                KartaKroku(order: order, akce: akce),
                KartaPrubehu(order: order, akce: akce),
                if (dvaSloupce)
                  Row(
                    key: const Key('nd-dvojice'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: zavady),
                      const SizedBox(width: 16),
                      Expanded(child: _pod(prubeh)),
                    ],
                  )
                else ...[
                  zavady,
                  ...prubeh,
                ],
              ]
            : [sekce[vybrana]!];
        return _seznam(context, karty);
      },
    );
  }

  Widget _seznam(BuildContext context, List<Widget> karty) {
    return ListView.separated(
      key: ValueKey('nd-obsah-${vybrana.name}'),
      padding: EdgeInsets.fromLTRB(
        okraj,
        okraj,
        okraj,
        48 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: karty.length,
      separatorBuilder: (_, _) => const SizedBox(height: 16),
      itemBuilder: (_, i) => karty[i],
    );
  }
}

/// Záložky nového detailu: Závady/úkony, Příjem, Dokumenty, Uloženky pneu
/// s počty (jako menu původního detailu). Vybraná tmavě plná. Na úzké
/// šířce se posouvají do stran.
class ZalozkyDetailu extends ConsumerWidget {
  const ZalozkyDetailu({
    super.key,
    required this.order,
    required this.vybrana,
    required this.onVyber,
  });

  final ServiceOrder order;
  final SekceDetailu vybrana;
  final ValueChanged<SekceDetailu> onVyber;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = BarvyNovehoDetailu.of(context);
    final odznaky = odznakySekci(
      ref,
      order.id,
      order.zavady.length + order.rucniUkony.length,
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final s in SekceDetailu.values)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: _Zalozka(
                key: Key('nd-zalozka-${s.name}'),
                text: '${s.nazev} ${odznaky[s]}',
                vybrana: s == vybrana,
                onTap: () => onVyber(s),
                barvy: b,
              ),
            ),
        ],
      ),
    );
  }
}

class _Zalozka extends StatelessWidget {
  const _Zalozka({
    super.key,
    required this.text,
    required this.vybrana,
    required this.onTap,
    required this.barvy,
  });

  final String text;
  final bool vybrana;
  final VoidCallback onTap;
  final BarvyNovehoDetailu barvy;

  @override
  Widget build(BuildContext context) {
    final zaobleni = BorderRadius.circular(
      RozmeryNovehoDetailu.zaobleniTlacitka,
    );
    return Semantics(
      selected: vybrana,
      button: true,
      child: Material(
        color: vybrana ? barvy.panel : Colors.transparent,
        borderRadius: zaobleni,
        child: InkWell(
          onTap: onTap,
          borderRadius: zaobleni,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: RozmeryNovehoDetailu.dotyk,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(
                widthFactor: 1,
                child: Text(
                  text,
                  style: AppTextStyles.cardBody.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: vybrana ? barvy.panelText : barvy.textTerciarni,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Telefon: tmavá hlavička roluje s obsahem, po odrolování zůstane nahoře
/// proužek se SPZ a zákazníkem. Pod hlavičkou záložky.
class _Telefon extends StatefulWidget {
  const _Telefon({
    required this.order,
    required this.akce,
    required this.zalozky,
    required this.obsah,
    required this.onMaterial,
  });

  final ServiceOrder order;
  final AkceDetailu akce;
  final Widget zalozky;
  final Widget obsah;
  final VoidCallback onMaterial;

  @override
  State<_Telefon> createState() => _TelefonState();
}

/// Nejmenší výška těla pod hlavičkou telefonu - lišta záložek a kousek obsahu.
const _minimumTela = 160.0;

class _TelefonState extends State<_Telefon> {
  final _hlavicka = GlobalKey();
  final _rolovani = ScrollController();
  bool _sbaleno = false;

  @override
  void dispose() {
    _rolovani.dispose();
    super.dispose();
  }

  /// Náhradní díly v hlavičce: záložka Materiál je pod dlouhou hlavičkou
  /// a nebylo by vidět, že se něco stalo - odrolovat hlavičku, ať jsou
  /// nahoře záložky (Jan 11. 12. 2026). Stejně na webu.
  void _naMaterial() {
    widget.onMaterial();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_rolovani.hasClients) return;
      final cil = _rolovani.position.maxScrollExtent;
      if (MediaQuery.of(context).disableAnimations) {
        _rolovani.jumpTo(cil);
      } else {
        _rolovani.animateTo(
          cil,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  bool _poRolovani(ScrollNotification n) {
    if (n.depth != 0) return false;
    final vyska = _hlavicka.currentContext?.size?.height ?? double.infinity;
    // Sbalit, až když je z hlavičky vidět jen kousek.
    final sbalit = n.metrics.pixels > vyska - 60;
    if (sbalit != _sbaleno) setState(() => _sbaleno = sbalit);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final barvy = BarvyNovehoDetailu.of(context);
    return ColoredBox(
      color: barvy.panel,
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: _poRolovani,
              child: NestedScrollView(
                controller: _rolovani,
                headerSliverBuilder: (context, _) => [
                  SliverToBoxAdapter(
                    child: Container(
                      key: _hlavicka,
                      color: barvy.panel,
                      padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
                      child: KeyedSubtree(
                        key: const Key('novy-detail-hlavicka'),
                        child: InfoPanel(
                          order: widget.order,
                          akce: widget.akce,
                          telefon: true,
                          onMaterial: _naMaterial,
                        ),
                      ),
                    ),
                  ),
                ],
                body: ColoredBox(
                  color: barvy.pozadi,
                  child: LayoutBuilder(
                    builder: (context, rozmery) {
                      final telo = Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            color: barvy.karta,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            child: widget.zalozky,
                          ),
                          Expanded(child: widget.obsah),
                        ],
                      );
                      // Než se hlavička odroluje, dostane tělo jen zbytek
                      // obrazovky - na nízkém telefonu s dlouhou hlavičkou
                      // míň než lišta záložek. Pak se kreslí v minimální
                      // výšce a ořízne, místo aby přeteklo.
                      if (rozmery.maxHeight >= _minimumTela) return telo;
                      return ClipRect(
                        child: OverflowBox(
                          alignment: Alignment.topCenter,
                          minHeight: _minimumTela,
                          maxHeight: _minimumTela,
                          child: telo,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            // Sbalená hlavička - SPZ, číslo zakázky, model a zákazník, ať
            // je pořád vidět, o jaký vůz jde.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: !_sbaleno,
                child: AnimatedOpacity(
                  opacity: _sbaleno ? 1 : 0,
                  duration: MediaQuery.of(context).disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  child: _SbalenaHlavicka(
                    order: widget.order,
                    akce: widget.akce,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Proužek po odrolování hlavičky telefonu: zpět, SPZ, číslo zakázky
/// a model nad zákazníkem, menu ⋯.
class _SbalenaHlavicka extends StatelessWidget {
  const _SbalenaHlavicka({required this.order, required this.akce});

  final ServiceOrder order;
  final AkceDetailu akce;

  @override
  Widget build(BuildContext context) {
    final b = BarvyNovehoDetailu.of(context);
    return Container(
      key: const Key('nd-sbalena-hlavicka'),
      color: b.panel,
      padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
      child: Row(
        children: [
          if (akce.onBack case final zpet?)
            IconButton(
              tooltip: 'Zpět',
              onPressed: zpet,
              color: b.panelText,
              icon: const Icon(Icons.arrow_back_rounded, size: 20),
            ),
          SpzStitek(spz: order.licensePlate, velky: false),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  [
                    order.id,
                    if (order.model.isNotEmpty) order.model,
                  ].join(' · '),
                  key: const Key('nd-sbalena-zakazka'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.metaSmall.copyWith(
                    color: b.panelTextTlumeny,
                  ),
                ),
                Text(
                  order.customerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.cardBody.copyWith(
                    color: b.panelText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          MenuDetailu(order: order, akce: akce, barva: b.panelText),
        ],
      ),
    );
  }
}

/// Horní lišta vpravo (tablet): záložky, stav z Heliosu a menu ⋯.
class _HorniLista extends StatelessWidget {
  const _HorniLista({
    required this.order,
    required this.akce,
    required this.zalozky,
  });

  final ServiceOrder order;
  final AkceDetailu akce;
  final Widget zalozky;

  @override
  Widget build(BuildContext context) {
    final barvy = BarvyNovehoDetailu.of(context);
    return Container(
      key: const Key('novy-detail-lista'),
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
      decoration: BoxDecoration(
        color: barvy.karta,
        border: Border(bottom: BorderSide(color: barvy.okrajKarty)),
      ),
      child: SafeArea(
        left: false,
        bottom: false,
        child: Row(
          children: [
            Expanded(child: zalozky),
            // Stav Helios je všude pod číslem zakázky (InfoPanel).
            const SizedBox(width: 8),
            MenuDetailu(order: order, akce: akce, barva: barvy.text),
          ],
        ),
      ),
    );
  }
}
