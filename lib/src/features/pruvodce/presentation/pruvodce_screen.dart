import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../../../core/widgets/prehravac_videa.dart';
import '../../orders/domain/repositories/service_order_repository.dart';
import '../data/pruvodce_data_source.dart';

/// Otevře průvodce aplikací přes celou obrazovku.
Future<void> ukazPruvodce(BuildContext context, PruvodceDataSource zdroj) {
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PruvodceScreen(zdroj: zdroj),
    ),
  );
}

/// Průvodce aplikací - krátké video ze služby. Stáhne se celé do dočasné
/// složky a pak se přehraje: minuta videa má pár MB a přehrávač pak
/// nepotřebuje token ani posílání po kouscích (iPhone ho chce u streamu).
/// Stejné video ukazuje web (Nastavení › O aplikaci).
class PruvodceScreen extends StatefulWidget {
  const PruvodceScreen({super.key, required this.zdroj});

  final PruvodceDataSource zdroj;

  @override
  State<PruvodceScreen> createState() => _PruvodceScreenState();
}

class _PruvodceScreenState extends State<PruvodceScreen> {
  VideoPlayerController? _prehravac;
  String? _chyba;

  @override
  void initState() {
    super.initState();
    _nacti();
  }

  Future<void> _nacti() async {
    setState(() => _chyba = null);
    try {
      final data = await widget.zdroj.stahniPruvodce();
      final slozka = await getTemporaryDirectory();
      // Pokaždé znovu - video se na serveru může vyměnit.
      final soubor = File('${slozka.path}/pruvodce.mp4');
      await soubor.writeAsBytes(data, flush: true);

      final prehravac = VideoPlayerController.file(soubor);
      await prehravac.initialize();
      if (!mounted) {
        await prehravac.dispose();
        return;
      }
      setState(() => _prehravac = prehravac);
      await prehravac.play();
    } on ServiceOrderException catch (chyba) {
      if (mounted) setState(() => _chyba = chyba.message);
    } catch (_) {
      if (mounted) setState(() => _chyba = 'Video se nepodařilo přehrát.');
    }
  }

  @override
  void dispose() {
    _prehravac?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prehravac = _prehravac;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Průvodce aplikací'),
        leading: IconButton(
          key: const Key('zavrit-pruvodce'),
          icon: const Icon(Icons.close_rounded),
          tooltip: 'Zavřít',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: switch ((prehravac, _chyba)) {
          (_, final String chyba) => ChybaVidea(text: chyba, onZnovu: _nacti),
          (final VideoPlayerController p, _) => OvladaniVidea(prehravac: p),
          _ => const Center(
            child: CircularProgressIndicator(color: Colors.white),
          ),
        },
      ),
    );
  }
}
