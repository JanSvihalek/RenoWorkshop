import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/features/settings/presentation/screens/settings_screen.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/app/router.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/core/widgets/workshop_bottom_nav.dart';
import 'package:renoworkshop/src/features/orders/presentation/widgets/filtr_lista.dart';
import 'package:renoworkshop/src/features/orders/presentation/widgets/order_card.dart';

import '../helpers/puvodni_detail.dart';
import '../helpers/fake_service_order_data_source.dart';

/// Vybere v liště filtrů nad seznamem jediný útvar, „Vše" výběr zruší.
Future<void> _vyberUtvar(WidgetTester tester, String polozka) async {
  // Útvar je první výběr v liště. Nejdřív se dosavadní výběr zruší.
  final utvar = find.byType(FiltrVyberVice<String>).first;
  await tester.tap(utvar);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('vyber-vice-vse')));
  await tester.pumpAndSettle();
  if (polozka == 'Vše') return;
  await tester.tap(utvar);
  await tester.pumpAndSettle();
  await tester.tap(find.text(polozka).last);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('vyber-vice-pouzit')));
  await tester.pumpAndSettle();
}

/// Zpětné tlačítko detailu - ikona se liší podle platformy.
Finder _backButton() => find.byWidgetPredicate(
  (widget) =>
      widget is Icon &&
      (widget.icon == Icons.arrow_back_rounded ||
          widget.icon == Icons.arrow_back_ios_new_rounded),
);

