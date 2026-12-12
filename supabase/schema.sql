-- =====================================================================
-- Supabase projekt "servisní záznamy" (ref pqehuuamgecmdmrdhmza)
-- Sdílený projekt: Servisní záznamy, Klima postupy, Kalibrace, Oprávnění.
-- Snímek schématu stažený 2026-11-14, doplněn o schéma kalibrace 2026-11-16 (jen čtení, nic nebylo změněno).
-- 2026-11-23: Kuchařka odebrána (přesunuta do projektu mtb-servis, schéma kucharka),
--             doplněno schéma opravneni (čtením přes konektor, v DB se nic neměnilo).
-- 2026-12-07: doplněna práva (GRANT) k tabulkám opravneni a k funkcím public.
-- 2026-12-12: zaznamy.stav (planovano/hotovo) + pozadavek, politika "firma - uprava" i pro plánované (migrace 20261212*).
-- Slouží jako záloha a zdroj pravdy; změny dělat novou migrací
-- v supabase/migrations/ a tento soubor pak obnovit.
-- Neobsahuje data ani klíče.
-- =====================================================================

-- ---------- Rozšíření ----------
create extension if not exists pg_trgm with schema extensions;
create extension if not exists unaccent with schema extensions;
create extension if not exists pgcrypto with schema extensions;

-- =====================================================================
-- SERVIS (servisní záznamy)
-- =====================================================================
create table public.profily (
  id uuid not null,
  email text,
  role text not null default 'technik'::text,
  aktivni boolean not null default false,
  token_hash text,
  vytvoreno timestamp with time zone not null default now(),
  aplikace text[] not null default '{}'::text[]
);
alter table public.profily add constraint profily_pkey PRIMARY KEY (id);
alter table public.profily add constraint profily_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table public.profily add constraint profily_role_check CHECK ((role = ANY (ARRAY['admin'::text, 'kancelar'::text, 'technik'::text])));
alter table public.profily add constraint profily_token_hash_key UNIQUE (token_hash);

create table public.technici (
  id uuid not null default gen_random_uuid(),
  user_id uuid default auth.uid(),
  jmeno text not null,
  ja boolean not null default false,
  aktivni boolean not null default true,
  vytvoreno timestamp with time zone not null default now(),
  ucet uuid
);
alter table public.technici add constraint technici_pkey PRIMARY KEY (id);
alter table public.technici add constraint technici_ucet_fkey FOREIGN KEY (ucet) REFERENCES profily(id) ON DELETE SET NULL;
alter table public.technici add constraint technici_ucet_key UNIQUE (ucet);
alter table public.technici add constraint technici_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
CREATE UNIQUE INDEX technici_jmeno_firma ON public.technici USING btree (lower(jmeno));

create table public.zaznamy (
  id uuid not null default gen_random_uuid(),
  user_id uuid not null default auth.uid(),
  vytvoreno timestamp with time zone not null default now(),
  upraveno timestamp with time zone not null default now(),
  datum_zasahu date not null default CURRENT_DATE,
  misto text,
  zakaznik text,
  zarizeni text,
  predmet text,
  material text,
  nahradni_dily text,
  prace_hod numeric(5,2),
  cesta_tam_hod numeric(5,2),
  cesta_zpet_hod numeric(5,2),
  prepis text,
  audio_cesta text,
  fotky text[] not null default '{}'::text[],
  ke_kontrole boolean not null default false,
  hledani text,
  typ text not null default 'servis'::text,
  akce text,
  cesta_km numeric(7,1),
  skupina uuid,
  servisni_ukony text,
  uctovani text,
  technici text[] not null default '{}'::text[],
  hodiny_technici jsonb,
  stav text not null default 'hotovo'::text,
  pozadavek text
);
comment on column public.zaznamy.stav is 'planovano = výjezd naplánovaný agentem/kanceláří, hotovo = provedená práce';
comment on column public.zaznamy.pozadavek is 'ID požadavku kancelářského agenta (P-RRRR-NNN)';
alter table public.zaznamy add constraint zaznamy_pkey PRIMARY KEY (id);
alter table public.zaznamy add constraint zaznamy_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table public.zaznamy add constraint zaznamy_cesta_km_check CHECK ((cesta_km >= (0)::numeric));
alter table public.zaznamy add constraint zaznamy_cesta_tam_hod_check CHECK ((cesta_tam_hod >= (0)::numeric));
alter table public.zaznamy add constraint zaznamy_cesta_zpet_hod_check CHECK ((cesta_zpet_hod >= (0)::numeric));
alter table public.zaznamy add constraint zaznamy_prace_hod_check CHECK ((prace_hod >= (0)::numeric));
alter table public.zaznamy add constraint zaznamy_hodiny_technici_objekt CHECK (((hodiny_technici IS NULL) OR (jsonb_typeof(hodiny_technici) = 'object'::text)));
alter table public.zaznamy add constraint zaznamy_typ_check CHECK ((typ = ANY (ARRAY['servis'::text, 'montaz'::text])));
alter table public.zaznamy add constraint zaznamy_stav_check CHECK ((stav = ANY (ARRAY['planovano'::text, 'hotovo'::text])));
alter table public.zaznamy add constraint zaznamy_uctovani_check CHECK (((uctovani IS NULL) OR (uctovani = ANY (ARRAY['cn'::text, 'smlouva'::text]))));
CREATE INDEX zaznamy_hledani_trgm ON public.zaznamy USING gin (hledani gin_trgm_ops);
CREATE INDEX zaznamy_skupina ON public.zaznamy USING btree (skupina) WHERE (skupina IS NOT NULL);
CREATE INDEX zaznamy_technici ON public.zaznamy USING gin (technici);
CREATE INDEX zaznamy_typ_datum ON public.zaznamy USING btree (user_id, typ, datum_zasahu DESC);
CREATE INDEX zaznamy_uzivatel_datum ON public.zaznamy USING btree (user_id, datum_zasahu DESC);

