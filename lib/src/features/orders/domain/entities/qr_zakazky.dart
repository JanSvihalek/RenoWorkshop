/// Odkaz na zakázku pro kolegu - v QR kódu i ve zprávě (e-mail, WhatsApp).
///
/// Od 18. 12. 2026 univerzální odkaz `https://renoworkshop.web.app/z/<číslo>`
/// (Jan): když má kolega aplikaci, telefon otevře rovnou detail zakázky
/// v ní (Android App Links, iOS Associated Domains), jinak se ukáže stránka
/// na Firebase Hostingu s proklikem do webové verze. Hosting a soubory
/// `.well-known` jsou v repu RenoWorkshopRoadmapa (`public/z/`).
///
/// Skener v aplikaci (Vyhledat) čte odkaz i dřívější tvar QR
/// `RENOWORKSHOP:ZAKAZKA:<číslo>` (8. 12. 2026), ať platí i vytištěné kódy.
/// Stejný tvar na webu (`web/src/spolecne/qrZakazky.ts`).
library;

/// Adresa, na kterou se číslo zakázky připojí. Cesta `/z/` musí sedět
/// s AndroidManifest.xml, apple-app-site-association a routerem.
const adresaOdkazuZakazky = 'https://renoworkshop.web.app/z/';

/// Dřívější obsah QR (jen text, bez adresy).
const predponaQrZakazky = 'RENOWORKSHOP:ZAKAZKA:';

/// Odkaz na zakázku [cislo] - do QR i do zprávy kolegovi.
String odkazZakazky(String cislo) =>
    '$adresaOdkazuZakazky${Uri.encodeComponent(cislo)}';

/// Obsah QR kódu zakázky [cislo].
String qrZakazky(String cislo) => odkazZakazky(cislo);

final _odkaz = RegExp(
  r'^https?://renoworkshop\.web\.app/z/([^/?#]+)/?(?:[?#].*)?$',
  caseSensitive: false,
);

// Číslo zakázky z Heliosu - písmena, číslice, pomlčky; nic jiného.
final _cislo = RegExp(r'^[A-Za-z0-9\-/]{1,40}$');

/// Číslo zakázky z přečteného QR kódu nebo odkazu, jinak `null`.
String? zakazkaZQr(String text) {
  final t = text.trim();
  String? cislo;
  if (t.toUpperCase().startsWith(predponaQrZakazky)) {
    cislo = t.substring(predponaQrZakazky.length).trim();
  } else if (_odkaz.firstMatch(t) case final m?) {
    try {
      cislo = Uri.decodeComponent(m.group(1)!);
    } on ArgumentError {
      return null;
    }
  }
  if (cislo == null || !_cislo.hasMatch(cislo)) return null;
  return cislo;
}
