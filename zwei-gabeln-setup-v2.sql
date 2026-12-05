-- =====================================================
-- Zwei Gabeln: Supabase-Setup v2
-- Bereiche: Auswaerts, Selbstgekocht, Rezepte
-- Im NEUEN Supabase-Projekt einmal im SQL-Editor ausfuehren.
-- Kann gefahrlos erneut laufen.
-- =====================================================

-- ---------- Gemeinsame Hilfsfunktion ----------
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

-- ---------- Kategorien (flexibel, 3 Arten) ----------
-- spot_rating   = Bewertungskategorien fuer Auswaerts
-- cooked_rating = Bewertungskategorien fuer Selbstgekocht
-- recipe        = Rezept-Kategorien (Mehrfachauswahl)
create table if not exists public.categories (
  id          uuid primary key default gen_random_uuid(),
  scope       text not null check (scope in ('spot_rating','cooked_rating','recipe')),
  name        text not null check (char_length(name) between 1 and 40),
  sort        int  not null default 100,
  created_at  timestamptz not null default now(),
  unique (scope, name)
);

insert into public.categories (scope, name, sort) values
  ('spot_rating',   'Service & Freundlichkeit', 1),
  ('spot_rating',   'Preis-Leistung',     2),
  ('spot_rating',   'Vibe',               3),
  ('spot_rating',   'Geschmack',          4),
  ('cooked_rating', 'Geschmack',          1),
  ('cooked_rating', 'Aufwand',            2),
  ('cooked_rating', 'Wiederkochen?',      3),
  ('cooked_rating', 'Optik',              4),
  ('recipe', 'Nudelgerichte',    1),
  ('recipe', 'Reis',             2),
  ('recipe', 'Schnell & Einfach',3),
  ('recipe', 'Dessert',          4),
  ('recipe', 'Kartoffeln',       5),
  ('recipe', 'Suppen & Eintöpfe', 6),
  ('recipe', 'Backen',           7)
on conflict (scope, name) do nothing;

-- ---------- Bereich 1: Auswaerts ----------
create table if not exists public.spots (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (char_length(name) between 1 and 120),
  type        text not null default 'restaurant'
              check (type in ('restaurant','cafe','bar','lieferdienst')),
  address     text,
  city        text,
  lat         double precision,
  lng         double precision,
  status      text not null default 'wishlist'
              check (status in ('wishlist','tested')),
  created_by  text not null check (created_by in ('duncan','alina')),
  created_at  timestamptz not null default now(),
  tested_at   timestamptz
);

-- Wunschliste: "Will ich hin". Match = beide haben eine Zeile.
create table if not exists public.votes (
  spot_id     uuid not null references public.spots(id) on delete cascade,
  person      text not null check (person in ('duncan','alina')),
  created_at  timestamptz not null default now(),
  primary key (spot_id, person)
);

-- Gerichte auf der Bistro-Karte eines Spots
create table if not exists public.dishes (
  id          uuid primary key default gen_random_uuid(),
  spot_id     uuid not null references public.spots(id) on delete cascade,
  name        text not null check (char_length(name) between 1 and 120),
  price       numeric(8,2) check (price is null or price >= 0),
  note        text,
  photos      text[] not null default '{}' check (cardinality(photos) <= 3),
  eaten_on    date,
  created_by  text not null check (created_by in ('duncan','alina')),
  created_at  timestamptz not null default now()
);

