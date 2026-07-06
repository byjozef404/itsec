-- ============================================================================
-- ITSecurity.az — FULL Supabase setup (idempotent, safe to run multiple times)
-- Run in: Supabase Dashboard → SQL Editor → New query → Run
--
-- This single file creates everything the app needs on a brand-new Supabase
-- project: tables, indexes, the auto-profile trigger, Row Level Security
-- policies, Storage buckets + policies, and Realtime publication. If a table
-- already exists it will NOT be touched (CREATE TABLE IF NOT EXISTS), only
-- missing pieces (columns, policies, buckets) are added.
-- ============================================================================

create extension if not exists pgcrypto;

-- ────────────────────────────────────────────────────────────────────────
-- 1) TABLES
-- ────────────────────────────────────────────────────────────────────────

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null,
  full_name text,
  phone text,
  role text not null default 'customer' check (role in ('customer','dealer','distributor','admin')),
  dealer_status text not null default 'none' check (dealer_status in ('none','pending','approved','rejected')),
  credit_limit numeric not null default 0,
  credit_used numeric not null default 0,
  address text,
  city text,
  country text not null default 'Azerbaijan',
  avatar_url text,
  language text not null default 'az' check (language in ('en','az','ru')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  name_az text,
  name_ru text,
  slug text not null unique,
  description text,
  image_url text,
  parent_id uuid references public.categories(id) on delete set null,
  sort_order int not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.brands (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  logo_url text,
  description text,
  website_url text,
  is_active boolean not null default true,
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  name_az text,
  name_ru text,
  slug text not null unique,
  sku text unique,
  description text,
  description_az text,
  description_ru text,
  category_id uuid references public.categories(id) on delete set null,
  brand_id uuid references public.brands(id) on delete set null,
  price numeric not null default 0,
  dealer_price numeric,
  distributor_price numeric,
  cost_price numeric,
  stock_qty int not null default 0,
  is_active boolean not null default true,
  is_featured boolean not null default false,
  thumbnail_url text,
  image_url_2 text,
  image_url_3 text,
  specifications jsonb not null default '{}'::jsonb,
  tags text[],
  weight_kg numeric,
  warranty_months int not null default 24,
  model_number text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists products_category_idx on public.products(category_id);
create index if not exists products_brand_idx on public.products(brand_id);

create table if not exists public.banners (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  subtitle text,
  image_url text not null,
  link_url text,
  button_text text,
  is_active boolean not null default true,
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.blog_posts (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  title_az text,
  title_ru text,
  slug text not null unique,
  content text,
  excerpt text,
  thumbnail_url text,
  author_id uuid references public.profiles(id) on delete set null,
  is_published boolean not null default false,
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.cart_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  quantity int not null default 1,
  created_at timestamptz not null default now(),
  unique (user_id, product_id)
);

create table if not exists public.wishlist_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (user_id, product_id)
);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  order_number text not null default '',
  user_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','confirmed','processing','shipped','delivered','cancelled','refunded')),
  is_dealer_order boolean not null default false,
  subtotal numeric not null default 0,
  discount_amount numeric not null default 0,
  tax_amount numeric not null default 0,
  total numeric not null default 0,
  shipping_name text,
  shipping_phone text,
  shipping_address text,
  shipping_city text,
  shipping_country text not null default 'Azerbaijan',
  notes text,
  invoice_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null,
  product_name text not null,
  product_sku text,
  quantity int not null default 1,
  unit_price numeric not null default 0,
  total_price numeric not null default 0
);

create table if not exists public.quote_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending',
  message text not null default '',
  quoted_amount numeric,
  admin_notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  admin_id uuid references public.profiles(id) on delete set null,
  subject text not null,
  content text not null,
  is_from_admin boolean not null default false,
  is_read boolean not null default false,
  parent_id uuid references public.messages(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.site_settings (
  key text primary key,
  value text,
  description text,
  updated_at timestamptz not null default now()
);

-- Auto-generate a readable order number (e.g. ITS-000123) if left blank.
create sequence if not exists public.order_number_seq;
create or replace function public.set_order_number()
returns trigger language plpgsql as $$
begin
  if new.order_number is null or new.order_number = '' then
    new.order_number := 'ITS-' || lpad(nextval('public.order_number_seq')::text, 6, '0');
  end if;
  return new;
end;
$$;
drop trigger if exists trg_set_order_number on public.orders;
create trigger trg_set_order_number
  before insert on public.orders
  for each row execute function public.set_order_number();

-- Auto-create a profile row whenever someone signs up via Supabase Auth.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, full_name)
  values (new.id, new.email, new.raw_user_meta_data->>'full_name')
  on conflict (id) do nothing;
  return new;
end;
$$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- 2nd/3rd product image columns (kept for projects created before this file).
alter table public.products
  add column if not exists image_url_2 text,
  add column if not exists image_url_3 text;

-- ────────────────────────────────────────────────────────────────────────
-- 2) ROW LEVEL SECURITY
-- ────────────────────────────────────────────────────────────────────────

