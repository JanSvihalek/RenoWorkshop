import 'package:flutter/material.dart';

import '../layout/rozlozeni.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';
import '../theme/dimens.dart';
import 'odznak_poctu.dart';
import 'workshop_bottom_nav.dart';

/// Svislý navigační pruh pro tablet.
///
/// Na tabletu u stání je obrazovka na šířku a spodní lišta by ukrajovala
/// z výšky, které je málo. Pruh vlevo ji nechá celou seznamu a detailu
/// a drží se blízko ruky, která tablet přidržuje.
///
/// Zůstává tmavý i ve světlém motivu: odděluje navigaci od obsahu
/// a odpovídá hlavičkám, které jsou navy v obou motivech.
class WorkshopSideNav extends StatelessWidget {
  const WorkshopSideNav({
    super.key,
    required this.active,
    required this.onSelect,
    required this.onVyhledat,
    this.onAplikace,
    this.zobrazitAdmin = false,
    this.zobrazitReporty = false,
    this.pocetZmen = 0,
    this.kompaktni = false,
  });

  final WorkshopTab active;
  final ValueChanged<WorkshopTab> onSelect;

  /// Položka Vyhledat - jen otevře skener, výsledek je v seznamu zakázek.
  final VoidCallback onVyhledat;

  /// Přepínač aplikací (Zakázky / Plán klempírny) - pod záložkami,
  /// oddělený, protože vede jinam než do appky. `null` = není.
  final VoidCallback? onAplikace;

  /// Záložka Admin - jen pro admina.
  final bool zobrazitAdmin;

  /// Záložka Reporty - admin a vedoucí s právem u pořadače.
  final bool zobrazitReporty;

  /// Zakázky s novou změnou od kolegů - číslo u Zakázek; 0 = bez čísla.
  final int pocetZmen;

  /// Telefon na šířku: užší pruh (72 px), menší logo a položky nahoře
  /// těsně pod sebou, ať se vejdou i do 390 px výšky.
  final bool kompaktni;

  static const _polozky = [
    (
      WorkshopTab.orders,
      'Zakázky',
      Icons.assignment_outlined,
      Icons.assignment,
    ),
    (
      WorkshopTab.reporty,
      'Reporty',
      Icons.insert_chart_outlined,
      Icons.insert_chart,
    ),
    (
      WorkshopTab.settings,
      'Nastavení',
      Icons.settings_outlined,
      Icons.settings,
    ),
    (
      WorkshopTab.admin,
      'Admin',
      Icons.admin_panel_settings_outlined,
      Icons.admin_panel_settings,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final tmava = context.isDarkMode;
    if (kompaktni) return _kompaktni(context);
    return RamNavigace(
      // Bílý klíč - na bílé liště na navy dlaždici jako ikona aplikace.
      // Pevný rozměr - dokud se obrázek nenačte, dlaždice nesmí
      // splasknout do čárky.
      logo: Container(
        width: tmava ? null : 40,
        height: tmava ? null : 40,
        padding: EdgeInsets.all(tmava ? 0 : 4),
        decoration: BoxDecoration(
          color: tmava ? null : AppColors.primary,
          borderRadius: BorderRadius.circular(Radii.button),
        ),
        child: Image.asset(
          'assets/icon/png/adaptive/renoworkshop-foreground-432.png',
          height: tmava ? 34 : 32,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        ),
      ),
      onAplikace: onAplikace,
      polozky: [
        for (final (tab, popisek, ikona, ikonaAktivni) in _polozky)
          if ((tab != WorkshopTab.admin || zobrazitAdmin) &&
              (tab != WorkshopTab.reporty || zobrazitReporty)) ...[
            PolozkaNavigace(
              popisek: popisek,
              ikona: tab == active ? ikonaAktivni : ikona,
              jeAktivni: tab == active,
              onTap: () => onSelect(tab),
              pocet: tab == WorkshopTab.orders ? pocetZmen : 0,
            ),
            if (tab == WorkshopTab.orders)
              PolozkaNavigace(
                key: const Key('nav-vyhledat'),
                popisek: 'Vyhledat',
                ikona: Icons.document_scanner_outlined,
                jeAktivni: false,
                onTap: onVyhledat,
              ),
          ],
      ],
    );
  }
}

/// Rám svislého pruhu na tabletu: logo, položky pod sebou, pod linkou
/// Aplikace. Zakázky i plánovač klempírny mají stejný.
///
/// Iniciály přihlášeného tu nejsou - jsou v hlavičce zakázek i s volbou
/// vzhledu, dvakrát vedle sebe působily jako chyba.
class RamNavigace extends StatelessWidget {
  const RamNavigace({
    super.key,
    required this.logo,
    required this.polozky,
    this.onAplikace,
  });

  final Widget logo;
  final List<Widget> polozky;

