# Servisní záznamy

Mobilní PWA pro HVAC techniky: záznamy ze servisních výjezdů a montáží, i hlasem (Siri / mikrofon), s fotkami, výkazem hodin a km.

## Zadání
- Kdo: technici firmy, každý vlastní účet; admin = Vladan. Vladan na iPhonu, ostatní technici na Androidu.
- Kde běží: GitHub Pages https://vm73.github.io/Servis/ + Supabase (sdílený projekt, viz níže) + OpenAI přes Edge Function.
- Hotovo když: záznam jde vytvořit z iPhonu (Siri zkratka i formulář) a z Androidu, je vidět všem technikům a adminovi, export do Excelu/textu funguje.

## Stack a nasazení
- Jeden soubor `index.html` (HTML + CSS + JS), `sw.js` (cache `servis-vN`), `manifest.webmanifest`, ikony `icon-180.png`, `icon-512.png`.
- Supabase JS z cdn.jsdelivr.net, Publishable key v `index.html`. **Nikdy** secret / service_role klíč do appky ani do repa.
- Edge Function `servis` (OpenAI): `?akce=prepis&pole=…` přepis nahrávky a rozdělení textu do polí. Klíč OpenAI jen v Supabase Secrets.
- Nasazení: soubory do kořene repa → GitHub Pages. Při každé změně zvýšit číslo verze v `index.html` **i** `CACHE` v `sw.js`.

## Sdílený Supabase projekt
- Projekt `pqehuuamgecmdmrdhmza` sdílí 4 appky: Servis, Klima postupy (repo VM73/Klima), Kalibrace (schéma `kalibrace`, aplikace `kalibrace`), Oprávnění (schéma `opravneni`, aplikace `opravneni`, Edge Function `opravneni-vycteni`). Kuchařka se přesunula do projektu mtb-servis.
- Přístup podle appky: `profily.aplikace` (pole hodnot `servis` / `klima` / `kalibrace` / `opravneni`). RLS každé tabulky musí kontrolovat svou appku, ne jen `aktivni`.
- Tabulky této appky: `zaznamy`, `technici`, `profily`; Storage `fotky`, `nahravky`. RPC: `nastav_muj_token`, `prejmenuj_technika`.

## Data
- Typ záznamu: servis / montáž. Montáž = jeden záznam na den; vícedenní akce se zadá rozsahem od–do, hodiny po dnech zvlášť.
- Pole: místo, zákazník, zařízení, úkony (rychlé volby: pájení, vakuování, revize PPK/TČ/VZT/chladicího zařízení…), materiál, náhradní díly, hodiny (sdílené technici), cesta tam / zpět (hodiny zvlášť), km (podle auta), fotky.
- Fakturace: „dle CN“ nebo „dle smlouvy“ = bez hodin, km, materiálu a dílů; oprava = hodiny + díly + materiál.
- Technici s celým jménem.

## Pravidla
- **Dopad na náklady a limity:** u každé úpravy předem zvážit a v souhrnu oznámit dopad na Claude (tokeny), GitHub (Actions minuty, Pages), Supabase (DB, Storage, Edge Functions – free tier), OpenAI/Anthropic API (cena za volání). Když se nic nemění, napsat „bez dopadu“.
- Nejjednodušší řešení, měnit jen to, co úkol vyžaduje (chirurgické změny, cílené záměny v `index.html`, ne přepis souboru).
- UI česky, iOS vzhled, použitelné od 320 px, Android i iPhone.
- Diagnostika: `?debug=1` zapne podrobný výpis (přihlášení, chyby), číslo verze viditelné v Nastavení.
- České názvy akcí ve Zkratkách iOS neodhadovat: neověřený název označit a vyžádat screenshot.
- PowerShell příkazy přesně, s `try/catch`, který vypíše status i tělo chyby.

## Testy
- Playwright: **iPhone 14 Pro Max (430×932, DPR 3, safe-area nahoře 59 px kvůli Dynamic Island, dole 34 px) = hlavní zařízení Vladana**, iPhone 13, Pixel 7, šířky 320 / 390 px; po každé změně celá sada.
- Sada `tests/test_planovane.py` (`python tests\test_planovane.py`): Supabase je nahrazená falešnými daty (page.route), ostrá DB se nečte ani nemění; safe-area se dosazuje do `env()` (Chromium ji neemuluje). Hlídá i, že nic nezajede pod horní lištu ani pod spodní okraj (seznam, Plánované, Dokončit, formulář).
- SQL a RLS ověřit i druhým (neadmin) uživatelem a uživatelem, který má jen `klima`.

## Stav
- **Verze 32 (12. 12. 2026, etapa 3B – plánované výjezdy):** sloupce `zaznamy.stav` ('planovano'/'hotovo', výchozí hotovo) a `pozadavek` (P-RRRR-NNN agenta); RLS „firma - uprava“ pustí ke `stav='planovano'` každého s rolí (migrace `supabase/migrations/20261212105120_…`, `…105437_…`, spuštěné 12. 12.). V seznamu nahoře oddíl **Plánované** (od nejbližšího, štítek Plánováno + Dnes/Zítra, požadavek na kartě, tlačítko **Dokončit**); filtry a hledání platí i pro ně. Dokončit = formulář předvyplněný z řádku (datum zůstává, jde změnit; prázdní technici → přihlášený), uložení = UPDATE téhož řádku `stav='hotovo'`; běžná úprava plánovaného zůstane planovano; nový záznam stav neposílá. Souhrny, kalendář/vytížení a exporty (CSV, text) jen hotovo (`hotoveVyberu()`). Pozor: `stav` = objekt filtrů, pole záznamu je `z.stav` (`jePlan(z)`). `?debug=1` loguje počet plánovaných a Dokončit (id).
- **Další krok: etapa 3C v kancelar-agent** (agent zapisuje plánované výjezdy do `zaznamy`). Živou zkoušku s plánovaným řádkem v ostré DB udělá chat po nasazení nebo agent v 3C.
- Verze 31: v Nastavení → Uživatelé přepínače aplikací Servis a Klima – mění `profily.aplikace`, ostatní hodnoty zachová; sám sobě Servis odebrat nejde). v30: schválený účet bez `servis` vidí hlášku „Účet nemá přístup k Servisu“.
- Plánováno: propojení s plánovačem výjezdů (záznam ↔ naplánovaný termín), servisní list předvyplněný z plánu, podpis zákazníka, bez cen na místě.

## Supabase v repu
- `supabase/schema.sql` + `supabase/functions/{servis,klima,opravneni-vycteni}/` – snímek celého sdíleného projektu (2026-11-14, obnoven 2026-11-23), postup změn v `supabase/README.md`.
- Změny DB jen novou migrací v `supabase/migrations/`, funkce nejdřív v repu, pak nasadit.
- Přístupy v Edge Functions (od 2026-11-14): `servis` zápis záznamu a cesty zpět jen s `'servis'` v `profily.aplikace`, přepis pole se `servis` nebo `klima`; `klima` jen schválený účet s `klima` (`klima_smi()`). Verify JWT zůstává vypnuté – funkce ověřují samy.

## Otevřené otázky
- README je prázdné – doplnit odkaz na appku a popis.

## Neměnit
- Strukturu tabulek a RLS bez SQL migrace a otestování druhým uživatelem.
- Publishable key a URL Supabase (sdílí je i Klima, Kalibrace a Oprávnění).
