import 'package:flutter_test/flutter_test.dart';
import 'package:renoworkshop/src/core/zarizeni/klic_zarizeni.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('klíč vznikne jednou a zůstává', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final prvni = await klicZarizeni(prefs);
    expect(prvni, matches(r'^[0-9a-f]{64}$'));
    expect(await klicZarizeni(prefs), prvni);
    // Poškozený se nahradí.
    await prefs.setString(klicZarizeniVUlozisti, 'x');
    expect(await klicZarizeni(prefs), isNot(anyOf('x', prvni)));
  });

  test('popis projde kontrolou služby', () {
    String popis(String system, String verze, {bool tablet = false}) =>
        popisZarizeniProSluzbu(system: system, verze: verze, tablet: tablet);
    expect(
      popis('ios', 'Version 18.1 (Build 22B83)', tablet: true),
      'iPad, iOS 18.1',
    );
    expect(popis('ios', 'Version 18.1.1 (Build 1)'), 'iPhone, iOS 18.1.1');
    expect(popis('android', 'UP1A.231005'), 'Telefon Android, UP1A.231005');
    expect(popis('windows', '"Windows 10 Pro" ž${'9' * 200}').length, 100);
    expect(popis('windows', '"žluťoučký"'), matches(r'^[\w.+(),;:/ -]+$'));
  });
}
