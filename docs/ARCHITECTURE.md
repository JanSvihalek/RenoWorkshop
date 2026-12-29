# Architektura RenoWorkshop

Stav k 22. 12. 2026 (verze 2.12.21). Celý systém včetně serverové strany
a databáze popisuje soukromý repozitář služby
(`RenoWorkshopApi/docs/PREHLED.md` a `DATABAZE.md`).

## S kým aplikace komunikuje

```mermaid
flowchart LR
    App["Aplikace<br/>RenoWorkshop"]
    API["RenoWorkshop API<br/>jen ve firemní síti"]
    Login["Microsoft Entra ID<br/>+ Firebase Auth"]
    Data[("Databáze dílny,<br/>fotky a dokumenty")]
    Helios[("ERP Helios")]

    App -- "přihlášení" --> Login
    Login -- "token na 1 hodinu" --> App
    App -- "JSON a fotky,<br/>token v hlavičce" --> API
    API <--> Data
    Helios -- "jen čtení" --> API
```

- Aplikace **nikdy nemluví s Heliosem, databází ani sdílenou složkou
  přímo**, všechno jde přes API.
- Adresa API se zadává při buildu (`API_BASE_URL`, viz [API.md](API.md)).
- Každý požadavek nese token a hlavičky `X-Klient`, `X-Klient-Verze`
  a `X-Zarizeni`.
  Příliš starou verzi služba odmítne (`426`) a aplikace ukáže výzvu
  k aktualizaci.

| Co | Kdy |
|---|---|
| seznam zakázek | při otevření, pak každou minutu a po stažení prstem |
| zápis stavu, poznámky, kontroly příjmu | hned; odpověď vrací aktuální stav |
| fotky | hned po vyfocení, zmenšené; v seznamech se stahují jen náhledy |
| log obrazovek, kroků a chyb | dávka jednou za minutu |
| dostupnost serveru na přihlašovací obrazovce | každých 15 s, při výpadku po 5 s |

**Offline fronta není.** Bez spojení se zápis nepovede a aplikace to řekne.
Výjimka jsou fotky: od vyfocení do nahrání leží ve vnitřní složce aplikace
(`uloziste_fotek.dart`), takže přežijí i její zavření. Po přihlášení se
nahrají samy, ale jen pod tím, kdo je vyfotil. Do galerie se neukládají.
Fotky z fotoaparátu se odesílají, až když technik focení dané části zavře -
do té doby je může zkontrolovat a zahodit. Co nešlo kvůli spojení nebo
serveru, zkouší fronta sama každou minutu a po návratu do aplikace.

## Co je kde uložené

| Co | Kde |
|---|---|
| zakázky, stavy, poznámky, příjem, plán, práva | na serveru; aplikace je drží jen v paměti |
| fotky a dokumenty | na serveru; nenahrané fotky ve vnitřní složce aplikace, dokud se neodešlou |
| dokument nebo video otevřené v aplikaci | dočasná složka telefonu |
| výchozí filtr, sloupce tabulky, složka fotek | na účtu, kopie v telefonu |
| vzhled, spoušť skeneru, karty/tabulka | jen v telefonu (`SharedPreferences`) |
| neodeslané záznamy logu | v telefonu, dokud se neodešlou |
| přihlášení | drží ho Firebase v telefonu, Face ID nebo otisk ho jen odemyká |

Hledaný text ani text poznámek se do logu nezapisuje.

## Cesta dat aplikací

```mermaid
flowchart TB
    API["RenoWorkshop API"] --> REST["RestServiceOrderDataSource"]
    MOCK["assets/mock<br/>ukázková data"] --> MDS["MockServiceOrderDataSource"]
    REST --> P["serviceOrderDataSourceProvider<br/>jediné místo, kde se vybírá zdroj"]
    MDS --> P
    P --> R["ServiceOrderRepositoryImpl<br/>převod na entity, paměť, stream"]
    R --> O["ordersStreamProvider"]
    O --> F["filteredOrdersProvider<br/>filtr, hledání, řazení"]
    F --> L["Seznam zakázek"]
    O --> D["Detail zakázky"]
    D -- "zápis" --> AC["orderActionsProvider"]
    AC --> R
```

