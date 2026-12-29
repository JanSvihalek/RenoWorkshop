import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/core/theme/app_theme.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/orders/presentation/screens/order_detail_screen.dart';

import 'package:renoworkshop/src/features/fotodokumentace/domain/entities/fotka.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/controllers/fotky_providers.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/ziskani_fotek.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';
import 'package:image/image.dart' as img;

import '../helpers/puvodni_detail.dart';
import '../helpers/fake_service_order_data_source.dart';

/// Fotoaparát bez zařízení: vrátí připravený JPEG.
class _FalesnyFotoaparat implements ZiskaniFotek {
  static Uint8List jpeg() =>
      Uint8List.fromList(img.encodeJpg(img.Image(width: 8, height: 8)));

  @override
  Future<Uint8List?> jednaFotka(BuildContext context) async => jpeg();

  @override
  Future<List<Uint8List>> zGalerie(BuildContext context) async => const [];

  @override
  Future<void> foceni(
    BuildContext context, {
    required String nadpis,
    required void Function(Uint8List fotka) onFotka,
    required ProviderListenable<List<NahravanaFotka>> vyfocene,
    required void Function(String klic) onZahodit,
  }) async {}
}

/// Kde vůz fyzicky stojí se zapisuje spolu s dílenským stavem - vůz se
/// hýbe právě tehdy, když se mění, co se s ním děje. Od 11. 12. jde místo
/// zadat i samo, bez stavu (tlačítko u Kde stojí).
void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  late FakeServiceOrderDataSource zdroj;

  Future<void> otevriDetail(
    WidgetTester tester, {
    bool novy = false,
    bool bezMista = false,
  }) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final dto = buildOrderDto(id: 'ZK-26-0001');
    zdroj = FakeServiceOrderDataSource([
      bezMista ? dto.copyWith(vymazatMisto: true) : dto,
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (novy)
            nastaveniUlozisteProvider.overrideWithValue(
              PametoveNastaveni(const Nastaveni(novyDetail: true)),
            )
          else
            puvodniDetail,
          serviceOrderDataSourceProvider.overrideWithValue(zdroj),
          ziskaniFotekProvider.overrideWithValue(_FalesnyFotoaparat()),
          // Bez izolátu - v testu se fotka jen propustí dál.
          pripravaFotkyProvider.overrideWithValue((data) async => data),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: OrderDetailScreen(orderId: 'ZK-26-0001', onBack: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pridejStav(
    WidgetTester tester, {
    String? misto,
    bool sFotkou = false,
  }) async {
    await tester.ensureVisible(find.byKey(const Key('pridat-stav')));
    await tester.tap(find.byKey(const Key('pridat-stav')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vyberte stav'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lakovna').last);
    await tester.pumpAndSettle();
    if (misto != null) {
      await tester.enterText(find.byKey(const Key('stav-misto')), misto);
    }
    if (sFotkou) {
      await tester.tap(find.byKey(const Key('vyfotit-misto')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.widgetWithText(FilledButton, 'Přidat'));
    await tester.pumpAndSettle();
  }

  testWidgets('místo zapsané u stavu se ukáže v detailu', (tester) async {
    await otevriDetail(tester);
    // Zakázka přišla ze serveru se starým místem.
    expect(find.textContaining('Stání 1'), findsWidgets);

    await pridejStav(tester, misto: 'Stání 4');

    expect(find.byKey(const Key('kde-vuz-stoji')), findsOneWidget);
    expect(zdroj.posledniMisto, 'Stání 4');
    expect(find.textContaining('Stání 4'), findsWidgets);
  });

  testWidgets('u dalšího stavu je místo předvyplněné a nemění se', (
    tester,
  ) async {
    await otevriDetail(tester);
    await pridejStav(tester, misto: 'Stání 4');
    zdroj.posledniMisto = null;

    await tester.ensureVisible(find.byKey(const Key('pridat-stav')));
    await tester.tap(find.byKey(const Key('pridat-stav')));
    await tester.pumpAndSettle();

    // Technik ho nepíše znovu - vůz obvykle zůstane stát.
    final pole = tester.widget<TextField>(find.byKey(const Key('stav-misto')));
    expect(pole.controller!.text, 'Stání 4');

    await tester.tap(find.text('Vyberte stav'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Připraveno k vyzvednutí').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Přidat'));
    await tester.pumpAndSettle();

    // Beze změny se místo neposílá, aby se nepřepsal čas zápisu.
    expect(zdroj.posledniMisto, isNull);
    expect(find.textContaining('Stání 4'), findsWidgets);
  });

  testWidgets('přesun vozu místo přepíše', (tester) async {
    await otevriDetail(tester);
    await pridejStav(tester, misto: 'Stání 4');
    await pridejStav(tester, misto: 'Lakovna');

    expect(zdroj.posledniMisto, 'Lakovna');
    expect(find.textContaining('Lakovna'), findsWidgets);
  });

  testWidgets('fotka místa se nahraje a ukáže u zápisu místa', (tester) async {
    await otevriDetail(tester);

    await pridejStav(tester, misto: 'Stání 4', sFotkou: true);
    // Fotka jde stejnou frontou jako fotky z příjmu.
    await tester.pumpAndSettle();

    final nahrane = zdroj.fotky['ZK-26-0001']!;
    expect(nahrane.single.kategorie, KategorieFotky.umisteni);
    expect(find.byKey(const Key('fotka-mista')), findsOneWidget);
  });

  testWidgets('fotka staršího místa se u nového místa neukáže', (tester) async {
    await otevriDetail(tester);
    await pridejStav(tester, misto: 'Stání 4', sFotkou: true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fotka-mista')), findsOneWidget);

    // Vůz se přesunul, nikdo nefotil - stará fotka by mátla.
    await pridejStav(tester, misto: 'Lakovna');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('fotka-mista')), findsNothing);
    expect(find.byKey(const Key('kde-vuz-stoji')), findsOneWidget);
  });

  /// Okno jen pro místo: stav do průběhu se nepřidá.
  Future<void> zadejMisto(
    WidgetTester tester,
    String tlacitko,
    String misto, {
    bool sFotkou = false,
  }) async {
    await tester.ensureVisible(find.byKey(Key(tlacitko)));
    await tester.tap(find.byKey(Key(tlacitko)));
    await tester.pumpAndSettle();
    expect(find.text('Kde vůz stojí'), findsOneWidget);
    expect(find.text('Vyberte stav'), findsNothing);
    await tester.enterText(find.byKey(const Key('misto-vozu')), misto);
    await tester.pump();
    if (sFotkou) {
      await tester.tap(find.byKey(const Key('vyfotit-misto')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.widgetWithText(FilledButton, 'Uložit'));
    await tester.pumpAndSettle();
  }

  testWidgets('nový detail: Kde stojí zadá jen místo, bez stavu', (
    tester,
  ) async {
    await otevriDetail(tester, novy: true);
    final stavu = (await zdroj.fetchOrder('ZK-26-0001'))!.statusHistory.length;

    await zadejMisto(tester, 'nd-kde-stoji-zmenit', 'Hala B', sFotkou: true);

    expect(zdroj.zadanaMista, ['Hala B']);
    expect(zdroj.posledniMisto, isNull);
    final po = await zdroj.fetchOrder('ZK-26-0001');
    expect(po!.statusHistory, hasLength(stavu));
    expect(find.textContaining('Hala B'), findsWidgets);
    expect(
      zdroj.fotky['ZK-26-0001']!.single.kategorie,
      KategorieFotky.umisteni,
    );
  });

  testWidgets('původní detail: Zadat u Kde stojí zadá jen místo', (
    tester,
  ) async {
    await otevriDetail(tester, bezMista: true);

    await zadejMisto(tester, 'kde-stoji-zadat', 'Stání 7');

    expect(zdroj.zadanaMista, ['Stání 7']);
    expect(zdroj.posledniMisto, isNull);
    expect(find.textContaining('Stání 7'), findsWidgets);
  });

  testWidgets('beze změny místa jde jen zavřít', (tester) async {
    await otevriDetail(tester, novy: true);
    await tester.ensureVisible(find.byKey(const Key('nd-kde-stoji-zmenit')));
    await tester.tap(find.byKey(const Key('nd-kde-stoji-zmenit')));
    await tester.pumpAndSettle();

    final ulozit = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Uložit'),
    );
    expect(ulozit.onPressed, isNull);
  });
}
