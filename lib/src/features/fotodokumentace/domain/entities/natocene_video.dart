import 'package:flutter/foundation.dart';

/// Nejdelší video. Po uplynutí se natáčení ukončí samo a video zůstane.
/// Delší by se po dílenské wi-fi nahrávalo věčnost a služba má strop
/// 150 MB (`MAX_VELIKOST_VIDEA`).
const nejdelsiVideo = Duration(minutes: 2);

/// Bitů za vteřinu. Na 720p obchůzku vozu stačí, dvě minuty mají kolem
/// 60 MB.
const datovyTokVidea = 4000000;

/// Video natočené v aplikaci, které ještě není na serveru. Do paměti se
/// celé nikdy nenačítá, pracuje se jen se souborem.
@immutable
class NatoceneVideo {
  const NatoceneVideo({
    required this.cesta,
    required this.delka,
    required this.velikost,
    this.prevest = false,
  });

  final String cesta;
  final Duration delka;
  final int velikost;

  /// Není v H.264 (iPhone umí natočit HEVC), před nahráním se převede -
  /// jinak by ho Edge a Chrome na počítači nepřehrály.
  final bool prevest;

  NatoceneVideo naCeste(String cesta) => NatoceneVideo(
    cesta: cesta,
    delka: delka,
    velikost: velikost,
    prevest: prevest,
  );
}