-- =====================================================================
-- KLIMA POSTUPY
-- =====================================================================
create table public.klima_vyrobci (
  id text not null default (gen_random_uuid())::text,
  nazev text not null,
  vytvoreno timestamp with time zone not null default now()
);
alter table public.klima_vyrobci add constraint klima_vyrobci_pkey PRIMARY KEY (id);

create table public.klima_postupy (
  id text not null default (gen_random_uuid())::text,
  vyrobce_id text not null,
  nazev text not null,
  kroky text[] not null default '{}'::text[],
  upozorneni text not null default ''::text,
  upraveno timestamp with time zone not null default now(),
  upravil uuid default auth.uid()
);
alter table public.klima_postupy add constraint klima_postupy_pkey PRIMARY KEY (id);
alter table public.klima_postupy add constraint klima_postupy_vyrobce_id_fkey FOREIGN KEY (vyrobce_id) REFERENCES klima_vyrobci(id) ON DELETE RESTRICT;
CREATE INDEX klima_postupy_vyrobce ON public.klima_postupy USING btree (vyrobce_id);

-- =====================================================================
-- FUNKCE
-- =====================================================================
-- Přístup Servis: role z profilu, jen aktivní a s 'servis' v aplikace
CREATE OR REPLACE FUNCTION public.moje_role()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select role from public.profily
  where id = (select auth.uid()) and aktivni and 'servis' = any(aplikace);
$function$
;

CREATE OR REPLACE FUNCTION public.moje_jmeno()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jmeno from public.technici where ucet = (select auth.uid()) limit 1;
$function$
;

-- Přístup Klima: aktivní a s 'klima' v aplikace
CREATE OR REPLACE FUNCTION public.klima_smi()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from public.profily
    where id = (select auth.uid()) and aktivni and 'klima' = any(aplikace));
$function$
;

CREATE OR REPLACE FUNCTION public.nastav_muj_token(hash text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.profily set token_hash = hash
   where id = (select auth.uid()) and aktivni;
$function$
;

CREATE OR REPLACE FUNCTION public.prejmenuj_technika(stare text, nove text)
 RETURNS integer
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  with u as (
    update public.zaznamy
       set technici = array_replace(technici, stare, nove),
           hodiny_technici = case when hodiny_technici ? stare
             then (hodiny_technici - stare) || jsonb_build_object(nove, hodiny_technici -> stare)
             else hodiny_technici end
     where stare = any(technici) and public.moje_role() = 'admin'
    returning 1
  )
  select count(*)::integer from u;
$function$
;

CREATE OR REPLACE FUNCTION public.novy_uzivatel()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  insert into public.profily (id, email) values (new.id, new.email)
  on conflict (id) do nothing;
  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.zaznamy_pred_ulozenim()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  new.upraveno := now();
  new.hledani  := lower(extensions.unaccent(concat_ws(' ',
                    new.akce, new.misto, new.zakaznik, new.zarizeni, new.predmet,
                    new.servisni_ukony, new.material, new.nahradni_dily,
                    array_to_string(new.technici, ' '), new.prepis)));
  return new;
end;
$function$
;

-- Práva funkcí (stav v DB 2026-12-07; nahrazuje migraci 202611161200 při obnově ze zálohy)
revoke execute on function public.moje_role(), public.moje_jmeno(), public.klima_smi(), public.nastav_muj_token(text) from public, anon;
grant execute on function public.moje_role(), public.moje_jmeno(), public.klima_smi(), public.nastav_muj_token(text) to authenticated, service_role;
revoke execute on function public.novy_uzivatel() from public, anon, authenticated;
grant execute on function public.novy_uzivatel() to service_role, supabase_auth_admin;

-- =====================================================================
-- TRIGGERY
-- =====================================================================
CREATE TRIGGER novy_uzivatel AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION novy_uzivatel();
CREATE TRIGGER zaznamy_pred_ulozenim BEFORE INSERT OR UPDATE ON public.zaznamy FOR EACH ROW EXECUTE FUNCTION zaznamy_pred_ulozenim();

-- =====================================================================
-- RLS
-- =====================================================================
alter table public.profily enable row level security;
alter table public.technici enable row level security;
alter table public.zaznamy enable row level security;
alter table public.klima_vyrobci enable row level security;
alter table public.klima_postupy enable row level security;

-- ---------- Servis ----------
create policy "profily - cteni" on public.profily as PERMISSIVE for SELECT to authenticated
  using (((id = ( SELECT auth.uid() AS uid)) OR (moje_role() IS NOT NULL)));
create policy "profily - sprava" on public.profily as PERMISSIVE for UPDATE to authenticated
  using ((moje_role() = 'admin'::text))
  with check ((moje_role() = 'admin'::text));

create policy "technici - cteni" on public.technici as PERMISSIVE for SELECT to authenticated
  using ((moje_role() IS NOT NULL));
create policy "technici - sprava" on public.technici as PERMISSIVE for ALL to authenticated
  using ((moje_role() = 'admin'::text))
  with check ((moje_role() = 'admin'::text));

create policy "firma - cteni" on public.zaznamy as PERMISSIVE for SELECT to authenticated
  using ((moje_role() IS NOT NULL));
create policy "firma - vlozeni" on public.zaznamy as PERMISSIVE for INSERT to authenticated
  with check (((user_id = ( SELECT auth.uid() AS uid)) AND (moje_role() IS NOT NULL)));
create policy "firma - uprava" on public.zaznamy as PERMISSIVE for UPDATE to authenticated
  using (((user_id = ( SELECT auth.uid() AS uid)) OR (moje_role() = ANY (ARRAY['admin'::text, 'kancelar'::text])) OR ((moje_role() IS NOT NULL) AND (moje_jmeno() = ANY (technici))) OR ((moje_role() IS NOT NULL) AND (stav = 'planovano'::text))))
  with check ((moje_role() IS NOT NULL));
create policy "firma - mazani" on public.zaznamy as PERMISSIVE for DELETE to authenticated
  using (((user_id = ( SELECT auth.uid() AS uid)) OR (moje_role() = 'admin'::text) OR ((moje_role() IS NOT NULL) AND (moje_jmeno() = ANY (technici)))));

-- ---------- Klima ----------
create policy klima_vyrobci_vse on public.klima_vyrobci as PERMISSIVE for ALL to authenticated
  using (klima_smi())
  with check (klima_smi());
create policy klima_postupy_vse on public.klima_postupy as PERMISSIVE for ALL to authenticated
  using (klima_smi())
  with check (klima_smi());

-- =====================================================================
-- STORAGE
-- =====================================================================
insert into storage.buckets (id, name, public) values ('fotky', 'fotky', false);
insert into storage.buckets (id, name, public) values ('nahravky', 'nahravky', false);

-- Servis: soubory ve složce <user_id>/…
create policy "servis - cteni souboru" on storage.objects as PERMISSIVE for SELECT to authenticated
  using (((bucket_id = ANY (ARRAY['nahravky'::text, 'fotky'::text])) AND (moje_role() IS NOT NULL)));
create policy "servis - nahrani souboru" on storage.objects as PERMISSIVE for INSERT to authenticated
  with check (((bucket_id = ANY (ARRAY['nahravky'::text, 'fotky'::text])) AND (moje_role() IS NOT NULL) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text)));
