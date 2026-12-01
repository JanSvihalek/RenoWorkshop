import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/features/orders/presentation/novy_detail/animace_osy.dart';
import 'package:renoworkshop/src/features/plan/presentation/osa_prubehu.dart';

/// Animace osy průběhu v novém detailu - jen při změně, s omezením pohybu
/// vůbec.
void main() {
  Widget obal(Widget dite, {bool bezAnimaci = false}) => MediaQuery(
    data: MediaQueryData(disableAnimations: bezAnimaci),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: SizedBox(width: 100, height: 40, child: dite)),
    ),
  );

  double meritkoBodu(WidgetTester tester) => tester
      .widget<ScaleTransition>(
        find.descendant(
          of: find.byType(AnimovanyBod),
          matching: find.byType(ScaleTransition),
        ),
      )
      .scale
      .value;

  double delkaCary(WidgetTester tester) => tester
      .widget<Transform>(
        find.descendant(
          of: find.byType(CaraOsy),
          matching: find.byType(Transform),
        ),
      )
      .transform
      .entry(0, 0);

  Widget bod(Object stav, {bool poskocit = true}) => AnimovanyBod(
    stav: stav,
    poskocit: poskocit,
    child: const SizedBox(width: 18, height: 18),
  );

  testWidgets('bod poskočí jen při změně na hotovo', (tester) async {
    await tester.pumpWidget(obal(bod('probiha')));
    // Při otevření se nic nehýbe.
    expect(meritkoBodu(tester), 1);

    await tester.pumpWidget(obal(bod('hotovo')));
    expect(meritkoBodu(tester), closeTo(0.3, 0.01));
    await tester.pump(const Duration(milliseconds: 270));
    expect(meritkoBodu(tester), closeTo(1.2, 0.01));
    await tester.pumpAndSettle();
    expect(meritkoBodu(tester), 1);

    // Na čekající se neposkakuje.
    await tester.pumpWidget(obal(bod('ceka', poskocit: false)));
    expect(meritkoBodu(tester), 1);
  });

  testWidgets('spojnice se po zmodrání protáhne', (tester) async {
    await tester.pumpWidget(
      obal(const CaraOsy(smer: Axis.horizontal, modra: true)),
    );
    expect(delkaCary(tester), 1);

    await tester.pumpWidget(
      obal(const CaraOsy(smer: Axis.horizontal, modra: false)),
    );
    expect(find.byType(Transform), findsNothing);
    await tester.pumpWidget(
      obal(const CaraOsy(smer: Axis.horizontal, modra: true)),
    );
    expect(delkaCary(tester), 0);
    await tester.pump(const Duration(milliseconds: 250));
    expect(delkaCary(tester), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(delkaCary(tester), 1);
  });

  testWidgets('s omezením pohybu bez animace', (tester) async {
    await tester.pumpWidget(obal(bod('probiha'), bezAnimaci: true));
    await tester.pumpWidget(obal(bod('hotovo'), bezAnimaci: true));
    expect(meritkoBodu(tester), 1);

    await tester.pumpWidget(
      obal(const CaraOsy(smer: Axis.vertical, modra: false), bezAnimaci: true),
    );
    await tester.pumpWidget(
      obal(const CaraOsy(smer: Axis.vertical, modra: true), bezAnimaci: true),
    );
    expect(
      tester
          .widget<Transform>(
            find.descendant(
              of: find.byType(CaraOsy),
              matching: find.byType(Transform),
            ),
          )
          .transform
          .entry(1, 1),
      1,
    );
  });

  testWidgets('probíhající bod pulzuje, s omezením pohybu ne', (tester) async {
    pulzovaniOsy = true;
    addTearDown(() => pulzovaniOsy = false);
    const pulz = PulzBodu(
      barva: Colors.blue,
      child: SizedBox(width: 18, height: 18),
    );
    await tester.pumpWidget(obal(pulz));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('nd-pulz')), findsOneWidget);

    await tester.pumpWidget(obal(pulz, bezAnimaci: true));
    await tester.pump();
    expect(find.byKey(const Key('nd-pulz')), findsNothing);
  });
}
