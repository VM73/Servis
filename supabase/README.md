# supabase/ – záloha sdíleného projektu

Supabase projekt **servisní záznamy** (`pqehuuamgecmdmrdhmza`) sdílí čtyři appky:
Servisní záznamy (toto repo), Klima postupy (VM73/Klima), Kalibrace (vlastní schéma `kalibrace`)
a Oprávnění (vlastní schéma `opravneni`, appka na vm73-prace.github.io).
Proto je jeho záloha celá tady, i pro Klimu, Kalibraci a Oprávnění.
Kuchařka se přesunula do projektu mtb-servis (schéma `kucharka`) – záloha je v repu VM73/mtb-servis.

| Soubor | Co obsahuje |
|---|---|
| `schema.sql` | tabulky, omezení, indexy, funkce, triggery, RLS politiky, Storage buckety a jejich politiky |
| `functions/servis/index.ts` | Edge Function `servis` – diktát ze Siri zkratky, přepis pole, cesta zpět (OpenAI) |
| `functions/klima/index.ts` | Edge Function `klima` – rozdělení nadiktovaného postupu do kroků |
| `functions/opravneni-vycteni/` | Edge Function `opravneni-vycteni` – AI vyčtení dokladu o oprávnění (Claude Haiku); `index.ts` + logika `vycteni.js` |
| `migrations/` | změny DB po snímku (spouštět přes konektor Supabase po Vladanově souhlasu, bez konektoru v SQL Editoru) |

Snímek stažen 2026-11-14 čtením přes konektor Supabase – v Supabase se nic neměnilo.
Obnoveno 2026-11-23 (týdenní kontrola): odebrána Kuchařka, doplněno schéma `opravneni` a funkce `opravneni-vycteni`.
Ověřeno 2026-12-07: struktura shodná s DB, do zálohy doplněna práva (GRANT).
Verze Edge Functions v době snímku: `servis` v17, `klima` v7, `opravneni-vycteni` v7.
Kód funkcí je přepsán z výpisu konektoru; před prvním nasazením z repa ho porovnej
s editorem v Supabase (Edge Functions → funkce → Code).

**Žádná data ani klíče.** Secrets (OPENAI_API_KEY, ANTHROPIC_API_KEY, SHORTCUT_TOKEN,
OWNER_USER_ID, OPRAVNENI_ANTHROPIC_API_KEY, …) jsou jen v Supabase → Edge Functions → Secrets.

## Záměrné výjimky z advisoru
- `kalibrace.upozorneni_data`, `opravneni.upozorneni_data`, `opravneni.zapis_upozorneni` smí volat `anon` –
  upozornění běží bez přihlášení a funkce ověřují token (hash v `kalibrace.nastaveni` / `opravneni.tajne`).
- SECURITY DEFINER funkce pro přihlášené (`*_smi`, `je_spravce`, `muj_technik`, `moje_role`, …) jsou pomocníci RLS;
  `opravneni.ai_zacni` / `ai_dokonci` navíc kontrolují `je_spravce()`.
- `opravneni.tajne` má RLS bez politik – záměr, přes API nedostupná.

## Pravidlo pro další změny
1. Změnu databáze napsat jako nový soubor `migrations/RRRRMMDDHHMM_popis.sql`.
2. Spustit přes konektor Supabase (po Vladanově souhlasu; bez konektoru v SQL Editoru) a ověřit druhým uživatelem (RLS).
3. Obnovit `schema.sql` (nechat Clauda stáhnout znovu).
4. Změnu Edge Function nejdřív v repu, pak nasadit – ne naopak.
