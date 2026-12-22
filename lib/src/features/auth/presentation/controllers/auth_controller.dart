import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/firebase_auth_repository.dart';
import '../../domain/entities/auth_state.dart';
import '../../domain/entities/employee.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../../../app/log_udalosti_provider.dart';
import '../../../../core/soubory/docasne_soubory.dart';

/// Jediné místo, kde se vybírá implementace přihlášení.
/// V testech se přepisuje na `PlaceholderAuthRepository`, aby nebylo
/// potřeba Firebase.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(),
);

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// Přihlášený zaměstnanec, nebo `null` - pro hlavičku a autora poznámek.
final currentEmployeeProvider = Provider<Employee?>((ref) {
  final state = ref.watch(authControllerProvider);
  return state is AuthSignedIn ? state.employee : null;
});

/// Zda vůbec nabízet biometrické tlačítko.
final biometricAvailableProvider = FutureProvider<bool>(
  (ref) => ref.watch(authRepositoryProvider).isBiometricSignInAvailable(),
);

/// Řídí přihlašovací flow. Reálné ověření přijde ve fázi 2 výměnou
/// [authRepositoryProvider] - tenhle controller ani UI se měnit nebudou.
class AuthController extends Notifier<AuthState> {
  /// Appka po spuštění vždycky začíná na login obrazovce, i když Firebase
  /// drží platnou relaci. Uložená relace se projeví jen tím, že se nabídne
  /// biometrické odemčení - dílenský telefon si často půjčuje víc lidí,
  /// takže tiché přihlášení bez ověření by bylo špatně.
  @override
  AuthState build() => const AuthSignedOut();

  Future<void> signIn(SignInMethod method) async {
    if (state is AuthSigningIn) return;
    state = AuthSigningIn(method);

    final repository = ref.read(authRepositoryProvider);
    try {
      final employee = switch (method) {
        SignInMethod.microsoftSso => await repository.signInWithMicrosoft(),
        SignInMethod.biometric => await repository.signInWithBiometrics(),
      };
      state = AuthSignedIn(employee);
      final log = ref.read(logUdalostiProvider)
        ..udalost('prihlaseni', detail: method.name);
      // Co se nasbíralo před přihlášením (i jeho chyby), jde hned.
      unawaited(log.odesli());
    } on AuthException catch (error) {
      ref
          .read(logUdalostiProvider)
          .chyba('prihlaseni_chyba', error.message, detail: method.name);
      // Vypršelé přihlášení biometrie odemknout nemůže - tlačítko zmizí.
      ref.invalidate(biometricAvailableProvider);
      state = AuthSignedOut(errorMessage: error.message);
    } catch (error, zasobnik) {
      ref
          .read(logUdalostiProvider)
          .chyba(
            'prihlaseni_chyba',
            error,
            zasobnik: zasobnik,
            detail: method.name,
          );
      state = AuthSignedOut(errorMessage: 'Přihlášení se nezdařilo: $error');
    }
  }

  /// Služba přihlášení odmítla jako příliš staré - zpátky na přihlášení
  /// s důvodem. Požadavků může být víc najednou, odhlašuje se jednou.
  Future<void> prihlaseniVyprselo(String zprava) async {
    if (state is! AuthSignedIn || _odhlasuje) return;
    _odhlasuje = true;
    try {
      await ref.read(authRepositoryProvider).signOut();
      unawaited(uklidDocasneSoubory());
      ref.invalidate(biometricAvailableProvider);
      state = AuthSignedOut(errorMessage: zprava);
    } finally {
      _odhlasuje = false;
    }
  }

  bool _odhlasuje = false;

  Future<void> signOut() async {
    // Poslat ještě s platným přihlášením - po odhlášení by služba dávku
    // odmítla.
    final log = ref.read(logUdalostiProvider)..udalost('odhlaseni');
    await log.odesli();
    await ref.read(authRepositoryProvider).signOut();
    unawaited(uklidDocasneSoubory());
    state = const AuthSignedOut();
  }
}
