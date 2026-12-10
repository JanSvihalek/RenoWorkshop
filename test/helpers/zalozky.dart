import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Přepne sekci v detailu zakázky: `zavady`, `prijem`, `dokumenty`,
/// `material`, nebo `ulozenky` (menu vlevo, na úzkém displeji nahoře).
///
/// Na nízkém telefonu může být menu pod vysokou hlavičkou - tělo se postaví
/// až po odrolování, proto se nejdřív roluje.
Future<void> naSekci(WidgetTester tester, String sekce) async {
  final polozka = find.byKey(Key('sekce-$sekce'));
  final rolovani = find.byType(NestedScrollView);
  for (
    var i = 0;
    i < 5 && polozka.evaluate().isEmpty && rolovani.evaluate().isNotEmpty;
    i++
  ) {
    await tester.drag(rolovani.first, const Offset(0, -200));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(polozka);
  await tester.pumpAndSettle();
  await tester.tap(polozka);
  await tester.pumpAndSettle();
}
