import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../features/orders/domain/repositories/service_order_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';
import 'hlaska_chyby.dart';

/// Stavební prvky stránek, které mají v aplikaci vypadat stejně jako na webu
/// (Reporty, Admin): nadpis s ovládáním, karta, filtr v mřížce, tabulka
/// a okno. Rozměry a barvy jsou z webu (styly/zaklad.css, prvky.css,
/// monitoring.css) - změny dělat na obou místech.

/// Barvy webu, které paleta aplikace nemá.
class BarvyWebu {
  const BarvyWebu._({
    required this.nadpis,
    required this.vybranaPilulka,
    required this.hlavniTlacitko,
    required this.nebezpeci,
    required this.oranzova,
    required this.zelena,
    required this.vybranyRadek,
    required this.klienti,
  });

  /// `--nadpis-navy`
  final Color nadpis;

  /// `--navy-prvek`
  final Color vybranaPilulka;
  final Color hlavniTlacitko;

  /// `--po-terminu`
  final Color nebezpeci;

  /// `--oranzova-text`
  final Color oranzova;

  /// `--vyt-nizke-na`
  final Color zelena;

  /// `--vybrana`
  final Color vybranyRadek;

  /// Popisek klienta -> (pozadí, text) štítku.
  final Map<String, (Color, Color)> klienti;

  /// `--accent-tmavsi` - odkazy a zápisy, v obou režimech stejná.
  Color get odkaz => AppColors.repairBlue;

  static const _svetle = BarvyWebu._(
    nadpis: AppColors.primary,
    vybranaPilulka: AppColors.primary,
    hlavniTlacitko: AppColors.primary,
    nebezpeci: AppColors.danger,
    oranzova: Color(0xFFB8740A),
    zelena: Color(0xFF1B6E3C),
    vybranyRadek: Color(0x1A4599FE),
    klienti: {
      'Aplikace': (Color(0xFFEAF2FC), Color(0xFF1F4F8F)),
      'Web': (Color(0xFFE3F5EA), Color(0xFF1B6E3C)),
      'Plánovač': (Color(0xFFFFF1D6), Color(0xFF8A5A00)),
    },
  );

  static const _tmave = BarvyWebu._(
    nadpis: AppColors.surfaceWhite,
    vybranaPilulka: AppColors.repairBlue,
    hlavniTlacitko: AppColors.accent,
    nebezpeci: Color(0xFFFF7A7A),
    oranzova: Color(0xFFE8A93A),
    zelena: Color(0xFF5FD38D),
    vybranyRadek: Color(0x294599FE),
    klienti: {
      'Aplikace': (Color(0x294599FE), Color(0xFF8CC0FF)),
      'Web': (Color(0x295FD38D), Color(0xFF5FD38D)),
      'Plánovač': (Color(0x29E8A93A), Color(0xFFE8A93A)),
    },
  );

  factory BarvyWebu.of(BuildContext context) =>
      context.isDarkMode ? _tmave : _svetle;
}

/// Písmo stránky - na webu 14 px s řádkem 1,45.
TextStyle _pismo(
  Color barva,
  double velikost, [
  FontWeight tloustka = FontWeight.w400,
]) => TextStyle(
  fontFamily: AppFonts.sans,
  fontSize: velikost,
  height: 1.45,
  // Material přidává mezery mezi písmena, web ne.
  letterSpacing: 0,
  fontWeight: tloustka,
  color: barva,
);

/// Tlumený malý text (`tlumene male`) - popis pod nadpisem, druhý řádek
/// v buňce tabulky.
TextStyle malyText(BuildContext context) => _pismo(context.palette.muted, 12);

/// Okraje stránky: na webu 28 px, v okně do 960 px jen 16.
EdgeInsets okrajeStranky(BuildContext context) =>
    MediaQuery.sizeOf(context).width <= 960
    ? const EdgeInsets.all(16)
    : const EdgeInsets.fromLTRB(28, 28, 28, 48);

/// Celá stránka: posouvá se jako celek i s nadpisem, obsah nejvýš 1400 px.
class StrankaWebu extends StatelessWidget {
  const StrankaWebu({
    super.key,
    required this.hlavicka,
    required this.onObnovit,
    required this.children,
    this.klicPosunu,
  });

  final HlavickaStranky hlavicka;

