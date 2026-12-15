import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:renoworkshop/src/app/app.dart';
import 'package:renoworkshop/src/core/chyby/zobrazeni_chyby.dart';
import 'package:renoworkshop/src/core/theme/app_theme.dart';
import 'package:renoworkshop/src/features/auth/data/placeholder_auth_repository.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/auth_controller.dart';
import 'package:renoworkshop/src/features/auth/presentation/controllers/stav_serveru.dart';
import 'package:renoworkshop/src/features/orders/data/dtos/service_order_dto.dart';
import 'package:renoworkshop/src/features/orders/domain/repositories/service_order_repository.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/orders/presentation/screens/order_detail_screen.dart';
import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

import '../helpers/fake_service_order_data_source.dart';
import '../helpers/puvodni_detail.dart';

const _zastarala = ServiceOrderException(
  'ZASTARALÁ VERZE APLIKACE',
  kod: 'app_outdated',
  zobrazeni: ZobrazeniChyby(
    ton: TonChyby.danger,
    ikona: 'update',
    nadpis: 'Zastaralá verze aplikace',
    text: 'Tato verze aplikace už nefunguje.\n**Aktualizujte aplikaci.**',
  ),
);

const _mimoNabidku = ServiceOrderException(
  'STAV NEBYL ULOŽEN',
  kod: 'status_not_offered',
  zobrazeni: ZobrazeniChyby(
    ton: TonChyby.warning,
    ikona: 'warning',
    nadpis: 'Stav nebyl uložen',
    text: 'Tento stav pořadač zakázky nenabízí.\n**Vyberte stav znovu.**',
  ),
);

/// Seznam zakázek, který služba odmítne (zastaralá verze).
class _ZastaralySeznam extends FakeServiceOrderDataSource {
  _ZastaralySeznam(super.orders);

  @override
  Future<List<ServiceOrderDto>> fetchOrders() async => throw _zastarala;
}

/// Zápis stavu, který služba odmítne s danou chybou.
class _OdmitnutyStav extends FakeServiceOrderDataSource {
  _OdmitnutyStav(super.orders, this.chyba);

  final ServiceOrderException chyba;

  @override
  Future<ServiceOrderDto?> pridejStav(
    String orderId, {
    String? kod,
    String? nazev,
    String? poznamka,
    String? misto,
    String? zavadaId,
    String? ukonId,
  }) async => throw chyba;
}

/// Formátovaná hláška ze služby: ikona v barvě tónu, nadpis, tučná část
/// (15. 12. 2026). Bez ní zůstává obyčejná hláška.
void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  testWidgets('zastaralá verze: seznam zakázek ukáže formátovanou hlášku', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            PlaceholderAuthRepository(
              ssoDelay: Duration.zero,
              biometricDelay: Duration.zero,
            ),
          ),
          serviceOrderDataSourceProvider.overrideWithValue(
            _ZastaralySeznam([buildOrderDto(id: 'ZK-26-0001')]),
          ),
          nastaveniUlozisteProvider.overrideWithValue(PametoveNastaveni()),
          pouzivaApiProvider.overrideWithValue(true),
          verzeAplikaceProvider.overrideWith((ref) async => '2.12.19 (440)'),
        ],
        child: const RenoWorkshopApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přihlásit se přes Microsoft'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('hlaska-chyby')), findsOneWidget);
    expect(find.text('Zastaralá verze aplikace'), findsOneWidget);
    expect(find.byIcon(Icons.system_update_alt_rounded), findsOneWidget);
    // Obecný nadpis a předpona třídy chyby se neukazují.
    expect(find.text('Zakázky se nepodařilo načíst'), findsNothing);
    expect(find.textContaining('ServiceOrderException'), findsNothing);
    // Tučná část je v textu.
    final text = tester.widget<Text>(
      find
          .descendant(
            of: find.byKey(const Key('hlaska-chyby')),
            matching: find.byType(Text),
          )
          .last,
    );
    final tucne = (text.textSpan! as TextSpan).children!
        .cast<TextSpan>()
        .where((c) => c.style?.fontWeight == FontWeight.w700)
        .map((c) => c.text);
    expect(tucne, ['Aktualizujte aplikaci.']);
  });

  Future<void> pridejStav(
    WidgetTester tester,
    ServiceOrderException chyba,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          puvodniDetail,
          serviceOrderDataSourceProvider.overrideWithValue(
            _OdmitnutyStav([buildOrderDto(id: 'ZK-26-0001')], chyba),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: OrderDetailScreen(orderId: 'ZK-26-0001', onBack: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('pridat-stav')));
    await tester.tap(find.byKey(const Key('pridat-stav')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vyberte stav'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lakovna').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Přidat'));
    await tester.pumpAndSettle();
  }

  testWidgets('nepovedený zápis s formátovanou hláškou ukáže okno s OK', (
    tester,
  ) async {
    await pridejStav(tester, _mimoNabidku);

    expect(find.byKey(const Key('okno-hlasky-chyby')), findsOneWidget);
    expect(find.text('Stav nebyl uložen'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    // Text převezme písmo okna - ne nouzové (48 px, červené), když by se
    // styl bral zvenčí okna.
    final text = tester.widget<RichText>(
      find.byWidgetPredicate(
        (w) =>
            w is RichText &&
            w.text.toPlainText().contains('Vyberte stav znovu.'),
      ),
    );
    expect(text.text.style?.fontSize, lessThan(24));

    await tester.tap(find.byKey(const Key('okno-hlasky-chyby-ok')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('okno-hlasky-chyby')), findsNothing);
  });

  testWidgets('obyčejná chyba zápisu zůstává lištou dole, bez předpony', (
    tester,
  ) async {
    await pridejStav(
      tester,
      const ServiceOrderException('Server teď neodpovídá.'),
    );

    expect(find.byKey(const Key('okno-hlasky-chyby')), findsNothing);
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('Server teď neodpovídá.'),
      ),
      findsOneWidget,
    );
  });
}