void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  Widget buildApp() {
    return ProviderScope(
      overrides: [
        puvodniDetail,
        authRepositoryProvider.overrideWithValue(
          PlaceholderAuthRepository(
            ssoDelay: Duration.zero,
            biometricDelay: Duration.zero,
          ),
        ),
        serviceOrderDataSourceProvider.overrideWithValue(
          FakeServiceOrderDataSource([
            buildOrderDto(
              id: 'ZK-26-0001',
              licensePlate: '8AB 4721',
              status: 'Klempířské práce',
              statusCode: 'klempirna',
              utvar: '11211',
            ),
            buildOrderDto(
              id: 'ZK-26-0002',
              licensePlate: '2SC 9014',
              customerName: 'Lucie Marková',
              status: 'Čeká na díly',
              statusCode: 'ceka_dily',
              utvar: '12211',
            ),
          ]),
        ),
      ],
      child: const RenoWorkshopApp(),
    );
  }

  testWidgets('bez přihlášení appka skončí na login obrazovce', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.text('RenoWorkshop'), findsOneWidget);
    expect(find.text('Přihlásit se přes Microsoft'), findsOneWidget);
    expect(find.text('Zakázky na dílně'), findsNothing);
  });

  testWidgets('po přihlášení se zobrazí seznam zakázek dílny', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();

    expect(find.text('Zakázky na dílně'), findsOneWidget);
    expect(find.text('8AB 4721'), findsOneWidget);
    expect(find.text('2SC 9014'), findsOneWidget);
  });

  testWidgets('odkaz na zakázku otevře po přihlášení její detail', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    // Tak předá cestu telefon po klepnutí na odkaz v e-mailu / WhatsAppu.
    final router = ProviderScope.containerOf(
      tester.element(find.byType(RenoWorkshopApp)),
    ).read(routerProvider);
    router.go('/z/ZK-26-0002');
    await tester.pumpAndSettle();
    expect(find.text('Přihlásit se přes Microsoft'), findsOneWidget);

    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();

    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      '/orders/ZK-26-0002',
    );
    expect(find.text('2SC 9014'), findsWidgets);
  });

  testWidgets('odkaz přes schéma renoworkshop:// otevře detail', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();

    // Tlačítko Otevřít v aplikaci na stránce /z/ (vestavěný prohlížeč iOS)
    // - systém předá celou adresu, router bere jen cestu.
    final router = ProviderScope.containerOf(
      tester.element(find.byType(RenoWorkshopApp)),
    ).read(routerProvider);
    router.go('renoworkshop://open/z/ZK-26-0002');
    await tester.pumpAndSettle();

    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      '/orders/ZK-26-0002',
    );
  });

  testWidgets('filtr útvaru zúží seznam', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();

    await _vyberUtvar(tester, '12211');
    expect(find.text('2SC 9014'), findsOneWidget);
    expect(find.text('8AB 4721'), findsNothing);

    await _vyberUtvar(tester, '11211');
    expect(find.text('8AB 4721'), findsOneWidget);
    expect(find.text('2SC 9014'), findsNothing);

    await _vyberUtvar(tester, 'Vše');
    expect(find.text('8AB 4721'), findsOneWidget);
    expect(find.text('2SC 9014'), findsOneWidget);
  });

  testWidgets('detail zakázky umí přidat stav a promítne ho do seznamu', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('8AB 4721'));
    await tester.pumpAndSettle();

    // Postup je ve stavu zakázky, pod prací na voze.
    await tester.scrollUntilVisible(
      find.byKey(const Key('pridat-stav')),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('POSTUP ZAKÁZKY'), findsOneWidget);
    // Stav se přidává odkazem v kartě postupu, velké tlačítko dole zmizelo.
    expect(find.text('Přidat stav'), findsNothing);
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('POSTUP ZAKÁZKY'),
          matching: find.byType(Row),
        ),
        matching: find.byKey(const Key('pridat-stav')),
      ),
      findsOneWidget,
    );

    // Stav se přidává formulářem: vyber v seznamu, volitelně poznámka,
    // potvrď. Neposouvá se o krok.
    await tester.ensureVisible(find.byKey(const Key('pridat-stav')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pridat-stav')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Vyberte stav'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lakovna').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'stání 4');
    await tester.tap(find.widgetWithText(FilledButton, 'Přidat'));
    await tester.pumpAndSettle();

    // Nový stav je v historii i v hlavičce detailu, poznámka u něj.
    expect(find.text('Lakovna'), findsWidgets);
    expect(find.text('stání 4'), findsOneWidget);

    // Omylem přidaný stav jde zrušit - nejdřív se zeptá.
    await tester.ensureVisible(find.byTooltip('Další akce').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Další akce').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zrušit stav'));
    await tester.pumpAndSettle();
    expect(find.text('Opravdu zrušit stav?'), findsOneWidget);
    await tester.tap(find.text('Ponechat'));
    await tester.pumpAndSettle();

    await tester.tap(_backButton());
    await tester.pumpAndSettle();

    // Na kartě konkrétně - „Lakovna" se objeví i ve filtrovacích chipech,
    // protože ten stav je nově mezi použitými.
    expect(
      find.descendant(
        of: find.byType(OrderCard),
        matching: find.text('Lakovna'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('nastavení ukáže přihlášeného a umí odhlásit', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();

    // "Moje směna" byla ze spodní navigace odebrána.
    expect(find.text('Moje směna'), findsNothing);

    await tester.tap(find.text('Nastavení'));
    await tester.pumpAndSettle();

    expect(find.text('Jan Dvořák'), findsOneWidget);
    expect(find.text('jan.dvorak@renocar.cz · Microsoft SSO'), findsOneWidget);
    expect(find.text('VZHLED A SPUŠTĚNÍ'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('VÝCHOZÍ FILTR ZÁKAZEK'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('VÝCHOZÍ FILTR ZÁKAZEK'), findsOneWidget);

    // Odhlášení je v hlavičce u jména, ne na konci seznamu.
    await tester.tap(find.byKey(const Key('odhlasit')));
    await tester.pumpAndSettle();

    // Odhlášení se ptá, ať se nestane omylem.
    expect(find.text('Odhlásit se?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('potvrdit-odhlaseni')));
    await tester.pumpAndSettle();

    expect(find.text('Přihlásit se přes Microsoft'), findsOneWidget);
  });

  testWidgets('stažení prstem znovu načte seznam ze serveru', (tester) async {
    final zdroj = FakeServiceOrderDataSource([
      buildOrderDto(id: 'ZK-26-0001', licensePlate: '8AB 4721'),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          puvodniDetail,
          authRepositoryProvider.overrideWithValue(
            PlaceholderAuthRepository(
              ssoDelay: Duration.zero,
              biometricDelay: Duration.zero,
            ),
          ),
          serviceOrderDataSourceProvider.overrideWithValue(zdroj),
        ],
        child: const RenoWorkshopApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();

    final pocetPredObnovou = zdroj.pocetNacteni;

    await tester.fling(find.text('8AB 4721'), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();

    // Dílenský stav je sdílený, takže obnova musí sáhnout na zdroj dat
    // znovu, ne vrátit, co má appka v paměti.
    expect(zdroj.pocetNacteni, greaterThan(pocetPredObnovou));
  });

  testWidgets('prázdný výsledek řekne, že nic není ani mezi ukončenými', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();

    // Něco, co v načtené dílně není - typicky stará zakázka.
    await tester.enterText(find.byType(TextField), 'WBA99999999999999');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    // Archiv se prohledá sám, bez klepnutí na tlačítko.
    expect(find.text('OTEVŘENÉ · 0'), findsOneWidget);
    expect(find.text('Žádná ukončená zakázka.'), findsOneWidget);
    // Zakázka založená před chvílí se dá dotáhnout z Heliosu.
    expect(find.text('Načíst nové zakázky z Heliosu'), findsOneWidget);
  });

  testWidgets('detail ukáže stav z Heliosu vedle dílenského', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('8AB 4721'));
    await tester.pumpAndSettle();

    // Dva nezávislé pohledy na tutéž zakázku: ERP a dílna.
    expect(find.text('Helios: Zpracováváno'), findsOneWidget);
    expect(find.text('Dílna: Klempířské práce'), findsOneWidget);
  });

  testWidgets('archiv se hledá sám, jakmile je co hledat', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();

    // Bez dotazu jen seznam dílny - v archivu by nebylo co hledat.
    expect(find.byKey(const Key('sekce-archiv')), findsNothing);

    await tester.enterText(find.byType(TextField).first, '8AB');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));

    // Hledá se i když seznam něco našel: tentýž vůz mohl být na dílně
    // už dřív a ta starší zakázka je jen v archivu.
    expect(find.text('OTEVŘENÉ · 1'), findsOneWidget);
    expect(find.byKey(const Key('sekce-archiv')), findsOneWidget);
    expect(find.text('8AB 4721'), findsOneWidget);
  });

  testWidgets('filtry jsou vedle sebe nad seznamem', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();

    // Útvar, stav, typ, zodpovídá a řazení - všechno v jedné liště,
    // ne schované pod tlačítkem.
    expect(find.text('Útvar'), findsOneWidget);
    // Dva stavy zvlášť, jako na kartě: z Heliosu a dílenský.
    expect(find.text('Stav Helios'), findsOneWidget);
    expect(find.text('Stav dílna'), findsOneWidget);
    expect(find.text('Typ'), findsOneWidget);
    expect(find.text('Zodpovídá'), findsOneWidget);
    expect(find.textContaining('Řadit'), findsOneWidget);
  });

  testWidgets('lišta záložek se při přepnutí nepřekresluje', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();

    // Lišta je nad obrazovkami, ne v nich: při přepnutí záložky se nesmí
    // postavit znovu, jinak by přeblikla spolu s obsahem.
    final pred = tester.element(find.byType(WorkshopBottomNav));

    await tester.tap(find.text('Nastavení'));
    await tester.pumpAndSettle();
    expect(find.text('VZHLED A SPUŠTĚNÍ'), findsOneWidget);

    final po = tester.element(find.byType(WorkshopBottomNav));
    expect(identical(pred, po), isTrue);

    // V liště - „Zakázky" je v nastavení i ve volbě úvodní záložky.
    await tester.tap(
      find.descendant(
        of: find.byType(WorkshopBottomNav),
        matching: find.text('Zakázky'),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      identical(tester.element(find.byType(WorkshopBottomNav)), pred),
      isTrue,
    );
    expect(find.text('8AB 4721'), findsOneWidget);
  });
}