  /// Potažení dolů - totéž co tlačítko Obnovit.
  final Future<void> Function() onObnovit;

  /// Karty pod sebou.
  final List<Widget> children;
  final Key? klicPosunu;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.palette.background,
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator.adaptive(
          onRefresh: onObnovit,
          child: SingleChildScrollView(
            key: klicPosunu,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: okrajeStranky(context),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1400),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    hlavicka,
                    for (final (i, dite) in children.indexed) ...[
                      if (i > 0) const SizedBox(height: 20),
                      dite,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nadpis stránky s popisem, vpravo ovládání. Když se vedle sebe nevejdou,
/// ovládání jde pod nadpis.
class HlavickaStranky extends StatelessWidget {
  const HlavickaStranky({
    super.key,
    required this.nadpis,
    this.popis,
    this.ovladani,
    this.onZpet,
  });

  final String nadpis;
  final String? popis;
  final Widget? ovladani;

  /// Šipka před nadpisem (Admin) - na webu není, v aplikaci chybí tlačítko
  /// zpět prohlížeče.
  final VoidCallback? onZpet;

  @override
  Widget build(BuildContext context) {
    final titulek = Text(
      nadpis,
      style: _pismo(BarvyWebu.of(context).nadpis, 24, FontWeight.w700),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 12,
        runSpacing: 12,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (onZpet == null)
                titulek
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    KulateTlacitko(
                      key: const Key('admin-zpet'),
                      ikona: Icons.arrow_back_rounded,
                      popis: 'Zpět',
                      onTap: onZpet,
                    ),
                    const SizedBox(width: 6),
                    Flexible(child: titulek),
                  ],
                ),
              if (popis != null) ...[
                const SizedBox(height: 4),
                Text(popis!, style: malyText(context)),
              ],
            ],
          ),
          ?ovladani,
        ],
      ),
    );
  }
}

/// Kulatá volba (období, druh logu) - vybraná tmavě modrá.
class PilulkyVolby<T> extends StatelessWidget {
  const PilulkyVolby({
    super.key,
    required this.volby,
    required this.vybrana,
    required this.onVyber,
  });

  final List<(T, String)> volby;

  /// `null` = žádná (vlastní období).
  final T? vybrana;
  final ValueChanged<T> onVyber;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final modra = BarvyWebu.of(context).vybranaPilulka;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (hodnota, popisek) in volby)
          Semantics(
            selected: hodnota == vybrana,
            child: TextButton(
              onPressed: () => onVyber(hodnota),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 11),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.standard,
                backgroundColor: hodnota == vybrana ? modra : palette.card,
                foregroundColor: hodnota == vybrana
                    ? Colors.white
                    : palette.muted2,
                shape: StadiumBorder(
                  side: BorderSide(
                    color: hodnota == vybrana ? modra : palette.hairline2,
                  ),
                ),
                textStyle: _pismo(palette.text, 12.5, FontWeight.w600),
              ),
              child: Text(popisek),
            ),
          ),
      ],
    );
  }
}

/// Kulaté tlačítko s ikonou (`ikonove`).
class KulateTlacitko extends StatelessWidget {
  const KulateTlacitko({
    super.key,
    required this.ikona,
    required this.popis,
    required this.onTap,
  });

  final IconData ikona;
  final String popis;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onTap,
    tooltip: popis,
    icon: Icon(ikona, size: 20),
    color: context.palette.muted2,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 38, height: 38),
    style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
  );
}

/// Volba a tlačítko Obnovit vpravo v hlavičce.
class OvladaniStranky extends StatelessWidget {
  const OvladaniStranky({
    super.key,
    required this.volba,
    required this.onObnovit,
  });

  final Widget volba;

  /// `null` = zrovna se načítá.
  final VoidCallback? onObnovit;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(child: volba),
      const SizedBox(width: 8),
      KulateTlacitko(
        key: const Key('stranka-obnovit'),
        ikona: Icons.refresh,
        popis: 'Obnovit',
        onTap: onObnovit,
      ),
    ],
  );
}

/// Karta (`mon-karta`) s nadpisem a popisem.
class KartaStranky extends StatelessWidget {
  const KartaStranky({super.key, this.nadpis, this.popis, required this.child});

