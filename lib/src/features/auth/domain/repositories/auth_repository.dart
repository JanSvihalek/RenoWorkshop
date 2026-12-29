import '../biometrie.dart';
import '../entities/auth_state.dart';
import '../entities/employee.dart';

/// Kontrakt přihlášení zaměstnance.
///
/// FÁZE 1: plní ho [PlaceholderAuthRepository] - žádné reálné ověření.
/// FÁZE 2: `FirebaseAuthRepository` nad Firebase Auth s poskytovatelem
/// Microsoft (OIDC / Entra ID), stejně jako v projektu RenoCharge:
///   - `OAuthProvider('microsoft.com')` s tenant ID RENOCAR,
///   - `local_auth` pro biometrické odemčení uloženého refresh tokenu,
///   - token v secure storage (Keychain / Keystore).
/// Registrace účtů se nikdy neotevírá veřejně - účty spravuje IT přes Entra ID.
abstract interface class AuthRepository {
  /// Účet uložený v zařízení, nebo `null`. Po spuštění ho odemyká
  /// biometrie, odhlášení ho smaže i se jménem.
  Employee? get currentEmployee;

  /// Čím jde na zařízení odemykat. `null`, když biometrii nemá nebo není
  /// nastavená - přihlašuje se pak jen přes Microsoft.
  Future<DruhBiometrie?> biometrieZarizeni();

  /// Přihlášení firemním účtem (interaktivní OIDC flow).
  Future<Employee> signInWithMicrosoft();

  /// Odemčení posledního přihlášení biometrií.
  Future<Employee> signInWithBiometrics();

  Future<void> signOut();
}

/// Uživatel přihlášení nebo ověření sám zavřel. Není to chyba.
class PrihlaseniZruseno implements Exception {
  const PrihlaseniZruseno();
}

/// Chyba přihlášení prezentovatelná uživateli.
class AuthException implements Exception {
  const AuthException(this.message, {this.druh = DruhUpozorneni.chyba});

  final String message;
  final DruhUpozorneni druh;

  @override
  String toString() => 'AuthException: $message';
}
