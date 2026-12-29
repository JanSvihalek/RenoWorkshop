import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:renoworkshop/src/features/auth/data/firebase_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/domain/biometrie.dart';
import 'package:renoworkshop/src/features/auth/domain/entities/auth_state.dart';
import 'package:renoworkshop/src/features/auth/domain/entities/employee.dart';
import 'package:renoworkshop/src/features/auth/domain/platnost_prihlaseni.dart';
import 'package:renoworkshop/src/features/auth/domain/pohled_prihlaseni.dart';
import 'package:renoworkshop/src/features/auth/domain/repositories/auth_repository.dart';

const _petr = Employee(
  id: '1',
  displayName: 'Dvořák Petr',
  email: 'petr.dvorak@renocar.cz',
  role: EmployeeRole.mechanic,
);

PohledPrihlaseni _pohled({
  Employee? ucet = _petr,
  DruhBiometrie? biometrie = DruhBiometrie.faceId,
  UpozorneniPrihlaseni? upozorneni,
  bool naTabletu = false,
}) => PohledPrihlaseni.sestav(
  ucet: ucet,
  biometrie: biometrie,
  upozorneni: upozorneni,
  naTabletu: naTabletu,
);

void main() {
  group('biometrie podle zařízení', () {
    DruhBiometrie? druh(TargetPlatform p, List<BiometricType> b) =>
        DruhBiometrie.zeZarizeni(p, b);

    test('Apple s Face ID', () {
      final d = druh(TargetPlatform.iOS, [BiometricType.face])!;
      expect(d.obliceje, isTrue);
      expect(d.odemknout, 'Odemknout přes Face ID');
      expect(d.znovu, 'Zkusit Face ID znovu');
      expect(d.neuspech, 'Face ID vás nepoznalo');
      expect(d.priste, 'Příště už bude stačit Face ID.');
    });

    test('Apple s Touch ID', () {
      final d = druh(TargetPlatform.iOS, [BiometricType.fingerprint])!;
      expect(d.obliceje, isFalse);
      expect(d.odemknout, 'Odemknout přes Touch ID');
      expect(d.znovu, 'Zkusit Touch ID znovu');
      expect(d.neuspech, 'Touch ID vás nepoznalo');
      expect(d.priste, 'Příště už bude stačit Touch ID.');
    });

    test('Android a nejistota - obecně, nikdy Face ID', () {
      for (final d in [
        druh(TargetPlatform.android, [
          BiometricType.weak,
          BiometricType.strong,
        ]),
        druh(TargetPlatform.android, [BiometricType.face]),
        druh(TargetPlatform.iOS, [
          BiometricType.face,
          BiometricType.fingerprint,
        ]),
        druh(TargetPlatform.iOS, [BiometricType.strong]),
      ]) {
        expect(d, DruhBiometrie.obecna);
      }
      const d = DruhBiometrie.obecna;
      expect(d.obliceje, isFalse);
      expect(d.odemknout, 'Odemknout biometricky');
      expect(d.znovu, 'Zkusit znovu');
      expect(d.neuspech, 'Ověření se nepovedlo');
      expect(d.priste, 'Příště už bude stačit biometrie.');
    });

    test('bez biometrie nebo nenastavená', () {
      expect(druh(TargetPlatform.iOS, []), isNull);
      expect(druh(TargetPlatform.android, []), isNull);
    });
  });

  group('stav obrazovky', () {
    test('známý uživatel', () {
      final p = _pohled();
      expect(p.ucet, _petr);
      expect(p.hlavni.popisek, 'Odemknout přes Face ID');
      expect(p.vedlejsi!.popisek, 'Přihlásit se přes Microsoft');
      expect(p.upozorneni, isNull);
      expect(p.napoveda, [
        'Nejste Dvořák Petr?',
        'Přihlaste se svým účtem přes Microsoft.',
      ]);
    });

    test('první přihlášení', () {
      final p = _pohled(ucet: null);
      expect(p.ucet, isNull);
      expect(p.hlavni.akce, AkcePrihlaseni.microsoft);
      expect(p.vedlejsi, isNull);
      expect(p.napoveda, [
        'Použijte svůj firemní účet.',
        'Příště už bude stačit Face ID.',
      ]);
    });

    test('bez biometrie není jméno ani věta o příště', () {
      final p = _pohled(biometrie: null);
      expect(p.ucet, isNull);
      expect(p.hlavni.akce, AkcePrihlaseni.microsoft);
      expect(p.vedlejsi, isNull);
      expect(p.napoveda, ['Použijte svůj firemní účet.']);
    });

    test('biometrie neuspěla', () {
      final p = _pohled(
        upozorneni: const UpozorneniPrihlaseni(
          DruhUpozorneni.biometrieNeuspela,
        ),
      );
      expect(p.ucet, _petr);
      expect(p.upozorneni!.nadpis, 'Face ID vás nepoznalo');
      expect(p.hlavni.popisek, 'Zkusit Face ID znovu');
      expect(p.vedlejsi!.akce, AkcePrihlaseni.microsoft);
      expect(p.napoveda, isEmpty);
    });

    test('zablokovaná biometrie nechá jen Microsoft', () {
      final p = _pohled(
        biometrie: DruhBiometrie.touchId,
        upozorneni: const UpozorneniPrihlaseni(
          DruhUpozorneni.biometrieZablokovana,
        ),
      );
      expect(p.ucet, _petr);
      expect(p.upozorneni!.nadpis, 'Touch ID je zablokované');
      expect(p.hlavni.akce, AkcePrihlaseni.microsoft);
      expect(p.vedlejsi, isNull);
    });

    test('nedostupná služba zopakuje poslední pokus', () {
      for (final metoda in SignInMethod.values) {
        final p = _pohled(
          upozorneni: UpozorneniPrihlaseni(
            DruhUpozorneni.nedostupna,
            pokus: metoda,
          ),
        );
        expect(p.hlavni.popisek, 'Zkusit znovu');
        expect(p.hlavni.metoda, metoda);
        expect(p.vedlejsi, isNull);
        expect(p.bezSluzby, isTrue);
        expect(p.upozorneni!.text, contains('Připojte telefon'));
        expect(p.upozorneni!.text, contains('RenPriv, ISPA nebo ISPI'));
      }
      final tablet = _pohled(
        ucet: null,
        naTabletu: true,
        upozorneni: const UpozorneniPrihlaseni(DruhUpozorneni.nedostupna),
      );
      expect(tablet.ucet, isNull);
      expect(tablet.upozorneni!.text, contains('Připojte tablet'));
    });

    test('ostatní chyby mají svůj text ve stejném upozornění', () {
      final p = _pohled(
        ucet: null,
        upozorneni: const UpozorneniPrihlaseni(
          DruhUpozorneni.chyba,
          zprava: 'Účet je zablokovaný.',
        ),
      );
      expect(p.upozorneni!.nadpis, 'Přihlášení se nepovedlo');
      expect(p.upozorneni!.text, 'Účet je zablokovaný.');
    });
  });

  test('chyby biometrie: zrušení, zablokování, neúspěch', () {
    Object vysledek(LocalAuthExceptionCode kod) =>
        chybaBiometrie(LocalAuthException(code: kod));
    Matcher chyba(DruhUpozorneni druh) =>
        isA<AuthException>().having((c) => c.druh, 'druh', druh);

    // „Zadat kód" na iPadu patří ke zrušení, ne k chybám.
    for (final kod in [
      LocalAuthExceptionCode.userCanceled,
      LocalAuthExceptionCode.userRequestedFallback,
      LocalAuthExceptionCode.systemCanceled,
    ]) {
      expect(vysledek(kod), isA<PrihlaseniZruseno>());
    }
    for (final kod in [
      LocalAuthExceptionCode.temporaryLockout,
      LocalAuthExceptionCode.biometricLockout,
    ]) {
      expect(vysledek(kod), chyba(DruhUpozorneni.biometrieZablokovana));
    }
    expect(
      vysledek(LocalAuthExceptionCode.unknownError),
      chyba(DruhUpozorneni.biometrieNeuspela),
    );
  });

  test('vypršení se pozná od zamítnutého přístupu', () {
    expect(jeHlaskaNovehoPrihlaseni(hlaskaNovehoPrihlaseni), isTrue);
    expect(
      jeHlaskaNovehoPrihlaseni('Váš účet nemá přístup do RenoWorkshopu.'),
      isFalse,
    );
  });
}