create policy "servis - mazani souboru" on storage.objects as PERMISSIVE for DELETE to authenticated
  using (((bucket_id = ANY (ARRAY['nahravky'::text, 'fotky'::text])) AND (((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text) OR (moje_role() = 'admin'::text))));

-- =====================================================================
-- KALIBRACE (vlastní schéma kalibrace, přibylo 2026-11-14 večer)
-- Přístup: aktivní profil s 'kalibrace' v profily.aplikace (kalibrace.smi()),
-- každý vidí jen své řádky (owner).
-- =====================================================================
create schema if not exists kalibrace;
grant usage on schema kalibrace to authenticated, anon;

create table kalibrace.skupiny (
  id uuid not null default gen_random_uuid(),
  owner uuid not null default auth.uid(),
  nazev text not null,
  typ text not null default 'jiny'::text,
  min_platnych integer not null default 1,
  poradi integer not null default 0,
  created_at timestamp with time zone not null default now(),
  vsechny_platne boolean not null default false
);
alter table kalibrace.skupiny add constraint skupiny_pkey PRIMARY KEY (id);
alter table kalibrace.skupiny add constraint skupiny_id_owner_key UNIQUE (id, owner);
alter table kalibrace.skupiny add constraint skupiny_owner_fkey FOREIGN KEY (owner) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table kalibrace.skupiny add constraint skupiny_nazev_check CHECK ((length(btrim(nazev)) > 0));
alter table kalibrace.skupiny add constraint skupiny_min_platnych_check CHECK ((min_platnych >= 1));
alter table kalibrace.skupiny add constraint skupiny_typ_check CHECK ((typ = ANY (ARRAY['anemometr'::text, 'balometr'::text, 'detektor_uniku'::text, 'dif_manometr'::text, 'jiny'::text])));
CREATE INDEX skupiny_owner_idx ON kalibrace.skupiny USING btree (owner, poradi);

create table kalibrace.pristroje (
  id uuid not null default gen_random_uuid(),
  owner uuid not null default auth.uid(),
  skupina_id uuid not null,
  vyrobce text not null default ''::text,
  model text not null,
  vyrobni_cislo text not null,
  technik text not null default ''::text,
  interval_mesicu integer not null default 12,
  doba_v_lab_dni integer not null default 14,
  predstih_dni integer,
  stav text not null default 'aktivni'::text,
  odeslano_dne date,
  ocekavany_navrat date,
  foto_path text,
  poznamka text not null default ''::text,
  created_at timestamp with time zone not null default now()
);
alter table kalibrace.pristroje add constraint pristroje_pkey PRIMARY KEY (id);
alter table kalibrace.pristroje add constraint pristroje_id_owner_key UNIQUE (id, owner);
alter table kalibrace.pristroje add constraint pristroje_owner_vyrobni_cislo_key UNIQUE (owner, vyrobni_cislo);
alter table kalibrace.pristroje add constraint pristroje_owner_fkey FOREIGN KEY (owner) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table kalibrace.pristroje add constraint pristroje_skupina_id_owner_fkey FOREIGN KEY (skupina_id, owner) REFERENCES kalibrace.skupiny(id, owner) ON DELETE RESTRICT;
alter table kalibrace.pristroje add constraint pristroje_model_check CHECK ((length(btrim(model)) > 0));
alter table kalibrace.pristroje add constraint pristroje_vyrobni_cislo_check CHECK ((length(btrim(vyrobni_cislo)) > 0));
alter table kalibrace.pristroje add constraint pristroje_interval_mesicu_check CHECK (((interval_mesicu >= 1) AND (interval_mesicu <= 120)));
alter table kalibrace.pristroje add constraint pristroje_doba_v_lab_dni_check CHECK (((doba_v_lab_dni >= 0) AND (doba_v_lab_dni <= 365)));
alter table kalibrace.pristroje add constraint pristroje_predstih_dni_check CHECK (((predstih_dni >= 0) AND (predstih_dni <= 365)));
alter table kalibrace.pristroje add constraint pristroje_stav_check CHECK ((stav = ANY (ARRAY['aktivni'::text, 'na_kalibraci'::text, 'vyrazeno'::text])));
CREATE INDEX pristroje_skupina_idx ON kalibrace.pristroje USING btree (skupina_id, owner);

create table kalibrace.kalibrace (
  id uuid not null default gen_random_uuid(),
  owner uuid not null default auth.uid(),
  pristroj_id uuid not null,
  datum_kalibrace date not null,
  platnost_do date not null,
  laborator text not null default ''::text,
  cislo_protokolu text not null default ''::text,
  protokol_path text,
  cena numeric(12,2),
  poznamka text not null default ''::text,
  created_at timestamp with time zone not null default now()
);
alter table kalibrace.kalibrace add constraint kalibrace_pkey PRIMARY KEY (id);
alter table kalibrace.kalibrace add constraint kalibrace_owner_fkey FOREIGN KEY (owner) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table kalibrace.kalibrace add constraint kalibrace_pristroj_id_owner_fkey FOREIGN KEY (pristroj_id, owner) REFERENCES kalibrace.pristroje(id, owner) ON DELETE CASCADE;
alter table kalibrace.kalibrace add constraint kalibrace_cena_check CHECK ((cena >= (0)::numeric));
alter table kalibrace.kalibrace add constraint kalibrace_check CHECK ((platnost_do >= datum_kalibrace));
CREATE INDEX kalibrace_owner_idx ON kalibrace.kalibrace USING btree (owner);
CREATE INDEX kalibrace_pristroj_idx ON kalibrace.kalibrace USING btree (pristroj_id, owner, datum_kalibrace DESC);

create table kalibrace.nastaveni (
  owner uuid not null default auth.uid(),
  email_upozorneni text,
  predstih_dni_vychozi integer not null default 30,
  token_hash text
);
alter table kalibrace.nastaveni add constraint nastaveni_pkey PRIMARY KEY (owner);
alter table kalibrace.nastaveni add constraint nastaveni_token_hash_key UNIQUE (token_hash);
alter table kalibrace.nastaveni add constraint nastaveni_owner_fkey FOREIGN KEY (owner) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table kalibrace.nastaveni add constraint nastaveni_token_hash_check CHECK ((token_hash ~ '^[0-9a-f]{64}$'::text));
alter table kalibrace.nastaveni add constraint nastaveni_predstih_dni_vychozi_check CHECK (((predstih_dni_vychozi >= 0) AND (predstih_dni_vychozi <= 365)));

-- Funkce (digest z pgcrypto ve schématu extensions)

CREATE OR REPLACE FUNCTION kalibrace.smi()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from public.profily
    where id = (select auth.uid()) and aktivni and 'kalibrace' = any(aplikace));
