import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/features/akce/presentation/akce_providers.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/monitoring/domain/logy.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/moje_prava.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

import '../helpers/fake_service_order_data_source.dart';

/// Admin › Logy v appce - stejný filtr, řazení a stránkování jako web.
void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  late FakeServiceOrderDataSource zdroj;

  Future<void> spust(WidgetTester tester, {double sirka = 1180}) async {
    tester.view.physicalSize = Size(sirka, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    zdroj = FakeServiceOrderDataSource([buildOrderDto()])
      ..prava = MojePrava.vse;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nastaveniUlozisteProvider.overrideWithValue(
            PametoveNastaveni(const Nastaveni()),
          ),
          authRepositoryProvider.overrideWithValue(
            PlaceholderAuthRepository(
              ssoDelay: Duration.zero,
              biometricDelay: Duration.zero,
            ),
          ),
          serviceOrderDataSourceProvider.overrideWithValue(zdroj),
          dnesProvider.overrideWithValue(DateTime(2026, 11, 19)),
        ],
        child: const RenoWorkshopApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-aplikace')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('aplikace-admin')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin-logy')));
    await tester.pumpAndSettle();
  }

  Future<void> tukni(WidgetTester tester, Finder cil) async {
    await tester.ensureVisible(cil);
    await tester.pumpAndSettle();
    await tester.tap(cil);
    await tester.pumpAndSettle();
  }

  Future<void> vyber(WidgetTester tester, String klic, String volba) async {
    await tukni(tester, find.byKey(Key(klic)));
    await tester.tap(find.text(volba).last);
    await tester.pumpAndSettle();
  }

  Map<String, String> dotaz() => zdroj.dotazyLogu.last.$2;

  testWidgets('přístupy: stránkování a filtr podle uživatele', (tester) async {
    await spust(tester);

    final (druh, prvni) = zdroj.dotazyLogu.single;
    expect(druh, DruhLogu.pristupy);
    expect(prvni, {
      'from': '2026-11-13',
      'to': '2026-11-19',
      'show': 'akce',
      'sort': 'cas',
      'dir': 'desc',
      'offset': '0',
      'limit': '100',
    });
    expect(find.text('1–100 z 140'), findsNWidgets(2));

    // Předchozí na první stránce nic neudělá.
    await tukni(tester, find.byKey(const Key('logy-predchozi')));
    expect(zdroj.dotazyLogu, hasLength(1));

    await tukni(tester, find.byKey(const Key('logy-dalsi-dole')));
    expect(dotaz()['offset'], '100');
    expect(find.text('101–140 z 140'), findsNWidgets(2));
    await tukni(tester, find.byKey(const Key('logy-predchozi')));
    expect(dotaz()['offset'], '0');

    await vyber(tester, 'logy-na-stranku', '50 na stránku');
    expect(dotaz()['limit'], '50');

    await vyber(tester, 'logy-filtr-zobrazit', 'Všechny požadavky');
    expect(dotaz()['show'], 'vse');

    // Klepnutí na jméno vyfiltruje jen toho uživatele - od první stránky.
    await tukni(tester, find.byKey(const Key('logy-dalsi')));
    expect(dotaz()['offset'], '50');
    await tukni(tester, find.text('Eva Malá').first);
    expect(dotaz()['email'], 'eva.mala@example.cz');
    expect(dotaz()['offset'], '0');

    await tukni(tester, find.text('Zrušit filtr (1)'));
    expect(dotaz().containsKey('email'), isFalse);
    // Volba Zobrazit zůstává.
    expect(dotaz()['show'], 'vse');
  });

  testWidgets('řádek se rozbalí, chyba služby je vidět celá', (tester) async {
    await spust(tester);

    await tukni(tester, find.text('19. 11. 2026, 8:25'));
    expect(find.text('internal: Database timeout'), findsOneWidget);
    // Otevřený je vždy jen jeden.
    await tukni(tester, find.text('19. 11. 2026, 8:18'));
    expect(find.text('internal: Database timeout'), findsNothing);
    expect(find.text('10.0.0.6'), findsOneWidget);
  });

  testWidgets('filtr, řazení hlavičkou; události mají vlastní pole', (
    tester,
  ) async {
    await spust(tester);

    await vyber(tester, 'logy-filtr-vysledek', 'Chyby služby 5xx');
    expect(dotaz()['result'], '5xx');

    await tukni(tester, find.byKey(const Key('razeni-trvani')));
    expect(dotaz()['sort'], 'trvani');
    expect(dotaz()['dir'], 'desc');
    await tukni(tester, find.byKey(const Key('razeni-trvani')));
    expect(dotaz()['dir'], 'asc');

    // Text se pošle až po dopsání, jedním dotazem.
    final pred = zdroj.dotazyLogu.length;
    final cesta = find.byKey(const Key('logy-filtr-cesta'));
    await tester.enterText(cesta, 'sta');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(cesta, 'stavy');
    await tester.pump(const Duration(milliseconds: 100));
    expect(zdroj.dotazyLogu, hasLength(pred));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(zdroj.dotazyLogu, hasLength(pred + 1));
    expect(dotaz()['path'], 'stavy');

    await tukni(tester, find.text('Události'));
    expect(zdroj.dotazyLogu.last.$1, DruhLogu.udalosti);
    // Výsledek i Jen akce patří jen k přístupům, řazení se vrátí na čas.
    // U událostí je show volba kliknutí.
    expect(dotaz().containsKey('result'), isFalse);
    expect(dotaz()['show'], 'vse');
    expect(dotaz()['sort'], 'cas');
    expect(find.text('sit_nedostupna'), findsOneWidget);

    await vyber(tester, 'logy-filtr-kliky', 'Bez kliknutí');
    expect(dotaz()['show'], 'bez_kliku');
  });

  testWidgets('telefon: pole pod sebou, tabulka do strany', (tester) async {
    await spust(tester, sirka: 390);
    final od = tester.getRect(find.byKey(const Key('logy-od')));
    final do_ = tester.getRect(find.byKey(const Key('logy-do')));
    expect(do_.top, greaterThan(od.bottom));
    expect(do_.left, od.left);
    await tukni(tester, find.byKey(const Key('razeni-trvani')));
    expect(dotaz()['sort'], 'trvani');
    expect(tester.takeException(), isNull);
  });

  test('popis stránky', () {
    expect(popisStrankyLogu(0, 0, 0), '0 záznamů');
    expect(popisStrankyLogu(100, 40, 140), '101–140 z 140');
  });

  test('dotaz: jen neprázdná pole daného logu', () {
    final f = FiltrLogu.vychozi(
      DateTime(2026, 11, 19, 15),
    ).copyWith(metoda: 'POST', hledat: 'x', zakazka: ' ');
    final d = f.dotaz(
      DruhLogu.pristupy,
      razeni: 'email',
      vzestupne: true,
      offset: 0,
      limit: 50,
    );
    expect(d['method'], 'POST');
    expect(d.containsKey('q'), isFalse);
    expect(d.containsKey('order'), isFalse);
    expect(d['dir'], 'asc');
    expect(f.pocet(DruhLogu.pristupy), 1);
    expect(f.pocet(DruhLogu.udalosti), 1);
    expect(f.bezFiltru().pocet(DruhLogu.pristupy), 0);
    expect(d['show'], 'akce');
    // Všechny požadavky - i automatické načítání; Zrušit filtr volbu nechá.
    final vse = f.copyWith(jenAkce: false);
    expect(
      vse.dotaz(
        DruhLogu.pristupy,
        razeni: 'cas',
        vzestupne: false,
        offset: 0,
        limit: 50,
      )['show'],
      'vse',
    );
    expect(vse.bezFiltru().jenAkce, isFalse);
    expect(vse.pocet(DruhLogu.pristupy), 1);
  });
}
