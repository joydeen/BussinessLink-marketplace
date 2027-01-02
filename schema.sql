-- OLD SCHEMA: do not run on the live database. See supabase/migrations.
do $$ begin raise exception 'schema.sql is out of date and unsafe to run. Use supabase/migrations.'; end $$;

-- BusinessLink Marketplace: database schema.
-- Run once in Supabase: SQL Editor > New query > paste this file > Run. Safe to run again.
-- Security lives here (row-level security and functions), not in the web page.

-- ===== tables =====
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text, phone text, address text, username text,
  business_type text check (business_type in ('Retailer','Wholesaler','Supplier') or business_type is null),
  main_category text, town text, reg_number text, description text,
  profile_done boolean not null default false,
  role text not null default 'user' check (role in ('user','admin')),
  buyer_plus_until timestamptz,
  buyer_plus_requested boolean not null default false,
  created_at timestamptz not null default now()
);

-- Existing projects: add the business profile columns if they are missing.
alter table public.profiles add column if not exists business_type text;
alter table public.profiles add column if not exists main_category text;
alter table public.profiles add column if not exists town text;
alter table public.profiles add column if not exists reg_number text;
alter table public.profiles add column if not exists description text;
alter table public.profiles add column if not exists profile_done boolean not null default false;
alter table public.profiles add column if not exists buyer_plus_until timestamptz;
alter table public.profiles add column if not exists buyer_plus_requested boolean not null default false;
alter table public.profiles add column if not exists username text;
create unique index if not exists profiles_username_key on public.profiles (lower(username)) where username is not null;
alter table public.profiles drop constraint if exists profiles_username_fmt;
alter table public.profiles add constraint profiles_username_fmt check (username is null or username ~ '^[a-z0-9_.]{3,24}$');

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
  min_qty integer not null default 1 check (min_qty >= 1),
  wholesale_price numeric(12,2) check (wholesale_price >= 0),
  price_currency text not null default 'USD' check (price_currency in ('USD','ZIG','BOTH')),
  price_zig numeric(12,2) check (price_zig is null or price_zig >= 0),
  condition text not null default 'New' check (condition in ('New','Used','Refurbished')),
  fulfilment text not null default 'delivery' check (fulfilment in ('delivery','local')),
  images text[] not null default '{}' check (cardinality(images) <= 10),
  status text not null default 'draft' check (status in ('draft','pending','published','archived')),
  featured boolean not null default false,
  moderated boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.products add column if not exists unit text check (unit is null or char_length(unit) <= 24);
alter table public.products add column if not exists price_currency text not null default 'USD' check (price_currency in ('USD','ZIG','BOTH'));
alter table public.products add column if not exists price_zig numeric(12,2) check (price_zig is null or price_zig >= 0);
update public.products set price_currency = 'USD' where price_currency is null;
-- Minimum order quantity is required for every product. Old rows without it get 1.
update public.products set min_qty = 1 where min_qty is null or min_qty < 1;
alter table public.products alter column min_qty set default 1;
alter table public.products alter column min_qty set not null;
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
  insert into public.profiles (id, name, phone, business_type, username)
  values (new.id, coalesce(new.raw_user_meta_data->>'name', ''), coalesce(new.raw_user_meta_data->>'phone', ''),
          nullif(nullif(new.raw_user_meta_data->>'business_type', 'None'), ''),
          nullif(lower(new.raw_user_meta_data->>'username'), ''))
  on conflict (id) do nothing;
  return new;
end $$;
revoke all on function public.handle_new_user() from public, anon, authenticated;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();
insert into public.profiles (id) select id from auth.users on conflict (id) do nothing;

-- ===== username sign-in =====
-- Look up the email for a username. Used with the password sign-in request.
create or replace function public.email_for_username(p_username text) returns text
language sql stable security definer set search_path = public as $$
  select u.email::text from public.profiles p join auth.users u on u.id = p.id
  where p.username = lower(trim(p_username)) limit 1
$$;
revoke all on function public.email_for_username(text) from public;
grant execute on function public.email_for_username(text) to anon, authenticated;