alter table public.profiles       enable row level security;
alter table public.categories     enable row level security;
alter table public.brands         enable row level security;
alter table public.products       enable row level security;
alter table public.banners        enable row level security;
alter table public.blog_posts     enable row level security;
alter table public.cart_items     enable row level security;
alter table public.wishlist_items enable row level security;
alter table public.orders         enable row level security;
alter table public.order_items    enable row level security;
alter table public.quote_requests enable row level security;
alter table public.messages       enable row level security;
alter table public.site_settings  enable row level security;

-- Helper: is the current user an admin? (SECURITY DEFINER avoids RLS recursion)
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

-- Small helper to (re)create a policy without erroring if it already exists.
do $$
begin
  -- profiles
  drop policy if exists "profiles_select_own_or_admin" on public.profiles;
  create policy "profiles_select_own_or_admin" on public.profiles for select
    using (auth.uid() = id or public.is_admin());
  drop policy if exists "profiles_update_own_or_admin" on public.profiles;
  create policy "profiles_update_own_or_admin" on public.profiles for update
    using (auth.uid() = id or public.is_admin());
  drop policy if exists "profiles_insert_own" on public.profiles;
  create policy "profiles_insert_own" on public.profiles for insert
    with check (auth.uid() = id);

  -- categories (public read active; admin full access)
  drop policy if exists "categories_public_read" on public.categories;
  create policy "categories_public_read" on public.categories for select
    using (is_active = true or public.is_admin());
  drop policy if exists "categories_admin_write" on public.categories;
  create policy "categories_admin_write" on public.categories for insert
    with check (public.is_admin());
  drop policy if exists "categories_admin_update" on public.categories;
  create policy "categories_admin_update" on public.categories for update
    using (public.is_admin());
  drop policy if exists "categories_admin_delete" on public.categories;
  create policy "categories_admin_delete" on public.categories for delete
    using (public.is_admin());

  -- brands
  drop policy if exists "brands_public_read" on public.brands;
  create policy "brands_public_read" on public.brands for select
    using (is_active = true or public.is_admin());
  drop policy if exists "brands_admin_write" on public.brands;
  create policy "brands_admin_write" on public.brands for insert with check (public.is_admin());
  drop policy if exists "brands_admin_update" on public.brands;
  create policy "brands_admin_update" on public.brands for update using (public.is_admin());
  drop policy if exists "brands_admin_delete" on public.brands;
  create policy "brands_admin_delete" on public.brands for delete using (public.is_admin());

  -- products
  drop policy if exists "products_public_read" on public.products;
  create policy "products_public_read" on public.products for select
    using (is_active = true or public.is_admin());
  drop policy if exists "products_admin_write" on public.products;
  create policy "products_admin_write" on public.products for insert with check (public.is_admin());
  drop policy if exists "products_admin_update" on public.products;
  create policy "products_admin_update" on public.products for update using (public.is_admin());
  drop policy if exists "products_admin_delete" on public.products;
  create policy "products_admin_delete" on public.products for delete using (public.is_admin());

  -- banners
  drop policy if exists "banners_public_read" on public.banners;
  create policy "banners_public_read" on public.banners for select
    using (is_active = true or public.is_admin());
  drop policy if exists "banners_admin_write" on public.banners;
  create policy "banners_admin_write" on public.banners for insert with check (public.is_admin());
  drop policy if exists "banners_admin_update" on public.banners;
  create policy "banners_admin_update" on public.banners for update using (public.is_admin());
  drop policy if exists "banners_admin_delete" on public.banners;
  create policy "banners_admin_delete" on public.banners for delete using (public.is_admin());

  -- blog_posts
  drop policy if exists "blog_public_read" on public.blog_posts;
  create policy "blog_public_read" on public.blog_posts for select
    using (is_published = true or public.is_admin());
  drop policy if exists "blog_admin_write" on public.blog_posts;
  create policy "blog_admin_write" on public.blog_posts for insert with check (public.is_admin());
  drop policy if exists "blog_admin_update" on public.blog_posts;
  create policy "blog_admin_update" on public.blog_posts for update using (public.is_admin());
  drop policy if exists "blog_admin_delete" on public.blog_posts;
  create policy "blog_admin_delete" on public.blog_posts for delete using (public.is_admin());

  -- cart_items (owner only)
  drop policy if exists "cart_owner_all" on public.cart_items;
  create policy "cart_owner_all" on public.cart_items for all
    using (auth.uid() = user_id) with check (auth.uid() = user_id);

  -- wishlist_items (owner only)
  drop policy if exists "wishlist_owner_all" on public.wishlist_items;
  create policy "wishlist_owner_all" on public.wishlist_items for all
    using (auth.uid() = user_id) with check (auth.uid() = user_id);

  -- orders (owner + admin)
  drop policy if exists "orders_select_own_or_admin" on public.orders;
  create policy "orders_select_own_or_admin" on public.orders for select
    using (auth.uid() = user_id or public.is_admin());
  drop policy if exists "orders_insert_own" on public.orders;
  create policy "orders_insert_own" on public.orders for insert
    with check (auth.uid() = user_id);
  drop policy if exists "orders_update_admin" on public.orders;
  create policy "orders_update_admin" on public.orders for update
    using (public.is_admin());

  -- order_items (visible if you can see the parent order)
  drop policy if exists "order_items_select" on public.order_items;
  create policy "order_items_select" on public.order_items for select
    using (exists (select 1 from public.orders o where o.id = order_id and (o.user_id = auth.uid() or public.is_admin())));
  drop policy if exists "order_items_insert" on public.order_items;
  create policy "order_items_insert" on public.order_items for insert
    with check (exists (select 1 from public.orders o where o.id = order_id and o.user_id = auth.uid()));

  -- quote_requests (owner + admin)
  drop policy if exists "quotes_select_own_or_admin" on public.quote_requests;
  create policy "quotes_select_own_or_admin" on public.quote_requests for select
    using (auth.uid() = user_id or public.is_admin());
  drop policy if exists "quotes_insert_own" on public.quote_requests;
  create policy "quotes_insert_own" on public.quote_requests for insert
    with check (auth.uid() = user_id);
  drop policy if exists "quotes_update_admin" on public.quote_requests;
  create policy "quotes_update_admin" on public.quote_requests for update
    using (public.is_admin());

  -- messages (owner + admin)
  drop policy if exists "messages_select_own_or_admin" on public.messages;
  create policy "messages_select_own_or_admin" on public.messages for select
    using (auth.uid() = user_id or public.is_admin());
  drop policy if exists "messages_insert_own_or_admin" on public.messages;
  create policy "messages_insert_own_or_admin" on public.messages for insert
    with check (auth.uid() = user_id or public.is_admin());
  drop policy if exists "messages_update_own_or_admin" on public.messages;
  create policy "messages_update_own_or_admin" on public.messages for update
    using (auth.uid() = user_id or public.is_admin());

  -- site_settings (public read, admin write)
  drop policy if exists "settings_public_read" on public.site_settings;
  create policy "settings_public_read" on public.site_settings for select using (true);
  drop policy if exists "settings_admin_write" on public.site_settings;
  create policy "settings_admin_write" on public.site_settings for insert with check (public.is_admin());
  drop policy if exists "settings_admin_update" on public.site_settings;
  create policy "settings_admin_update" on public.site_settings for update using (public.is_admin());
