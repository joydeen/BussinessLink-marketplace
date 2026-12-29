-- BusinessLink Marketplace: database schema.
-- Run once in Supabase: SQL Editor > New query > paste this file > Run. Safe to run again.
-- Security lives here (row-level security and functions), not in the web page.

-- ===== tables =====
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text, phone text, address text,
  business_type text check (business_type in ('Retailer','Wholesaler','Supplier') or business_type is null),
  main_category text, town text, reg_number text, description text,
  profile_done boolean not null default false,
  role text not null default 'user' check (role in ('user','admin')),
  created_at timestamptz not null default now()
);

-- Existing projects: add the business profile columns if they are missing.
alter table public.profiles add column if not exists business_type text;
alter table public.profiles add column if not exists main_category text;
alter table public.profiles add column if not exists town text;
alter table public.profiles add column if not exists reg_number text;
alter table public.profiles add column if not exists description text;
alter table public.profiles add column if not exists profile_done boolean not null default false;

create table if not exists public.stores (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null unique references auth.users(id) on delete cascade,
  slug text not null unique check (slug ~ '^[a-z0-9-]{2,60}$'),
  name text not null check (char_length(name) between 2 and 80),
  seller_type text, category text,
  description text check (char_length(description) <= 4000),
  location text, phone text, email text, hours text, policies text, reg_number text,
  accent text not null default '#102A56' check (accent ~ '^#[0-9A-Fa-f]{6}$'),
  logo_url text,
  offers_delivery boolean not null default true,
  offers_collection boolean not null default true,
  delivery_fee numeric(10,2) not null default 0 check (delivery_fee >= 0),
  verification text not null default 'none' check (verification in ('none','pending','verified')),
  status text not null default 'active' check (status in ('active','suspended')),
  featured boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  store_id uuid not null references public.stores(id) on delete cascade,
  name text not null check (char_length(name) between 2 and 140),
  description text check (char_length(description) <= 4000),
  category smallint not null default 0 check (category between 0 and 9),
  price numeric(12,2) not null check (price >= 0),
  sale_price numeric(12,2) check (sale_price >= 0),
  stock integer not null default 0 check (stock >= 0),
  min_qty integer check (min_qty >= 1),
  wholesale_price numeric(12,2) check (wholesale_price >= 0),
  condition text not null default 'New' check (condition in ('New','Used','Refurbished')),
  fulfilment text not null default 'delivery' check (fulfilment in ('delivery','local')),
  images text[] not null default '{}' check (cardinality(images) <= 10),
  status text not null default 'draft' check (status in ('draft','pending','published','archived')),
  featured boolean not null default false,
  moderated boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.products add column if not exists unit text check (unit is null or char_length(unit) <= 24);
create index if not exists products_store_idx on public.products (store_id);
create index if not exists products_status_idx on public.products (status, created_at desc);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  num bigint generated always as identity,
  store_id uuid not null references public.stores(id),
  buyer uuid not null references auth.users(id),
  buyer_name text, buyer_phone text, address text,
  method text not null check (method in ('Delivery','Collection')),
  status smallint not null default 0 check (status between 0 and 6),
  fee numeric(10,2) not null default 0,
  payment_status text not null default 'unpaid',
  created_at timestamptz not null default now()
);
create index if not exists orders_store_idx on public.orders (store_id, created_at desc);
create index if not exists orders_buyer_idx on public.orders (buyer, created_at desc);

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null,
  name text not null,
  qty integer not null check (qty > 0),
  price numeric(12,2) not null
);
create index if not exists order_items_order_idx on public.order_items (order_id);

