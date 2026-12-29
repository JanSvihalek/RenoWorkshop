import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/core/theme/app_colors.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/stav_serveru.dart';
import 'package:renoworkshop/src/features/novinky/novinky.dart';
import 'package:renoworkshop/src/features/orders/presentation/widgets/order_search_field.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/moje_prava.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/orders/presentation/screens/order_detail_screen.dart';
import 'package:renoworkshop/src/features/pruvodce/data/pruvodce_data_source.dart';
import 'package:renoworkshop/src/features/pruvodce/presentation/pruvodce_screen.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

import '../helpers/fake_service_order_data_source.dart';

/// Zdroj s videem - jako služba. Bez něj jsou to ukázková data.
class _SVideem extends FakeServiceOrderDataSource
    implements PruvodceDataSource {
  _SVideem(super.orders);

  @override
  Future<Uint8List> stahniPruvodce() async => throw Exception('bez videa');
}

/// Nabídka účtu u kolečka s iniciálami.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('cs_CZ');
    // Skutečné písmo - testovací je o dost širší a karty by přetekly.
    final rodiny =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final rodina in rodiny.cast<Map<String, dynamic>>()) {
      final nacteni = FontLoader(rodina['family'] as String);
      for (final font in rodina['fonts'] as List) {
        nacteni.addFont(
          rootBundle.load((font as Map<String, dynamic>)['asset'] as String),
        );
      }
      await nacteni.load();
    }
  });

  late PametoveNastaveni uloziste;

  Future<void> spust(
    WidgetTester tester, {
    Size velikost = const Size(390, 844),
    FakeViewPadding vyrez = FakeViewPadding.zero,
    bool ukazka = false,
    double pismo = 1,
  }) async {
    tester.view
      ..physicalSize = velikost
      ..devicePixelRatio = 1
      ..padding = vyrez
      ..viewPadding = vyrez;
    tester.platformDispatcher.textScaleFactorTestValue = pismo;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    uloziste = PametoveNastaveni();
    final zakazky = [buildOrderDto(id: 'ZK-26-0001')];
    final zdroj = ukazka
        ? FakeServiceOrderDataSource(zakazky)
        : _SVideem(zakazky);
    // Jinak by se po přihlášení ukázalo okno s novinkou.
    zdroj.nastaveniUctu['newsSeen'] = 'n1';
    if (!ukazka) {
      zdroj.prava = MojePrava.fromJson({
        'role': 'admin',
        'department': {
          'code': '21215',
          'label': 'Klempírna',
          'branch': 'Čestlice',
        },
      });
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            PlaceholderAuthRepository(
              ssoDelay: Duration.zero,
              biometricDelay: Duration.zero,
            ),
          ),
          serviceOrderDataSourceProvider.overrideWithValue(zdroj),
          nastaveniUlozisteProvider.overrideWithValue(uloziste),
          pouzivaApiProvider.overrideWithValue(!ukazka),
          verzeAplikaceProvider.overrideWith((ref) async => '2.13.9 (1)'),
          novinkyProvider.overrideWith(
            (ref) async => [
              if (!ukazka)
                Novinka(
                  id: 'n1',
                  datum: DateTime(2026, 12),
                  nadpis: 'Novinka',
                  text: 'Text novinky.',
                ),
            ],
          ),
        ],
        child: const RenoWorkshopApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();
  }

  final nabidka = find.byKey(const Key('nabidka-uctu'));
  final kolecko = find.byKey(const Key('menu-uzivatele'));

  Future<void> otevri(WidgetTester tester) async {
    await tester.tap(kolecko);
    await tester.pumpAndSettle();
    expect(nabidka, findsOneWidget);
  }

  Finder vNabidce(String text) =>
      find.descendant(of: nabidka, matching: find.text(text));

  Future<void> klepni(WidgetTester tester, String klic) async {
    await tester.ensureVisible(find.byKey(Key(klic)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(klic)));
    await tester.pumpAndSettle();
  }

  testWidgets('kdo je přihlášený, útvar a verze bez čísla buildu', (
    tester,
  ) async {
    await spust(tester);
    await otevri(tester);
    expect(vNabidce('Čestlice · Klempírna'), findsOneWidget);
    expect(vNabidce('Verze 2.13.9'), findsOneWidget);
    expect(vNabidce('Co je nového'), findsOneWidget);
    expect(vNabidce('Průvodce aplikací'), findsOneWidget);
  });

  testWidgets('ukázková data: jen pobočka, bez novinek a videa', (
    tester,
  ) async {
    await spust(tester, ukazka: true);
    await otevri(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('ucet-zarazeni'))).data,
      'Brno',
    );
    expect(vNabidce('Co je nového'), findsNothing);
    expect(vNabidce('Průvodce aplikací'), findsNothing);
    expect(vNabidce('Nastavení'), findsOneWidget);
  });

  testWidgets('vzhled se změní hned, nabídka zůstane, jde zpět na Systém', (
    tester,
  ) async {
    await spust(tester);
    await otevri(tester);
    ThemeMode? rezim() =>
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode;

    await tester.tap(vNabidce('Tmavý'));
    await tester.pumpAndSettle();
    expect(rezim(), ThemeMode.dark);
    expect(uloziste.nacti().vzhled, RezimVzhledu.tmavy);
    expect(
      tester.widget<Material>(nabidka).color,
      AppPalette.dark.card,
      reason: 'otevřená nabídka se přebarví taky',
    );

    await tester.tap(vNabidce('Systém'));
    await tester.pumpAndSettle();
    expect(rezim(), ThemeMode.system);
    expect(uloziste.nacti().vzhled, RezimVzhledu.podleSystemu);
    expect(nabidka, findsOneWidget);
  });

  testWidgets('Co je nového a Průvodce nabídku zavřou a otevřou se', (
    tester,
  ) async {
    await spust(tester);
    await otevri(tester);
    await klepni(tester, 'ucet-novinky');
    expect(nabidka, findsNothing);
    expect(find.byKey(const Key('okno-novinek')), findsOneWidget);
    await tester.tap(find.byKey(const Key('novinky-rozumim')));
    await tester.pumpAndSettle();

    await otevri(tester);
    await tester.tap(find.byKey(const Key('ucet-pruvodce')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(nabidka, findsNothing);
    expect(find.byType(PruvodceScreen), findsOneWidget);
  });

  testWidgets('odhlášení se ptá: Zrušit nechá přihlášeného, Odhlásit odhlásí', (
    tester,
  ) async {
    await spust(tester);
    await otevri(tester);
    await klepni(tester, 'ucet-odhlasit');
    expect(nabidka, findsNothing);
    expect(find.text('Odhlásit se?'), findsOneWidget);
    await tester.tap(find.text('Zrušit'));
    await tester.pumpAndSettle();
    expect(kolecko, findsOneWidget);

    await otevri(tester);
    await klepni(tester, 'ucet-odhlasit');
    await tester.tap(find.byKey(const Key('potvrdit-odhlaseni')));
    await tester.pumpAndSettle();
    expect(kolecko, findsNothing);
  });

  testWidgets(
    'zavře ji klepnutí mimo, na kolečko i zpět, zakázka se neotevře',
    (tester) async {
      await spust(tester);
      final karta = tester.getCenter(find.textContaining('ZK-26-0001').first);

      await otevri(tester);
      expect(find.byKey(const Key('ucet-otevreny')), findsOneWidget);
      // Vedle nabídky je karta jen úzký proužek - bod v její výšce.
      await tester.tapAt(Offset(20, karta.dy));
      await tester.pumpAndSettle();
      expect(nabidka, findsNothing);
      expect(find.byType(OrderDetailScreen), findsNothing);
      expect(find.byKey(const Key('ucet-otevreny')), findsNothing);

      await otevri(tester);
      await tester.tapAt(tester.getCenter(kolecko));
      await tester.pumpAndSettle();
      expect(nabidka, findsNothing);

      await otevri(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(nabidka, findsNothing);
      expect(kolecko, findsOneWidget);
    },
  );

  testWidgets('čtečka: jméno, tlačítko a jestli je nabídka otevřená', (
    tester,
  ) async {
    final semantika = tester.ensureSemantics();
    await spust(tester);
    final uzel = tester.getSemantics(
      find.bySemanticsLabel(RegExp(r'^Účet: .+')),
    );
    expect(
      uzel,
      isSemantics(isButton: true, hasExpandedState: true, isExpanded: false),
    );
    semantika.dispose();
  });

  for (final (nazev, velikost, vyrez, ztmavene) in [
    (
      'telefon na výšku',
      const Size(390, 844),
      const FakeViewPadding(top: 47, bottom: 34),
      true,
    ),
    (
      'telefon naležato',
      const Size(844, 390),
      const FakeViewPadding(left: 47, right: 47, bottom: 21),
      true,
    ),
    ('malý telefon', const Size(320, 568), FakeViewPadding.zero, true),
    (
      'tablet na šířku',
      const Size(1180, 820),
      const FakeViewPadding(top: 24, bottom: 20),
      false,
    ),
    (
      'tablet na výšku',
      const Size(820, 1180),
      const FakeViewPadding(top: 24, bottom: 20),
      false,
    ),
  ]) {
    for (final pismo in [1.0, 1.6]) {
      testWidgets('$nazev, písmo $pismo: pod kolečkem a celá na obrazovce', (
        tester,
      ) async {
        await spust(tester, velikost: velikost, vyrez: vyrez, pismo: pismo);
        expect(tester.getSize(kolecko).width, greaterThanOrEqualTo(44));
        expect(tester.getSize(kolecko).height, greaterThanOrEqualTo(44));
        await otevri(tester);
        final okno = tester.getRect(nabidka);
        final kruh = tester
            .getRect(find.byKey(const Key('ucet-otevreny')))
            .deflate(4);
        // Větší plocha pro prst kolečko v hlavičce neposunula.
        final helios = tester.getRect(
          find.byKey(const Key('nacist-z-heliosu')),
        );
        expect(kruh.height, helios.height);
        expect(kruh.top, closeTo(helios.top, 0.01));
        if (pismo == 1 && velikost.width < 600) {
          expect(helios.top, vyrez.top + 12);
          final nadpis = tester.getRect(find.text('Zakázky na dílně'));
          expect(nadpis.top, helios.top);
          expect(
            tester.getRect(find.byType(OrderSearchField)).top,
            closeTo(math.max(helios.bottom, nadpis.bottom) + 14, 0.01),
          );
        }
        expect(okno.top, closeTo(kruh.bottom + 8, 0.01));
        expect(okno.right, lessThanOrEqualTo(kruh.right + 0.01));
        expect(okno.width, lessThanOrEqualTo(328));
        expect(okno.left, greaterThanOrEqualTo(12 + vyrez.left));
        expect(
          okno.right,
          lessThanOrEqualTo(velikost.width - 12 - vyrez.right),
        );
        expect(
          okno.bottom,
          lessThanOrEqualTo(velikost.height - 12 - vyrez.bottom),
        );
        final plocha = tester
            .widgetList<ModalBarrier>(find.byType(ModalBarrier))
            .last;
        expect(plocha.color != null, ztmavene);
        // Všechno jde doposunout - i poslední řádek.
        await klepni(tester, 'ucet-odhlasit');
        expect(find.text('Odhlásit se?'), findsOneWidget);
      });
    }
  }

  testWidgets('změna velikosti okna: drží se kolečka, po otočení se zavře', (
    tester,
  ) async {
    await spust(tester);
    await otevri(tester);
    tester.view.physicalSize = const Size(430, 844);
    await tester.pumpAndSettle();
    final kruh = tester.getRect(find.byKey(const Key('ucet-otevreny')));
    expect(tester.getRect(nabidka).right, closeTo(kruh.right - 4, 0.01));

    // Naležato má hlavička jiné rozložení a kolečko v ní je nové.
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(nabidka, findsNothing);
    await otevri(tester);
  });
}