$function$;

-- Data pro upozornění (volá se bez přihlášení, chráněno tokenem z kalibrace.nastaveni)
CREATE OR REPLACE FUNCTION kalibrace.upozorneni_data(token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  vlastnik uuid;
begin
  select n.owner into vlastnik
    from kalibrace.nastaveni n join public.profily p on p.id = n.owner
   where n.token_hash = encode(extensions.digest(coalesce(token, ''), 'sha256'), 'hex')
     and p.aktivni and 'kalibrace' = any(p.aplikace);
  if vlastnik is null then
    raise exception 'neplatný token' using errcode = '28000';
  end if;
  return jsonb_build_object(
    'nastaveni', (select jsonb_build_object('email_upozorneni', n.email_upozorneni, 'predstih_dni_vychozi', n.predstih_dni_vychozi)
                    from kalibrace.nastaveni n where n.owner = vlastnik),
    'skupiny',   (select coalesce(jsonb_agg(to_jsonb(s) order by s.poradi), '[]'::jsonb) from kalibrace.skupiny s where s.owner = vlastnik),
    'pristroje', (select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) from kalibrace.pristroje x where x.owner = vlastnik),
    'kalibrace', (select coalesce(jsonb_agg(to_jsonb(k)), '[]'::jsonb) from kalibrace.kalibrace k where k.owner = vlastnik)
  );
end;
$function$;

-- Práva (stav v DB: tabulky jen authenticated, smi jen authenticated, upozorneni_data jen anon)
revoke all on all tables in schema kalibrace from public, anon;
grant select, insert, update, delete on all tables in schema kalibrace to authenticated;
revoke execute on all functions in schema kalibrace from public;
grant execute on function kalibrace.smi() to authenticated;
grant execute on function kalibrace.upozorneni_data(text) to anon;

-- RLS
alter table kalibrace.skupiny enable row level security;
alter table kalibrace.pristroje enable row level security;
alter table kalibrace.kalibrace enable row level security;
alter table kalibrace.nastaveni enable row level security;
-- stejná politika "vlastni" pro skupiny, pristroje, kalibrace, nastaveni
create policy vlastni on kalibrace.skupiny as PERMISSIVE for ALL to authenticated
  using (((owner = ( SELECT auth.uid() AS uid)) AND ( SELECT kalibrace.smi() AS smi)))
  with check (((owner = ( SELECT auth.uid() AS uid)) AND ( SELECT kalibrace.smi() AS smi)));
create policy vlastni on kalibrace.pristroje as PERMISSIVE for ALL to authenticated
  using (((owner = ( SELECT auth.uid() AS uid)) AND ( SELECT kalibrace.smi() AS smi)))
  with check (((owner = ( SELECT auth.uid() AS uid)) AND ( SELECT kalibrace.smi() AS smi)));
create policy vlastni on kalibrace.kalibrace as PERMISSIVE for ALL to authenticated
  using (((owner = ( SELECT auth.uid() AS uid)) AND ( SELECT kalibrace.smi() AS smi)))
  with check (((owner = ( SELECT auth.uid() AS uid)) AND ( SELECT kalibrace.smi() AS smi)));
create policy vlastni on kalibrace.nastaveni as PERMISSIVE for ALL to authenticated
  using (((owner = ( SELECT auth.uid() AS uid)) AND ( SELECT kalibrace.smi() AS smi)))
  with check (((owner = ( SELECT auth.uid() AS uid)) AND ( SELECT kalibrace.smi() AS smi)));

-- Storage: soubory ve složce <user_id>/…
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('kalibrace-fotky', 'kalibrace-fotky', false, 1048576, '{image/jpeg}');
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('kalibrace-protokoly', 'kalibrace-protokoly', false, 10485760, '{application/pdf,image/jpeg,image/png,image/heic}');
create policy "kalibrace - cteni souboru" on storage.objects as PERMISSIVE for SELECT to authenticated
  using (((bucket_id = ANY (ARRAY['kalibrace-protokoly'::text, 'kalibrace-fotky'::text])) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text) AND ( SELECT kalibrace.smi() AS smi)));