create table if not exists public.threads (
  id uuid primary key default gen_random_uuid(),
  store_id uuid not null references public.stores(id) on delete cascade,
  buyer uuid not null default auth.uid() references auth.users(id) on delete cascade,
  buyer_name text,
  product_id uuid references public.products(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  thread_id uuid not null references public.threads(id) on delete cascade,
  sender uuid not null default auth.uid() references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index if not exists messages_thread_idx on public.messages (thread_id, created_at);

-- chat requests: a buyer sends a request first; the store owner accepts it before both sides can chat
alter table public.threads add column if not exists status text not null default 'pending';
alter table public.threads drop constraint if exists threads_status_check;
alter table public.threads add constraint threads_status_check check (status in ('pending','accepted'));
update public.threads t set status = 'accepted'
 where t.status = 'pending' and exists (select 1 from public.messages m where m.thread_id = t.id);

create table if not exists public.wishlist (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  primary key (user_id, product_id)
);

create table if not exists public.saved_sellers (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  store_id uuid not null references public.stores(id) on delete cascade,
  primary key (user_id, store_id)
);

-- ===== helper functions =====
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin')
$$;

create or replace function public.is_verified() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from auth.users u where u.id = auth.uid()
                and (u.email_confirmed_at is not null or u.phone_confirmed_at is not null))
$$;

create or replace function public.owns_store(sid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.stores where id = sid and owner = auth.uid())
$$;

create or replace function public.in_thread(tid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.threads t
    where t.id = tid and (t.buyer = auth.uid() or public.owns_store(t.store_id))
  )
$$;

revoke all on function public.in_thread(uuid) from public, anon;
grant execute on function public.in_thread(uuid) to authenticated;

-- ===== new accounts get a profile =====
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, name, phone, business_type)
  values (new.id, coalesce(new.raw_user_meta_data->>'name', ''), coalesce(new.raw_user_meta_data->>'phone', ''),
          nullif(new.raw_user_meta_data->>'business_type', ''))
  on conflict (id) do nothing;
  return new;
end $$;
revoke all on function public.handle_new_user() from public, anon, authenticated;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();
insert into public.profiles (id) select id from auth.users on conflict (id) do nothing;

-- ===== guards: only admins can change roles, verification, suspension, moderation =====
-- (Running statements from the SQL editor, where there is no signed-in user, is allowed.)
create or replace function public.guard_profile() returns trigger language plpgsql set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then new.role := old.role; end if;
  return new;
end $$;
drop trigger if exists guard_profile on public.profiles;
create trigger guard_profile before update on public.profiles
  for each row execute function public.guard_profile();

create or replace function public.guard_store() returns trigger language plpgsql set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if tg_op = 'INSERT' then
      new.status := 'active'; new.featured := false; new.verification := 'none';
    else
      new.status := old.status; new.featured := old.featured;
      new.owner := old.owner; new.slug := old.slug;
      if new.verification is distinct from old.verification
         and not (old.verification = 'none' and new.verification = 'pending') then
        new.verification := old.verification;
      end if;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists guard_store on public.stores;
create trigger guard_store before insert or update on public.stores
  for each row execute function public.guard_store();

create or replace function public.guard_product() returns trigger language plpgsql set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if tg_op = 'INSERT' then
      new.moderated := false;
    else
      new.moderated := old.moderated; new.store_id := old.store_id;
    end if;
    if new.moderated and new.status = 'published' then new.status := 'archived'; end if;
  end if;
  return new;
end $$;
drop trigger if exists guard_product on public.products;
create trigger guard_product before insert or update on public.products
  for each row execute function public.guard_product();

