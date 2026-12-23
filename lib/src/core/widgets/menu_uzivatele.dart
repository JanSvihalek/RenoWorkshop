import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Avatar v hlavičce otevře Nastavení - jako na webu (Jan 15. 12. 2026).
/// Vzhled se přepíná tam, rychlá nabídka u avataru zrušena.
class MenuUzivatele extends StatelessWidget {
  const MenuUzivatele({
    super.key,
    required this.jmeno,
    required this.email,
    required this.initials,
    this.velikost = 34,
  });

  final String? jmeno;
  final String? email;
  final String initials;
  final double velikost;

  @override
  Widget build(BuildContext context) {
    final popis = ['Nastavení', ?jmeno, ?email].join('\n');
    return Tooltip(
      message: popis,
      child: Semantics(
        button: true,
        label: 'Nastavení',
        child: InkWell(
          key: const Key('menu-uzivatele'),
          customBorder: const CircleBorder(),
          onTap: () => context.go(AppRoutes.settings),
          child: _Kolecko(initials: initials, velikost: velikost),
        ),
      ),
    );
  }
}

class _Kolecko extends StatelessWidget {
  const _Kolecko({required this.initials, this.velikost = 34});

  final String initials;
  final double velikost;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: velikost,
      height: velikost,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.accent,
        shape: BoxShape.circle,
      ),
      child: Text(
        initials,
        style: const TextStyle(
          fontFamily: AppFonts.sans,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }
}
