import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../orders/presentation/controllers/orders_providers.dart';

export '../../../orders/presentation/controllers/orders_providers.dart'
    show buildSeSluzbouProvider, pouzivaApiProvider;

/// Dostupnost služby - v nastavení a pro upozornění na přihlášení.
enum StavServeru {
  /// Dotaz na službu ještě běží.
  zjistuje('Zjišťuji…'),

  /// Služba odpověděla - technik je na firemní síti.
  online('Připojeno'),

  /// Služba neodpovídá: telefon je mimo firemní síť, nebo služba neběží.
  nedostupny('Nedostupný'),

  /// Build bez API nebo zapnutá ukázková data - na server se neptá.
  ukazka('Ukázková data');

  const StavServeru(this.popisek);

  final String popisek;
}

/// Jak často se to zkouší znovu, dokud server neodpovídá. Technik zapne
/// wi-fi a čeká u přihlašovací obrazovky - má se to spravit samo, bez
/// zavírání aplikace.
const opakovaniDotazu = Duration(seconds: 5);

/// Jak často se ověřuje, že spojení pořád trvá. Bez toho by po vypnutí
/// wi-fi dál svítilo „připojeno", dokud by se na stav nikdo neklepl.
const kontrolaSpojeni = Duration(seconds: 15);

/// Dostupnost služby. Ptá se na `/health`, tedy bez přihlášení - smysl to
/// má právě předtím, než se technik přihlásí.
final stavServeruProvider = FutureProvider.autoDispose<StavServeru>((
  ref,
) async {
  if (!ref.watch(pouzivaApiProvider)) return StavServeru.ukazka;
  final bezi = await ref.watch(serviceOrderDataSourceProvider).serverBezi();

  // Ptá se znovu, dokud stav někdo zobrazuje (autoDispose) - bez spojení
  // často, ať se po zapnutí wi-fi spraví hned, se spojením méně.
  final timer = Timer(
    bezi ? kontrolaSpojeni : opakovaniDotazu,
    ref.invalidateSelf,
  );
  ref.onDispose(timer.cancel);
  return bezi ? StavServeru.online : StavServeru.nedostupny;
});

/// Verze aplikace i s číslem buildu, např. `1.2.0 (73)`. Bere se ze
/// skutečného balíčku, ne z natvrdo psaného textu - jinak by čísla
/// v hlášení chyb nikomu nepomohla.
final verzeAplikaceProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  final build = info.buildNumber;
  return build.isEmpty ? info.version : '${info.version} ($build)';
});
