import 'dart:typed_data';

/// Průvodce aplikací - video leží na službě (`GET /guide/video`), ať jde
/// vyměnit bez nové verze appky. Ukázková data ho nemají.
abstract interface class PruvodceDataSource {
  /// Celé video (MP4). Chyba, když na serveru zatím není.
  Future<Uint8List> stahniPruvodce();
}
