import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/log/popis_kliku.dart';
import '../core/theme/app_theme.dart';
import '../features/fotodokumentace/presentation/controllers/fotky_providers.dart';
import '../features/settings/presentation/controllers/nastaveni_controller.dart';
import '../features/settings/presentation/controllers/nastaveni_uctu_provider.dart';
import 'log_udalosti_provider.dart';
import 'router.dart';
import 'package:flutter/services.dart';

/// Kořen appky. Světlý i tmavý režim si volí uživatel v nastavení,
/// výchozí je podle systému. Hlavičky obrazovek jsou ve tmavém režimu
/// firemní navy, ve světlém bílé.
class RenoWorkshopApp extends ConsumerWidget {
  const RenoWorkshopApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Výchozí filtr, pohled plánovače… z účtu - po přihlášení.
    ref.watch(nastaveniUctuProvider);
    // Fotky, které se minule nestihly nahrát - taky po přihlášení.
    ref.watch(obnovaFotekProvider);
    ref.watch(sledovaniNavratuProvider);
    return MaterialApp.router(
      title: 'RenoWorkshop',
      debugShowCheckedModeBanner: false,
      routerConfig: ref.watch(routerProvider),
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(nastaveniProvider).vzhled.themeMode,
      // Hodiny a baterie podle hlavičky: na bílé tmavé, na navy bílé.
      // Tmavé obrazovky (přihlášení, skener) si nastavují bílé samy.
      // Každé klepnutí na tlačítko, záložku, menu… do logu událostí.
      builder: (context, child) => SledovaniKliku(
        onKlik: (detail) => ref.read(logUdalostiProvider).klik(detail),
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: context.isDarkMode
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          child: child!,
        ),
      ),
      locale: const Locale('cs', 'CZ'),
      supportedLocales: const [Locale('cs', 'CZ')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
