/// QR kód zakázky pro kolegu (Jan 8. 12. 2026): kolega ho naskenuje
/// v aplikaci (Vyhledat) a otevře se mu rovnou detail zakázky.
///
/// Schválně ne odkaz na web: fotoaparát telefonu by jinak otevřel webovou
/// verzi. Tenhle text pozná jen skener RenoWorkshopu, fotoaparát ukáže
/// jen text. Stejný tvar na webu (`web/src/spolecne/qrZakazky.ts`).
library;

const predponaQrZakazky = 'RENOWORKSHOP:ZAKAZKA:';

/// Obsah QR kódu zakázky [cislo].
String qrZakazky(String cislo) => '$predponaQrZakazky$cislo';

/// Číslo zakázky z přečteného QR kódu, jinak `null`.
String? zakazkaZQr(String text) {
  final t = text.trim();
  if (!t.toUpperCase().startsWith(predponaQrZakazky)) return null;
  final cislo = t.substring(predponaQrZakazky.length).trim();
  // Číslo zakázky z Heliosu - písmena, číslice, pomlčky; nic jiného.
  if (cislo.isEmpty || !RegExp(r'^[A-Za-z0-9\-/]{1,40}$').hasMatch(cislo)) {
    return null;
  }
  return cislo;
}