-- ===== guards: only admins can change roles, verification, suspension, moderation =====
-- (Running statements from the SQL editor, where there is no signed-in user, is allowed.)
create or replace function public.guard_profile() returns trigger language plpgsql set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.role := old.role;
    new.buyer_plus_until := old.buyer_plus_until;
  end if;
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

-- ===== buyer chat limit: 5 businesses free per buyer; Buyer Plus ($1 / 30 days) removes the limit =====
create or replace function public.guard_thread_limit() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  used int;
  plus_until timestamptz;
begin
  if auth.uid() is null or public.is_admin() then return new; end if;
  if new.buyer is distinct from auth.uid() then return new; end if;
  if exists (select 1 from public.threads t where t.buyer = new.buyer and t.store_id = new.store_id) then
    return new; -- already chatting with this business
  end if;
  select buyer_plus_until into plus_until from public.profiles where id = new.buyer;
  if plus_until is not null and plus_until > now() then return new; end if;
  select count(distinct t.store_id) into used from public.threads t where t.buyer = new.buyer;
  if used >= 5 then
    raise exception 'Free chat limit reached. You can chat with 5 businesses for free. Get Buyer Plus for $1 a month to chat with more.';
  end if;
  return new;
end $$;
drop trigger if exists guard_thread_limit on public.threads;
create trigger guard_thread_limit before insert on public.threads
  for each row execute function public.guard_thread_limit();

