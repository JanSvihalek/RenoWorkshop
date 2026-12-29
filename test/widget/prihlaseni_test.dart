import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/core/theme/app_theme.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/domain/biometrie.dart';
import 'package:renoworkshop/src/features/auth/domain/entities/auth_state.dart';
import 'package:renoworkshop/src/features/auth/domain/entities/employee.dart';
import 'package:renoworkshop/src/features/auth/domain/repositories/auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/stav_serveru.dart';
import 'package:renoworkshop/src/features/auth/presentation/screens/login_screen.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

import '../helpers/fake_service_order_data_source.dart';

const petr = Employee(
  id: '1',
  displayName: 'Dvořák Petr',
  email: 'petr.dvorak@renocar.cz',
  role: EmployeeRole.mechanic,
);

/// Biometrie i Microsoft skončí tím, co test zrovna nastaví.
class _Ucty extends PlaceholderAuthRepository {
  _Ucty({super.ulozeny, super.biometrie})
    : super(ssoDelay: Duration.zero, biometricDelay: Duration.zero);

  Exception? chybaBiometrie;
  Exception? chybaMicrosoftu;
  Completer<void>? cekani;
  int overeni = 0;

  @override
  Future<Employee> signInWithBiometrics() async {
    overeni++;
    await cekani?.future;
    if (chybaBiometrie case final chyba?) throw chyba;
    return super.signInWithBiometrics();
  }

  @override
  Future<Employee> signInWithMicrosoft() async {
    if (chybaMicrosoftu case final chyba?) throw chyba;
    return super.signInWithMicrosoft();
  }
}

const _neuspech = AuthException('x', druh: DruhUpozorneni.biometrieNeuspela);
const _blokace = AuthException('x', druh: DruhUpozorneni.biometrieZablokovana);