-- ===== orders are created and updated only by these functions =====
-- place_order re-checks stock, prices and delivery rules on the server, splits the cart by store,
-- and reduces stock in one transaction. Buyers can never set prices or write orders directly.
create or replace function public.place_order(p_items jsonb, p_name text, p_phone text, p_address text, p_method text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  sid uuid; new_id uuid; l record; p public.products; st public.stores;
  u numeric; has_del boolean; ids jsonb := '[]'::jsonb;
begin
  if auth.uid() is null then raise exception 'Sign in to place an order'; end if;
  if p_method not in ('Delivery','Collection') then raise exception 'Choose delivery or collection'; end if;
  if coalesce(trim(p_name), '') = '' or coalesce(trim(p_phone), '') = '' then
    raise exception 'Your name and phone number are required';
  end if;
  if p_method = 'Delivery' and coalesce(trim(p_address), '') = '' then
    raise exception 'A delivery address is required';
  end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Your cart is empty';
  end if;

  for sid in
    select distinct pr.store_id
    from jsonb_to_recordset(p_items) as x(product_id uuid, qty int)
    join public.products pr on pr.id = x.product_id
  loop
    select * into st from public.stores where id = sid;
    if st.status <> 'active' then raise exception '% is not taking orders right now', st.name; end if;
    if p_method = 'Delivery' and not st.offers_delivery then
      raise exception '% does not offer delivery. Choose collection.', st.name;
    end if;
    if p_method = 'Collection' and not st.offers_collection then
      raise exception '% does not offer collection. Choose delivery.', st.name;
    end if;

    insert into public.orders (store_id, buyer, buyer_name, buyer_phone, address, method)
    values (sid, auth.uid(), trim(p_name), trim(p_phone), nullif(trim(p_address), ''), p_method)
    returning id into new_id;

    has_del := false;
    for l in
      select x.product_id, sum(x.qty)::int as qty
      from jsonb_to_recordset(p_items) as x(product_id uuid, qty int)
      join public.products pr on pr.id = x.product_id
      where pr.store_id = sid
      group by x.product_id
    loop
      select * into p from public.products where id = l.product_id for update;
      if p.status <> 'published' or l.qty < 1 or p.stock < l.qty then
        raise exception 'Not enough stock for %', p.name;
      end if;
      u := case when p.wholesale_price is not null and p.min_qty is not null and l.qty >= p.min_qty
                then p.wholesale_price else coalesce(p.sale_price, p.price) end;
      insert into public.order_items (order_id, product_id, name, qty, price)
      values (new_id, p.id, p.name, l.qty, u);
      update public.products set stock = stock - l.qty where id = p.id;
      if p.fulfilment = 'delivery' then has_del := true; end if;
    end loop;

    if p_method = 'Delivery' and has_del then
      update public.orders set fee = st.delivery_fee where id = new_id;
    end if;
    ids := ids || to_jsonb(new_id);
  end loop;

  if jsonb_array_length(ids) = 0 then raise exception 'Those items are no longer available'; end if;
  return ids;
end $$;

create or replace function public.set_order_status(p_order uuid, p_status int) returns void
language plpgsql security definer set search_path = public as $$
declare o public.orders;
begin
  select * into o from public.orders where id = p_order for update;
  if not found or not public.owns_store(o.store_id) then raise exception 'Order not found'; end if;
  if p_status < 0 or p_status > 6 then raise exception 'Invalid status'; end if;
  if o.status = 6 then raise exception 'A cancelled order cannot be changed'; end if;
  if p_status = 6 then
    update public.products pr set stock = pr.stock + i.qty
    from public.order_items i where i.order_id = o.id and pr.id = i.product_id;
  end if;
  update public.orders set status = p_status where id = o.id;
end $$;

revoke all on function public.place_order(jsonb, text, text, text, text) from public, anon;
revoke all on function public.set_order_status(uuid, int) from public, anon;
grant execute on function public.place_order(jsonb, text, text, text, text) to authenticated;
grant execute on function public.set_order_status(uuid, int) to authenticated;

-- ===== row-level security =====
do $$
declare t text;
begin
  foreach t in array array['profiles','stores','products','orders','order_items','threads','messages','wishlist','saved_sellers'] loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

do $$
declare r record;
begin
  for r in select policyname, tablename from pg_policies
           where schemaname = 'public'
             and tablename in ('profiles','stores','products','orders','order_items','threads','messages','wishlist','saved_sellers')
  loop
    execute format('drop policy if exists %I on public.%I', r.policyname, r.tablename);
  end loop;
end $$;

create policy "profiles read own" on public.profiles for select to authenticated
  using (id = auth.uid());
create policy "profiles update own" on public.profiles for update to authenticated
  using (id = auth.uid() and public.is_verified()) with check (id = auth.uid() and public.is_verified());

create policy "stores read" on public.stores for select
  using (status = 'active' or owner = auth.uid() or public.is_admin());
create policy "stores insert" on public.stores for insert to authenticated
  with check (owner = auth.uid() and public.is_verified());
create policy "stores update" on public.stores for update to authenticated
  using ((owner = auth.uid() and public.is_verified()) or public.is_admin()) with check ((owner = auth.uid() and public.is_verified()) or public.is_admin());
create policy "stores delete" on public.stores for delete to authenticated
  using (public.is_admin());

create policy "products read" on public.products for select using (
  (status = 'published' and exists (select 1 from public.stores s where s.id = store_id and s.status = 'active'))
  or public.owns_store(store_id) or public.is_admin());
create policy "products insert" on public.products for insert to authenticated
  with check (public.owns_store(store_id) and public.is_verified());
create policy "products update" on public.products for update to authenticated
  using ((public.owns_store(store_id) and public.is_verified()) or public.is_admin())
  with check ((public.owns_store(store_id) and public.is_verified()) or public.is_admin());
create policy "products delete" on public.products for delete to authenticated
  using ((public.owns_store(store_id) and public.is_verified()) or public.is_admin());

-- orders and messages are private to the buyer and the store owner (admins are not included)
create policy "orders read" on public.orders for select to authenticated
  using (buyer = auth.uid() or public.owns_store(store_id));
create policy "order items read" on public.order_items for select to authenticated
  using (exists (select 1 from public.orders o
                 where o.id = order_id and (o.buyer = auth.uid() or public.owns_store(o.store_id))));

create policy "threads read" on public.threads for select to authenticated
  using (buyer = auth.uid() or public.owns_store(store_id));
create policy "threads insert" on public.threads for insert to authenticated
  with check (buyer = auth.uid());
create policy "threads update" on public.threads for update to authenticated
  using (public.owns_store(store_id)) with check (public.owns_store(store_id));
create policy "threads delete" on public.threads for delete to authenticated
  using (public.owns_store(store_id) or buyer = auth.uid());
create policy "messages read" on public.messages for select to authenticated
  using (public.in_thread(thread_id));
create policy "messages insert" on public.messages for insert to authenticated
  with check (sender = auth.uid() and public.in_thread(thread_id)
    and exists (select 1 from public.threads t where t.id = thread_id
                and (t.status = 'accepted' or (t.status = 'pending' and t.buyer = auth.uid()))));

create policy "wishlist own" on public.wishlist for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "saved sellers own" on public.saved_sellers for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ===== public sales counts (used for "trending"; shows totals only, no buyer details) =====
drop view if exists public.product_sales;
create or replace function public.product_sales() returns table (product_id uuid, sold int)
language sql stable security definer set search_path = public as $$
  select oi.product_id, sum(oi.qty)::int
  from public.order_items oi join public.orders o on o.id = oi.order_id
  where o.status <> 6 and oi.product_id is not null
  group by oi.product_id
$$;
revoke all on function public.product_sales() from public;
grant execute on function public.product_sales() to anon, authenticated;

-- ===== public business directory =====
-- Suppliers, wholesalers and retailers can be found by anyone. Only business details are exposed
-- (no delivery address, role or other private profile fields).
drop view if exists public.business_directory;
create view public.business_directory as
select p.id as user_id, p.name, p.business_type, p.main_category, p.town,
       p.phone, p.description, p.reg_number, p.created_at,
       s.id as store_id, s.name as store_name, s.slug as store_slug,
       s.logo_url, s.accent, s.verification, s.location,
       (select count(*) from public.products pr
         where pr.store_id = s.id and pr.status = 'published')::int as product_count
from public.profiles p
left join public.stores s on s.owner = p.id and s.status = 'active'
where p.profile_done = true and p.business_type is not null;
grant select on public.business_directory to anon, authenticated;

-- ===== table privileges (row-level security above decides which rows) =====
grant usage on schema public to anon, authenticated;
grant select on public.stores, public.products to anon, authenticated;
grant select on public.profiles, public.orders, public.order_items, public.threads,
                public.messages, public.wishlist, public.saved_sellers to authenticated;
grant insert, update, delete on public.stores, public.products to authenticated;
grant update on public.profiles to authenticated;
grant insert on public.threads, public.messages to authenticated;
grant update, delete on public.threads to authenticated;
grant insert, delete on public.wishlist, public.saved_sellers to authenticated;

-- ===== image storage =====
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('images', 'images', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "images upload own folder" on storage.objects;
create policy "images upload own folder" on storage.objects for insert to authenticated
  with check (bucket_id = 'images' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "images delete own" on storage.objects;
create policy "images delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'images' and (storage.foldername(name))[1] = auth.uid()::text);

-- ===== after you create your own account in the app, make yourself an admin =====
-- update public.profiles set role = 'admin'
--   where id = (select id from auth.users where email = 'you@example.com');
