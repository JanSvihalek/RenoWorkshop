import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/dimens.dart';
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
          (_, final String chyba) => _Chyba(text: chyba, onZnovu: _nacti),
          (final VideoPlayerController p, _) => _Prehravac(prehravac: p),
          _ => const Center(
            child: CircularProgressIndicator(color: Colors.white),
          ),
        },
      ),
    );
  }
}

class _Prehravac extends StatelessWidget {
  const _Prehravac({required this.prehravac});

  final VideoPlayerController prehravac;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: prehravac,
      builder: (context, stav, _) {
        final hraje = stav.isPlaying;
        final konec =
            !hraje &&
            stav.duration > Duration.zero &&
            stav.position >= stav.duration;

        void prepni() {
          if (hraje) {
            prehravac.pause();
          } else {
            if (konec) prehravac.seekTo(Duration.zero);
            prehravac.play();
          }
        }

        return Column(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: prepni,
                behavior: HitTestBehavior.opaque,
                child: Center(
                  child: AspectRatio(
                    aspectRatio: stav.aspectRatio,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        VideoPlayer(prehravac),
                        if (!hraje)
                          Container(
                            padding: const EdgeInsets.all(Insets.base),
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              konec
                                  ? Icons.replay_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 48,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Insets.base,
                Insets.sm,
                Insets.xl,
                Insets.base,
              ),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('pruvodce-prehrat'),
                    onPressed: prepni,
                    color: Colors.white,
                    icon: Icon(
                      hraje ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    ),
                  ),
                  Expanded(
                    child: VideoProgressIndicator(
                      prehravac,
                      allowScrubbing: true,
                      padding: const EdgeInsets.symmetric(
                        vertical: Insets.base,
                      ),
                      colors: const VideoProgressColors(
                        playedColor: AppColors.accent,
                        bufferedColor: Colors.white24,
                        backgroundColor: Colors.white12,
                      ),
                    ),
                  ),
                  const SizedBox(width: Insets.base),
                  Text(
                    '${_cas(stav.position)} / ${_cas(stav.duration)}',
                    style: AppTextStyles.monoLabel.copyWith(
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  static String _cas(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}

class _Chyba extends StatelessWidget {
  const _Chyba({required this.text, required this.onZnovu});

  final String text;
  final VoidCallback onZnovu;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Insets.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppTextStyles.cardBody.copyWith(color: Colors.white),
            ),
            const SizedBox(height: Insets.lg),
            OutlinedButton(
              onPressed: onZnovu,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white38),
              ),
              child: const Text('Zkusit znovu'),
            ),
          ],
        ),
      ),
    );
  }
}