  /// Přepínač aplikací. `null` = není.
  final VoidCallback? onAplikace;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      // I s okrajem displeje vlevo - obsah odsadí SafeArea.
      width: context.sirkaNavigace,
      decoration: BoxDecoration(
        color: palette.hlavicka,
        border: context.isDarkMode
            ? null
            : Border(right: BorderSide(color: palette.hairline2)),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            const SizedBox(height: Insets.xl),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Insets.base),
              child: logo,
            ),
            const SizedBox(height: Insets.xxl),
            for (final polozka in polozky) ...[
              polozka,
              const SizedBox(height: Insets.sm),
            ],
            if (onAplikace case final otevri?) ...[
              const SizedBox(height: Insets.sm),
              Container(width: 32, height: 1, color: palette.hairline2),
              const SizedBox(height: Insets.md),
              PolozkaNavigace(
                key: const Key('nav-aplikace'),
                popisek: 'Aplikace',
                ikona: Icons.apps_rounded,
                jeAktivni: false,
                onTap: otevri,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

extension on WorkshopSideNav {
  /// Pruh pro telefon na šířku: 72 px, logo 36 px, položky 60 px široké
  /// s mezerou 4 px; při malé výšce se posouvá.
  Widget _kompaktni(BuildContext context) {
    final palette = context.palette;
    final tmava = context.isDarkMode;
    return Container(
      // 72 px a okraj displeje vlevo (výřez iPhonu) - obsah odsadí SafeArea.
      width: context.sirkaNavigace,
      // Přes celou výšku - posuvný obsah by pruh jinak zkrátil na svou výšku.
      height: double.infinity,
      decoration: BoxDecoration(
        color: palette.hlavicka,
        border: tmava
            ? null
            : Border(right: BorderSide(color: palette.hairline2)),
      ),
      child: SafeArea(
        right: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: Insets.base),
          child: Column(
            children: [
              Container(
                width: 36,
                height: 36,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: tmava ? null : AppColors.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Image.asset(
                  'assets/icon/png/adaptive/renoworkshop-foreground-432.png',
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                ),
              ),
              const SizedBox(height: Insets.base),
              for (final (tab, popisek, ikona, ikonaAktivni)
                  in WorkshopSideNav._polozky)
                if ((tab != WorkshopTab.admin || zobrazitAdmin) &&
                    (tab != WorkshopTab.reporty || zobrazitReporty)) ...[
                  PolozkaNavigace(
                    popisek: popisek,
                    ikona: tab == active ? ikonaAktivni : ikona,
                    jeAktivni: tab == active,
                    onTap: () => onSelect(tab),
                    pocet: tab == WorkshopTab.orders ? pocetZmen : 0,
                    kompaktni: true,
                  ),
                  const SizedBox(height: 4),
                  if (tab == WorkshopTab.orders) ...[
                    PolozkaNavigace(
                      key: const Key('nav-vyhledat'),
                      popisek: 'Vyhledat',
                      ikona: Icons.document_scanner_outlined,
                      jeAktivni: false,
                      onTap: onVyhledat,
                      kompaktni: true,
                    ),
                    const SizedBox(height: 4),
                  ],
                ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Jedna položka svislého pruhu - ikona a popisek pod ní.
class PolozkaNavigace extends StatelessWidget {
  const PolozkaNavigace({
    super.key,
    required this.popisek,
    required this.ikona,
    required this.jeAktivni,
    required this.onTap,
    this.pocet = 0,
    this.kompaktni = false,
  });

  final String popisek;
  final IconData ikona;
  final bool jeAktivni;
  final VoidCallback onTap;
  final int pocet;

  /// Telefon na šířku: 60 px široká, svisle 6 px, popisek 10 px.
  final bool kompaktni;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      selected: jeAktivni,
      label: popisek,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: kompaktni ? 60 : null,
          // Krátký popisek (Plán) má dlaždici jako ostatní.
          constraints: BoxConstraints(minWidth: kompaktni ? 60 : 56),
          margin: kompaktni
              ? null
              : const EdgeInsets.symmetric(horizontal: Insets.sm),
          padding: EdgeInsets.symmetric(
            vertical: kompaktni ? 6 : Insets.base,
            horizontal: Insets.xs,
          ),
          decoration: BoxDecoration(
            color: jeAktivni ? palette.hlavickaPrvek : Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.card),
          ),
          child: Column(
            children: [
              OdznakPoctu(
                pocet: pocet,
                child: Icon(
                  ikona,
                  size: 22,
                  color: jeAktivni
                      ? palette.naHlavicce
                      : palette.naHlavicceTlumene,
                ),
              ),
              SizedBox(height: kompaktni ? 2 : 4),
              // Delší popisek („Nastavení") se radši zmenší, než aby se
              // dotýkal okrajů dlaždice nebo se zalomil.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  popisek,
                  maxLines: 1,
                  softWrap: false,
                  style: AppTextStyles.metaSmall.copyWith(
                    fontSize: kompaktni ? 10 : 10.5,
                    color: jeAktivni
                        ? palette.naHlavicce
                        : palette.naHlavicceTlumene,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
