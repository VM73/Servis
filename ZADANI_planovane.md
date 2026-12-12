# ZADÁNÍ: plánované výjezdy v appce Servis (etapa 3B, rozhodnuto 12. 12. 2026)

**Hotovo, když:** řádek `zaznamy` se `stav = 'planovano'` se technikovi ukáže nahoře v oddílu Plánované se štítkem Plánováno; tlačítko Dokončit otevře předvyplněný formulář a po uložení je záznam `hotovo`; exporty a souhrny hodin/km plánované nepočítají; stávající záznamy a chování beze změny.

## Kontext
- Kancelářský agent (repo vm73-prace/kancelar-agent) bude do `public.zaznamy` zapisovat naplánované výjezdy (účet agent-kancelar@davidservis.cz, role kancelar) – AŽ PO nasazení této verze appky.
- **Migrace už proběhla 12. 12. 2026 přes konektor** (projekt pqehuuamgecmdmrdhmza, název `zaznamy_stav_pozadavek`), ověřeno: 53 řádků `hotovo`:
```sql
alter table public.zaznamy
  add column stav text not null default 'hotovo'
    check (stav in ('planovano','hotovo')),
  add column pozadavek text;
comment on column public.zaznamy.stav is
  'planovano = výjezd naplánovaný agentem/kanceláří, hotovo = provedená práce';
comment on column public.zaznamy.pozadavek is
  'ID požadavku kancelářského agenta (P-RRRR-NNN)';
```
- **Druhá migrace (RLS) proběhla 12. 12. 2026** (`zaznamy_rls_uprava_planovane`), ověřeno v pg_policies – plánovaný záznam smí upravit (Dokončit) každý s rolí, i když není v `technici`:
```sql
alter policy "firma - uprava" on public.zaznamy
  using (
    (user_id = (select auth.uid()))
    or (moje_role() = any (array['admin','kancelar']))
    or ((moje_role() is not null) and (moje_jmeno() = any (technici)))
    or ((moje_role() is not null) and (stav = 'planovano'))
  )
  with check (moje_role() is not null);
```
  → obě ulož do `supabase/migrations/` (20261212_…, stejný obsah) a doplň `supabase/schema.sql`. NESPOUŠTĚT znovu. Mazání beze změny.
- Pozor na kolizi názvů: v `index.html` je objekt filtrů `const stav = {…}` (ř. ~981) – pole záznamu je `z.stav`, nepleť si je.

## Úkol
1. `SLOUPCE` (ř. ~971) doplnit o `stav,pozadavek`.
2. Seznam: nahoře oddíl **Plánované** (řazeno podle `datum_zasahu`, nejbližší nahoře), karta se štítkem **Plánováno** (modrý) + datum, zákazník, místo, předmět; DNES/ZÍTRA zvýraznit. Pod tím běžný seznam jen `hotovo`. Filtry (technik, typ, období, hledání) platí i pro Plánované; hledání plánované ukáže se štítkem.
3. **Dokončit** na kartě plánovaného → otevře formulář předvyplněný z řádku (typ, účtování, akce, zákazník, místo, zařízení, předmět, datum); technik doplní technici/hodiny/km/úkony/materiál/fotky a Uloží → UPDATE téhož řádku `stav = 'hotovo'` (žádný nový řádek). Datum lze změnit. Zrušení formuláře nic nemění.
4. Běžná úprava plánovaného (bez Dokončit) zůstane `planovano`.
5. Souhrny hodin, km, člověkohodin a statistiky, export do Excelu (CSV) i do textu: jen `hotovo` (plánované vynechat). V Nastavení/exportu volitelně zaškrtávátko „včetně plánovaných“ NE – nedělat.
6. Nový záznam z appky = `hotovo` (výchozí z DB, nic neposílat).
7. `?debug=1`: log počtu plánovaných a klik Dokončit (id).
8. Verze 32 v `index.html` + `CACHE` v `sw.js`.

## Testy
- Playwright iPhone 13, Pixel 7, 320/390 px – celá sada + nové: plánovaný řádek v oddílu Plánované, Dokončit → hotovo, export bez plánovaných, souhrny bez plánovaných.
- Test na ostrých datech jen čtením; pro živou zkoušku vlož 1 plánovaný testovací řádek POUZE po souhlasu Vladana a po testu ho smaž (nebo nech kancelářského agenta, až bude 3C hotová).
- Druhý (neadmin) uživatel: vidí plánované a smí Dokončit i bez svého jména v `technici` (nová RLS); hotový cizí záznam dál upravit nesmí. Při Dokončit předvyplň přihlášeného technika do `technici`. Další změny RLS jen po souhlasu Vladana.

## Náklady
Supabase 0 (sloupce už jsou), GitHub Pages 0, OpenAI 0 (přepis se nemění). Claude Code ~45–60 min.

## Konec sezení
CLAUDE.md (stav v32, další krok = etapa 3C v kancelar-agent), commit bez diakritiky, push (= nasazení na Pages). Shrnutí napiš i do `C:\Agent\kancelar-agent\_pro_chat\posledni.md`.
