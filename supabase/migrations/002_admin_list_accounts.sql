-- BusinessLink migration 002. Applied 2 January 2027.
create or replace function public.admin_list_accounts()
returns table (id uuid, name text, phone text, business_type text, town text, reg_number text, approved boolean)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Only admins can see this'; end if;
  return query select p.id, p.name, p.phone, p.business_type, p.town, p.reg_number, p.account_approved
    from public.profiles p order by p.account_approved, p.created_at desc limit 500;
end $$;
revoke all on function public.admin_list_accounts() from public, anon;
grant execute on function public.admin_list_accounts() to authenticated;
