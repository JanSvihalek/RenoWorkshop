import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/domain/entities/auth_state.dart';
import 'package:renoworkshop/src/features/auth/domain/platnost_prihlaseni.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';

void main() {
  test('nové přihlášení se chce o den dřív, než vyprší', () {
    final ted = DateTime.utc(2026, 12, 22, 12);
    bool pred(Duration doba) => casNaNovePrihlaseni(ted.subtract(doba), ted);

    expect(pred(const Duration(days: 12, hours: 23)), isFalse);
    expect(pred(const Duration(days: 13, hours: 1)), isTrue);
    expect(casNaNovePrihlaseni(null, ted), isFalse);
  });

  test('vypršení odhlásí s důvodem; odhlášeného nechá být', () async {
    final repository = PlaceholderAuthRepository(
      ssoDelay: Duration.zero,
      biometricDelay: Duration.zero,
    );
    final container = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final controller = container.read(authControllerProvider.notifier);

    await controller.prihlaseniVyprselo('Důvod');
    expect(
      container.read(authControllerProvider),
      isA<AuthSignedOut>().having((s) => s.upozorneni, 'důvod', isNull),
    );

    await controller.signIn(SignInMethod.microsoftSso);
    // Víc požadavků najednou.
    await Future.wait([
      controller.prihlaseniVyprselo('Důvod'),
      controller.prihlaseniVyprselo('Důvod'),
    ]);
    expect(
      container.read(authControllerProvider),
      isA<AuthSignedOut>().having(
        (s) => (s.upozorneni?.druh, s.upozorneni?.zprava),
        'důvod',
        (DruhUpozorneni.chyba, 'Důvod'),
      ),
    );
    expect(repository.currentEmployee, isNull);
  });
}
