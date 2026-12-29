import 'employee.dart';

/// Způsob přihlášení nabízený na login obrazovce.
enum SignInMethod {
  /// Firemní účet přes Microsoft Entra ID (Firebase Auth + OIDC).
  microsoftSso,

  /// Odemčení uloženého přihlášení biometrií.
  biometric,
}

/// Proč poslední pokus neskončil přihlášením - žluté upozornění.
enum DruhUpozorneni {
  /// Zařízení uživatele nepoznalo, jde to zkusit znovu.
  biometrieNeuspela,

  /// Po více pokusech biometrii zablokovalo zařízení.
  biometrieZablokovana,

  /// Zařízení se nespojilo se službou RenoWorkshopu.
  nedostupna,

  /// Uběhla doba, po které je nutné nové přihlášení přes Microsoft.
  vyprselo,

  /// Okno Microsoftu na iOS se zavřelo bez přihlášení. Od zrušení nejde
  /// poznat chybu Firebase „missing initial state" (firebase-ios-sdk
  /// #16277), po které druhý pokus obvykle projde.
  nedokonceno,

  /// Všechno ostatní, s textem chyby.
  chyba,
}

class UpozorneniPrihlaseni {
  const UpozorneniPrihlaseni(this.druh, {this.zprava, this.pokus});

  final DruhUpozorneni druh;

  /// Text chyby u [DruhUpozorneni.chyba].
  final String? zprava;

  /// Co se má zopakovat po [DruhUpozorneni.nedostupna].
  final SignInMethod? pokus;
}

/// Stav přihlášení. Router se podle něj rozhoduje o přesměrování.
sealed class AuthState {
  const AuthState();
}

class AuthSignedOut extends AuthState {
  const AuthSignedOut({this.upozorneni});

  /// Čím skončil poslední pokus, nebo `null`.
  final UpozorneniPrihlaseni? upozorneni;
}

class AuthSigningIn extends AuthState {
  const AuthSigningIn(this.method, {this.predchozi});

  final SignInMethod method;

  /// Upozornění z doby před pokusem - během ověřování zůstává na obrazovce,
  /// ať tlačítka neposkočí.
  final UpozorneniPrihlaseni? predchozi;
}

class AuthSignedIn extends AuthState {
  const AuthSignedIn(this.employee);

  final Employee employee;
}