-- Admins only: list buyers who asked for Buyer Plus or have it on.
create or replace function public.admin_buyer_plus()
returns table (id uuid, name text, phone text, requested boolean, until timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Only admins can see this'; end if;
  return query
    select p.id, p.name, p.phone, p.buyer_plus_requested, p.buyer_plus_until
    from public.profiles p
    where p.buyer_plus_requested = true
       or p.buyer_plus_until > now() - interval '30 days'
    order by p.buyer_plus_requested desc, p.buyer_plus_until desc nulls last
    limit 200;
end $$;
revoke all on function public.admin_buyer_plus() from public, anon;
grant execute on function public.admin_buyer_plus() to authenticated;

-- Admins only: turn on Buyer Plus for a buyer. Adds days to the current end date, or to today if it ended.
create or replace function public.set_buyer_plus(p_user uuid, p_days int default 30)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare
  new_until timestamptz;
begin
  if not public.is_admin() then raise exception 'Only admins can do this'; end if;
  if p_days is null or p_days < 1 or p_days > 366 then raise exception 'Days must be between 1 and 366'; end if;
  update public.profiles
     set buyer_plus_until = greatest(coalesce(buyer_plus_until, now()), now()) + make_interval(days => p_days),
         buyer_plus_requested = false
   where id = p_user
   returning buyer_plus_until into new_until;
  if new_until is null then raise exception 'Buyer not found'; end if;
  return new_until;
end $$;
revoke all on function public.set_buyer_plus(uuid, int) from public, anon;
grant execute on function public.set_buyer_plus(uuid, int) to authenticated;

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
      if p.status <> 'published' or p.stock < l.qty then
        raise exception 'Not enough stock for %', p.name;
      end if;
      if l.qty < coalesce(p.min_qty, 1) then
        raise exception 'Minimum order for % is % units', p.name, coalesce(p.min_qty, 1);
      end if;
      u := coalesce(p.sale_price, p.price);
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

create or replace function public.set_order_paid(p_order uuid, p_paid boolean) returns void
language plpgsql security definer set search_path = public as $$
declare o public.orders;
begin
  select * into o from public.orders where id = p_order for update;
  if not found or not public.owns_store(o.store_id) then raise exception 'Order not found'; end if;
  if o.status = 6 then raise exception 'A cancelled order cannot be changed'; end if;
  update public.orders set payment_status = case when p_paid then 'paid' else 'unpaid' end where id = o.id;
end $$;

create or replace function public.my_product_hearts()
returns table(product_id uuid, hearts bigint)
language sql stable security definer set search_path = public as $$
  select w.product_id, count(*)::bigint as hearts
  from public.wishlist w
  join public.products p on p.id = w.product_id
  join public.stores s on s.id = p.store_id
  where s.owner = auth.uid()
  group by w.product_id
$$;

-- ===== admin dashboard: full app data for admins only =====
create or replace function public.admin_dashboard()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Only admins can see this'; end if;
  return jsonb_build_object(
    'generated_at', now(),
    'stats', jsonb_build_object(
      'users', (select count(*) from public.profiles),
      'stores', (select count(*) from public.stores),
      'stores_suspended', (select count(*) from public.stores where status = 'suspended'),
      'verifications_pending', (select count(*) from public.stores where verification = 'pending'),
      'products', (select count(*) from public.products),
      'products_published', (select count(*) from public.products where status = 'published'),
      'orders', (select count(*) from public.orders),
      'orders_pending', (select count(*) from public.orders where status = 0),
      'orders_cancelled', (select count(*) from public.orders where status = 6),
      'unpaid_orders', (select count(*) from public.orders where payment_status = 'unpaid' and status <> 6),
      'gmv', (select coalesce(sum(oi.qty * oi.price), 0) from public.order_items oi join public.orders o on o.id = oi.order_id where o.status <> 6),
      'threads', (select count(*) from public.threads),
      'pending_threads', (select count(*) from public.threads where status = 'pending'),
      'messages', (select count(*) from public.messages),
      'plus_active', (select count(*) from public.profiles where buyer_plus_until > now()),
      'plus_requests', (select count(*) from public.profiles where buyer_plus_requested = true)
    ),
    'users', coalesce((select jsonb_agg(to_jsonb(u) order by u.created_at desc nulls last) from (
      select p.id, p.name, p.username, p.phone, p.address, p.business_type, p.main_category, p.town,
             p.reg_number, p.description, p.profile_done, p.role, p.buyer_plus_until, p.buyer_plus_requested, p.created_at,
             au.email, au.last_sign_in_at,
             (select count(*) from public.stores s where s.owner = p.id)::int as stores,
             (select count(*) from public.orders o where o.buyer = p.id)::int as orders
      from public.profiles p left join auth.users au on au.id = p.id
      order by p.created_at desc nulls last limit 500
    ) u), '[]'::jsonb),
    'stores', coalesce((select jsonb_agg(to_jsonb(s) order by s.created_at desc nulls last) from (
      select st.id, st.owner, st.name, st.slug, st.seller_type, st.category, st.location, st.phone, st.email,
             st.reg_number, st.verification, st.status, st.featured, st.created_at,
             coalesce(pf.name, '') as owner_name, pf.username as owner_username, au.email as owner_email,
             (select count(*) from public.products pr where pr.store_id = st.id)::int as product_count,
             (select count(*) from public.orders o where o.store_id = st.id)::int as order_count,
             (select coalesce(sum(oi.qty * oi.price), 0) from public.order_items oi join public.orders o on o.id = oi.order_id where o.store_id = st.id and o.status <> 6) as revenue
      from public.stores st left join public.profiles pf on pf.id = st.owner left join auth.users au on au.id = st.owner
      order by st.created_at desc nulls last limit 500
    ) s), '[]'::jsonb),
    'products', coalesce((select jsonb_agg(to_jsonb(pr) order by pr.created_at desc nulls last) from (
      select p.id, p.store_id, st.name as store_name, p.name, p.category, p.price, p.sale_price, p.price_currency,
             p.price_zig, p.stock, p.min_qty, p.unit, p.status, p.featured, p.moderated, p.created_at,
             (select count(*) from public.wishlist w where w.product_id = p.id)::int as hearts
      from public.products p join public.stores st on st.id = p.store_id
      order by p.created_at desc nulls last limit 500
    ) pr), '[]'::jsonb),
    'orders', coalesce((select jsonb_agg(to_jsonb(o) order by o.created_at desc nulls last) from (
      select o.id, o.num, o.store_id, st.name as store_name, o.buyer, coalesce(pf.name, o.buyer_name) as buyer_name,
             o.buyer_phone, o.address, o.method, o.status, o.payment_status, o.fee, o.created_at,
             (select coalesce(sum(oi.qty * oi.price), 0) from public.order_items oi where oi.order_id = o.id) as total,
             coalesce((select jsonb_agg(jsonb_build_object('name', oi.name, 'qty', oi.qty, 'price', oi.price, 'product_id', oi.product_id)) from public.order_items oi where oi.order_id = o.id), '[]'::jsonb) as items
      from public.orders o join public.stores st on st.id = o.store_id left join public.profiles pf on pf.id = o.buyer
      order by o.created_at desc nulls last limit 300
    ) o), '[]'::jsonb),
    'threads', coalesce((select jsonb_agg(to_jsonb(t) order by t.last_at desc nulls last) from (
      select th.id, th.store_id, st.name as store_name, th.buyer, coalesce(pf.name, th.buyer_name) as buyer_name,
             th.product_id, pr.name as product_name, th.status, th.created_at,
             (select max(m.created_at) from public.messages m where m.thread_id = th.id) as last_at,
             (select count(*) from public.messages m where m.thread_id = th.id)::int as message_count,
             coalesce((select jsonb_agg(jsonb_build_object('sender', m.sender, 'body', m.body, 'created_at', m.created_at) order by m.created_at) from (
               select m.sender, m.body, m.created_at from public.messages m where m.thread_id = th.id order by m.created_at desc limit 100
             ) m), '[]'::jsonb) as messages
      from public.threads th join public.stores st on st.id = th.store_id left join public.profiles pf on pf.id = th.buyer left join public.products pr on pr.id = th.product_id
      order by th.created_at desc limit 300
    ) t), '[]'::jsonb)
  );
end $$;

-- Admins only: change a user role. You cannot remove your own admin role.
create or replace function public.admin_set_role(p_user uuid, p_role text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Only admins can do this'; end if;
  if p_role not in ('user', 'admin') then raise exception 'Invalid role'; end if;
  if p_user = auth.uid() and p_role <> 'admin' then raise exception 'You cannot remove your own admin role'; end if;
  update public.profiles set role = p_role where id = p_user;
  if not found then raise exception 'User not found'; end if;
end $$;

-- Admins only: change an order status. Cancelling puts the stock back.
create or replace function public.admin_set_order_status(p_order uuid, p_status int) returns void
language plpgsql security definer set search_path = public as $$
declare o public.orders;
begin
  if not public.is_admin() then raise exception 'Only admins can do this'; end if;
  select * into o from public.orders where id = p_order for update;
  if not found then raise exception 'Order not found'; end if;
  if p_status is null or p_status < 0 or p_status > 6 then raise exception 'Invalid status'; end if;
  if o.status = 6 then raise exception 'A cancelled order cannot be changed'; end if;
  if p_status = 6 then
    update public.products pr set stock = pr.stock + i.qty
    from public.order_items i where i.order_id = o.id and pr.id = i.product_id;
  end if;
  update public.orders set status = p_status where id = o.id;
end $$;

-- Admins only: mark an order paid or unpaid.
create or replace function public.admin_set_order_paid(p_order uuid, p_paid boolean) returns void
language plpgsql security definer set search_path = public as $$
declare o public.orders;
begin
  if not public.is_admin() then raise exception 'Only admins can do this'; end if;
  select * into o from public.orders where id = p_order for update;
  if not found then raise exception 'Order not found'; end if;
  if o.status = 6 then raise exception 'A cancelled order cannot be changed'; end if;
  update public.orders set payment_status = case when p_paid then 'paid' else 'unpaid' end where id = o.id;
end $$;

revoke all on function public.admin_dashboard() from public, anon;
revoke all on function public.admin_set_role(uuid, text) from public, anon;
revoke all on function public.admin_set_order_status(uuid, int) from public, anon;
revoke all on function public.admin_set_order_paid(uuid, boolean) from public, anon;
grant execute on function public.admin_dashboard() to authenticated;
grant execute on function public.admin_set_role(uuid, text) to authenticated;
grant execute on function public.admin_set_order_status(uuid, int) to authenticated;
grant execute on function public.admin_set_order_paid(uuid, boolean) to authenticated;

revoke all on function public.place_order(jsonb, text, text, text, text) from public, anon;
revoke all on function public.set_order_status(uuid, int) from public, anon;
revoke all on function public.set_order_paid(uuid, boolean) from public, anon;
revoke all on function public.my_product_hearts() from public, anon;
grant execute on function public.place_order(jsonb, text, text, text, text) to authenticated;
grant execute on function public.set_order_status(uuid, int) to authenticated;
grant execute on function public.set_order_paid(uuid, boolean) to authenticated;
grant execute on function public.my_product_hearts() to authenticated;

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
