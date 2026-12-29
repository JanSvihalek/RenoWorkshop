import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Drobnosti, které umí jen telefon sám: nechat svítit displej a otevřít
/// nastavení aplikace. Protějšek je v `AppDelegate.swift`
/// a `MainActivity.kt`.
class KanalZarizeni {
  const KanalZarizeni();

  static const _kanal = MethodChannel('renoworkshop/zarizeni');

  /// Displej sám nezhasne, dokud se to nevypne.
  Future<void> nezhasinej(bool zapnuto) => _zavolej('nezhasinej', zapnuto);

  /// Nastavení telefonu na stránce aplikace - tam se povoluje fotoaparát.
  Future<void> otevriNastaveni() => _zavolej('otevriNastaveni');

  Future<void> _zavolej(String metoda, [Object? argument]) async {
    try {
      await _kanal.invokeMethod<void>(metoda, argument);
    } on Exception {
      // Displej zhasne jako obvykle, nastavení si člověk otevře sám.
    }
  }
}

final kanalZarizeniProvider = Provider<KanalZarizeni>(
  (ref) => const KanalZarizeni(),
);