end $$;

-- ────────────────────────────────────────────────────────────────────────
-- 3) STORAGE BUCKETS (product/category/banner/blog images + avatars)
-- ────────────────────────────────────────────────────────────────────────

insert into storage.buckets (id, name, public)
values
  ('products', 'products', true),
  ('categories', 'categories', true),
  ('banners', 'banners', true),
  ('blog', 'blog', true),
  ('avatars', 'avatars', true)
on conflict (id) do nothing;

do $$
begin
  -- Public read for everything in these buckets (needed so images render on
  -- the storefront for logged-out visitors too).
  drop policy if exists "public_read_media" on storage.objects;
  create policy "public_read_media" on storage.objects for select
    using (bucket_id in ('products','categories','banners','blog','avatars'));

  -- Admin can upload/update/delete in the catalogue/content buckets.
  drop policy if exists "admin_write_media" on storage.objects;
  create policy "admin_write_media" on storage.objects for insert
    with check (bucket_id in ('products','categories','banners','blog') and public.is_admin());
  drop policy if exists "admin_update_media" on storage.objects;
  create policy "admin_update_media" on storage.objects for update
    using (bucket_id in ('products','categories','banners','blog') and public.is_admin());
  drop policy if exists "admin_delete_media" on storage.objects;
  create policy "admin_delete_media" on storage.objects for delete
    using (bucket_id in ('products','categories','banners','blog') and public.is_admin());

  -- Any signed-in user can manage files inside their own avatars folder
  -- (uploaded as avatars/<user_id>/filename.webp).
  drop policy if exists "user_write_own_avatar" on storage.objects;
  create policy "user_write_own_avatar" on storage.objects for insert
    with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
  drop policy if exists "user_update_own_avatar" on storage.objects;
  create policy "user_update_own_avatar" on storage.objects for update
    using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
  drop policy if exists "user_delete_own_avatar" on storage.objects;
  create policy "user_delete_own_avatar" on storage.objects for delete
    using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
end $$;

-- ────────────────────────────────────────────────────────────────────────
-- 4) REALTIME — live updates in the storefront/admin without a page reload
-- ────────────────────────────────────────────────────────────────────────

do $$
begin
  begin alter publication supabase_realtime add table public.products;      exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.categories;    exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.brands;       exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.banners;      exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.blog_posts;   exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.orders;       exception when duplicate_object then null; end;
end $$;

-- ────────────────────────────────────────────────────────────────────────
-- 5) FIRST ADMIN USER
-- ────────────────────────────────────────────────────────────────────────
-- After you sign up once through the site's /auth page with your own email,
-- run this (replace the email) to promote that account to admin:
--
--   update public.profiles set role = 'admin' where email = 'you@example.com';
--
-- ============================================================================
-- Done. Your database, security rules, storage buckets and realtime are now
-- fully configured to match the app (including admin category management).
-- ============================================================================