  final String? nadpis;
  final String? popis;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.hairline),
        boxShadow: palette.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (nadpis != null) ...[
            Text(
              nadpis!,
              style: _pismo(BarvyWebu.of(context).nadpis, 16, FontWeight.w600),
            ),
            if (popis != null) ...[
              const SizedBox(height: 2),
              Text(popis!, style: malyText(context)),
            ],
            const SizedBox(height: 14),
          ],
          child,
        ],
      ),
    );
  }
}

/// Pole filtru v mřížce - sloupce nejméně 180 px, na telefonu jeden.
class MrizkaFiltru extends StatelessWidget {
  const MrizkaFiltru({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => KartaStranky(
    child: LayoutBuilder(
      builder: (context, rozmery) {
        const mezera = 12.0;
        final sloupcu = math.max(
          1,
          (rozmery.maxWidth + mezera) ~/ (180 + mezera),
        );
        final sirka = (rozmery.maxWidth - (sloupcu - 1) * mezera) / sloupcu;
        return Wrap(
          spacing: mezera,
          runSpacing: mezera,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            // O chlup užší - zaokrouhlení by poslední pole shodilo dolů.
            for (final pole in children)
              SizedBox(width: sirka - 0.01, child: pole),
          ],
        );
      },
    ),
  );
}

/// Popisek nad polem filtru.
class PoleFiltru extends StatelessWidget {
  const PoleFiltru({super.key, required this.popisek, required this.child});

  final String popisek;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(popisek, style: _pismo(context.palette.muted, 12, FontWeight.w600)),
      const SizedBox(height: 4),
      child,
    ],
  );
}

const _vyskaPole = 43.0;
final _zaobleniPole = BorderRadius.circular(10);

BoxDecoration _ramecekPole(BuildContext context) => BoxDecoration(
  color: context.palette.card,
  borderRadius: _zaobleniPole,
  border: Border.all(color: context.palette.hairline2, width: 1.5),
);

/// Datum - klepnutím kalendář.
class PoleData extends StatelessWidget {
  const PoleData({
    super.key,
    required this.hodnota,
    required this.od,
    required this.do_,
    required this.onZmena,
  });

  final DateTime hodnota;

  /// Meze výběru v kalendáři.
  final DateTime od;
  final DateTime do_;
  final ValueChanged<DateTime> onZmena;

  Future<void> _vyber(BuildContext context) async {
    // Meze se podle okolností posouvají, výběr v nich musí ležet.
    final prvni = hodnota.isBefore(od) ? hodnota : od;
    final posledni = hodnota.isAfter(do_) ? hodnota : do_;
    final den = await showDatePicker(
      context: context,
      initialDate: hodnota,
      firstDate: prvni,
      lastDate: posledni,
    );
    if (den != null && den != hodnota) onZmena(den);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _vyber(context),
        borderRadius: _zaobleniPole,
        child: Ink(
          height: _vyskaPole,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: _ramecekPole(context),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  DateFormat('dd.MM.yyyy').format(hodnota),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _pismo(palette.text, 14),
                ),
              ),
              Icon(
                Icons.calendar_today_outlined,
                size: 16,
                color: palette.text,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Výběr z možností (kód, popisek).
class PoleVyberu<T> extends StatelessWidget {
  const PoleVyberu({
    super.key,
    required this.hodnota,
    required this.volby,
    required this.onZmena,
    this.sirkaNabidky = 240,
  });

  final T hodnota;
  final List<(T, String)> volby;
  final ValueChanged<T> onZmena;

  /// Nejmenší šířka rozbalené nabídky - pole bývá užší než popisky.
  final double sirkaNabidky;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final styl = _pismo(palette.text, 14);
    // Hodnota mimo nabídku (volby se teprve načítají) = první možnost.
    final index = math.max(0, volby.indexWhere((v) => v.$1 == hodnota));
    return Container(
      height: _vyskaPole,
      padding: const EdgeInsets.only(left: 12, right: 6),
      decoration: _ramecekPole(context),
      child: LayoutBuilder(
        builder: (context, rozmery) => DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            value: index,
            isExpanded: true,
            isDense: true,
            menuWidth: math.max(rozmery.maxWidth + 32, sirkaNabidky),
            menuMaxHeight: 420,
            borderRadius: _zaobleniPole,
            dropdownColor: palette.card,
            icon: Icon(
              Icons.keyboard_arrow_down,
              size: 20,
              color: palette.text,
            ),
            style: styl,
            selectedItemBuilder: (_) => [
              for (final (_, popisek) in volby)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    popisek,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: styl,
                  ),
                ),
            ],
            items: [
              for (final (i, (_, popisek)) in volby.indexed)
                DropdownMenuItem(
                  value: i,
                  child: Text(
                    popisek,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (i) {
              if (i != null && i != index) onZmena(volby[i].$1);
            },
          ),
        ),
      ),
    );
  }
}