create policy "kalibrace - nahrani souboru" on storage.objects as PERMISSIVE for INSERT to authenticated
  with check (((bucket_id = ANY (ARRAY['kalibrace-protokoly'::text, 'kalibrace-fotky'::text])) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text) AND ( SELECT kalibrace.smi() AS smi)));
create policy "kalibrace - zmena souboru" on storage.objects as PERMISSIVE for UPDATE to authenticated
  using (((bucket_id = ANY (ARRAY['kalibrace-protokoly'::text, 'kalibrace-fotky'::text])) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text) AND ( SELECT kalibrace.smi() AS smi)))
  with check (((bucket_id = ANY (ARRAY['kalibrace-protokoly'::text, 'kalibrace-fotky'::text])) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text) AND ( SELECT kalibrace.smi() AS smi)));
create policy "kalibrace - mazani souboru" on storage.objects as PERMISSIVE for DELETE to authenticated
  using (((bucket_id = ANY (ARRAY['kalibrace-protokoly'::text, 'kalibrace-fotky'::text])) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text) AND ( SELECT kalibrace.smi() AS smi)));

-- =====================================================================
-- OPRÁVNĚNÍ (vlastní schéma opravneni, přibylo po 2026-11-16; snímek 2026-11-23)
-- Evidence oprávnění/certifikátů techniků. Přístup: aktivní profil s 'opravneni'
-- v profily.aplikace (opravneni.smi()); role spravce/technik v opravneni.uzivatele.
-- Upozornění běží bez přihlášení přes upozorneni_data/zapis_upozorneni, chráněno
-- tokenem (sha256 v opravneni.tajne) – anon EXECUTE je záměr.
-- =====================================================================
create schema if not exists opravneni;
grant usage on schema opravneni to anon, authenticated;

create table opravneni.kategorie (
  id text not null,
  nazev text not null,
  poradi integer not null default 0
);
alter table opravneni.kategorie add constraint kategorie_pkey PRIMARY KEY (id);
alter table opravneni.kategorie add constraint kategorie_id_check CHECK (((id ~ '^[a-z0-9]{2,20}$'::text) AND (id <> 'vse'::text)));
alter table opravneni.kategorie add constraint kategorie_nazev_check CHECK ((length(btrim(nazev)) > 0));

create table opravneni.druhy (
  id uuid not null default gen_random_uuid(),
  kategorie text not null,
  nazev text not null,
  vydavatel text not null default ''::text,
  popis text not null default ''::text,
  lhuta_mesicu integer,
  neurcita boolean not null default false,
  predstih_dni integer,
  vice_vyrobcu boolean not null default false,
  aktivni boolean not null default true,
  poradi integer not null default 0,
  created_at timestamp with time zone not null default now()
);
alter table opravneni.druhy add constraint druhy_pkey PRIMARY KEY (id);
alter table opravneni.druhy add constraint druhy_check CHECK ((neurcita OR (lhuta_mesicu IS NOT NULL)));
alter table opravneni.druhy add constraint druhy_kategorie_fkey FOREIGN KEY (kategorie) REFERENCES opravneni.kategorie(id) ON DELETE RESTRICT;
alter table opravneni.druhy add constraint druhy_lhuta_mesicu_check CHECK (((lhuta_mesicu >= 1) AND (lhuta_mesicu <= 240)));
alter table opravneni.druhy add constraint druhy_nazev_check CHECK ((length(btrim(nazev)) > 0));
alter table opravneni.druhy add constraint druhy_predstih_dni_check CHECK (((predstih_dni >= 0) AND (predstih_dni <= 730)));
CREATE INDEX druhy_kategorie_idx ON opravneni.druhy USING btree (kategorie, poradi);

create table opravneni.technici (
  id uuid not null default gen_random_uuid(),
  jmeno text not null,
  email text not null default ''::text,
  aktivni boolean not null default true,
  created_at timestamp with time zone not null default now()
);
alter table opravneni.technici add constraint technici_pkey PRIMARY KEY (id);
alter table opravneni.technici add constraint technici_jmeno_check CHECK ((length(btrim(jmeno)) > 0));

create table opravneni.opravneni (
  id uuid not null default gen_random_uuid(),
  technik_id uuid not null,
  druh_id uuid not null,
  cislo text not null default ''::text,
  vydavatel text not null default ''::text,
  vydano date,
  platnost_do date,
  neurcita boolean not null default false,
  vyrobci text[] not null default '{}'::text[],
  predstih_dni integer,
  objednano_na date,
  objednano_pozn text not null default ''::text,
  poznamka text not null default ''::text,
  bez_dokladu boolean not null default false,
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now()
);
alter table opravneni.opravneni add constraint opravneni_pkey PRIMARY KEY (id);
alter table opravneni.opravneni add constraint opravneni_id_technik_id_key UNIQUE (id, technik_id);
alter table opravneni.opravneni add constraint opravneni_check CHECK ((neurcita OR (platnost_do IS NOT NULL)));
alter table opravneni.opravneni add constraint opravneni_check1 CHECK (((platnost_do IS NULL) OR (vydano IS NULL) OR (platnost_do >= vydano)));
alter table opravneni.opravneni add constraint opravneni_druh_id_fkey FOREIGN KEY (druh_id) REFERENCES opravneni.druhy(id) ON DELETE RESTRICT;
alter table opravneni.opravneni add constraint opravneni_predstih_dni_check CHECK (((predstih_dni >= 0) AND (predstih_dni <= 730)));
alter table opravneni.opravneni add constraint opravneni_technik_id_fkey FOREIGN KEY (technik_id) REFERENCES opravneni.technici(id) ON DELETE RESTRICT;
CREATE INDEX opravneni_druh_idx ON opravneni.opravneni USING btree (druh_id);
CREATE INDEX opravneni_platnost_idx ON opravneni.opravneni USING btree (platnost_do);
CREATE INDEX opravneni_technik_idx ON opravneni.opravneni USING btree (technik_id);

