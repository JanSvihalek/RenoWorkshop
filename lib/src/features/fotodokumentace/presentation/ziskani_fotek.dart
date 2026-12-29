import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/soubory/docasne_soubory.dart';
import 'controllers/fotky_providers.dart';
import 'screens/seriove_foceni_screen.dart';

/// Odkud se berou fotky do fotodokumentace - galerie telefonu a sériové
/// focení. Vlastní rozhraní, ať testy nepotřebují fotoaparát ani galerii.
abstract interface class ZiskaniFotek {
  /// Vybrané fotky z galerie; prázdný seznam, když uživatel nic nevybral.
  Future<List<Uint8List>> zGalerie(BuildContext context);

  /// Jedna fotka z fotoaparátu, nebo `null`, když uživatel focení zrušil.
  /// Pro místo vozu u dílenského stavu - sériové focení by tam bylo moc.
  Future<Uint8List?> jednaFotka(BuildContext context);

  /// Sériové focení, skončí zavřením fotoaparátu. Každá pořízená fotka jde
  /// hned do [onFotka], ať o ni technik nepřijde; [vyfocene] jsou fotky
  /// z tohoto focení a [onZahodit] zahodí tu, která se nepovedla.
  Future<void> foceni(
    BuildContext context, {
    required String nadpis,
    required void Function(Uint8List fotka) onFotka,
    required ProviderListenable<List<NahravanaFotka>> vyfocene,
    required void Function(String klic) onZahodit,
  });
}

final ziskaniFotekProvider = Provider<ZiskaniFotek>((ref) => _ZiskaniFotek());

class _ZiskaniFotek implements ZiskaniFotek {
  final ImagePicker _picker = ImagePicker();

  /// Obsah fotky; dočasnou kopii od pluginu po přečtení smaže.
  Future<Uint8List> _precti(XFile soubor) async {
    final data = await soubor.readAsBytes();
    unawaited(smazSnimek(soubor.path));
    return data;
  }

  @override
  Future<List<Uint8List>> zGalerie(BuildContext context) async {
    try {
      // Rozměry a kvalita už tady: na iOS tím galerie převede HEIC na JPEG
      // a nepřenáší se plné rozlišení. Konečnou úpravu stejně dělá
      // pripravFotku.
      final soubory = await _picker.pickMultiImage(
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 90,
      );
      return [for (final soubor in soubory) await _precti(soubor)];
    } on PlatformException catch (chyba) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              chyba.code == 'photo_access_denied'
                  ? 'Aplikace nemá přístup ke galerii. Povolte ho v nastavení.'
                  : 'Galerii se nepodařilo otevřít.',
            ),
          ),
        );
      }
      return const [];
    }
  }

  @override
  Future<Uint8List?> jednaFotka(BuildContext context) async {
    try {
      final snimek = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 90,
      );
      return snimek == null ? null : await _precti(snimek);
    } on PlatformException catch (chyba) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              chyba.code == 'camera_access_denied'
                  ? 'Aplikace nemá přístup k fotoaparátu. Povolte ho '
                        'v nastavení.'
                  : 'Fotoaparát se nepodařilo otevřít.',
            ),
          ),
        );
      }
      return null;
    }
  }

  @override
  Future<void> foceni(
    BuildContext context, {
    required String nadpis,
    required void Function(Uint8List fotka) onFotka,
    required ProviderListenable<List<NahravanaFotka>> vyfocene,
    required void Function(String klic) onZahodit,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => SerioveFoceniScreen(
          nadpis: nadpis,
          onFotka: onFotka,
          vyfocene: vyfocene,
          onZahodit: onZahodit,
        ),
      ),
    );
  }
}
