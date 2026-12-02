-- =====================================================================
-- Faith Circle — database schema (Supabase / Postgres)
-- Run once: Supabase dashboard > SQL Editor > New query > paste > Run
-- Safe to re-run on an empty project. Plain Postgres: portable to any
-- Postgres host later (Neon, AWS RDS, Google Cloud SQL, etc).
-- =====================================================================

-- ---------- Tables ---------------------------------------------------

create table if not exists public.churches (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (char_length(name) between 2 and 120),
  city        text check (char_length(city) <= 80),
  code        text unique not null default lower(substr(md5(random()::text), 1, 6)),
  status      text not null default 'active' check (status in ('active','suspended')),
  created_by  uuid references auth.users on delete set null default auth.uid(),
  created_at  timestamptz not null default now()
);

create table if not exists public.profiles (
  id             uuid primary key references auth.users on delete cascade,
  email          text,
  full_name      text check (char_length(full_name) <= 80),
  church_id      uuid references public.churches on delete set null,
  role           text not null default 'member'  check (role in ('member','church_admin')),
  status         text not null default 'none'    check (status in ('none','pending','approved','blocked')),
  is_site_admin  boolean not null default false,
  created_at     timestamptz not null default now()
);

create table if not exists public.contractors (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null default auth.uid() references auth.users on delete cascade,
  church_id     uuid not null references public.churches on delete cascade,
  business      text not null check (char_length(business) between 2 and 120),
  trade         text not null check (char_length(trade) <= 40),
  phone         text check (char_length(phone) <= 30),
  email         text check (char_length(email) <= 120),
  service_area  text check (char_length(service_area) <= 120),
  bio           text check (char_length(bio) <= 1000),
  hidden        boolean not null default false,
  created_at    timestamptz not null default now()
);

create table if not exists public.reviews (
  id             uuid primary key default gen_random_uuid(),
  contractor_id  uuid not null references public.contractors on delete cascade,
  user_id        uuid not null default auth.uid() references auth.users on delete cascade,
  rating         int  not null check (rating between 1 and 5),
  body           text check (char_length(body) <= 1500),
  author_name    text,                    -- filled in automatically
  hidden         boolean not null default false,
  created_at     timestamptz not null default now(),
  unique (contractor_id, user_id)          -- one review per person per contractor
);

create index if not exists contractors_church_idx  on public.contractors (church_id, created_at desc);
create index if not exists contractors_trade_idx   on public.contractors (church_id, trade);
create index if not exists reviews_contractor_idx  on public.reviews (contractor_id);
create index if not exists profiles_church_idx     on public.profiles (church_id, status);

-- ---------- Helper functions (run with owner rights, bypass RLS) -----

create or replace function public.is_site_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select is_site_admin from profiles where id = auth.uid()), false)
$$;

-- The church the caller is an APPROVED member of (null otherwise)
create or replace function public.my_church() returns uuid
language sql stable security definer set search_path = public as $$
  select p.church_id from profiles p join churches c on c.id = p.church_id
  where p.id = auth.uid() and p.status = 'approved' and c.status = 'active'
$$;

-- The church the caller belongs to in any status (so pending people can see its name)
create or replace function public.my_church_any() returns uuid
language sql stable security definer set search_path = public as $$
  select church_id from profiles where id = auth.uid()
$$;