Detail čte ze stejného streamu jako seznam, takže se zápis v detailu hned
projeví i v seznamu. Filtruje a řadí se v telefonu, na server se chodí jen
pro hledání v archivu.

## Vrstvy

```
presentation  obrazovky, widgety, Riverpod providery
     |  závisí na
   domain     entity a pravidla (čistý Dart, žádný Flutter)
     ^  implementuje
    data      DTO, datové zdroje, implementace repository
```

Doména nezná nikoho. Výměna zdroje dat se tak nedotkne obrazovek
a pravidla jdou testovat bez Flutteru.

```
lib/src/
  app/                 MaterialApp, router s kontrolou přihlášení, log
  core/                theme, rozložení, hlášky chyb, log, společné widgety
  features/
    orders/            zakázky: seznam, detail, stavy, skener
    prijem/            příjem vozidla, dezén pneu
    fotodokumentace/   focení, prohlížení, dokumenty
    vozidla/           hledání a karta vozidla
    plan/              plánovač klempírny a kapacita dílen
    material/          náhradní díly
    ulozenky/          uskladněné pneumatiky
    diagnostika/       protokoly diagnostiky BMW
    akce/              marketingové akce a kampaně
    reporty/           reporty pro vedoucí
    zakaznik/          odkaz pro zákazníka
    uzivatele/         záložka Admin: uživatelé a práva
    monitoring/        monitoring a logy (admin)
    settings/          nastavení v telefonu a na účtu
    novinky/ pruvodce/ co je nového, video průvodce
    auth/              přihlášení
```

## Přihlášení a práva

- `FirebaseAuthRepository`: Microsoft účet přes Firebase, povolený jen
  firemní tenant. Token si Firebase obnovuje sám.
- Přihlášení hlídá `redirect` v `app/router.dart`.
- Práva posílá služba (`GET /me`). Aplikace podle nich schovává, co uživatel
  nesmí, **rozhoduje ale vždy služba**.
- `PlaceholderAuthRepository` slouží jen testům a vývoji.

## Adaptivní chrome

Platforma se čte přes `Theme.of(context).platform` (extension `context.isIOS`),
ne přes `dart:io` - jde ji tak přepnout v testech.

| Prvek | iOS | Android |
|---|---|---|
| Titul v hlavičce | 25 px | 21 px |
| Zpět | chevron | šipka |
| Hlavní CTA | radius 13 | pill, radius 26 |
| Biometrie | "Odemknout přes Face ID" / "Touch ID" podle zařízení | "Odemknout biometricky" |
| Spodní navigace | outline ikony, label 10.5 | plná aktivní ikona, label 11.5 |

## Design tokeny

`core/theme/` drží paletu (`AppColors` + `AppPalette` jako `ThemeExtension` pro
light/dark), typografii (`AppTextStyles`) a rozměry (`Insets`, `Radii`, `Sizes`).
App bar zůstává navy `#031E49` v obou režimech kvůli rychlé orientaci; badge
stavů jsou plné barvy kvůli čitelnosti na dálku a v rukavicích.

Další appka rodiny (RenoSales) převezme `core/` beze změny a vymění jen hodnoty
v `AppColors`.

## Testy

```
test/domain, data, unit     pravidla, mapování odpovědí, zdroje dat
test/widget, presentation   obrazovky, světlý i tmavý režim, iOS i Android
test/prijem, fotodokumentace, log
test/helpers                náhradní zdroje dat a ukázkové zakázky
```

Widget testy nahrazují datový zdroj přes `ProviderScope.overrides`, takže
běží bez sítě a bez služby.
