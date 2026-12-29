import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Drobnosti, které umí jen telefon sám: nechat svítit displej, otevřít
/// nastavení aplikace a převést video. Protějšek je v `AppDelegate.swift`
/// a `MainActivity.kt`.
class KanalZarizeni {
  const KanalZarizeni();

  static const _kanal = MethodChannel('renoworkshop/zarizeni');

  /// Displej sám nezhasne, dokud se to nevypne.
  Future<void> nezhasinej(bool zapnuto) => _zavolej('nezhasinej', zapnuto);

  /// Nastavení telefonu na stránce aplikace - tam se povoluje fotoaparát.
  Future<void> otevriNastaveni() => _zavolej('otevriNastaveni');

  /// Převede video do H.264, které přehraje i Edge a Chrome na počítači.
  /// Umí to jen iPhone a iPad - Android v něm natáčí rovnou.
  Future<bool> prevedVideo({required String z, required String na}) async {
    try {
      return await _kanal.invokeMethod<bool>('prevedVideo', {
            'z': z,
            'na': na,
          }) ??
          false;
    } on Exception {
      return false;
    }
  }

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
