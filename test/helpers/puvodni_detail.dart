import 'package:renoworkshop/src/features/settings/data/nastaveni_uloziste.dart';
import 'package:renoworkshop/src/features/settings/domain/entities/nastaveni.dart';
import 'package:renoworkshop/src/features/settings/presentation/controllers/nastaveni_controller.dart';

/// Testy původního detailu zakázky - výchozí je od 4. 12. 2026 nový.
/// S původním detailem (fáze 3) zmizí i tohle.
final puvodniDetail = nastaveniUlozisteProvider.overrideWithValue(
  PametoveNastaveni(const Nastaveni(novyDetail: false)),
);
