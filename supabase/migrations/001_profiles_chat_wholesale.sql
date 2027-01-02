-- BusinessLink migration 001. Applied 2 January 2027.

-- 1. Business profile columns the app already uses, plus wholesale approval.
alter table public.profiles
  add column if not exists business_type text
    check (business_type in ('Retailer','Wholesaler','Supplier')),
  add column if not exists main_category text,
  add column if not exists town text,
  add column if not exists reg_number text,
  add column if not exists description text,
  add column if not exists profile_done boolean not null default false,
  add column if not exists account_approved boolean not null default false;

-- Users cannot change their own role or approval.
create or replace function public.guard_profile() returns trigger
language plpgsql set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.role := old.role;
    new.account_approved := old.account_approved;
  end if;
  return new;
end $$;

create or replace function public.admin_approve_account(p_user uuid, p_approved boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Only admins can do this'; end if;
  update public.profiles set account_approved = p_approved where id = p_user;
  if not found then raise exception 'Account not found'; end if;
end $$;
revoke all on function public.admin_approve_account(uuid, boolean) from public, anon;
grant execute on function public.admin_approve_account(uuid, boolean) to authenticated;

-- 2. Product unit (saving a product needs it).
alter table public.products
  add column if not exists unit text check (char_length(unit) <= 24);

-- 3. Chat requests.
alter table public.threads
  add column if not exists status text not null default 'pending'
    check (status in ('pending','accepted'));
update public.threads t set status = 'accepted'
 where exists (select 1 from public.messages m where m.thread_id = t.id);

create or replace function public.guard_thread_insert() returns trigger
language plpgsql set search_path = public as $$
begin
  if auth.uid() is not null then new.status := 'pending'; end if;
  return new;
end $$;
drop trigger if exists guard_thread_insert on public.threads;
create trigger guard_thread_insert before insert on public.threads
  for each row execute function public.guard_thread_insert();

-- The store owner may change only the status.
revoke update on public.threads from anon, authenticated;
grant update (status) on public.threads to authenticated;
drop policy if exists "threads update" on public.threads;
create policy "threads update" on public.threads for update to authenticated
  using (public.owns_store(store_id)) with check (public.owns_store(store_id));
drop policy if exists "threads delete" on public.threads;
create policy "threads delete" on public.threads for delete to authenticated
  using (buyer = auth.uid() or public.owns_store(store_id));

drop policy if exists "messages insert" on public.messages;
create policy "messages insert" on public.messages for insert to authenticated
  with check (sender = auth.uid() and public.in_thread(thread_id)
    and exists (select 1 from public.threads t
                where t.id = thread_id and t.status = 'accepted'));

-- Message rate limit: 20 a minute per sender.
create or replace function public.guard_message_rate() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from public.messages
       where sender = new.sender and created_at > now() - interval '1 minute') >= 20 then
    raise exception 'You are sending messages too quickly. Wait a minute.';
  end if;
  return new;
end $$;
revoke all on function public.guard_message_rate() from public, anon, authenticated;
drop trigger if exists guard_message_rate on public.messages;
create trigger guard_message_rate before insert on public.messages
  for each row execute function public.guard_message_rate();

-- 4. Wholesale prices: separate table, approved accounts only.
create or replace function public.can_see_wholesale() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and (account_approved or role = 'admin'))
$$;
revoke all on function public.can_see_wholesale() from public, anon;
grant execute on function public.can_see_wholesale() to authenticated;

create table if not exists public.product_wholesale (
  product_id uuid primary key references public.products(id) on delete cascade,
  price numeric(12,2) not null check (price >= 0),
  min_qty integer not null default 1 check (min_qty >= 1)
);
alter table public.product_wholesale enable row level security;
revoke all on public.product_wholesale from anon, authenticated;
grant select, insert, update, delete on public.product_wholesale to authenticated;

insert into public.product_wholesale (product_id, price, min_qty)
  select id, wholesale_price, greatest(coalesce(min_qty, 1), 1)
  from public.products where wholesale_price is not null
  on conflict (product_id) do nothing;
update public.products set wholesale_price = null where wholesale_price is not null;
-- The old column stays (nothing is dropped) but can no longer hold a price.
alter table public.products drop constraint if exists products_no_public_wholesale;
alter table public.products add constraint products_no_public_wholesale
  check (wholesale_price is null);

drop policy if exists "wholesale read" on public.product_wholesale;
create policy "wholesale read" on public.product_wholesale for select to authenticated
  using (
    exists (select 1 from public.products p
            where p.id = product_id and public.owns_store(p.store_id))
    or (public.can_see_wholesale() and exists (
          select 1 from public.products p join public.stores s on s.id = p.store_id
          where p.id = product_id and p.status = 'published' and s.status = 'active'))
  );
drop policy if exists "wholesale write" on public.product_wholesale;
create policy "wholesale write" on public.product_wholesale for all to authenticated
  using (exists (select 1 from public.products p
                 where p.id = product_id and public.owns_store(p.store_id)))
  with check (exists (select 1 from public.products p
                 where p.id = product_id and public.owns_store(p.store_id)));

-- 5. Checkout: enforce minimum order; wholesale price only for approved accounts.
create or replace function public.place_order(p_items jsonb, p_name text, p_phone text, p_address text, p_method text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  sid uuid; new_id uuid; l record; p public.products; st public.stores;
  u numeric; w numeric; has_del boolean; ids jsonb := '[]'::jsonb;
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
      if l.qty < p.min_qty then
        raise exception 'Minimum order for % is %', p.name, p.min_qty;
      end if;
      w := null;
      if public.can_see_wholesale() then
        select price into w from public.product_wholesale
         where product_id = p.id and l.qty >= min_qty;
      end if;
      u := coalesce(w, p.sale_price, p.price);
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

-- 6. A maintenance function that should not be callable through the API.
revoke execute on function public.rls_auto_enable() from public, anon, authenticated;

