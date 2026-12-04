import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/core/theme/app_theme.dart';
import 'package:renoworkshop/src/features/orders/data/dtos/service_order_dto.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/dilensky_stav.dart';
import 'package:renoworkshop/src/features/orders/domain/entities/zavada.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/orders/presentation/screens/order_detail_screen.dart';

import '../helpers/puvodni_detail.dart';
import '../helpers/fake_service_order_data_source.dart';

/// Hlavička detailu (IČO, schování zákazníka, zadání zpracovatele)
/// a Zahájit/Dokončit u závad - zapisují se do průběhu opravy.
void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  const zavada = Zavada(id: '77', nazev: 'Výměna oleje', text: '');

  Future<FakeServiceOrderDataSource> otevri(
    WidgetTester tester,
    ServiceOrderDto zakazka, {
    Map<String?, List<NabidkaStavu>> nabidkaPoradacu = const {},
  }) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final zdroj = FakeServiceOrderDataSource([zakazka])
      ..nabidkaPoradacu.addAll(nabidkaPoradacu);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          puvodniDetail,
          serviceOrderDataSourceProvider.overrideWithValue(zdroj),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: OrderDetailScreen(orderId: zakazka.id, onBack: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return zdroj;
  }

  group('stav závady', () {
    DilenskyStav zaznam(String id, String? zavadaId, {DateTime? dokonceno}) =>
        DilenskyStav(
          id: id,
          nazev: 'x',
          zavadaId: zavadaId,
          dokonceno: dokonceno,
        );

    test('čeká, probíhá, dokončená; přerušenou jde zahájit znovu', () {
      expect(stavZavady('1', const []), isA<ZavadaCeka>());
      expect(stavZavady('1', [zaznam('a', '1')]), isA<ZavadaProbiha>());
      expect(
        stavZavady('1', [zaznam('a', '1', dokonceno: DateTime(2026, 11, 3))]),
        isA<ZavadaHotova>(),
      );
      expect(
        stavZavady('1', [zaznam('b', '2'), zaznam('a', '1')]),
        isA<ZavadaCeka>(),
      );
    });

    test('název kroku: popis, jinak první řádek poznámky, nejvýš 100', () {
      expect(zavada.nazevKroku, 'Výměna oleje');
      expect(const Zavada(id: '1', text: 'Olej\nvýměna').nazevKroku, 'Olej');
      expect(const Zavada(id: '1', text: '').nazevKroku, 'Závada');
      expect(
        Zavada(id: '1', nazev: 'a' * 150, text: '').nazevKroku,
        hasLength(100),
      );
    });
  });

  testWidgets('závadu jde zahájit a dokončit, krok je v průběhu', (
    tester,
  ) async {
    final zdroj = await otevri(tester, buildOrderDto(defects: const [zavada]));

    final zahajit = find.byKey(const Key('zavada-zahajit-77'));
    await tester.ensureVisible(zahajit);
    await tester.pumpAndSettle();
    await tester.tap(zahajit);
    await tester.pumpAndSettle();

    expect(find.text('Zahájit: Výměna oleje'), findsOneWidget);
    expect(find.text('STAV'), findsNothing, reason: 'stav se nevybírá');
    await tester.tap(find.widgetWithText(FilledButton, 'Zahájit'));
    await tester.pumpAndSettle();

    final ulozena = zdroj.ulozeneDto('ZK-26-0001');
    expect(ulozena.statusHistory.first['defectId'], '77');
    expect(ulozena.statusHistory.first['label'], 'Výměna oleje');
    expect(find.byKey(const Key('zavada-probiha-77')), findsOneWidget);
    expect(zahajit, findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('osa-prubehu')),
        matching: find.textContaining('Výměna oleje'),
      ),
      findsWidgets,
    );

    final dokoncit = find.byKey(const Key('zavada-dokoncit-77'));
    await tester.ensureVisible(dokoncit);
    await tester.pumpAndSettle();
    await tester.tap(dokoncit);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('zavada-hotovo-77')), findsOneWidget);
    // Hotový úkon má zelenou fajfku.
    expect(find.byKey(const Key('zavada-fajfka-77')), findsOneWidget);
    // Dokončený krok má fajfku i v průběhu opravy (k dřívějšímu hotovému
    // stavu z testovacích dat).
    expect(
      find.descendant(
        of: find.byKey(const Key('osa-prubehu')),
        matching: find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('osa-fajfka-'),
        ),
      ),
      findsNWidgets(2),
    );
    expect(zahajit, findsNothing);
  });

  testWidgets('ostatní přání pod závadami: vždy všechna, i Ne a Nezadáno', (
    tester,
  ) async {
    await otevri(
      tester,
      buildOrderDto(
        defects: const [zavada],
        customerWishes: const {
          'wash': true,
          'washProgram': 'P3',
          'returnParts': false,
          'operatingFluids': null,
        },
      ),
    );
    expect(find.text('OSTATNÍ PŘÁNÍ'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('prani-zakaznika'))).dy,
      greaterThan(tester.getTopLeft(find.text('Výměna oleje').first).dy),
    );
    expect(find.text('Mytí: Ano · P3'), findsOneWidget);
    expect(find.text('Vrátit vyměněné díly: Ne'), findsOneWidget);
    expect(find.text('Provozní kapaliny: Nezadáno'), findsOneWidget);
  });

  testWidgets('stavy podle pořadače; úprava starého stavu mu nechá kód', (
    tester,
  ) async {
    final zdroj = await otevri(
      tester,
      buildOrderDto(folder: {'code': '16015', 'label': 'BMW CLI'}).copyWith(
        statusHistory: [
          {
            'id': 's1',
            'code': 'klempirna',
            'label': 'Klempířské práce',
            'author': 'Jan Dvořák',
            'createdAt': '2026-08-20T09:00:00',
          },
        ],
      ),
      nabidkaPoradacu: {
        '16015': const [
          NabidkaStavu(kod: 'odvoz_nupaky', nazev: 'Odvoz do Nupak'),
          NabidkaStavu(kod: 'demontaz', nazev: 'Demontáž'),
        ],
      },
    );

    // Přidat stav: jen stavy pořadače.
    await tester.ensureVisible(find.byKey(const Key('pridat-stav')));
    await tester.tap(find.byKey(const Key('pridat-stav')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vyberte stav'));
    await tester.pumpAndSettle();
    expect(find.text('Odvoz do Nupak'), findsWidgets);
    expect(find.text('Lakovna'), findsNothing);
    await tester.tap(find.text('Odvoz do Nupak').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Přidat'));
    await tester.pumpAndSettle();
    expect(
      zdroj.ulozeneDto('ZK-26-0001').statusHistory.first['code'],
      'odvoz_nupaky',
    );

    // Upravit starý stav, který v nabídce pořadače není: kód zůstane.
    await tester.ensureVisible(find.byKey(const Key('osa-stav-s1')));
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('osa-stav-s1')),
        matching: find.byTooltip('Další akce'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('osa-upravit')));
    await tester.pumpAndSettle();
    expect(find.text('Klempířské práce'), findsWidgets);
    await tester.enterText(
      find.byKey(const Key('upravit-stav-poznamka')),
      'Hotovo',
    );
    await tester.tap(find.byKey(const Key('upravit-stav-ulozit')));
    await tester.pumpAndSettle();
    final upraveny = zdroj
        .ulozeneDto('ZK-26-0001')
        .statusHistory
        .firstWhere((z) => z['id'] == 's1');
    expect(upraveny['code'], 'klempirna');
    expect(upraveny['note'], 'Hotovo');
  });

  testWidgets('stav: zrušení se zeptá, stav zůstane se štítkem; úprava', (
    tester,
  ) async {
    final zdroj = await otevri(
      tester,
      buildOrderDto().copyWith(
        statusHistory: [
          {
            'id': 's2',
            'code': 'lakovna',
            'label': 'Lakovna',
            'author': 'Jan Dvořák',
            'createdAt': '2026-08-21T09:00:00',
            'editedAt': '2026-08-21T09:10:00',
            'editedBy': 'Jan Dvořák',
          },
          {
            'id': 's1',
            'code': 'klempirna',
            'label': 'Klempířské práce',
            'author': 'Jan Dvořák',
            'createdAt': '2026-08-20T09:00:00',
          },
        ],
        cancelledStatuses: [
          {
            'id': 's0',
            'code': 'pripraveno',
            'label': 'Připraveno k vyzvednutí',
            'author': 'Petr',
            'createdAt': '2026-08-20T10:00:00',
            'cancelledAt': '2026-08-20T10:05:00',
            'cancelledBy': 'Petr',
          },
        ],
      ),
    );
    Finder vRadku(String id, Finder co) =>
        find.descendant(of: find.byKey(Key('osa-stav-$id')), matching: co);

    // Zrušený zůstává vidět, se štítkem a kdo ho zrušil; akce nemá.
    await tester.ensureVisible(find.byKey(const Key('osa-stav-s0')));
    expect(vRadku('s0', find.byKey(const Key('osa-zruseno'))), findsOneWidget);
    expect(vRadku('s0', find.textContaining('zrušil')), findsOneWidget);
    expect(vRadku('s0', find.byTooltip('Další akce')), findsNothing);
    expect(vRadku('s2', find.byKey(const Key('osa-upraveno'))), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);

    // Zrušit: nejdřív se zeptá, Ponechat nic nezmění.
    Future<void> zrusit({required bool potvrdit}) async {
      await tester.ensureVisible(find.byKey(const Key('osa-stav-s2')));
      await tester.tap(vRadku('s2', find.byTooltip('Další akce')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('osa-zrusit')));
      await tester.pumpAndSettle();
      expect(find.text('Opravdu zrušit stav?'), findsOneWidget);
      await tester.tap(
        find.byKey(Key(potvrdit ? 'zrusit-stav-ano' : 'zrusit-stav-ne')),
      );
      await tester.pumpAndSettle();
    }

    await zrusit(potvrdit: false);
    expect(zdroj.ulozeneDto('ZK-26-0001').cancelledStatuses, hasLength(1));

    await zrusit(potvrdit: true);
    final po = zdroj.ulozeneDto('ZK-26-0001');
    expect(po.cancelledStatuses.map((z) => z['id']), ['s2', 's0']);
    expect(po.statusHistory.map((z) => z['id']), ['s1']);
    // Aktuální je poslední nezrušený.
    expect(po.status, 'Klempířské práce');
    expect(find.byKey(const Key('osa-zruseno')), findsNWidgets(2));

    // Upravit: jiná poznámka.
    await tester.ensureVisible(find.byKey(const Key('osa-stav-s1')));
    await tester.tap(vRadku('s1', find.byTooltip('Další akce')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('osa-upravit')));
    await tester.pumpAndSettle();
    expect(find.text('Upravit stav'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('upravit-stav-poznamka')),
      'PP dveře',
    );
    await tester.tap(find.byKey(const Key('upravit-stav-ulozit')));
    await tester.pumpAndSettle();
    final upraveny = zdroj.ulozeneDto('ZK-26-0001').statusHistory.single;
    expect(upraveny['note'], 'PP dveře');
    expect(upraveny['code'], 'klempirna');
    expect(upraveny['editedBy'], 'Test Technik');
  });

  testWidgets('nevyplněná přání jsou Nezadáno', (tester) async {
    await otevri(tester, buildOrderDto());
    expect(find.textContaining(': Nezadáno'), findsNWidgets(3));
  });

  testWidgets(
    'ruční úkon: přidávání schované, Zahájit s vazbou na úkon a smazání',
    (tester) async {
      final zdroj = await otevri(
        tester,
        buildOrderDto(
          defects: const [zavada],
          manualTasks: [
            RucniUkon(
              id: 'ukon-1',
              nazev: 'Výměna stírátek',
              pridal: 'Test Technik',
              pridano: DateTime(2026, 11, 8, 8, 50),
            ),
          ],
        ),
      );
      expect(find.text('HELIOS'), findsOneWidget);
      // Závady a úkony se zadávají jen v Heliosu (12. 11. 2026).
      expect(find.byKey(const Key('pridat-ukon')), findsNothing);

      expect(find.text('Výměna stírátek'), findsWidgets);
      expect(find.text('RUČNĚ · MIMO HELIOS'), findsOneWidget);
      expect(find.text('· 1 z Heliosu · 1 ručně mimo Helios'), findsOneWidget);
      expect(find.textContaining('přidal Test Technik'), findsOneWidget);

      final zahajit = find.byKey(const Key('ukon-zahajit-ukon-1'));
      await tester.ensureVisible(zahajit);
      await tester.pumpAndSettle();
      await tester.tap(zahajit);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Zahájit'));
      await tester.pumpAndSettle();
      final ulozena = zdroj.ulozeneDto('ZK-26-0001');
      expect(ulozena.statusHistory.first['taskId'], 'ukon-1');
      expect(ulozena.statusHistory.first['defectId'], isNull);
      expect(find.byKey(const Key('ukon-probiha-ukon-1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('ukon-menu-ukon-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Smazat úkon'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ukon-smazat-potvrdit')));
      await tester.pumpAndSettle();
      expect(find.text('RUČNĚ · MIMO HELIOS'), findsNothing);
      expect(zdroj.ulozeneDto('ZK-26-0001').manualTasks, isEmpty);
    },
  );

  test('přerušený ruční úkon jde zahájit znovu', () {
    const historie = [
      DilenskyStav(id: 'b', nazev: 'jiný krok'),
      DilenskyStav(id: 'a', nazev: 'x', ukonId: 'u1'),
    ];
    final stav = stavZavady('u1', historie, rucni: true);
    expect(stav, isA<ZavadaCeka>());
    expect((stav as ZavadaCeka).preruseno, isTrue);
    expect(stavZavady('u1', historie), isA<ZavadaCeka>());
    expect((stavZavady('u1', historie) as ZavadaCeka).preruseno, isFalse);
  });

  testWidgets('hlavička: IČO, schování celého pruhu a Zadat u zpracovatele', (
    tester,
  ) async {
    await otevri(tester, buildOrderDto(customerIco: '12345678'));

    expect(find.text('IČO 12345678'), findsOneWidget);
    expect(find.text('ZÁKAZNÍK'), findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('zpracovatel-zmenit')),
              matching: find.byType(Text),
            ),
          )
          .data,
      'Zadat',
    );

    await tester.tap(find.byKey(const Key('skryt-udaje')));
    await tester.pumpAndSettle();
    expect(find.text('ZÁKAZNÍK'), findsNothing);
    expect(find.byKey(const Key('kontakt')), findsNothing);
    expect(find.text('ZPRACOVÁVÁ'), findsNothing);

    await tester.tap(find.byKey(const Key('skryt-udaje')));
    await tester.pumpAndSettle();
    expect(find.text('ZÁKAZNÍK'), findsOneWidget);
  });
}