/// Textové pole (`pole`).
class PoleTextu extends StatelessWidget {
  const PoleTextu({
    super.key,
    required this.controller,
    required this.napoveda,
    this.onZmena,
    this.onPotvrdit,
    this.maxDelka,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String napoveda;
  final ValueChanged<String>? onZmena;
  final ValueChanged<String>? onPotvrdit;
  final int? maxDelka;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    OutlineInputBorder okraj(Color barva) => OutlineInputBorder(
      borderRadius: _zaobleniPole,
      borderSide: BorderSide(color: barva, width: 1.5),
    );
    return TextField(
      controller: controller,
      onChanged: onZmena,
      onSubmitted: onPotvrdit,
      maxLength: maxDelka,
      autofocus: autofocus,
      autocorrect: false,
      style: _pismo(palette.text, 14),
      decoration: InputDecoration(
        isDense: true,
        counterText: '',
        hintText: napoveda,
        hintStyle: _pismo(palette.muted, 14),
        filled: true,
        fillColor: palette.card,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 11.5,
        ),
        enabledBorder: okraj(palette.hairline2),
        focusedBorder: okraj(AppColors.accent),
      ),
    );
  }
}

/// Druh tlačítka - textové je jen nápis s ikonou.
enum VzhledTlacitka { textove, textoveNebezpecne, hlavni, nebezpecne }

/// Tlačítko (`tlacitko`).
class TlacitkoStranky extends StatelessWidget {
  const TlacitkoStranky({
    super.key,
    required this.popisek,
    required this.onTap,
    this.ikona,
    this.ikonaVpravo = false,
    this.vzhled = VzhledTlacitka.textove,
  });

  final String popisek;
  final VoidCallback? onTap;
  final IconData? ikona;
  final bool ikonaVpravo;
  final VzhledTlacitka vzhled;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final barvy = BarvyWebu.of(context);
    final (pozadi, text) = switch (vzhled) {
      VzhledTlacitka.textove => (Colors.transparent, palette.text),
      VzhledTlacitka.textoveNebezpecne => (Colors.transparent, barvy.nebezpeci),
      VzhledTlacitka.hlavni => (barvy.hlavniTlacitko, Colors.white),
      VzhledTlacitka.nebezpecne => (AppColors.danger, Colors.white),
    };
    final znak = ikona == null ? null : Icon(ikona, size: 18);
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        backgroundColor: pozadi,
        foregroundColor: text,
        disabledForegroundColor: text.withValues(alpha: 0.35),
        disabledBackgroundColor: pozadi.withValues(alpha: pozadi.a * 0.35),
        shape: RoundedRectangleBorder(borderRadius: _zaobleniPole),
        textStyle: _pismo(text, 14, FontWeight.w600),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (!ikonaVpravo) ?znak,
          // Velké písmo v systému - popisek se zkrátí, nepřeteče.
          Flexible(
            child: Text(popisek, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          if (ikonaVpravo) ?znak,
        ],
      ),
    );
  }
}

/// Sloupec tabulky. Tabulka vyplní šířku karty: každý sloupec má aspoň
/// [min] a zbytek se rozdělí podle [podil]. Co se nevejde, jde posunout
/// do strany.
class SloupecTabulky {
  const SloupecTabulky(
    this.nadpis, {
    required this.min,
    required this.podil,
    this.vpravo = false,
    this.razeni,
  });

  final String nadpis;
  final double min;
  final double podil;

  /// Čísla - zarovnat vpravo.
  final bool vpravo;

  /// Kód řazení pro službu; bez něj podle sloupce řadit nejde.
  final String? razeni;
}

class RadekTabulky {
  const RadekTabulky({
    this.key,
    required this.bunky,
    this.onTap,
    this.vybrany = false,
    this.tooltip,
    this.detail,
  });

