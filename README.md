# RenoWorkshop

Interní mobilní nástroj pro dílnu **RENOCAR a.s.** (BMW / MINI / BMW Motorrad).
Mechanici, servisní poradci a vedoucí v něm sledují a posouvají servisní
zakázky, přijímají vozy, fotí a plánují klempírnu a lakovnu.

**Není to zákaznická aplikace.** Uživatel je vždy zaměstnanec servisu
a přihlašuje se firemním účtem Microsoft. Registrace účtů se nikdy neotevře
veřejnosti. Aplikace funguje jen ve firemní síti.

## Co umí

- seznam zakázek s filtry, hledáním v archivu a zvýrazněním změn od kolegů,
- detail zakázky: průběh opravy, závady, poznámky, materiál, dokumenty,
- skener SPZ, VIN a QR kódů, karta vozidla,
- příjem vozidla s checklistem a fotodokumentací,
- plánovač klempírny a lakovny s kapacitou dílen,
- reporty pro vedoucí, správa uživatelů, monitoring a logy pro admina.

Co je nového ve verzích, ukazuje aplikace v okně *Co je nového*.

## Jak to funguje

Aplikace mluví jen se službou **RenoWorkshop API** ve firemní síti. Ta čte
zakázky z ERP Helios a ukládá data dílny. Diagramy jsou
v [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

| Dokument | Obsah |
|---|---|
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | komunikace, co je kde uložené, vrstvy kódu |
| [docs/API.md](docs/API.md) | kontrakt REST API mezi aplikací a službou |
| [docs/CI.md](docs/CI.md) | sestavení, podpisy, verze |
| [docs/NASTAVENI.md](docs/NASTAVENI.md) | první nastavení buildů krok za krokem |

Přehled celého systému a diagram databáze jsou v soukromém repozitáři služby
(`RenoWorkshopApi/docs/PREHLED.md` a `DATABAZE.md`).

## Spuštění

```bash
flutter pub get
flutter run              # ukázková data, bez služby
flutter test
flutter analyze
dart format --set-exit-if-changed lib test   # kontroluje i workflow
```

Bez `API_BASE_URL` jede aplikace na ukázkových datech
(`assets/mock/service_orders.json`). Proti službě:

```bash
flutter run --dart-define=API_BASE_URL=https://<adresa>/api/
```

Adresa musí končit lomítkem. V buildu se službou jde ukázková data zapnout
v Nastavení.

- Flutter 3.41.8, stejný jako ve workflow
- Package / bundle ID: `dev.svihalek.renoworkshop`
- Fonty IBM Plex Sans a Mono jsou přibalené v `assets/fonts/` (SIL OFL)

## CI/CD

Workflow [Sestavení aplikace](.github/workflows/sestaveni.yml) běží po pushi
do `main` a na ruční spuštění: formátování, analýza, testy, release APK
a podepsané IPA do TestFlightu. **Mac není potřeba**, podpis pro iOS používá
certifikát vyrobený přes OpenSSL na Windows.
