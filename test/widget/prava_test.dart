import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/features/akce/presentation/akce_providers.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/orders/data/dtos/service_order_dto.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/moje_prava.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

import '../helpers/fake_service_order_data_source.dart';

/// Práva k pořadačům: jen čtení schová akce, které zapisují, a uživatel
/// bez práv dostane hlášku místo prázdného seznamu.
void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  const bsl = {'code': '10026', 'label': 'BMW BSL'};

  Future<FakeServiceOrderDataSource> spust(
    WidgetTester tester, {
    required List<ServiceOrderDto> zakazky,
    required MojePrava prava,
  }) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final zdroj = FakeServiceOrderDataSource(zakazky)..prava = prava;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nastaveniUlozisteProvider.overrideWithValue(
            PametoveNastaveni(const Nastaveni(novyDetail: false)),
          ),
          authRepositoryProvider.overrideWithValue(
            PlaceholderAuthRepository(
              ssoDelay: Duration.zero,
              biometricDelay: Duration.zero,
            ),
          ),
          serviceOrderDataSourceProvider.overrideWithValue(zdroj),
          dnesProvider.overrideWithValue(DateTime(2026, 10, 14)),
        ],
        child: const RenoWorkshopApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();
    return zdroj;
  }

  test('pravidla: W zápis, R jen čtení, admin vše', () {
    const user = MojePrava(
      role: 'user',
      poradace: {'10026': 'W', '16015': 'R'},
    );
    expect(user.smiZapisovat('10026'), isTrue);
    expect(user.smiZapisovat('16015'), isFalse);
    expect(user.smiZapisovat(null), isFalse);
    expect(MojePrava.vse.smiZapisovat(null), isTrue);
    expect(const MojePrava(role: 'user', poradace: {}).bezPristupu, isTrue);
    expect(
      MojePrava.fromJson({
        'role': 'user',
        'folders': [
          {'code': '10026', 'access': 'R'},
        ],
      }).poradace,
      {'10026': 'R'},
    );
  });

  test('plánovač po pobočkách, nezávisle na pořadačích', () {
    // Zápis k pořadači v plánovači nic nedává.
    const jenPoradac = MojePrava(role: 'user', poradace: {'10026': 'W'});
    expect(jenPoradac.smiPlanovat('1'), isFalse);
    expect(jenPoradac.vidiPlanovac, isFalse);
    const planovac = MojePrava(
      role: 'user',
      poradace: {},
      planovac: {'1': 'W', '2': 'R'},
    );
    expect(planovac.vidiPlanovac, isTrue);
    expect(planovac.smiPlanovat('1'), isTrue);
    expect(planovac.smiPlanovat('2'), isFalse);
    expect(planovac.smiPlanovat(null), isFalse);
    expect(planovac.smiCist('10026'), isFalse);
    expect(MojePrava.vse.smiPlanovat(null), isTrue);
    expect(
      MojePrava.fromJson({
        'role': 'user',
        'planner': [
          {'code': '1', 'label': 'Brno', 'access': 'W'},
          {'code': '5', 'label': 'Bubeneč', 'access': 'R'},
        ],
      }).planovac,
      {'1': 'W', '5': 'R'},
    );
  });

  testWidgets('jen čtení: štítek a bez akcí, které zapisují', (tester) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(utvar: '11215', canPlanBodyshop: true, folder: bsl),
      ],
      prava: const MojePrava(role: 'user', poradace: {'10026': 'R'}),
    );
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('jen-cteni')), findsOneWidget);
    expect(find.byKey(const Key('pridat-stav')), findsNothing);
    expect(find.byKey(const Key('plan-pridat-ukon')), findsNothing);
    expect(find.text('Převzít'), findsNothing);
  });

  testWidgets('zápis, v plánovači jen prohlíží: stav ano, plánovat ne', (
    tester,
  ) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(utvar: '11215', canPlanBodyshop: true, folder: bsl),
      ],
      prava: const MojePrava(
        role: 'user',
        poradace: {'10026': 'W'},
        planovac: {'1': 'R'},
      ),
    );
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('pridat-stav')), findsOneWidget);
    expect(find.byKey(const Key('plan-pridat-ukon')), findsNothing);
    expect(find.byKey(const Key('otevrit-planovac')), findsOneWidget);
  });

  testWidgets('bez poboček v plánovači: bez dlaždice i odkazu', (tester) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(utvar: '11215', canPlanBodyshop: true, folder: bsl),
      ],
      prava: const MojePrava(role: 'user', poradace: {'10026': 'W'}),
    );
    final nav = find.byKey(const Key('nav-aplikace'));
    await tester.tap(
      nav.evaluate().isNotEmpty
          ? nav
          : find.byKey(const Key('prepinac-aplikaci')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('panel-aplikaci')), findsOneWidget);
    expect(find.byKey(const Key('aplikace-plan')), findsNothing);
    await tester.tapAt(const Offset(1200, 900));
    await tester.pumpAndSettle();

    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('otevrit-planovac')), findsNothing);
  });

  testWidgets('plánuje pobočku i jen se čtením pořadače', (tester) async {
    await spust(
      tester,
      zakazky: [
        buildOrderDto(utvar: '11215', canPlanBodyshop: true, folder: bsl),
      ],
      prava: const MojePrava(
        role: 'user',
        poradace: {'10026': 'R'},
        planovac: {'1': 'W'},
      ),
    );
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();

    // Zakázky jen čte, plánovat ale smí - plánovač je zvlášť. Stav zapsat
    // může taky, jinak by úkon z plánu nešel zahájit (služba to povoluje).
    expect(find.byKey(const Key('jen-cteni')), findsOneWidget);
    expect(find.byKey(const Key('pridat-stav')), findsOneWidget);
    expect(find.byKey(const Key('plan-pridat-ukon')), findsOneWidget);
  });

  test('plánovače k zápisu s názvy z /me, admin všechny', () {
    final json = {
      'role': 'user',
      'planner': [
        {'code': '1', 'label': 'Brno', 'access': 'R'},
        {'code': '2', 'label': 'Nupaky', 'access': 'W'},
      ],
    };
    expect(MojePrava.fromJson(json).planovaceKZapisu.map((p) => p.label), [
      'Nupaky',
    ]);
    expect(
      MojePrava.fromJson({
        ...json,
        'role': 'admin',
      }).planovaceKZapisu.map((p) => p.code),
      ['1', '2'],
    );
  });

  test('plánovač zakázky ze služby, u starší služby pobočka zakázky', () {
    final dto = buildOrderDto(utvar: '15215', canPlanBodyshop: true);
    expect(dto.toDomain().pobockaPlanu?.code, '5');
    final presunuta = ServiceOrderDto.fromJson({
      ...dto.toJson(),
      'bodyshopBranch': {'code': '2', 'label': 'Nupaky'},
    });
    expect(presunuta.toDomain().pobockaPlanu?.label, 'Nupaky');
    expect(presunuta.toDomain().branch?.code, '5');
  });

  testWidgets('zakázku jiné pobočky zaplánuje do svého plánovače', (
    tester,
  ) async {
    // Zakázka z Bubenče, opravuje se v Nupakách - tam plánuje.
    final zdroj = await spust(
      tester,
      zakazky: [
        buildOrderDto(utvar: '15215', canPlanBodyshop: true, folder: bsl),
      ],
      prava: const MojePrava(
        role: 'user',
        poradace: {'10026': 'R'},
        planovac: {'2': 'W', '5': 'R'},
        nazvyPlanovacu: {'2': 'Nupaky', '5': 'Bubeneč'},
      ),
    );
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('plan-pridat-ukon')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-planovac')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('plan-planovac-popis'))).data,
      'Zakázka se zaplánuje do plánovače Nupaky.',
    );

    await tester.tap(find.byKey(const Key('plan-obdobi')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('14').first);
    await tester.pump();
    await tester.tap(find.text('16').first);
    await tester.pump();
    await tester.tap(find.text('Použít'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('plan-aw')), '4');
    await tester.pump();
    await tester.tap(find.byKey(const Key('plan-ulozit')));
    await tester.pumpAndSettle();

    expect(zdroj.posledniUkon?.pobocka, '2');
  });

  testWidgets('zakázku mimo klempírnu zaplánuje jen s výběrem plánovače', (
    tester,
  ) async {
    // Servisní zakázka (11211) výchozí plánovač nemá.
    final zdroj = await spust(
      tester,
      zakazky: [buildOrderDto(folder: bsl)],
      prava: const MojePrava(
        role: 'user',
        poradace: {'10026': 'R'},
        planovac: {'1': 'W', '2': 'W'},
        nazvyPlanovacu: {'1': 'Brno', '2': 'Nupaky'},
      ),
    );
    await tester.tap(find.text('1AA 1111'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('plan-pridat-ukon')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('plan-planovac-popis'))).data,
      'Zakázka není z klempírny - vyberte, kde se bude opravovat.',
    );

    await tester.tap(find.byKey(const Key('plan-obdobi')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('14').first);
    await tester.pump();
    await tester.tap(find.text('16').first);
    await tester.pump();
    await tester.tap(find.text('Použít'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('plan-aw')), '4');
    await tester.pump();
    final ulozit = find.byKey(const Key('plan-ulozit'));
    expect(
      tester.widget<FilledButton>(ulozit).onPressed,
      isNull,
      reason: 'bez plánovače se neuloží',
    );

    await tester.tap(find.byKey(const Key('plan-planovac')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nupaky').last);
    await tester.pumpAndSettle();
    await tester.tap(ulozit);
    await tester.pumpAndSettle();

    expect(zdroj.posledniUkon?.pobocka, '2');
  });

  testWidgets('bez práv: hláška místo prázdného seznamu', (tester) async {
    await spust(
      tester,
      zakazky: const [],
      prava: const MojePrava(role: 'user', poradace: {}),
    );
    expect(find.byKey(const Key('bez-pristupu')), findsOneWidget);
  });
}