create or replace function public.is_church_admin(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_site_admin() or exists (
    select 1 from profiles
    where id = auth.uid() and church_id = cid and role = 'church_admin' and status = 'approved')
$$;

create or replace function public.contractor_church(cid uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select church_id from contractors where id = cid
$$;

-- ---------- New sign-ups get a profile automatically -----------------

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, email, full_name)
  values (new.id, new.email, nullif(trim(new.raw_user_meta_data->>'full_name'), ''))
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- Member actions -------------------------------------------

create or replace function public.create_church(n text, c text) returns text
language plpgsql security definer set search_path = public as $$
declare cid uuid; ccode text;
begin
  if auth.uid() is null then raise exception 'Please sign in first'; end if;
  insert into churches (name, city) values (trim(n), nullif(trim(c), ''))
    returning id, code into cid, ccode;
  update profiles set church_id = cid, role = 'church_admin', status = 'approved'
    where id = auth.uid();
  return ccode;
end $$;

create or replace function public.join_church(c text) returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid; cstatus text;
begin
  if auth.uid() is null then raise exception 'Please sign in first'; end if;
  select id, status into cid, cstatus from churches where code = lower(trim(c));
  if cid is null then raise exception 'No church found with that code'; end if;
  if cstatus <> 'active' then raise exception 'That church is not accepting members right now'; end if;
  if exists (select 1 from profiles where id = auth.uid() and status = 'blocked' and church_id = cid) then
    raise exception 'Please contact your church admin';
  end if;
  update profiles set church_id = cid, role = 'member', status = 'pending' where id = auth.uid();
end $$;

create or replace function public.leave_church() returns void
language sql security definer set search_path = public as $$
  update profiles set church_id = null, role = 'member', status = 'none'
  where id = auth.uid() and status <> 'blocked'
$$;

create or replace function public.set_my_name(n text) returns void
language sql security definer set search_path = public as $$
  update profiles set full_name = nullif(trim(n), '') where id = auth.uid()
$$;

-- ---------- Admin actions --------------------------------------------

-- action: 'approve' | 'block' | 'remove' | 'make_admin' | 'make_member'
create or replace function public.admin_member(target uuid, action text) returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid;
begin
  select church_id into cid from profiles where id = target;
  if cid is null or not public.is_church_admin(cid) then raise exception 'Not allowed'; end if;
  if target = auth.uid() and not public.is_site_admin() then
    raise exception 'You cannot change your own access';
  end if;
  if    action = 'approve'     then update profiles set status = 'approved' where id = target;
  elsif action = 'block'       then update profiles set status = 'blocked', role = 'member' where id = target;
  elsif action = 'remove'      then update profiles set church_id = null, status = 'none', role = 'member' where id = target;
  elsif action = 'make_admin'  then update profiles set role = 'church_admin', status = 'approved' where id = target;
  elsif action = 'make_member' then update profiles set role = 'member' where id = target;
  else raise exception 'Unknown action'; end if;
end $$;

create or replace function public.admin_update_church(cid uuid, n text, c text, new_code boolean) returns text
language plpgsql security definer set search_path = public as $$
declare ccode text;
begin
  if not public.is_church_admin(cid) then raise exception 'Not allowed'; end if;
  update churches set
    name = coalesce(nullif(trim(n), ''), name),
    city = coalesce(nullif(trim(c), ''), city),
    code = case when new_code then lower(substr(md5(random()::text), 1, 6)) else code end
  where id = cid returning code into ccode;
  return ccode;
end $$;

create or replace function public.site_set_church_status(cid uuid, s text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_site_admin() then raise exception 'Not allowed'; end if;
  update churches set status = s where id = cid;
end $$;

create or replace function public.site_overview()
returns table (id uuid, name text, city text, code text, status text,
               members bigint, pending bigint, listings bigint, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_site_admin() then raise exception 'Not allowed'; end if;
  return query
    select c.id, c.name, c.city, c.code, c.status,
      (select count(*) from profiles p where p.church_id = c.id and p.status = 'approved'),
      (select count(*) from profiles p where p.church_id = c.id and p.status = 'pending'),
      (select count(*) from contractors k where k.church_id = c.id),
      c.created_at
    from churches c order by c.created_at desc;
end $$;

-- Tiny call used by the free keep-alive job so the free database never pauses
create or replace function public.ping() returns int
language sql stable as $$ select 1 $$;

-- Non-admins may not hide/unhide or move listings
create or replace function public.guard_contractor() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_church_admin(old.church_id) and (
       new.hidden is distinct from old.hidden
    or new.church_id is distinct from old.church_id
    or new.user_id is distinct from old.user_id) then
    raise exception 'Not allowed';
  end if;
  return new;
end $$;
drop trigger if exists contractors_guard on public.contractors;
create trigger contractors_guard before update on public.contractors
  for each row execute function public.guard_contractor();

-- Reviews carry the reviewer's display name (members can't read other profiles)
create or replace function public.review_author() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.author_name := coalesce((select full_name from profiles where id = auth.uid()), 'Church member');
  return new;
end $$;
drop trigger if exists reviews_author on public.reviews;
create trigger reviews_author before insert on public.reviews
  for each row execute function public.review_author();

-- ---------- Row-level security ---------------------------------------

alter table public.churches    enable row level security;
alter table public.profiles    enable row level security;
alter table public.contractors enable row level security;
alter table public.reviews     enable row level security;

drop policy if exists churches_read on public.churches;
create policy churches_read on public.churches for select
  using (id = public.my_church_any() or public.is_site_admin());

drop policy if exists profiles_read on public.profiles;
create policy profiles_read on public.profiles for select
  using (id = auth.uid() or public.is_church_admin(church_id));
-- (profiles are changed only through the functions above)

drop policy if exists contractors_read on public.contractors;
create policy contractors_read on public.contractors for select
  using ((church_id = public.my_church() and not hidden)
         or user_id = auth.uid()
         or public.is_church_admin(church_id));

drop policy if exists contractors_add on public.contractors;
create policy contractors_add on public.contractors for insert
  with check (church_id = public.my_church() and user_id = auth.uid() and not hidden);

drop policy if exists contractors_edit on public.contractors;
create policy contractors_edit on public.contractors for update
  using (user_id = auth.uid() or public.is_church_admin(church_id));

drop policy if exists contractors_delete on public.contractors;
create policy contractors_delete on public.contractors for delete
  using (user_id = auth.uid() or public.is_church_admin(church_id));

drop policy if exists reviews_read on public.reviews;
create policy reviews_read on public.reviews for select
  using ((not hidden and public.contractor_church(contractor_id) = public.my_church())
         or user_id = auth.uid()
         or public.is_church_admin(public.contractor_church(contractor_id)));

drop policy if exists reviews_add on public.reviews;
create policy reviews_add on public.reviews for insert
  with check (user_id = auth.uid() and not hidden
    and exists (select 1 from public.contractors k
                where k.id = contractor_id and k.church_id = public.my_church()
                  and not k.hidden and k.user_id <> auth.uid()));

drop policy if exists reviews_moderate on public.reviews;
create policy reviews_moderate on public.reviews for update
  using (public.is_church_admin(public.contractor_church(contractor_id)));

drop policy if exists reviews_delete on public.reviews;
create policy reviews_delete on public.reviews for delete
  using (user_id = auth.uid() or public.is_church_admin(public.contractor_church(contractor_id)));

-- ---------- Access grants (new Supabase projects require these) ------

grant usage on schema public to anon, authenticated;
revoke all on all tables in schema public from anon;
grant select, insert, update, delete on all tables in schema public to authenticated;
revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
grant execute on function public.ping() to anon;