create table opravneni.doklady (
  id uuid not null default gen_random_uuid(),
  opravneni_id uuid not null,
  technik_id uuid not null,
  path text not null,
  typ text not null default ''::text,
  nazev text not null default ''::text,
  velikost integer,
  aktualni boolean not null default true,
  nahrano timestamp with time zone not null default now()
);
alter table opravneni.doklady add constraint doklady_pkey PRIMARY KEY (id);
alter table opravneni.doklady add constraint doklady_path_key UNIQUE (path);
alter table opravneni.doklady add constraint doklady_check CHECK ((split_part(path, '/'::text, 1) = (technik_id)::text));
alter table opravneni.doklady add constraint doklady_opravneni_id_technik_id_fkey FOREIGN KEY (opravneni_id, technik_id) REFERENCES opravneni.opravneni(id, technik_id) ON DELETE CASCADE;
alter table opravneni.doklady add constraint doklady_velikost_check CHECK ((velikost >= 0));
CREATE INDEX doklady_opravneni_idx ON opravneni.doklady USING btree (opravneni_id, nahrano DESC);
CREATE INDEX doklady_technik_idx ON opravneni.doklady USING btree (technik_id);
CREATE UNIQUE INDEX doklady_jeden_aktualni ON opravneni.doklady USING btree (opravneni_id) WHERE aktualni;

create table opravneni.nastaveni (
  id integer not null default 1,
  predstih_dni integer not null default 90,
  prijemci text not null default ''::text,
  vyrobci text not null default ''::text
);
alter table opravneni.nastaveni add constraint nastaveni_pkey PRIMARY KEY (id);
alter table opravneni.nastaveni add constraint nastaveni_id_check CHECK ((id = 1));
alter table opravneni.nastaveni add constraint nastaveni_predstih_dni_check CHECK (((predstih_dni >= 0) AND (predstih_dni <= 730)));

-- token pro upozornění (jen hash), bez politik = nedostupné přes API
create table opravneni.tajne (
  id integer not null default 1,
  token_hash text
);
alter table opravneni.tajne add constraint tajne_pkey PRIMARY KEY (id);
alter table opravneni.tajne add constraint tajne_id_check CHECK ((id = 1));
alter table opravneni.tajne add constraint tajne_token_hash_check CHECK ((token_hash ~ '^[0-9a-f]{64}$'::text));

create table opravneni.uzivatele (
  user_id uuid not null,
  role text not null,
  technik_id uuid
);
alter table opravneni.uzivatele add constraint uzivatele_pkey PRIMARY KEY (user_id);
alter table opravneni.uzivatele add constraint uzivatele_check CHECK (((role = 'spravce'::text) OR (technik_id IS NOT NULL)));
alter table opravneni.uzivatele add constraint uzivatele_role_check CHECK ((role = ANY (ARRAY['spravce'::text, 'technik'::text])));
alter table opravneni.uzivatele add constraint uzivatele_technik_id_fkey FOREIGN KEY (technik_id) REFERENCES opravneni.technici(id) ON DELETE SET NULL;
alter table opravneni.uzivatele add constraint uzivatele_technik_id_key UNIQUE (technik_id);
alter table opravneni.uzivatele add constraint uzivatele_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

create table opravneni.upozorneni_log (
  id bigint generated always as identity not null,
  cas timestamp with time zone not null default now(),
  typ text not null,
  prijemce text not null,
  polozky uuid[] not null default '{}'::uuid[],
  stav text not null default 'ok'::text,
  chyba text
);
alter table opravneni.upozorneni_log add constraint upozorneni_log_pkey PRIMARY KEY (id);
alter table opravneni.upozorneni_log add constraint upozorneni_log_stav_check CHECK ((stav = ANY (ARRAY['ok'::text, 'chyba'::text])));
alter table opravneni.upozorneni_log add constraint upozorneni_log_typ_check CHECK ((typ = ANY (ARRAY['vstup'::text, 'tydenni'::text, 'souhrn'::text, 'test'::text])));
CREATE INDEX upozorneni_log_cas_idx ON opravneni.upozorneni_log USING btree (cas DESC);

-- log AI vyčtení dokladů (Edge Function opravneni-vycteni), bez obsahu dokladu
create table opravneni.ai_log (
  id bigint generated always as identity not null,
  cas timestamp with time zone not null default now(),
  user_id uuid not null default auth.uid(),
  zdroj text not null,
  typ_souboru text not null,
  velikost_b integer not null,
  model text not null,
  tokeny_vstup integer,
  tokeny_vystup integer,
  cena_usd numeric(10,6),
  stav text not null default 'probiha'::text,
  kod_chyby text,
  trvani_ms integer
);
alter table opravneni.ai_log add constraint ai_log_pkey PRIMARY KEY (id);
alter table opravneni.ai_log add constraint ai_log_kod_chyby_check CHECK ((char_length(kod_chyby) <= 60));
alter table opravneni.ai_log add constraint ai_log_stav_check CHECK ((stav = ANY (ARRAY['probiha'::text, 'ok'::text, 'chyba'::text])));
alter table opravneni.ai_log add constraint ai_log_typ_souboru_check CHECK ((typ_souboru = ANY (ARRAY['image/jpeg'::text, 'image/png'::text, 'image/webp'::text, 'image/gif'::text, 'application/pdf'::text])));
alter table opravneni.ai_log add constraint ai_log_velikost_b_check CHECK ((velikost_b >= 0));
alter table opravneni.ai_log add constraint ai_log_zdroj_check CHECK ((zdroj = ANY (ARRAY['vybrany'::text, 'ulozeny'::text])));
CREATE INDEX ai_log_cas_idx ON opravneni.ai_log USING btree (cas DESC);

-- Funkce (digest z pgcrypto ve schématu extensions)
CREATE OR REPLACE FUNCTION opravneni.smi()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from public.profily
    where id = (select auth.uid()) and aktivni and 'opravneni' = any(aplikace));
$function$
;

CREATE OR REPLACE FUNCTION opravneni.je_spravce()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select opravneni.smi() and exists (select 1 from opravneni.uzivatele
    where user_id = (select auth.uid()) and role = 'spravce');
$function$
;

