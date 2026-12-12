-- 2026-12-12: plánovaný záznam smí upravit (Dokončit) každý s rolí, i když není v technici
-- STAV: spuštěno 2026-12-12 přes konektor Supabase (migrace zaznamy_rls_uprava_planovane), ověřeno v pg_policies.
-- NESPOUŠTĚT ZNOVU. Mazání beze změny.
alter policy "firma - uprava" on public.zaznamy
  using (
    (user_id = (select auth.uid()))
    or (moje_role() = any (array['admin','kancelar']))
    or ((moje_role() is not null) and (moje_jmeno() = any (technici)))
    or ((moje_role() is not null) and (stav = 'planovano'))
  )
  with check (moje_role() is not null);
