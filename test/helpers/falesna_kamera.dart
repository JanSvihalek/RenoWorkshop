import 'dart:async';
import 'dart:io';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// Kamera jako na tabletu bez blesku a s pevným ostřením: spustí se, ale
/// blesk ani ostření nastavit nejde. Na takovém tabletu focení u příjmu
/// padalo s „setFlashModeFailed".
class FalesnaKamera extends CameraPlatform with MockPlatformInterfaceMixin {
  final _inicializovano = StreamController<CameraInitializedEvent>.broadcast();

  /// Rozměr náhledu, jak ho hlásí snímač - na šířku.
  Size nahled = const Size(1280, 720);

  /// Start kamery selže - třeba ji drží jiná aplikace.
  bool startSelze = false;

  /// Kód, se kterým start selže.
  String kodChyby = 'CameraAccess';
  int zavreno = 0;

  /// Telefon s bleskem: setFlashMode projde a pamatuje si režim.
  bool maBlesk = false;
  FlashMode? blesk;

  /// Nejvyšší zoom a všechno, co se nastavilo.
  double zoomDo = 10;
  final List<double> zoomy = [];

  @override
  Future<double> getMaxZoomLevel(int cameraId) async => zoomDo;

  @override
  Future<void> setZoomLevel(int cameraId, double zoom) async => zoomy.add(zoom);

  /// S čím se fotoaparát naposledy spustil.
  MediaSettings? nastaveni;

  /// Natočené video, které vrátí ukončení; `null` = zařízení ho nedopsalo.
  List<int>? video;
  bool nataci = false;
  int pocetNataceni = 0;

  @override
  Future<void> startVideoCapturing(VideoCaptureOptions options) async {
    nataci = true;
    pocetNataceni++;
  }

  @override
  Future<XFile> stopVideoRecording(int cameraId) async {
    nataci = false;
    final data = video;
    if (data == null) throw PlatformException(code: 'IOError');
    final soubor = File(
      '${Directory.systemTemp.path}/renoworkshop-test-${identityHashCode(this)}-$pocetNataceni.mp4',
    )..writeAsBytesSync(data);
    snimky.add(soubor);
    return XFile(soubor.path);
  }

  /// Soubory, které „fotoaparát" vyrobil - test je uklidí.
  final List<File> snimky = [];

  @override
  Future<List<CameraDescription>> availableCameras() async => const [
    CameraDescription(
      name: 'zadni',
      lensDirection: CameraLensDirection.back,
      sensorOrientation: 90,
    ),
  ];

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();

  @override
  Future<int> createCameraWithSettings(
    CameraDescription cameraDescription,
    MediaSettings mediaSettings,
  ) async {
    nastaveni = mediaSettings;
    return 1;
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      _inicializovano.stream;

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) => _chyby.stream;

  /// Otevřený a tichý - kamera na první chybu čeká, prázdný stream by
  /// skončil výjimkou.
  final _chyby = StreamController<CameraErrorEvent>.broadcast();

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async {
    if (startSelze) {
      throw PlatformException(code: kodChyby, message: 'Obsazeno');
    }
    _inicializovano.add(
      CameraInitializedEvent(
        1,
        nahled.width,
        nahled.height,
        ExposureMode.auto,
        false,
        FocusMode.auto,
        false,
      ),
    );
  }

  @override
  Future<void> setFlashMode(int cameraId, FlashMode mode) async {
    if (!maBlesk) {
      throw PlatformException(
        code: 'setFlashModeFailed',
        message: 'Bez blesku',
      );
    }
    blesk = mode;
  }

  @override
  Future<XFile> takePicture(int cameraId) async {
    final soubor = File(
      '${Directory.systemTemp.path}/renoworkshop-test-${identityHashCode(this)}-${snimky.length}.jpg',
    )..writeAsBytesSync(img.encodeJpg(img.Image(width: 8, height: 8)));
    snimky.add(soubor);
    return XFile(soubor.path);
  }

  @override
  Future<void> setFocusMode(int cameraId, FocusMode mode) async =>
      throw PlatformException(code: 'setFocusModeFailed', message: 'Pevné');

  @override
  Widget buildPreview(int cameraId) => const ColoredBox(color: Colors.black);

  @override
  Future<void> dispose(int cameraId) async => zavreno++;

  /// Uklidí soubory, které „fotoaparát" vyrobil.
  void uklid() {
    for (final soubor in snimky) {
      try {
        if (soubor.existsSync()) soubor.deleteSync();
      } on FileSystemException {
        // Windows drží soubor otevřený déle - úklid dočasného souboru
        // není důvod shodit test.
      }
    }
  }
}