  final Key? key;
  final List<Widget> bunky;
  final VoidCallback? onTap;
  final bool vybrany;
  final String? tooltip;

  /// Rozbalený řádek pod tímhle, přes celou šířku.
  final Widget? detail;
}

/// Tabulka (`mon-tabulka`).
class TabulkaStranky extends StatelessWidget {
  const TabulkaStranky({
    super.key,
    required this.sloupce,
    required this.radky,
    this.razeni,
    this.vzestupne = false,
    this.onRazeni,
  });

  final List<SloupecTabulky> sloupce;
  final List<RadekTabulky> radky;

  /// Podle kterého sloupce je seřazeno ([SloupecTabulky.razeni]).
  final String? razeni;
  final bool vzestupne;
  final ValueChanged<String>? onRazeni;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    // Větší písmo v systému = širší sloupce, ať se čísla nelámou.
    final zvetseni = MediaQuery.textScalerOf(context).scale(13.5) / 13.5;
    return LayoutBuilder(
      builder: (context, rozmery) {
        final nejmene = sloupce.fold(0.0, (s, x) => s + x.min * zvetseni);
        final podilu = sloupce.fold(0.0, (s, x) => s + x.podil);
        final sirka = math.max(nejmene, rozmery.maxWidth);
        final sirky = [
          for (final s in sloupce)
            s.min * zvetseni + (sirka - nejmene) * s.podil / podilu,
        ];
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: sirka,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: palette.hairline2),
                    ),
                  ),
                  child: Row(
                    children: [
                      for (final (i, s) in sloupce.indexed)
                        SizedBox(width: sirky[i], child: _hlavicka(context, s)),
                    ],
                  ),
                ),
                for (final r in radky) ..._radek(context, r, sirky),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _hlavicka(BuildContext context, SloupecTabulky s) {
    final palette = context.palette;
    final aktivni = s.razeni != null && s.razeni == razeni;
    final obsah = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        mainAxisAlignment: s.vpravo
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          Flexible(
            child: Text(
              s.nadpis,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: _pismo(palette.muted, 12, FontWeight.w600),
            ),
          ),
          if (aktivni) ...[
            const SizedBox(width: 2),
            Icon(
              vzestupne ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
              size: 16,
              color: palette.muted,
            ),
          ],
        ],
      ),
    );
    final kod = s.razeni;
    if (kod == null || onRazeni == null) return obsah;
    return InkWell(
      key: Key('razeni-$kod'),
      onTap: () => onRazeni!(kod),
      child: obsah,
    );
  }

  List<Widget> _radek(
    BuildContext context,
    RadekTabulky r,
    List<double> sirky,
  ) {
    final palette = context.palette;
    final vybrana = BarvyWebu.of(context).vybranyRadek;
    BoxDecoration pozadi({required bool vybrany}) => BoxDecoration(
      color: vybrany ? vybrana : null,
      border: Border(bottom: BorderSide(color: palette.hairline)),
    );
    Widget radek = Ink(
      decoration: pozadi(vybrany: r.vybrany),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, bunka) in r.bunky.indexed)
            Container(
              width: sirky[i],
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              alignment: sloupce[i].vpravo ? Alignment.topRight : null,
              child: DefaultTextStyle.merge(
                style: _pismo(palette.text, 13.5).copyWith(
                  fontFeatures: sloupce[i].vpravo
                      ? const [FontFeature.tabularFigures()]
                      : null,
                ),
                textAlign: sloupce[i].vpravo ? TextAlign.right : null,
                child: bunka,
              ),
            ),
        ],
      ),
    );
    if (r.onTap != null) radek = InkWell(onTap: r.onTap, child: radek);
    if (r.tooltip != null) radek = Tooltip(message: r.tooltip, child: radek);
    return [
      Material(key: r.key, color: Colors.transparent, child: radek),
      if (r.detail != null)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: pozadi(vybrany: true),
          child: r.detail,
        ),
    ];
  }
}

/// Buňka se dvěma řádky: hlavní text a pod ním malý tlumený.
class DvaRadky extends StatelessWidget {
  const DvaRadky(this.hlavni, this.maly, {super.key});

  final Widget hlavni;
  final String maly;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      hlavni,
      if (maly.isNotEmpty) Text(maly, style: malyText(context)),
    ],
  );
}