-- ---------- Bereich 3: Rezepte ----------
-- ingredients: [{"amount": 250, "unit": "g", "name": "Spaghetti"}, ...]
-- steps:       [{"text": "Wasser kochen", "timer_seconds": 600}, ...]
create table if not exists public.recipes (
  id               uuid primary key default gen_random_uuid(),
  title            text not null check (char_length(title) between 1 and 120),
  note             text,
  source_url       text,
  prep_minutes     int check (prep_minutes is null or prep_minutes >= 0),
  servings         int not null default 2 check (servings > 0),
  ingredients      jsonb not null default '[]'::jsonb,
  steps            jsonb not null default '[]'::jsonb,
  photos           text[] not null default '{}' check (cardinality(photos) <= 3),
  created_by       text not null check (created_by in ('duncan','alina')),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

drop trigger if exists recipes_updated_at on public.recipes;
create trigger recipes_updated_at before update on public.recipes
  for each row execute function public.set_updated_at();

create table if not exists public.recipe_categories (
  recipe_id    uuid not null references public.recipes(id) on delete cascade,
  category_id  uuid not null references public.categories(id) on delete cascade,
  primary key (recipe_id, category_id)
);

-- ---------- Bereich 2: Selbstgekocht ----------
-- recipe_id: Verknuepfung zum Rezept ("Heute gekocht" / "Als Rezept speichern")
create table if not exists public.cooked (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (char_length(name) between 1 and 120),
  cooked_by   text not null default 'zusammen'
              check (cooked_by in ('alina','duncan','zusammen')),
  cooked_on   date not null default current_date,
  note        text,
  photos      text[] not null default '{}' check (cardinality(photos) <= 5),
  recipe_id   uuid references public.recipes(id) on delete set null,
  created_by  text not null check (created_by in ('duncan','alina')),
  created_at  timestamptz not null default now()
);

-- ---------- Bewertungen (fuer Spot, Gericht oder Selbstgekochtes) ----------
create table if not exists public.ratings (
  id           uuid primary key default gen_random_uuid(),
  spot_id      uuid references public.spots(id)  on delete cascade,
  dish_id      uuid references public.dishes(id) on delete cascade,
  cooked_id    uuid references public.cooked(id) on delete cascade,
  category_id  uuid not null references public.categories(id) on delete cascade,
  person       text not null check (person in ('duncan','alina')),
  stars        smallint not null check (stars between 1 and 5),
  updated_at   timestamptz not null default now(),
  check (num_nonnulls(spot_id, dish_id, cooked_id) = 1)
);

create unique index if not exists ratings_spot_uq
  on public.ratings (spot_id, category_id, person) where spot_id is not null;
create unique index if not exists ratings_dish_uq
  on public.ratings (dish_id, category_id, person) where dish_id is not null;
create unique index if not exists ratings_cooked_uq
  on public.ratings (cooked_id, category_id, person) where cooked_id is not null;

-- ---------- Hilfs-Indizes ----------
create index if not exists dishes_spot_idx   on public.dishes(spot_id);
create index if not exists cooked_recipe_idx on public.cooked(recipe_id);
create index if not exists cooked_date_idx   on public.cooked(cooked_on desc);

-- ---------- Rezept-Statistik: "Schon 3x gekocht, Ø Couple-Score 4,8" ----------
create or replace view public.recipe_stats
with (security_invoker = true) as
select
  r.id as recipe_id,
  count(distinct c.id)                         as times_cooked,
  round(avg(rt.stars)::numeric, 1)             as avg_couple_score,
  max(c.cooked_on)                             as last_cooked_on
from public.recipes r
left join public.cooked  c  on c.recipe_id = r.id
left join public.ratings rt on rt.cooked_id = c.id
group by r.id;

-- ---------- Zugriffsregeln: offen fuer die App (2er-Kreis, kein Login) ----------
do $$
declare t text;
begin
  foreach t in array array[
    'categories','spots','votes','dishes','recipes','recipe_categories','cooked','ratings'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "app_zugriff" on public.%I', t);
    execute format(
      'create policy "app_zugriff" on public.%I for all to anon, authenticated using (true) with check (true)',
      t
    );
  end loop;
end $$;

-- ---------- Echtzeit: Aenderungen erscheinen sofort auf dem anderen Handy ----------
do $$
declare t text;
begin
  foreach t in array array[
    'categories','spots','votes','dishes','recipes','recipe_categories','cooked','ratings'
  ] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- ---------- Foto-Speicher: Bucket "photos", max. 5 MB, nur Bilder ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update
  set public = true,
      file_size_limit = 5242880,
      allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "photos_app_zugriff" on storage.objects;
create policy "photos_app_zugriff" on storage.objects
  for all to anon, authenticated
  using (bucket_id = 'photos')
  with check (bucket_id = 'photos');
