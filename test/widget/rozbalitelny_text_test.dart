import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/core/widgets/rozbalitelny_text.dart';

void main() {
  Future<void> ukaz(WidgetTester tester, String text) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(width: 300, child: RozbalitelnyText(text)),
        ),
      ),
    ),
  );

  testWidgets('krátký text celý, bez odkazu', (tester) async {
    await ukaz(tester, 'Seřídit geometrii');
    expect(find.widgetWithText(SelectableText, 'Seřídit geometrii'), findsOne);
    expect(find.text('Zobrazit celé'), findsNothing);
  });

  testWidgets('dlouhý text sbalený na 4 řádky, rozbalí se a zase sbalí', (
    tester,
  ) async {
    final dlouhy = List.filled(20, 'Vyměnit, lakovat do barvy.').join('\n');
    await ukaz(tester, dlouhy);

    final sbaleny = tester.widget<Text>(find.text(dlouhy));
    expect(sbaleny.maxLines, radkySbalenehoTextu);
    expect(sbaleny.overflow, TextOverflow.ellipsis);

    await tester.tap(find.text('Zobrazit celé'));
    await tester.pump();
    expect(find.widgetWithText(SelectableText, dlouhy), findsOne);

    await tester.ensureVisible(find.text('Sbalit'));
    await tester.tap(find.text('Sbalit'));
    await tester.pump();
    expect(find.text('Zobrazit celé'), findsOne);
  });
}