CREATE OR REPLACE FUNCTION opravneni.muj_technik()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select u.technik_id from opravneni.uzivatele u
   where u.user_id = (select auth.uid()) and u.role = 'technik' and opravneni.smi();
$function$
;

CREATE OR REPLACE FUNCTION opravneni.nastaveni_vypocet()
 RETURNS TABLE(predstih_dni integer, vyrobci text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select n.predstih_dni, n.vyrobci from opravneni.nastaveni n where opravneni.smi();
$function$
;

CREATE OR REPLACE FUNCTION opravneni.nastav_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin new.updated_at := now(); return new; end;
$function$
;

CREATE OR REPLACE FUNCTION opravneni.ai_zacni(zdroj text, typ_souboru text, velikost_b integer, model text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  limit_den constant int := 30;
  zacatek_dne timestamptz := date_trunc('day', now() at time zone 'Europe/Prague') at time zone 'Europe/Prague';
  pocet int;
  nove_id bigint;
begin
  if not opravneni.je_spravce() then
    raise exception 'jen správce' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtext('opravneni.ai_log'));
  select count(*) into pocet from opravneni.ai_log l where l.cas >= zacatek_dne;
  if pocet >= limit_den then
    return jsonb_build_object('limit_prekrocen', true, 'pocet', pocet, 'limit', limit_den);
  end if;
  insert into opravneni.ai_log (zdroj, typ_souboru, velikost_b, model)
  values (ai_zacni.zdroj, ai_zacni.typ_souboru, ai_zacni.velikost_b, left(ai_zacni.model, 60))
  returning id into nove_id;
  return jsonb_build_object('id', nove_id, 'pocet', pocet + 1, 'limit', limit_den);
end;
$function$
;

CREATE OR REPLACE FUNCTION opravneni.ai_dokonci(id bigint, stav text, kod_chyby text, tokeny_vstup integer, tokeny_vystup integer, cena_usd numeric, trvani_ms integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not opravneni.je_spravce() then
    raise exception 'jen správce' using errcode = '42501';
  end if;
  if ai_dokonci.stav not in ('ok', 'chyba') then
    raise exception 'stav: ok nebo chyba' using errcode = '22023';
  end if;
  update opravneni.ai_log l
     set stav = ai_dokonci.stav, kod_chyby = left(ai_dokonci.kod_chyby, 60),
         tokeny_vstup = ai_dokonci.tokeny_vstup, tokeny_vystup = ai_dokonci.tokeny_vystup,
         cena_usd = ai_dokonci.cena_usd, trvani_ms = ai_dokonci.trvani_ms
   where l.id = ai_dokonci.id and l.user_id = (select auth.uid()) and l.stav = 'probiha';
end;
$function$
;

CREATE OR REPLACE FUNCTION opravneni.over_token(token text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if coalesce(token, '') = '' or not exists (
       select 1 from opravneni.tajne t
        where t.token_hash is not null
          and t.token_hash = encode(extensions.digest(token, 'sha256'), 'hex')) then
    raise exception 'neplatný token' using errcode = '28000';
  end if;
end;
$function$
;

-- Data pro upozornění (volá se bez přihlášení, chráněno tokenem z opravneni.tajne)
CREATE OR REPLACE FUNCTION opravneni.upozorneni_data(token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform opravneni.over_token(token);
  return jsonb_build_object(
    'nastaveni', (select jsonb_build_object('predstih_dni', n.predstih_dni, 'prijemci', n.prijemci) from opravneni.nastaveni n where n.id = 1),
    'kategorie', (select coalesce(jsonb_agg(jsonb_build_object('id', k.id, 'nazev', k.nazev, 'poradi', k.poradi) order by k.poradi), '[]'::jsonb) from opravneni.kategorie k),
    'druhy', (select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'kategorie', d.kategorie, 'nazev', d.nazev, 'predstih_dni', d.predstih_dni)), '[]'::jsonb) from opravneni.druhy d),
    'technici', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'jmeno', t.jmeno, 'email', t.email, 'aktivni', t.aktivni)), '[]'::jsonb) from opravneni.technici t),
    'opravneni', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'technik_id', o.technik_id, 'druh_id', o.druh_id, 'cislo', o.cislo,
                    'platnost_do', o.platnost_do, 'neurcita', o.neurcita, 'predstih_dni', o.predstih_dni, 'objednano_na', o.objednano_na,
                    'updated_at', o.updated_at)), '[]'::jsonb) from opravneni.opravneni o),
    'log', (select coalesce(jsonb_agg(jsonb_build_object('cas', l.cas, 'typ', l.typ, 'prijemce', l.prijemce, 'polozky', l.polozky, 'stav', l.stav) order by l.cas), '[]'::jsonb)
              from opravneni.upozorneni_log l where l.cas > now() - interval '400 days')
  );
end;
$function$
;

CREATE OR REPLACE FUNCTION opravneni.zapis_upozorneni(token text, zaznamy jsonb)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  pocet int;
begin
  perform opravneni.over_token(token);
  if jsonb_typeof(zaznamy) is distinct from 'array' or jsonb_array_length(zaznamy) > 200 then
    raise exception 'zaznamy: čekám pole s nejvýš 200 položkami' using errcode = '22023';
  end if;
  insert into opravneni.upozorneni_log (typ, prijemce, polozky, stav, chyba)
  select z->>'typ', left(z->>'prijemce', 320),
         coalesce((select array_agg(p::uuid) from jsonb_array_elements_text(z->'polozky') p), '{}'),
         coalesce(z->>'stav', 'ok'), left(z->>'chyba', 1000)
    from jsonb_array_elements(zaznamy) z;
  get diagnostics pocet = row_count;
  return pocet;
end;
$function$
;

CREATE TRIGGER opravneni_updated_at BEFORE UPDATE ON opravneni.opravneni FOR EACH ROW EXECUTE FUNCTION opravneni.nastav_updated_at();

