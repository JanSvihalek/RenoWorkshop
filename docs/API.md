# Kontrakt REST API

Rozhraní mezi mobilní appkou a službou RenoWorkshop API (běží na RENDCAPP
vedle RenoDesku). Přehled s diagramy - architektura, synchronizace, mapa
endpointů - je v [`RenoWorkshopApi/docs/PREHLED.md`](https://github.com/JanSvihalek/RenoWorkshopApi/blob/main/docs/PREHLED.md);
tady je přesný tvar požadavků a odpovědí základních tras. Novější trasy
(plánovač, materiál, reporty, správa…) mají popis v mapě endpointů
tamtéž a v hlavičkách souborů `src/routes/` služby. Klientskou stranu plní
[`RestServiceOrderDataSource`](../lib/src/features/orders/data/datasources/rest_service_order_data_source.dart),
ověřenou testy v `test/data/rest_service_order_data_source_test.dart` — server
tedy stačí napsat proti tomuhle dokumentu a appka se na něj napojí beze změny.

## Role služby

Appka **nikdy nemluví s Heliosem přímo**. API stojí mezi nimi a drží dvě
oddělené věci:

| Data | Vlastník | Chování |
|---|---|---|
| zakázka, vozidlo, zákazník, mechanik, termíny | Helios (read-only) | projekce, obnovuje se každých ~5 minut, přepisuje se |
| stav na dílně, poznámky, příjem, fotky, předmět opravy | RenoWorkshop | vzniká v appce, synchronizace na to nesmí sáhnout |

Spojují se přes číslo zakázky (`reference_subjektu` z Heliosu).

## Základní adresa

Klient si ji skládá relativně, takže **musí končit lomítkem**:

```
https://<host>/renoworkshop/api/
```

Nastavuje se při buildu appky:

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://…/renoworkshop/api/
```

Bez té proměnné appka běží na mock datech — tak běží testy i `flutter run`
při vývoji.

### Dnešní adresa: zatím bez šifrování

Buildy z CI míří na

```
http://renoworkshop.renocar.cz:8093/api/
```

Nastavuje se na jednom místě, v `ADRESA_API` v hlavičce
[sestaveni.yml](../.github/workflows/sestaveni.yml).

**Je to dočasné.** Server čeká na certifikát a bez něj mobilní aplikace na
HTTPS nedosáhne. Jméno žije jen ve vnitřním DNS, takže provoz nikdy neopustí
firemní síť a mimo ni se telefon nemá kam připojit. Cenou je, že přihlašovací
token jde po síti čitelně — na zaměstnanecké wi-fi, která je oddělená od
zákaznické, je to pro tuhle fázi únosné.

Aby to vůbec fungovalo, jsou v aplikaci **dvě výjimky pro nešifrovaný provoz**,
obě svázané výhradně s tímhle jménem:

| Platforma | Soubor |
|---|---|
| Android | `android/app/src/main/res/xml/network_security_config.xml` |
| iOS | `ios/Runner/Info.plist`, klíč `NSAppTransportSecurity` |

**Až bude certifikát**, zruší se to třemi kroky: v `ADRESA_API` přepsat na
`https://renoworkshop.renocar.cz:8444/api/`, smazat oba soubory s výjimkou
(u iOS jen ten klíč) a odebrat `android:networkSecurityConfig` z manifestu.
Postup vydání certifikátu je v `RenoWorkshopApi/docs/CERTIFIKAT.md`.

## Dílenský stav

Zakázka má dva nezávislé stavy. **Stav z Heliosu** (`heliosStatus`) je jen
ke čtení — posílá se už přeložený číselníkem, tedy `Zpracováváno`, ne číslo.
Aplikace ho zobrazuje zeleně, protože Helios je zelený a je pak na první
pohled poznat, který údaj je z ERP. **Dílenský stav** si vede RenoWorkshop
sám a je podrobnější.

Dílenský stav se **přidává, neposouvá**: oprava po bouračce běží týdny
a stavy se vracejí i přeskakují, takže žádné pravidlo o krocích neplatí.

| Pole | Co je |
|---|---|
| `status` | text aktuálního stavu, `null` u zakázky bez stavu |
| `statusCode` | kód z číselníku, `null` u ručně zapsaného |
| `statusHistory` | celá historie, **nejnovější první**; každý záznam má `id`, `code`, `label`, `note`, `author`, `createdAt` |

Aktuální stav je první záznam historie. Zakázka, které stav nikdo nedal,
má `status: null` — z Heliosu se neodvozuje.

### GET /stavy

Číselník pro nabídku v aplikaci. Spravuje se v databázi, takže nový stav
se v telefonech objeví sám.

```json
[
  { "code": "prijato", "label": "Přijato" },
  { "code": "rozpocet", "label": "Rozpočet" }
]
```

### POST /orders/{id}/stavy

Přidá stav do historie. Buď `code` z číselníku, nebo `label` s vlastním
textem:

```json
{ "code": "lakovna", "note": "rozpočet schválen", "bay": "Lakovna" }
{ "label": "Čeká na díl z Německa" }
```

`bay` je nepovinné místo, kde vůz po tomhle kroku stojí (volný text,
nejvýš 60 znaků). Chybějící pole nechá to, co je u zakázky zapsané;
prázdný text místo smaže. Server si k němu uloží čas a autora - zakázka
je pak vrací jako `bay`, `bayAt` a `bayBy`. Vůz se hýbe právě tehdy, když
se mění, co se s ním děje, proto se místo zapisuje u stavu.

`note` je nepovinná poznámka ke kroku — kde vůz stojí, na kterém je
zvedáku, na co se čeká.

Vrací celou aktualizovanou zakázku. Název se ukládá i u číselníkového
stavu — přejmenování v číselníku nesmí zpětně přepsat historii. Kód, který
v číselníku není, vrací `400` `unknown_status`.

### POST /orders/{id}/stavy/{zaznamId}/zruseni

Zruší omylem přidaný stav. Stav se **nemaže**: zakázka ho vrací v poli
`cancelledStatuses` (stejný tvar jako `statusHistory`, navíc `cancelledAt`
a `cancelledBy`) a aplikace ho ukáže v postupu se štítkem Zrušeno.
`statusHistory`, `status` i `statusCode` obsahují jen platné stavy, takže
aktuální je poslední nezrušený. Zrušení nejde vrátit, opakované nic nemění.
Vrací aktualizovanou zakázku.

`DELETE /orders/{id}/stavy/{zaznamId}` dělá totéž - kvůli starším verzím
aplikace, které stav mazaly.

### PATCH /orders/{id}/stavy/{zaznamId}

Oprava stavu, když se někdo ukliknul. Pole, které chybí, se nemění:

```json
{ "code": "montaz", "note": "PP dveře" }
{ "label": "Čeká na díl z Německa" }
{ "note": "" }
```

`code` z číselníku, nebo `label` s vlastním textem; prázdné `note` poznámku
smaže. Čas a autor stavu zůstávají, přibude `editedAt` a `editedBy`.
Původní znění si server zapíše do logu událostí (`stav_upraven`). U kroku
zahájeného u závady nebo ručního úkonu (`defectId`/`taskId`) jde změnit jen
poznámka, jinak `409` `not_editable`; stejně u zrušeného stavu.

## Autorizace

Každý požadavek nese Firebase ID token:

```
Authorization: Bearer <firebase id token>
```

Server ho musí ověřit knihovnou `firebase-admin` (projekt `renoworkshop`).
Neověřovat ho jen naoko: appka je jen klient, skutečná kontrola patří sem.

Z tokenu se čte `uid`, `email` a `name` — hodí se jako autor poznámek.
Práva drží databáze služby: role `admin` nebo `user` a u každého pořadače
zápis, čtení, nebo nic. Aplikace si je čte přes `GET /me`.

| Situace | Kód |
|---|---|
| chybí nebo neplatný token | `401` |
| přihlášení starší než 14 dní (`auth_time` v tokenu) | `401` `login_expired` |
| zablokované nebo nepovolené zařízení (hlavička `X-Zarizeni`) | `401` `login_expired` |
| platný token, ale uživatel nemá právo | `403` |
| příliš stará verze aplikace (`X-Klient-Verze`) | `426` `app_outdated` |

Na `401` appka ukáže „Přihlášení vypršelo", u `403` a `426` hlášku ze
serveru. Na `login_expired` navíc uživatele odhlásí a hlášku ukáže na
přihlašovací obrazovce (od verze 2.12.22).

## Formát

Požadavky i odpovědi jsou `application/json; charset=utf-8`. Datum a čas
v ISO 8601 bez zóny, v místním čase (`2026-08-21T07:15:00`) — tak to appka
parsuje dnes u mock dat.

Chyba má vždycky tenhle tvar; `error.message` se ukazuje uživateli, takže
musí být česky a srozumitelně:

```json
{ "error": { "code": "order_closed", "message": "Zakázka je uzavřená." } }
```

## Endpointy

### GET /orders

Vrací pole aktivních zakázek. Filtrování a hledání dělá appka lokálně, takže
zatím žádné query parametry — až seznam naroste přes pár set položek, přidá se
stránkování.

```json
[
  {
    "id": "ZK-26-0418",
    "licensePlate": "8AB 4721",
    "model": "BMW X5 xDrive40d",
    "customerName": "Petr Novák",
    "repairSubject": "Zadní nárazník, víko kufru",
    "insurer": { "id": 60001, "name": "Kooperativa" },
    "insuranceClaimNumber": "4201234567",
    "folder": { "code": "10026", "label": "BMW BSL" },
    "status": "Klempířské práce",
    "statusCode": "klempirna",
    "statusHistory": [
      {
        "code": "klempirna",
        "label": "Klempířské práce",
        "author": "Jan Dvořák",
        "createdAt": "2026-08-24T08:10:00"
      },
      {
        "code": "ceka_dily",
        "label": "Čeká na díly",
        "author": "Petra Válková",
        "createdAt": "2026-08-21T13:05:00"
      }
    ],
    "branch": { "code": "1", "label": "Brno" },
    "department": { "code": "11211", "label": "Servis BMW Brno" },
    "orderType": { "code": "801", "label": "801 · Běžná" },
    "receivedAt": "2026-08-21T07:15:00",
    "dueAt": "2026-08-26T16:00:00",
    "vin": "WBAKS4105L9KL83914",
    "heliosStatus": "Zpracováváno",
    "mechanicName": "Jan Dvořák",
    "mechanicCode": "1042",
    "serviceAdvisorName": "Martina Horáková",
    "bay": "Stání 4",
    "bayAt": "2026-09-23T10:21:00",
    "bayBy": "Jan Dvořák",
    "notes": [
      {
        "id": "N-0418-1",
        "text": "Výměna zadních tlumičů, dotažení dle předpisu 120 Nm.",
        "author": "Jan Dvořák",
        "createdAt": "2026-08-25T09:40:00"
      }
    ],
    "workItems": [],
    "defects": []
  }
]
```

Povinné je všechno kromě `mechanicName`, `serviceAdvisorName`, `bay`,
`branch`, `department`, `orderType`, **`receivedAt` a `dueAt`**, které smějí
být `null`. `notes`, `workItems` a `defects` smějí být prázdné pole.
`workItems` je zatím vždy prázdné - závady z Heliosu chodí v `defects`.

Ta dvě data chybí častěji, než se čeká: Helios nemá datum přijetí u každé
zakázky a termín se u spousty z nich doplní až později. Aplikace pak
u zakázky ukáže pomlčku, neřadí ji dopředu a nehlásí ji jako opožděnou.
Není to výjimečný stav, ale běžný — první ostrý build na tom spadl, protože
tenhle odstavec dřív tvrdil, že jsou povinná.

`mechanicName` je **zodpovědná osoba z Heliosu** (`hlv.zodpovida`), ne
mechanik, který na voze zrovna dělá. Aplikace ji nikdy nemění — je to údaj
z ERP. `mechanicCode` je její kód, podle kterého se dá filtrovat i po
přejmenování.

`orderType` je typ zakázky, v Heliosu *řada*: `code` je její číslo
(`801` běžná, `802` interní, `803` PDI...), `label` číslo řady a název ze
serverové převodní tabulky (`801 · Běžná`). Aplikace význam kódu nezná - zobrazuje `label`,
filtruje podle `code`. Nová řada se tak objeví sama, bez nové verze
aplikace. Zakázka bez vyplněné řady má `null`.

Když řada v převodní tabulce chybí, přijde v `label` samo číslo. Je to
záměr: je vidět, že se má doplnit, a zakázka nezmizí.

Řada sama typ vždy neurčí - v řadě 801 jsou běžné i jiné zakázky a rozliší
je až řada v Caris (`carisSeries`). Zakázka s caris řadou má `code`
ve tvaru `801/12` a `label` z převodní tabulky kombinací; chybějící
kombinace přijde jako kód (`801/12`), ne jako název samotné řady.

### GET /orders/{id}

Jedna zakázka ve stejném tvaru. Neexistující vrací `404` — appka to bere jako
„zakázka zmizela", ne jako chybu.

### Nové změny (`unseenChange`)

Seznam, detail a odpověď po zápisu nesou u zakázky poslední změnu od
**někoho jiného**, kterou přihlášený ještě neviděl:

```json
"unseenChange": {
  "kind": "status",            // status | finished | cancelled | edited | note
  "label": "Lakovna",          // název stavu, nebo začátek poznámky
  "by": "Eva Malá",
  "at": "2026-11-24T10:05:00",
  "count": 2,                  // kolik nových změn celkem
  "items": [                   // všechny nové změny, nejstarší první
    { "field": "status", "id": "<id záznamu postupu>", "kind": "finished", "defectId": "123" },
    { "field": "note",   "id": "<id poznámky>",        "kind": "note",     "defectId": null }
  ]
}
```

`null` = nic nového. Sleduje se průběh (nový, dokončený, zrušený a upravený
stav) a poznámky v pracovním listu. Každý uživatel zvlášť; vlastní změny se
nepočítají. Změny starší než první načtení seznamu po nasazení se
nepočítají vůbec. Hledání v archivu (`/orders/search`) pole posílá jako
`null`.

`items` slouží detailu: změněné prvky (krok postupu podle `id` záznamu,
poznámka, závada podle `defectId` u Zahájit/Dokončit a čip „Dílna" u každé
změny stavu) se jednou krátce rozsvítí. Starší služba pole neposílá.

- `POST /orders/{id}/seen` → `204` — zakázku viděl (appka i web posílají
  s otevřením detailu). Stačí právo číst.
- `POST /orders/seen` `{ "ids": ["…"] }` → `204` — „Označit vše jako
  přečtené".

### GET /orders/search?q=…

Hledání **napříč archivem**, tedy i mezi uzavřenými zakázkami. Prohledává
číslo zakázky, VIN, SPZ a zákazníka; mezery se ignorují, protože z OCR
chodí SPZ jednou s mezerou a jednou bez.

Vrací pole zakázek ve stejném tvaru jako `GET /orders`, nejvýš sto.
Dotaz kratší než tři znaky vrací `400`.

Aplikace to volá, když se v načteném seznamu nic nenajde, nebo když
uživatel načte VIN fotoaparátem.

### Závady u zakázky

Každá zakázka nese pole `defects` - závady (úkony) zapsané poradcem
v Heliosu, v pořadí zápisu. Jen ke čtení, aplikace je nemění.

```json
"defects": [
  { "id": "9001", "code": "001", "title": "Zadní nárazník", "text": "Vyměnit
lakovat do barvy" },
  { "id": "9002", "code": null, "title": null, "text": "Seřídit geometrii" }
]
```

`title` je stručný popis (`nazev_subjektu`), `text` podrobnosti z poznámky
a může mít víc řádků. Bez `title` aplikace ukáže jen `text`. U rozdělané zakázky se změna v Heliosu projeví
do pěti minut, u ukončené po nočním běhu. Starší verze API pole neposílá -
aplikace ho pak bere jako prázdné.

### Pojišťovna u zakázky

`insurer` je pojišťovna pojistné události z Heliosu (`pojistovna1` na
hlavičce zakázky), `null` u zakázky, která pojistnou událostí není.
`name` může být prázdný, když se organizace ještě nedotáhla - aplikace
pak ukáže číslo.

`insuranceClaimNumber` je číslo pojistné události - uživatelsky definovaný
atribut `ino_cpu` v Heliosu. Text (pojišťovny ho píší různě), nejvýš
100 znaků, `null` = nezadáno. Hledání v archivu podle něj zakázku najde.

### Pořadač zakázky

`folder` je pořadač zakázky v Heliosu (`cislo_poradace`) - v zásadě značka
a pobočka zpracování. `label` je krátký název z převodní tabulky
`poradace` na serveru; když v ní pořadač chybí, přijde jako `label` samo
číslo. `null` u zakázky bez pořadače nebo ze starší verze API.

### PUT /orders/{id}/repair-subject

Předmět opravy - co se na voze opravuje. Zapisuje ho dílna ručně, Helios
ho nezná. Přepisuje se celý, prázdný text ho smaže.

```json
{ "text": "Zadní nárazník, víko kufru" }
```

Vrací celou zakázku. Text delší než 1000 znaků vrací `400`. U zakázky je
v poli `repairSubject`, `null` = zatím nezadáno. Hledání v archivu
(`/orders/search`) prohledává i předmět opravy.

### Zpracovatel zakázky

Kdo má vůz právě na starosti. Vede ho dílna v aplikaci, do Heliosu se
nevrací. U zakázky v poli `assignee`, `null` = nikdo:

```json
"assignee": {
  "id": 501,
  "name": "Dvořák Jan",
  "email": "jan.dvorak@renocar.cz",
  "since": "2026-10-05T09:30:00",
  "assignedBy": "Petra Válková"
}
```

`id` je `cislo_subjektu` zaměstnance v Heliosu, `name` a `email` snímek
z chvíle přiřazení, `since` místní čas. Starší API pole neposílá - pak
`null`.

**GET /orders/{id}/assignees** - koho lze přiřadit: zaměstnanci z útvaru
zakázky, podle abecedy. S `?all=1` všichni. `filtered: false` = filtrovat
se nedalo (zakázka bez útvaru nebo `all`) a jsou tu všichni.

```json
{
  "department": { "code": "12211", "label": "Auta Servis" },
  "filtered": true,
  "employees": [
    { "id": 501, "name": "Dvořák Jan", "code": "1042",
      "email": "jan.dvorak@renocar.cz",
      "department": { "code": "12211", "label": "Auta Servis" } }
  ]
}
```

**PUT /orders/{id}/assignee** `{ "employeeId": 501 }` přiřadí,
`{ "employeeId": null }` zakázku uvolní. Neznámý zaměstnanec `400`.

**PUT /orders/{id}/assignee/me** - převzít: zpracovatelem se stane
přihlášený, spárovaný se zaměstnancem v Heliosu podle e-mailu. Když
takový není, `409` s kódem `employee_not_found` a hláškou pro uživatele.

Obě PUT vrací celou zakázku. Stejný zpracovatel podruhé nic nezapíše.

### GET /vehicles/search?q=…

Hledání vozidla podle **SPZ nebo VIN** pro záložku Vozidla. Hledá v zrcadle
vozidel z Heliosu, tedy ve všech vozech, ne jen v těch na dílně. Mezery
a pomlčky se ignorují (`2BK 9485` z fotoaparátu = `2BK9485` z Heliosu),
stačí část značky. Přesná shoda jde první, nejvýš 20 vozidel. Dotaz kratší
než tři znaky vrací `400`.

```json
[
  {
    "id": 51234,
    "licensePlate": "2BK 9485",
    "vin": "WBA8E9C50GK123456",
    "model": "BMW 320d Touring",
    "ownerName": "Stavby Novák s.r.o.",
    "orderCount": 3
  }
]
```

Jedna SPZ může vrátit víc vozidel - značky se po přeregistraci přidělují
znovu. Aplikace po naskenování otevře kartu rovnou jen u jediného výsledku.

### GET /vehicles/{id}

Karta vozidla. `id` je `cislo_subjektu` z Heliosu, neexistující vrací `404`.

```json
{
  "id": 51234,
  "licensePlate": "2BK 9485",
  "vin": "WBA8E9C50GK123456",
  "model": "BMW 320d Touring",
  "series": "F31",
  "fuel": "Nafta",
  "engine": "B47D20",
  "mileage": 123456,
  "soldAt": "2019-05-14",
  "color": { "code": "475", "name": "Black Sapphire metalíza" },
  "owner": {
    "id": 60001,
    "name": "Stavby Novák s.r.o.",
    "customerNumber": "Z-10042",
    "ico": "12345678",
    "dic": "CZ12345678",
    "street": "Masarykova 123/4",
    "city": "Brno",
    "zip": "60200",
    "phone": "+420 777 123 456",
    "email": "info@stavbynovak.cz"
  },
  "contact": { "id": 7, "name": "Petr Řidič", "phone": "+420 603 000 111", "email": null },
  "orders": [ ],
  "otherOrders": [
    {
      "id": "Z1212507001",
      "receivedAt": "2025-03-01T08:00:00",
      "branch": { "code": "2", "label": "Čestlice" },
      "folder": { "code": "10026", "label": "BMW CLI" }
    }
  ],
  "hiddenOpenOrders": 1
}
```

- `owner` je **dnešní** majitel vozu. Každá zakázka v `orders` si nese svého
  tehdejšího zákazníka (`customerName`) - po prodeji vozu se rozejdou.
- `orders` jsou zakázky vozu z pořadačů, ke kterým má uživatel právo,
  rozdělané i ukončené, od nejnovější, ve stejném tvaru jako `GET /orders`.
  Rozliší je `isActive`.
- `otherOrders` jsou **ukončené** zakázky z ostatních pořadačů - jen přehled,
  detail k nim vrací `403`. `branch` i `folder` mohou být `null`.
  `hiddenOpenOrders` je počet otevřených zakázek tamtéž, nic dalšího se o nich neposílá.
- `owner` i `contact` mohou být `null`. Domácí adresa kontaktní osoby se
  neposílá, i když ji server má.
- `soldAt` je `prodej_datum` vozidla z Heliosu, ne rok výroby - ten Helios
  nevede. Aplikace ho ukazuje jako „Datum registrace“.
- `color` je barva vozu z číselníku barev Heliosu (`code` = kód laku), `null`
  = neznámá. Stejný tvar má u zakázky `vehicleColor` - plán klempírny z něj
  předvyplní kód laku.

### POST /orders/{id}/notes

Přidá poznámku, vrací aktualizovanou zakázku.

```json
{ "text": "Objednán vodní chladič, dodání 26. 8." }
```

Autora bere server z tokenu (jméno, jinak e-mail); `author` v těle se použije
jen tehdy, když ho token nemá. Text nejvýš 2000 znaků, prázdný vrací `400`.

## Číselníky

**Pobočka a útvar** nejsou pevný číselník - appka je bere z dat, takže nová
pobočka v Heliosu se objeví sama, bez nové verze aplikace.

V Heliosu je uložený jen **útvar** (`subjekty.reference_subjektu`), pětimístný
kód typu `12211`. **Pobočku z něj odvozuje API druhou číslicí:**

| Číslice | Pobočka |
|---|---|
| 1 | Brno |
| 2 | Čestlice |
| 3 | Kongresové Centrum |
| 4 | Česká |
| 5 | Bubeneč |

Kód s neznámou druhou číslicí (v datech je například `10005`) dostane
`branch: null`; appka takovou zakázku ukáže jako „Bez pobočky", nezahazuje ji.
Stejně tak zakázka bez vyplněného zpracovatele nemá `department`
a zakázka bez vyplněného typu nemá `orderType`.

Odvození patří na server schválně - kdyby pravidlo přestalo platit nebo
přibyla pobočka, mění se to na jednom místě.

## Příjem vozidla

Checklist, co má technik při příjmu na voze zkontrolovat. Kontroly jsou
v číselníku v databázi (`prijem_kontroly_ciselnik`) - nová kontrola se
v telefonech objeví sama a hned je povinná. Jeden příjem na zakázku;
vzniká první vyplněnou položkou.

| Endpoint | Co dělá |
|---|---|
| `GET /orders/{id}/intake` | příjem zakázky; u nezahájeného prázdný checklist |
| `PUT /orders/{id}/intake/items/{kod}` | změna jedné položky, vrací celý příjem |
| `POST /orders/{id}/intake/complete` | dokončení - jen s vyplněnými povinnými body |
| `DELETE /orders/{id}/intake/complete` | znovuotevření dokončeného příjmu |

```json
{
  "status": "in_progress",
  "startedBy": "Jan Dvořák",
  "startedAt": "2026-09-15T08:02:11",
  "completedBy": null,
  "completedAt": null,
  "missing": 1,
  "items": [
    {
      "code": "brzdy",
      "label": "Brzdy: destičky, kotouče, hadičky",
      "type": "check",
      "required": true,
      "checked": true,
      "value": null,
      "note": "Opotřebené destičky vpředu",
      "changedBy": "Jan Dvořák",
      "changedAt": "2026-09-15T08:05:40"
    },
    {
      "code": "stk",
      "label": "Datum platnosti STK",
      "type": "date",
      "required": true,
      "checked": false,
      "value": null,
      "note": null,
      "changedBy": null,
      "changedAt": null
    }
  ]
}
```

- `status`: `not_started` · `in_progress` · `completed`.
- `type`: `check` se zaškrtává (`checked`), `date` se vyplňuje datem
  `RRRR-MM-DD` ve `value` (platnost STK).
- PUT posílá jen to, co se mění: `{"checked": true}`, `{"value": "2027-05-31"}`
  nebo `{"note": "…"}` (`null` smaže). Aplikace změnu ukáže hned a posílá
  je po jedné za sebou.
- Dokončit bez vyplněného checklistu: `422` `intake_incomplete` se seznamem
  chybějících bodů v `message`. Změna dokončeného příjmu: `409`
  `intake_completed`. Neznámá nebo vyřazená kontrola: `404`.
- `required: false` má jen vyplněná kontrola, která byla mezitím
  z číselníku vyřazena - zůstává vidět, ale dokončení neblokuje.

## Fotodokumentace

Fotky **nepocházejí z Heliosu** - jsou to naše data jako stav a poznámky.
Soubory neleží na RENDCAPPu, ale ve sdílené složce na souborovém serveru
(`FOTO_ADRESAR` služby, dnes `\\renocar.local\share\Foto-doc` na RENDCFILE):

```
Foto-doc\<pobočka>\<číslo zakázky>\<kategorie>\<čas>-<id>.jpg
```

Pobočka je složka zvolená v nastavení aplikace (parametr `branch`); bez
volby rozhodne pořadač zakázky (`poradace.slozka`) a bez něj `Nezarazeno`. **Telefon na sdílenou složku nesahá** - posílá fotku službě
a stahuje ji přes ni, vždy s přihlášením.

Kategorie (`category`): `exterier` · `poskozeni` · `kola` · `stk` ·
`interier` · `tachometr` · `vin` · `ostatni`.

| Endpoint | Co dělá |
|---|---|
| `GET /orders/{id}/photos` | seznam fotek zakázky, nejnovější první |
| `POST /orders/{id}/photos?category=…&branch=…` | nahrání; tělo je JPEG (`Content-Type: image/jpeg`), vrací `201` a fotku. `branch` je nepovinný |
| `GET /photos/branches` | složky poboček ve Foto-doc (`["Brno", "KCP", …]`) pro nastavení |
| `GET /photos/{photoId}` | soubor fotky (`image/jpeg`) |
| `DELETE /photos/{photoId}` | smaže soubor i záznam, `204` |

```json
{
  "id": "5f0c2a9d1e7b44c8a3d6e1f2",
  "category": "poskozeni",
  "size": 512384,
  "uploadedBy": "Jan Dvořák",
  "uploadedAt": "2026-09-15T10:30:12"
}
```

- Autor a čas bere server z tokenu a ze svých hodin, ne z telefonu.
- Aplikace fotku před odesláním srovná podle EXIFu, zmenší (delší strana
  2000 px) a uloží jako JPEG 85 - kolem půl megabajtu. Server přijme jen
  JPEG do 15 MB.
- `branch` musí být existující složka ve Foto-doc (velikost písmen
  nerozhoduje), jinak `400` `unknown_branch` - překlep ani stará volba
  v telefonu nezaloží novou složku. Seznam poboček vynechává `Nezarazeno`
  a skryté složky.
- Bez `FOTO_ADRESAR` vrací všechny fotkové endpointy `503`
  (`photo_storage_unavailable`); nepovedený zápis na souborový server `502`
  (`photo_storage_failed`). Obě chyby mají srozumitelnou `message`.

## Protokol zakázky

**POST /orders/{id}/protocol** - vytvoří (přepíše) PDF protokol zakázky ve
složce zakázky na Foto-doc a vrátí ho jako dokument (stejný tvar jako
položka `GET /orders/{id}/documents`), takže jde rovnou stáhnout přes
`GET /orders/{id}/documents/{docId}`. Jinak se protokol obnovuje sám po
změnách zakázky. `409` s kódem `protocol_locked`, když ho má někdo
otevřený; `503` bez úložiště.

## Ostatní dokumentace

PDF, skeny, tabulky a cokoli dalšího ze složky zakázky ve Foto-doc, **co
neleží ve složkách kategorií fotek** (`Exterier`, `VIN`...). Nemá tabulku
v databázi - služba čte složku, takže soubor vložený kolegou z počítače je
v aplikaci hned. Aplikace je ukazuje v kategorii Ostatní dokumentace.

| Endpoint | Co dělá |
|---|---|
| `GET /orders/{id}/documents` | dokumenty zakázky ze všech poboček, nejnovější první |
| `POST /orders/{id}/documents?name=…&branch=…` | nahrání; tělo je soubor (`Content-Type: application/octet-stream`), jde do složky `Ostatni`; vrací `201` |
| `GET /orders/{id}/documents/{docId}` | soubor dokumentu se správným `Content-Type` |

```json
{
  "id": "S0NQL09zdGF0bmkvUHJvdG9rb2wucGRm",
  "name": "Protokol.pdf",
  "folder": "Ostatni",
  "size": 245120,
  "modifiedAt": "2026-09-21T10:15:00"
}
```

- `id` je umístění souboru (pobočka a cesta) v base64url. Služba ho pustí jen
  do složky zakázky z adresy, ne do složek kategorií fotek.
- `folder` je podsložka ve složce zakázky (`Ostatni`, `Faktury/2026`),
  `null` = přímo ve složce zakázky.
- Nahrát jde pdf, jpg, jpeg, png, heic, doc, docx, xls, xlsx, txt a csv do
  25 MB, jinak `400` `unsupported_document`. Stejné jméno nic nepřepíše,
  uloží se jako `Protokol (2).pdf`. `branch` funguje stejně jako u fotek.
- Mazání z aplikace není.

## Provoz

### GET /health

Mimo `/api` a **bez přihlášení** - pro monitoring a pro přihlašovací
obrazovku aplikace, která podle něj ukazuje „ONLINE" nebo „Server
nedostupný".

```json
{ "stav": "ok", "posledniSynchronizace": "2026-09-21T12:05:03.000Z", "chybaSynchronizace": null }
```

`posledniSynchronizace` je konec posledního běhu. Posílá se tak, jak leží
v databázi, s příponou `.000Z` - číslice jsou ale místní čas serveru
(viz *Časy* v PROVOZ.md), `Z` tu neznamená UTC.

### POST /sync

Ruční načtení zakázek z Heliosu - tlačítko v hlavičce seznamu zakázek.
Nejvýš **jednou za minutu pro celou dílnu**; další volání dostane `429`
s hláškou, za kolik vteřin to zkusit. Když už přenos běží (pětiminutový
časovač), počká se na jeho výsledek a na Helios nejde druhý dotaz.

```json
{ "pocet": 1460 }
```

## Co ještě není vyřešené

- **Změny od kolegů hned.** Seznam se obnovuje každou minutu, okamžité
  doručení (websocket, notifikace) zatím není.
- **Offline zápisy.** Posun stavu bez signálu se dnes ztratí. Až bude potřeba,
  přibude fronta v appce a `409` se bude řešit sloučením.