void main() {
  late FakeServiceOrderDataSource zdroj;
  late ProviderContainer container;

  Future<void> otevri(
    WidgetTester tester,
    _Ucty ucty, {
    bool serverOdpovida = true,
    // `null` = podle nastavení, jako doopravdy.
    bool? pouzivaApi = true,
    Size velikost = const Size(390, 844),
    double pismo = 1,
    bool tmavy = false,
  }) async {
    tester.view.physicalSize = velikost;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    zdroj = FakeServiceOrderDataSource([buildOrderDto()])
      ..serverOdpovida = serverOdpovida;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serviceOrderDataSourceProvider.overrideWithValue(zdroj),
          authRepositoryProvider.overrideWithValue(ucty),
          verzeAplikaceProvider.overrideWith((ref) async => '2.13.6 (445)'),
          buildSeSluzbouProvider.overrideWithValue(true),
          if (pouzivaApi != null)
            pouzivaApiProvider.overrideWithValue(pouzivaApi),
        ],
        child: MaterialApp(
          theme: tmavy ? AppTheme.dark() : AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(pismo)),
            child: child!,
          ),
          home: const LoginScreen(),
        ),
      ),
    );
    container = ProviderScope.containerOf(
      tester.element(find.byType(LoginScreen)),
    );
    await tester.pumpAndSettle();
  }

  AuthState stav() => container.read(authControllerProvider);
  final microsoft = find.text('Přihlásit se přes Microsoft');

  testWidgets('první přihlášení: jen Microsoft a verze', (tester) async {
    final ucty = _Ucty(biometrie: DruhBiometrie.touchId);
    await otevri(tester, ucty);

    expect(microsoft, findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.byKey(const Key('prihlaseni-ucet')), findsNothing);
    expect(
      find.textContaining('Příště už bude stačit Touch ID.'),
      findsOneWidget,
    );
    expect(find.text('Verze 2.13.6 (445)'), findsOneWidget);
    expect(ucty.overeni, 0);
  });

  testWidgets('známý uživatel: ověření se spustí samo a pustí ho', (
    tester,
  ) async {
    final ucty = _Ucty(ulozeny: petr);
    await otevri(tester, ucty);

    expect(ucty.overeni, 1);
    expect(stav(), isA<AuthSignedIn>());
  });

  testWidgets('samo jen jednou - po zrušení, neúspěchu ani odhlášení ne', (
    tester,
  ) async {
    final ucty = _Ucty(ulozeny: petr, biometrie: DruhBiometrie.faceId)
      ..chybaBiometrie = const PrihlaseniZruseno();
    await otevri(tester, ucty);

    // Zrušení: čistá obrazovka se jménem, bez upozornění.
    expect(ucty.overeni, 1);
    expect(find.text('Dvořák Petr'), findsOneWidget);
    expect(find.text('DP'), findsOneWidget);
    expect(find.byKey(const Key('prihlaseni-upozorneni')), findsNothing);

    // Návrat z pozadí okno znovu neotevře.
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(ucty.overeni, 1);

    ucty.chybaBiometrie = _neuspech;
    await tester.tap(find.text('Odemknout přes Face ID'));
    await tester.pumpAndSettle();
    expect(ucty.overeni, 2);
    expect(find.text('Face ID vás nepoznalo'), findsOneWidget);

    ucty.chybaBiometrie = null;
    await tester.tap(find.text('Zkusit Face ID znovu'));
    await tester.pumpAndSettle();
    expect(stav(), isA<AuthSignedIn>());

    // Po odhlášení není co odemknout: jméno i tlačítko zmizí.
    unawaited(container.read(authControllerProvider.notifier).signOut());
    await tester.pumpAndSettle();
    expect(ucty.overeni, 3);
    expect(find.text('Dvořák Petr'), findsNothing);
    expect(find.text('Odemknout přes Face ID'), findsNothing);
    expect(microsoft, findsOneWidget);
  });

  testWidgets('zablokovaná biometrie: jméno zůstane, tlačítko ne', (
    tester,
  ) async {
    await otevri(tester, _Ucty(ulozeny: petr)..chybaBiometrie = _blokace);

    expect(find.text('Dvořák Petr'), findsOneWidget);
    expect(find.text('Ověření je zablokované'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(microsoft, findsOneWidget);
  });

  testWidgets('zrušený Microsoft vrátí předchozí stav', (tester) async {
    final ucty = _Ucty(ulozeny: petr)
      ..chybaBiometrie = _neuspech
      ..chybaMicrosoftu = const PrihlaseniZruseno();
    await otevri(tester, ucty);

    await tester.tap(microsoft);
    await tester.pumpAndSettle();
    expect(find.text('Ověření se nepovedlo'), findsOneWidget);
    expect(find.text('Přihlášení se nepovedlo'), findsNothing);
  });

  testWidgets('při ověřování jsou tlačítka neaktivní, kolečko v použitém', (
    tester,
  ) async {
    final ucty = _Ucty(ulozeny: petr)
      ..chybaBiometrie = const PrihlaseniZruseno();
    await otevri(tester, ucty);
    ucty.cekani = Completer();

    await tester.tap(find.text('Odemknout biometricky'));
    await tester.pump();
    for (final tlacitko in tester.widgetList<FilledButton>(
      find.byType(FilledButton),
    )) {
      expect(tlacitko.onPressed, isNull);
    }
    expect(
      find.descendant(
        of: find.byKey(const Key('prihlaseni-biometrie')),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    ucty.cekani!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('bez služby se nepřihlásí, po zapnutí wi-fi se spraví samo', (
    tester,
  ) async {
    final ucty = _Ucty(ulozeny: petr);
    await otevri(tester, ucty, serverOdpovida: false);

    // Služba se ověří dřív, než vyskočí okno biometrie.
    expect(ucty.overeni, 0);
    expect(find.text('RenoWorkshop není dostupný'), findsOneWidget);
    expect(find.textContaining('RenPriv, ISPA nebo ISPI'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);

    await tester.tap(find.text('Zkusit znovu'));
    await tester.pumpAndSettle();
    expect(find.text('RenoWorkshop není dostupný'), findsOneWidget);

    zdroj.serverOdpovida = true;
    await tester.pump(opakovaniDotazu + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('RenoWorkshop není dostupný'), findsNothing);
    expect(find.text('Odemknout biometricky'), findsOneWidget);
    expect(ucty.overeni, 0);
  });

  testWidgets('dostupnost služby je vidět dole ještě před přihlášením', (
    tester,
  ) async {
    await otevri(tester, _Ucty());
    expect(find.text('Server: připojeno'), findsOneWidget);

    // Odejde z dosahu wi-fi: změní se jen řádek dole, bez upozornění.
    zdroj.serverOdpovida = false;
    await tester.pump(kontrolaSpojeni + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Server: nedostupný'), findsOneWidget);
    expect(find.text('RenoWorkshop není dostupný'), findsNothing);
    expect(microsoft, findsOneWidget);

    zdroj.serverOdpovida = true;
    await tester.pump(opakovaniDotazu + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Server: připojeno'), findsOneWidget);
  });

  testWidgets('Zkusit znovu zopakuje poslední pokus', (tester) async {
    final ucty = _Ucty(ulozeny: petr);
    await otevri(tester, ucty, serverOdpovida: false);

    zdroj.serverOdpovida = true;
    await tester.tap(find.text('Zkusit znovu'));
    await tester.pumpAndSettle();
    expect(ucty.overeni, 1);
    expect(stav(), isA<AuthSignedIn>());
  });

  testWidgets('ukázková data službu nepotřebují a mají štítek', (tester) async {
    await otevri(tester, _Ucty(), serverOdpovida: false, pouzivaApi: false);
    expect(find.text('Ukázková data'), findsNothing);

    container.read(nastaveniProvider.notifier).zmenUkazkovaData(true);
    await tester.pumpAndSettle();
    expect(find.text('Ukázková data'), findsOneWidget);
    expect(find.textContaining('Server:'), findsNothing);

    await tester.tap(microsoft);
    await tester.pumpAndSettle();
    expect(stav(), isA<AuthSignedIn>());
  });

  testWidgets('podržení verze zapne ukázková data i bez služby', (
    tester,
  ) async {
    await otevri(tester, _Ucty(), serverOdpovida: false, pouzivaApi: null);
    await tester.tap(microsoft);
    await tester.pumpAndSettle();
    expect(find.text('RenoWorkshop není dostupný'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    final verze = find.byKey(const Key('prihlaseni-verze'));

    Future<void> podrz(Duration jakDlouho) async {
      final prst = await tester.startGesture(tester.getCenter(verze));
      await tester.pump(jakDlouho);
      await prst.up();
    }

    // Krátké podržení nic neudělá.
    await podrz(const Duration(milliseconds: 4500));
    await tester.pumpAndSettle();
    expect(find.text('Zapnout ukázková data?'), findsNothing);

    // Omyl zastaví dotaz.
    await podrz(const Duration(milliseconds: 5100));
    await tester.pumpAndSettle();
    expect(find.text('Zapnout ukázková data?'), findsOneWidget);
    await tester.tap(find.text('Zrušit'));
    await tester.pumpAndSettle();
    expect(container.read(nastaveniProvider).ukazkovaData, isFalse);
    expect(find.text('RenoWorkshop není dostupný'), findsOneWidget);

    await podrz(const Duration(milliseconds: 5100));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('potvrdit-ukazkova-data')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('prihlaseni-ukazkova-data')), findsOneWidget);
    expect(find.text('RenoWorkshop není dostupný'), findsNothing);

    // Stejně jdou vypnout.
    await podrz(const Duration(milliseconds: 5100));
    await tester.pumpAndSettle();
    expect(find.text('Vypnout ukázková data?'), findsOneWidget);
    await tester.tap(find.text('Zrušit'));
    await tester.pumpAndSettle();

    await tester.tap(microsoft);
    await tester.pumpAndSettle();
    expect(stav(), isA<AuthSignedIn>());
  });

  testWidgets('vypršení a zamítnutý přístup mají jiný nadpis', (tester) async {
    await otevri(tester, _Ucty());
    final controller = container.read(authControllerProvider.notifier);

    unawaited(controller.signIn(SignInMethod.microsoftSso));
    await tester.pumpAndSettle();
    unawaited(
      controller.prihlaseniVyprselo(
        'Z bezpečnostních důvodů je potřeba se jednou za 14 dní znovu '
        'přihlásit přes Microsoft.',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Přihlášení vypršelo'), findsOneWidget);
    expect(find.text('Přihlaste se prosím znovu.'), findsOneWidget);

    unawaited(controller.signIn(SignInMethod.microsoftSso));
    await tester.pumpAndSettle();
    unawaited(controller.prihlaseniVyprselo('Váš účet nemá přístup.'));
    await tester.pumpAndSettle();
    expect(find.text('Přihlášení se nepovedlo'), findsOneWidget);
    expect(find.text('Váš účet nemá přístup.'), findsOneWidget);
  });

  testWidgets('rozložení: tablet i telefon naležato mají panely vedle sebe', (
    tester,
  ) async {
    for (final (velikost, vedleSebe) in [
      (const Size(1194, 834), true),
      (const Size(820, 1180), false),
      (const Size(932, 430), true),
      (const Size(667, 375), true),
      (const Size(390, 844), false),
    ]) {
      await otevri(tester, _Ucty(), velikost: velikost);
      expect(
        find.text('Přihlášení'),
        vedleSebe ? findsOneWidget : findsNothing,
        reason: '$velikost',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('malý telefon, naležato a velké písmo nepřetečou', (
    tester,
  ) async {
    for (final velikost in const [
      Size(320, 568),
      Size(844, 390),
      Size(1194, 834),
      Size(820, 1180),
    ]) {
      for (final chyba in [_neuspech, _blokace]) {
        await otevri(
          tester,
          _Ucty(ulozeny: petr, biometrie: DruhBiometrie.faceId)
            ..chybaBiometrie = chyba,
          velikost: velikost,
          pismo: 2,
        );
        expect(tester.takeException(), isNull, reason: '$velikost');
        await tester.scrollUntilVisible(
          microsoft,
          80,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpWidget(const SizedBox());
      }
    }
  });
}