-- Práva funkcí (stav v DB 2026-11-23; PUBLIC odebráno u všech)
--   authenticated: smi, je_spravce, muj_technik, nastaveni_vypocet, ai_zacni, ai_dokonci
--   anon:          upozorneni_data, zapis_upozorneni (záměr – chráněno tokenem)
--   nikdo z API:   over_token, nastav_updated_at
revoke execute on all functions in schema opravneni from public;
grant execute on function opravneni.smi(), opravneni.je_spravce(), opravneni.muj_technik(), opravneni.nastaveni_vypocet(),
  opravneni.ai_zacni(text, text, integer, text), opravneni.ai_dokonci(bigint, text, text, integer, integer, numeric, integer) to authenticated;
grant execute on function opravneni.upozorneni_data(text), opravneni.zapis_upozorneni(text, jsonb) to anon;

-- Práva tabulek (stav v DB 2026-12-07; tajne nikdo z API, logy jen čtení)
grant select, insert, update, delete on opravneni.kategorie, opravneni.druhy, opravneni.technici, opravneni.opravneni,
  opravneni.doklady, opravneni.nastaveni, opravneni.uzivatele to authenticated;
grant select on opravneni.ai_log, opravneni.upozorneni_log to authenticated;

-- RLS (tajne: RLS bez politik = jen service_role)
alter table opravneni.ai_log enable row level security;
alter table opravneni.doklady enable row level security;
alter table opravneni.druhy enable row level security;
alter table opravneni.kategorie enable row level security;
alter table opravneni.nastaveni enable row level security;
alter table opravneni.opravneni enable row level security;
alter table opravneni.tajne enable row level security;
alter table opravneni.technici enable row level security;
alter table opravneni.upozorneni_log enable row level security;
alter table opravneni.uzivatele enable row level security;

create policy spravce on opravneni.ai_log as PERMISSIVE for SELECT to authenticated
  using (( SELECT opravneni.je_spravce() AS je_spravce));
create policy spravce on opravneni.doklady as PERMISSIVE for ALL to authenticated
  using (( SELECT opravneni.je_spravce() AS je_spravce))
  with check (( SELECT opravneni.je_spravce() AS je_spravce));
create policy technik_cte on opravneni.doklady as PERMISSIVE for SELECT to authenticated
  using ((technik_id = ( SELECT opravneni.muj_technik() AS muj_technik)));
create policy spravce on opravneni.druhy as PERMISSIVE for ALL to authenticated
  using (( SELECT opravneni.je_spravce() AS je_spravce))
  with check (( SELECT opravneni.je_spravce() AS je_spravce));
create policy technik_cte on opravneni.druhy as PERMISSIVE for SELECT to authenticated
  using (( SELECT opravneni.smi() AS smi));
create policy spravce on opravneni.kategorie as PERMISSIVE for ALL to authenticated
  using (( SELECT opravneni.je_spravce() AS je_spravce))
  with check (( SELECT opravneni.je_spravce() AS je_spravce));
create policy technik_cte on opravneni.kategorie as PERMISSIVE for SELECT to authenticated
  using (( SELECT opravneni.smi() AS smi));
create policy spravce on opravneni.nastaveni as PERMISSIVE for ALL to authenticated
  using (( SELECT opravneni.je_spravce() AS je_spravce))
  with check (( SELECT opravneni.je_spravce() AS je_spravce));
create policy spravce on opravneni.opravneni as PERMISSIVE for ALL to authenticated
  using (( SELECT opravneni.je_spravce() AS je_spravce))
  with check (( SELECT opravneni.je_spravce() AS je_spravce));
create policy technik_cte on opravneni.opravneni as PERMISSIVE for SELECT to authenticated
  using ((technik_id = ( SELECT opravneni.muj_technik() AS muj_technik)));
create policy spravce on opravneni.technici as PERMISSIVE for ALL to authenticated
  using (( SELECT opravneni.je_spravce() AS je_spravce))
  with check (( SELECT opravneni.je_spravce() AS je_spravce));
create policy technik_cte on opravneni.technici as PERMISSIVE for SELECT to authenticated
  using ((id = ( SELECT opravneni.muj_technik() AS muj_technik)));
create policy spravce on opravneni.upozorneni_log as PERMISSIVE for SELECT to authenticated
  using (( SELECT opravneni.je_spravce() AS je_spravce));
create policy spravce on opravneni.uzivatele as PERMISSIVE for ALL to authenticated
  using (( SELECT opravneni.je_spravce() AS je_spravce))
  with check (( SELECT opravneni.je_spravce() AS je_spravce));
create policy svuj_ucet on opravneni.uzivatele as PERMISSIVE for SELECT to authenticated
  using (((user_id = ( SELECT auth.uid() AS uid)) AND ( SELECT opravneni.smi() AS smi)));

-- Storage: doklady ve složce <technik_id>/…, nahrává a maže jen správce
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('opravneni-doklady', 'opravneni-doklady', false, 10485760, '{application/pdf,image/jpeg,image/png,image/heic}');
create policy "opravneni - cteni dokladu" on storage.objects as PERMISSIVE for SELECT to authenticated
  using (((bucket_id = 'opravneni-doklady'::text) AND (( SELECT opravneni.je_spravce() AS je_spravce) OR ((storage.foldername(name))[1] = (( SELECT opravneni.muj_technik() AS muj_technik))::text))));
create policy "opravneni - nahrani dokladu" on storage.objects as PERMISSIVE for INSERT to authenticated
  with check (((bucket_id = 'opravneni-doklady'::text) AND ( SELECT opravneni.je_spravce() AS je_spravce)));
create policy "opravneni - zmena dokladu" on storage.objects as PERMISSIVE for UPDATE to authenticated
  using (((bucket_id = 'opravneni-doklady'::text) AND ( SELECT opravneni.je_spravce() AS je_spravce)))
  with check (((bucket_id = 'opravneni-doklady'::text) AND ( SELECT opravneni.je_spravce() AS je_spravce)));
create policy "opravneni - mazani dokladu" on storage.objects as PERMISSIVE for DELETE to authenticated
  using (((bucket_id = 'opravneni-doklady'::text) AND ( SELECT opravneni.je_spravce() AS je_spravce)));
