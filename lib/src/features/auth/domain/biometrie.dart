import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:local_auth/local_auth.dart' show BiometricType;

/// Čím se na zařízení odemyká - a jak se tomu na přihlášení říká.
///
/// Jediné místo s názvy: obrazovka si odsud jen bere texty a ikonu. Když
/// typ nejde spolehlivě zjistit, platí [obecna] - Face ID se nikdy
/// neukazuje odhadem.
enum DruhBiometrie {
  faceId(
    obliceje: true,
    odemknout: 'Odemknout přes Face ID',
    znovu: 'Zkusit Face ID znovu',
    neuspech: 'Face ID vás nepoznalo',
    zablokovano: 'Face ID je zablokované',
    priste: 'Příště už bude stačit Face ID.',
  ),
  touchId(
    obliceje: false,
    odemknout: 'Odemknout přes Touch ID',
    znovu: 'Zkusit Touch ID znovu',
    neuspech: 'Touch ID vás nepoznalo',
    zablokovano: 'Touch ID je zablokované',
    priste: 'Příště už bude stačit Touch ID.',
  ),
  obecna(
    obliceje: false,
    odemknout: 'Odemknout biometricky',
    znovu: 'Zkusit znovu',
    neuspech: 'Ověření se nepovedlo',
    zablokovano: 'Ověření je zablokované',
    priste: 'Příště už bude stačit biometrie.',
  );

  const DruhBiometrie({
    required this.obliceje,
    required this.odemknout,
    required this.znovu,
    required this.neuspech,
    required this.zablokovano,
    required this.priste,
  });

  /// Ikona: obličej v rámečku, jinak otisk prstu.
  final bool obliceje;

  /// Hlavní tlačítko.
  final String odemknout;

  /// Hlavní tlačítko po neúspěchu.
  final String znovu;

  /// Nadpis upozornění po neúspěchu.
  final String neuspech;

  /// Nadpis upozornění po příliš mnoha pokusech.
  final String zablokovano;

  /// Věta pod prvním přihlášením.
  final String priste;

  /// Z toho, co hlásí zařízení. `null` = biometrie není nebo není nastavená.
  ///
  /// Android vrací jen sílu ověření (weak / strong), ne jestli je to otisk
  /// nebo obličej - proto obecné texty.
  static DruhBiometrie? zeZarizeni(
    TargetPlatform platforma,
    List<BiometricType> nastavene,
  ) {
    if (nastavene.isEmpty) return null;
    if (platforma != TargetPlatform.iOS || nastavene.length > 1) return obecna;
    return switch (nastavene.single) {
      BiometricType.face => faceId,
      BiometricType.fingerprint => touchId,
      _ => obecna,
    };
  }
}
