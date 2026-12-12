-- 2026-12-12: plánované výjezdy (etapa 3B) – stav záznamu a vazba na požadavek kancelářského agenta
-- STAV: spuštěno 2026-12-12 přes konektor Supabase (migrace zaznamy_stav_pozadavek), ověřeno: 53 řádků 'hotovo'.
-- NESPOUŠTĚT ZNOVU.
alter table public.zaznamy
  add column stav text not null default 'hotovo'
    check (stav in ('planovano','hotovo')),
  add column pozadavek text;
comment on column public.zaznamy.stav is
  'planovano = výjezd naplánovaný agentem/kanceláří, hotovo = provedená práce';
comment on column public.zaznamy.pozadavek is
  'ID požadavku kancelářského agenta (P-RRRR-NNN)';
