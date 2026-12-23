import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../platform/platform_info.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';
import 'odznak_poctu.dart';

/// Záložky spodní navigace.
///
/// Pořadí je zároveň pořadí větví v routeru (`StatefulShellRoute`).
enum WorkshopTab { orders, reporty, settings, admin }

/// Spodní navigace dílny.
class WorkshopBottomNav extends StatelessWidget {
  const WorkshopBottomNav({
    super.key,
    required this.active,
    required this.onSelect,
    required this.onVyhledat,
    required this.onAplikace,
    this.zobrazitAdmin = false,
    this.zobrazitReporty = false,
    this.pocetZmen = 0,
  });

  final WorkshopTab active;
  final ValueChanged<WorkshopTab> onSelect;

  /// Položka Vyhledat - jen otevře skener, výsledek je v seznamu zakázek.
  final VoidCallback onVyhledat;

  /// Přepínač aplikací (Zakázky / Plán klempírny) - poslední v liště, na
  /// všech záložkách (Jan 23. 12. 2026).
  final VoidCallback onAplikace;

  /// Záložka Admin - jen pro admina.
  final bool zobrazitAdmin;

  /// Záložka Reporty - admin a vedoucí s právem u pořadače.
  final bool zobrazitReporty;

  /// Zakázky s novou změnou od kolegů - číslo u Zakázek; 0 = bez čísla.
  final int pocetZmen;

  static const List<_NavItem> _items = [
    _NavItem(
      WorkshopTab.orders,
      'Zakázky',
      Icons.assignment_outlined,
      Icons.assignment,
    ),
    _NavItem(
      WorkshopTab.reporty,
      'Reporty',
      Icons.insert_chart_outlined,
      Icons.insert_chart,
    ),
    _NavItem(
      WorkshopTab.settings,
      'Nastavení',
      Icons.settings_outlined,
      Icons.settings,
    ),
    _NavItem(
      WorkshopTab.admin,
      'Admin',
      Icons.admin_panel_settings_outlined,
      Icons.admin_panel_settings,
    ),
  ];

  /// Není to záložka, ale akce - proto chybí mezi větvemi routeru. `tab` se
  /// u ní nepoužívá.
  static const _vyhledat = _NavItem(
    WorkshopTab.orders,
    'Vyhledat',
    Icons.document_scanner_outlined,
    Icons.document_scanner_outlined,
  );

  @override
  Widget build(BuildContext context) {
    return RamSpodniNavigace(
      polozky: [
        for (final item in _items) ...[
          if ((item.tab != WorkshopTab.admin || zobrazitAdmin) &&
              (item.tab != WorkshopTab.reporty || zobrazitReporty))
            PolozkaSpodniNavigace(
              popisek: item.label,
              ikona: item.icon,
              ikonaAktivni: item.activeIcon,
              jeAktivni: item.tab == active,
              pocet: item.tab == WorkshopTab.orders ? pocetZmen : 0,
              onTap: item.tab == active ? null : () => onSelect(item.tab),
            ),
          if (item.tab == WorkshopTab.orders)
            PolozkaSpodniNavigace(
              key: const Key('nav-vyhledat'),
              popisek: _vyhledat.label,
              ikona: _vyhledat.icon,
              jeAktivni: false,
              onTap: onVyhledat,
            ),
        ],
        PolozkaSpodniNavigace(
          key: const Key('nav-aplikace'),
          popisek: 'Aplikace',
          ikona: Icons.apps_rounded,
          jeAktivni: false,
          onTap: onAplikace,
        ),
      ],
    );
  }
}

/// Lišta dole - stejná v zakázkách i v plánovači na telefonu.
class RamSpodniNavigace extends StatelessWidget {
  const RamSpodniNavigace({super.key, required this.polozky});

  final List<Widget> polozky;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isIOS = context.isIOS;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: EdgeInsets.only(
            top: isIOS ? 9 : 10,
            left: 8,
            right: 8,
            bottom: bottomInset + (isIOS ? 8 : 10),
          ),
          decoration: BoxDecoration(
            color: palette.card.withValues(alpha: 0.94),
            border: Border(top: BorderSide(color: palette.hairline)),
          ),
          child: Row(
            children: [for (final polozka in polozky) Expanded(child: polozka)],
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.tab, this.label, this.icon, this.activeIcon);

  final WorkshopTab tab;
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// Položka lišty dole - ikona s popiskem.
class PolozkaSpodniNavigace extends StatelessWidget {
  const PolozkaSpodniNavigace({
    super.key,
    required this.popisek,
    required this.ikona,
    this.ikonaAktivni,
    required this.jeAktivni,
    required this.onTap,
    this.pocet = 0,
  });

  final String popisek;
  final IconData ikona;

  /// Plná ikona vybrané položky (jen Android).
  final IconData? ikonaAktivni;
  final bool jeAktivni;
  final VoidCallback? onTap;
  final int pocet;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isIOS = context.isIOS;
    final activeColor = context.isDarkMode
        ? AppColors.accent
        : AppColors.primary;
    final color = jeAktivni ? activeColor : palette.muted;

    return Semantics(
      button: true,
      selected: jeAktivni,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OdznakPoctu(
              pocet: pocet,
              child: Icon(
                // Android: aktivní ikona plná, iOS: vždy outline.
                jeAktivni && !isIOS ? ikonaAktivni ?? ikona : ikona,
                size: isIOS ? 22 : 24,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            // Při větším písmu v zařízení se zmenší, ať je popisek celý.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                popisek,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: AppFonts.sans,
                  fontSize: isIOS ? 10.5 : 11.5,
                  fontWeight: jeAktivni ? FontWeight.w600 : FontWeight.w500,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
