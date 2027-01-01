import 'package:camera/camera.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/core/theme/app_theme.dart';
import 'package:renoworkshop/src/core/widgets/ovladani_fotoaparatu.dart';
import 'package:renoworkshop/src/features/fotodokumentace/domain/entities/fotka.dart';
import 'package:renoworkshop/src/features/fotodokumentace/presentation/screens/seriove_foceni_screen.dart';
import 'package:renoworkshop/src/features/orders/presentation/controllers/orders_providers.dart';
import 'package:renoworkshop/src/features/orders/presentation/screens/skener_screen.dart';

import '../helpers/fake_service_order_data_source.dart';
import '../helpers/falesna_kamera.dart';

void main() {
  late CameraPlatform puvodni;
  late FalesnaKamera kamera;

  setUp(() {
    puvodni = CameraPlatform.instance;
    kamera = FalesnaKamera();
    CameraPlatform.instance = kamera;
  });
  tearDown(() {
    CameraPlatform.instance = puvodni;
    kamera.uklid();
  });

  Future<void> otevri(WidgetTester tester, Widget obrazovka) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serviceOrderDataSourceProvider.overrideWithValue(
            FakeServiceOrderDataSource([buildOrderDto(id: 'ZK-1')]),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: obrazovka),
      ),
    );
    // Start kamery je řada asynchronních kroků - pár snímků, ne
    // pumpAndSettle (náhled se překresluje pořád).
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('focení u příjmu se spustí i na zařízení bez blesku', (
    tester,
  ) async {
    await otevri(
      tester,
      const SerioveFoceniScreen(
        orderId: 'ZK-1',
        kategorie: KategorieFotky.exterier,
      ),
    );

    expect(find.byType(CameraPreview), findsOneWidget);
    expect(find.textContaining('nepodařilo spustit'), findsNothing);
  });

  testWidgets('skener se spustí i na zařízení s pevným ostřením', (
    tester,
  ) async {
    await otevri(tester, SkenerScreen(onNalezeno: (_) {}, onBack: () {}));

    expect(find.byType(CameraPreview), findsOneWidget);
    expect(find.textContaining('nepodařilo spustit'), findsNothing);
  });

  testWidgets('skener má ovládání stejné a na stejném místě jako focení', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    kamera.maBlesk = true;
    List<Rect> ovladani(String svetlo) => [
      for (final co in [
        find.byType(SpoustFotoaparatu),
        find.widgetWithIcon(IconButton, Icons.close_rounded),
        find.byTooltip(svetlo),
      ])
        tester.getRect(co),
    ];

    await otevri(
      tester,
      const SerioveFoceniScreen(
        orderId: 'ZK-1',
        kategorie: KategorieFotky.exterier,
      ),
    );
    final foceni = ovladani('Blesk vypnutý');
    await tester.pumpWidget(const SizedBox());
    await otevri(
      tester,
      SkenerScreen(onNalezeno: (_) {}, onBack: () {}, onRucne: () {}),
    );
    expect(ovladani('Přisvítit'), foceni);
    expect(tester.takeException(), isNull);
    final rucne = tester.getRect(find.byKey(const Key('skener-rucne')));
    expect(rucne.overlaps(foceni.first), isFalse);
    expect(rucne.right, lessThanOrEqualTo(390));

    await tester.tap(find.byTooltip('Přisvítit'));
    await tester.pumpAndSettle();
    expect(kamera.blesk, FlashMode.torch);
  });

  testWidgets('kamera, která se nespustí, se zavře a technik vidí proč', (
    tester,
  ) async {
    kamera.startSelze = true;
    await otevri(
      tester,
      const SerioveFoceniScreen(
        orderId: 'ZK-1',
        kategorie: KategorieFotky.exterier,
      ),
    );

    expect(
      find.text('Fotoaparát se nepodařilo spustit (CameraAccess).'),
      findsOneWidget,
    );
    expect(kamera.zavreno, 1);
  });
}
