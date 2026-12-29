import 'biometrie.dart';
import 'entities/auth_state.dart';
import 'entities/employee.dart';

/// Co dělá tlačítko na přihlašovací obrazovce.
enum AkcePrihlaseni { biometrie, microsoft, zopakovat }

class TlacitkoPrihlaseni {
  const TlacitkoPrihlaseni(this.akce, this.popisek, this.metoda);

  final AkcePrihlaseni akce;
  final String popisek;

  /// Čím se přihlašuje - u [AkcePrihlaseni.zopakovat] poslední pokus.
  final SignInMethod metoda;
}

class TextUpozorneni {
  const TextUpozorneni(this.nadpis, this.text, {this.bezSite = false});

  final String nadpis;
  final String text;

  /// Ikona přeškrtnuté wi-fi místo vykřičníku.
  final bool bezSite;
}

/// Co je právě na přihlašovací obrazovce. Bez widgetů, ať jde testovat.
class PohledPrihlaseni {
  const PohledPrihlaseni({
    required this.hlavni,
    this.ucet,
    this.vedlejsi,
    this.upozorneni,
    this.biometrie,
  });

  static const firemniUcet = 'Použijte svůj firemní účet.';

  /// Účet, který jde odemknout. `null` = první přihlášení, bez jména.
  final Employee? ucet;

  /// Jediné plné tlačítko.
  final TlacitkoPrihlaseni hlavni;
  final TlacitkoPrihlaseni? vedlejsi;
  final TextUpozorneni? upozorneni;

  /// Co je na zařízení nastavené.
  final DruhBiometrie? biometrie;

  /// Ikona u biometrie: obličej v rámečku, jinak otisk prstu.
  bool get biometrieObliceje => biometrie?.obliceje ?? false;

  bool get bezSluzby => upozorneni?.bezSite ?? false;

  /// Věty pod tlačítky. S upozorněním nejsou, radí už ono.
  List<String> get napoveda {
    if (upozorneni != null) return const [];
    return switch (ucet) {
      final ucet? => [
        'Nejste ${ucet.displayName}?',
        'Přihlaste se svým účtem přes Microsoft.',
      ],
      null => [firemniUcet, ?biometrie?.priste],
    };
  }

  static const _microsoft = TlacitkoPrihlaseni(
    AkcePrihlaseni.microsoft,
    'Přihlásit se přes Microsoft',
    SignInMethod.microsoftSso,
  );

  /// [ucet] je přihlášení uložené v zařízení, [biometrie] co je na něm
  /// nastavené.
  factory PohledPrihlaseni.sestav({
    required Employee? ucet,
    required DruhBiometrie? biometrie,
    required UpozorneniPrihlaseni? upozorneni,
    required bool naTabletu,
  }) {
    final znamy = biometrie == null ? null : ucet;
    final text = _text(upozorneni, biometrie, naTabletu: naTabletu);

    if (upozorneni?.druh == DruhUpozorneni.nedostupna) {
      return PohledPrihlaseni(
        ucet: znamy,
        hlavni: TlacitkoPrihlaseni(
          AkcePrihlaseni.zopakovat,
          'Zkusit znovu',
          upozorneni!.pokus ?? SignInMethod.microsoftSso,
        ),
        upozorneni: text,
      );
    }
    if (znamy == null || biometrie == null) {
      return PohledPrihlaseni(
        hlavni: _microsoft,
        upozorneni: text,
        biometrie: biometrie,
      );
    }
    if (upozorneni?.druh == DruhUpozorneni.biometrieZablokovana) {
      return PohledPrihlaseni(
        ucet: znamy,
        biometrie: biometrie,
        hlavni: _microsoft,
        upozorneni: text,
      );
    }
    return PohledPrihlaseni(
      ucet: znamy,
      biometrie: biometrie,
      hlavni: TlacitkoPrihlaseni(
        AkcePrihlaseni.biometrie,
        upozorneni?.druh == DruhUpozorneni.biometrieNeuspela
            ? biometrie.znovu
            : biometrie.odemknout,
        SignInMethod.biometric,
      ),
      vedlejsi: _microsoft,
      upozorneni: text,
    );
  }

  static TextUpozorneni? _text(
    UpozorneniPrihlaseni? upozorneni,
    DruhBiometrie? biometrie, {
    required bool naTabletu,
  }) {
    if (upozorneni == null) return null;
    final nazvy = biometrie ?? DruhBiometrie.obecna;
    return switch (upozorneni.druh) {
      DruhUpozorneni.biometrieNeuspela => TextUpozorneni(
        nazvy.neuspech,
        'Zkuste to znovu, nebo se přihlaste přes Microsoft.',
      ),
      DruhUpozorneni.biometrieZablokovana => TextUpozorneni(
        nazvy.zablokovano,
        'Zařízení ho po více pokusech zablokovalo. '
        'Přihlaste se přes Microsoft.',
      ),
      DruhUpozorneni.nedostupna => TextUpozorneni(
        'RenoWorkshop není dostupný',
        'Nejspíš nejste ve firemní síti. Připojte '
            '${naTabletu ? 'tablet' : 'telefon'} k firemní wi-fi '
            '(RenPriv, ISPA nebo ISPI) a zkuste to znovu.',
        bezSite: true,
      ),
      DruhUpozorneni.vyprselo => const TextUpozorneni(
        'Přihlášení vypršelo',
        'Přihlaste se prosím znovu.',
      ),
      DruhUpozorneni.nedokonceno => const TextUpozorneni(
        'Přihlášení se nedokončilo',
        'Zkuste to prosím znovu, druhý pokus obvykle projde.',
      ),
      DruhUpozorneni.chyba => TextUpozorneni(
        'Přihlášení se nepovedlo',
        upozorneni.zprava ?? 'Zkuste to prosím znovu.',
      ),
    };
  }
}
