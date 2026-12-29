import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/dimens.dart';

/// Video ze souboru nebo ze serveru: načtení, přehrání a chyba s možností
/// zkusit to znovu. Na tmavém podkladu, přes celé místo, které dostane.
class PrehravacVidea extends StatefulWidget {
  const PrehravacVidea({super.key, required this.zdroj, this.aktivni = true});

  /// Adresa videa (`file:` nebo `http:`). Bere se až před přehráním - odkaz
  /// ze služby platí jen chvíli.
  final Future<Uri> Function() zdroj;

  /// Při listování je připravená i vedlejší stránka; hraje jen ta, která
  /// je vidět.
  final bool aktivni;

  @override
  State<PrehravacVidea> createState() => _PrehravacVideaState();
}

class _PrehravacVideaState extends State<PrehravacVidea> {
  VideoPlayerController? _prehravac;
  bool _nacita = false;
  bool _chyba = false;

  @override
  void initState() {
    super.initState();
    if (widget.aktivni) unawaited(_nacti());
  }

  @override
  void didUpdateWidget(PrehravacVidea stary) {
    super.didUpdateWidget(stary);
    if (stary.aktivni == widget.aktivni) return;
    if (!widget.aktivni) {
      unawaited(_prehravac?.pause());
    } else if (_prehravac == null && !_chyba) {
      unawaited(_nacti());
    }
  }

  @override
  void dispose() {
    _zahod();
    super.dispose();
  }

  void _zahod() {
    _prehravac?.removeListener(_hlidejChybu);
    unawaited(_prehravac?.dispose());
    _prehravac = null;
  }

  Future<void> _nacti() async {
    if (_nacita) return;
    _nacita = true;
    if (_chyba) setState(() => _chyba = false);
    VideoPlayerController? prehravac;
    try {
      final adresa = await widget.zdroj();
      if (!mounted) return;
      prehravac = adresa.isScheme('file')
          ? VideoPlayerController.file(File.fromUri(adresa))
          : VideoPlayerController.networkUrl(adresa);
      await prehravac.initialize();
      if (!mounted) {
        await prehravac.dispose();
        return;
      }
      prehravac.addListener(_hlidejChybu);
      setState(() => _prehravac = prehravac);
      if (widget.aktivni) await prehravac.play();
    } catch (_) {
      if (_prehravac == null) unawaited(prehravac?.dispose());
      if (mounted) setState(() => _chyba = true);
    } finally {
      _nacita = false;
    }
  }

  /// Výpadek sítě nebo prošlý odkaz uprostřed přehrávání.
  void _hlidejChybu() {
    if (!(_prehravac?.value.hasError ?? false) || !mounted) return;
    setState(() {
      _zahod();
      _chyba = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_chyba) {
      return ChybaVidea(
        text: 'Video se nepodařilo přehrát.',
        onZnovu: () => unawaited(_nacti()),
      );
    }
    final prehravac = _prehravac;
    return prehravac == null
        ? const Center(child: CircularProgressIndicator(color: Colors.white))
        : OvladaniVidea(prehravac: prehravac);
  }
}

/// Obraz videa s tlačítkem, posuvníkem a časem.
class OvladaniVidea extends StatelessWidget {
  const OvladaniVidea({super.key, required this.prehravac});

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
                excludeFromSemantics: true,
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
                    key: const Key('video-prehrat'),
                    tooltip: hraje ? 'Pozastavit' : 'Přehrát',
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
                    '${casVidea(stav.position)} / ${casVidea(stav.duration)}',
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
}

/// „0:45", „2:00".
String casVidea(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

class ChybaVidea extends StatelessWidget {
  const ChybaVidea({super.key, required this.text, required this.onZnovu});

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
