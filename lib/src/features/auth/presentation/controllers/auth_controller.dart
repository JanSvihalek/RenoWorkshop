import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/firebase_auth_repository.dart';
import '../../domain/biometrie.dart';
import '../../domain/entities/auth_state.dart';
import '../../domain/entities/employee.dart';
import '../../domain/platnost_prihlaseni.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../../orders/presentation/controllers/orders_providers.dart';
import '../../../../app/log_udalosti_provider.dart';
import 'stav_serveru.dart';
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

/// Čím jde na zařízení odemykat. Zjišťuje se při každém otevření
/// přihlášení - biometrii si uživatel mohl mezitím nastavit.
final biometrieZarizeniProvider = FutureProvider.autoDispose<DruhBiometrie?>(
  (ref) => ref
      .watch(authRepositoryProvider)
      .biometrieZarizeni()
      .timeout(const Duration(seconds: 2), onTimeout: () => null),
);

/// Řídí přihlášení, odemčení a odhlášení.
class AuthController extends Notifier<AuthState> {
  /// Appka po spuštění vždycky začíná na login obrazovce, i když Firebase
  /// drží platnou relaci. Uložená relace se projeví jen tím, že se nabídne
  /// biometrické odemčení - dílenský telefon si často půjčuje víc lidí,
  /// takže tiché přihlášení bez ověření by bylo špatně.
  @override
  AuthState build() => const AuthSignedOut();

  /// Ověření se samo spustí jen jednou za běh aplikace, a jen jako první
  /// věc - ne po odhlášení, zrušení ani neúspěchu.
  bool _samoUzBylo = false;

  /// Spustí odemčení hned po otevření aplikace, když je co odemknout.
  Future<void> odemkniSamo({required bool jdeOdemknout}) async {
    if (_samoUzBylo) return;
    _samoUzBylo = true;
    if (jdeOdemknout) await signIn(SignInMethod.biometric);
  }

  Future<void> signIn(SignInMethod method) async {
    final pred = state;
    if (pred is! AuthSignedOut) return;
    _samoUzBylo = true;
    state = AuthSigningIn(method, predchozi: pred.upozorneni);

    // Bez služby by se uživatel dostal jen k prázdnému seznamu s chybou.
    if (ref.read(pouzivaApiProvider) &&
        !await ref.read(serviceOrderDataSourceProvider).serverBezi()) {
      _zapisChybu('Služba není dostupná', method);
      // Ať řádek dole neříká „připojeno" z minulého dotazu.
      ref.invalidate(stavServeruProvider);
      state = AuthSignedOut(
        upozorneni: UpozorneniPrihlaseni(
          DruhUpozorneni.nedostupna,
          pokus: method,
        ),
      );
      return;
    }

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
    } on PrihlaseniZruseno {
      state = AuthSignedOut(upozorneni: _poZruseni(method, pred.upozorneni));
    } on AuthException catch (error) {
      _zapisChybu(error.message, method);
      // Biometrii mohl mezitím někdo v zařízení vypnout. Zablokovanou by
      // zařízení hlásilo taky jako vypnutou a zmizelo by i jméno.
      if (error.druh == DruhUpozorneni.biometrieNeuspela) {
        ref.invalidate(biometrieZarizeniProvider);
      }
      state = AuthSignedOut(
        upozorneni: UpozorneniPrihlaseni(error.druh, zprava: error.message),
      );
    } catch (error, zasobnik) {
      _zapisChybu(error, method, zasobnik: zasobnik);
      state = AuthSignedOut(
        upozorneni: UpozorneniPrihlaseni(
          DruhUpozorneni.chyba,
          zprava: 'Přihlášení se nezdařilo: $error',
        ),
      );
    }
  }

  /// Zrušená biometrie nechá čistou obrazovku, zrušený Microsoft vrátí, co
  /// na ní bylo. Nedostupná služba už mezitím odpověděla.
  static UpozorneniPrihlaseni? _poZruseni(
    SignInMethod metoda,
    UpozorneniPrihlaseni? predchozi,
  ) =>
      metoda == SignInMethod.biometric ||
          predchozi?.druh == DruhUpozorneni.nedostupna
      ? null
      : predchozi;

  void _zapisChybu(Object chyba, SignInMethod metoda, {StackTrace? zasobnik}) =>
      ref
          .read(logUdalostiProvider)
          .chyba(
            'prihlaseni_chyba',
            chyba,
            zasobnik: zasobnik,
            detail: metoda.name,
          );

  /// Služba zase odpovídá (technik zapnul wi-fi) - upozornění zmizí samo.
  void sluzbaOdpovida() {
    if (state case AuthSignedOut(
      upozorneni: UpozorneniPrihlaseni(druh: DruhUpozorneni.nedostupna),
    )) {
      state = const AuthSignedOut();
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
      state = AuthSignedOut(
        upozorneni: UpozorneniPrihlaseni(
          jeHlaskaNovehoPrihlaseni(zprava)
              ? DruhUpozorneni.vyprselo
              : DruhUpozorneni.chyba,
          zprava: zprava,
        ),
      );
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