/// Text buňky, který se nemá lámat (čas, doba).
class NezalomenyText extends StatelessWidget {
  const NezalomenyText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.fade,
    style: style,
  );
}

/// Odkaz v buňce - číslo zakázky, SPZ.
class OdkazTabulky extends StatelessWidget {
  const OdkazTabulky(this.text, {super.key, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Text(
      text,
      style: TextStyle(
        color: BarvyWebu.of(context).odkaz,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// Odkud přišel požadavek - Aplikace, Web, Plánovač.
class StitekKlienta extends StatelessWidget {
  const StitekKlienta(this.popisek, {super.key});

  final String popisek;

  @override
  Widget build(BuildContext context) {
    final barvy = BarvyWebu.of(context).klienti;
    final (pozadi, text) = barvy[popisek] ?? barvy['Aplikace']!;
    return Align(
      alignment: Alignment.topLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: ShapeDecoration(
          color: pozadi,
          shape: const StadiumBorder(),
        ),
        child: Text(
          popisek,
          maxLines: 1,
          softWrap: false,
          style: _pismo(text, 11.5, FontWeight.w600),
        ),
      ),
    );
  }
}

/// Načítání s textem.
class NacitaniStranky extends StatelessWidget {
  const NacitaniStranky(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Row(
      children: [
        const SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
        const SizedBox(width: 10),
        Flexible(child: Text(text, style: _pismo(context.palette.muted, 14))),
      ],
    ),
  );
}

/// Chyba načtení: formátovaná hláška ze služby, jinak červený text.
class ChybaStranky extends StatelessWidget {
  const ChybaStranky(this.chyba, {super.key, required this.nahradni});

  final Object? chyba;

  /// Text, když chyba není od služby.
  final String nahradni;

  @override
  Widget build(BuildContext context) {
    final zobrazeni = zobrazeniChyby(chyba);
    if (zobrazeni != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: HlaskaChyby(zobrazeni),
      );
    }
    return Text(switch (chyba) {
      ServiceOrderException(:final message) => message,
      _ => nahradni,
    }, style: _pismo(BarvyWebu.of(context).nebezpeci, 13));
  }
}

/// Prázdná stránka nebo chybějící právo.
class PrazdnoStranky extends StatelessWidget {
  const PrazdnoStranky({
    super.key,
    required this.ikona,
    required this.nadpis,
    this.text,
  });

  final IconData ikona;
  final String nadpis;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      constraints: const BoxConstraints(minHeight: 200),
      padding: const EdgeInsets.all(32),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Icon(ikona, size: 40, color: palette.muted),
          Text(
            nadpis,
            textAlign: TextAlign.center,
            style: _pismo(palette.text, 16, FontWeight.w700),
          ),
          if (text != null)
            Text(
              text!,
              textAlign: TextAlign.center,
              style: _pismo(palette.muted, 13),
            ),
        ],
      ),
    );
  }
}

/// Otevře [OknoStranky] se ztmavením jako na webu.
Future<T?> ukazOkno<T>(BuildContext context, WidgetBuilder okno) =>
    showDialog<T>(
      context: context,
      barrierColor: const Color(0x7304121F),
      builder: okno,
    );

/// Okno uprostřed (`okno`) - nadpis, křížek, obsah a případně tlačítka.
class OknoStranky extends StatelessWidget {
  const OknoStranky({
    super.key,
    required this.nadpis,
    this.podnadpis,
    required this.child,
    this.akce = const [],
    this.sirka = 520,
  });

  final String nadpis;
  final String? podnadpis;
  final Widget child;
  final List<Widget> akce;
  final double sirka;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Dialog(
      backgroundColor: palette.card,
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.all(
        MediaQuery.sizeOf(context).width < 600 ? 12 : 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      constraints: BoxConstraints(maxWidth: sirka),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 20, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nadpis,
                        style: _pismo(palette.text, 18, FontWeight.w700),
                      ),
                      if (podnadpis != null) ...[
                        const SizedBox(height: 2),
                        Text(podnadpis!, style: _pismo(palette.muted, 13)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                KulateTlacitko(
                  ikona: Icons.close,
                  popis: 'Zavřít',
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
              child: DefaultTextStyle.merge(
                style: _pismo(palette.text, 14),
                child: child,
              ),
            ),
          ),
          if (akce.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: akce,
              ),
            ),
        ],
      ),
    );
  }
}
