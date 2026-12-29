import '../../../core/config/app_config.dart';

/// Hláška, když je potřeba nové přihlášení - stejná jako ze služby.
const hlaskaNovehoPrihlaseni =
    'Z bezpečnostních důvodů je potřeba se jednou za '
    '${AppConfig.prihlaseniDni} dní znovu přihlásit přes Microsoft.';

/// Je hláška služby o vypršelém přihlášení? Stejnou cestou (401
/// `login_expired`) chodí i zamítnutý přístup a tam by výzva k novému
/// přihlášení mátla. Počet dní si určuje služba, proto jen začátek věty.
bool jeHlaskaNovehoPrihlaseni(String zprava) =>
    zprava.startsWith('Z bezpečnostních důvodů je potřeba se jednou za ');

/// Je při odemykání čas přihlásit se znovu přes Microsoft?
///
/// Služba přihlášení starší než [AppConfig.prihlaseniDni] odmítne. Účet
/// zablokovaný v Entra ID by jinak zůstal v appce přihlášený napořád.
/// Bez známého času se neptá - rozhodne služba.
bool casNaNovePrihlaseni(DateTime? casPrihlaseni, DateTime ted) =>
    casPrihlaseni != null &&
    ted.difference(casPrihlaseni) >
        const Duration(days: AppConfig.prihlaseniDni - 1);
