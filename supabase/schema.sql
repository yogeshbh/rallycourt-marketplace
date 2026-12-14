-- RallyCourt multi-tenant badminton marketplace schema
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Organizer',
  avatar_url text,
  created_at timestamptz not null default now()
);

create table if not exists public.tournaments (
  id uuid primary key default gen_random_uuid(),
  organizer_id uuid not null references public.profiles(id) on delete restrict,
  title text not null,
  slug text not null unique,
  description text not null default '',
  banner_url text,
  venue text,
  city text,
  country text not null default 'India',
  start_date date not null,
  end_date date not null,
  registration_deadline date,
  entry_fee numeric(10,2) not null default 0,
  currency text not null default 'INR',
  format text not null default 'knockout' check (format in ('knockout','round_robin','group_knockout')),
  status text not null default 'upcoming' check (status in ('upcoming','registration_open','live','completed')),
  visibility text not null default 'draft' check (visibility in ('draft','public')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (end_date >= start_date)
);

create table if not exists public.tournament_admins (
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'admin' check (role in ('owner','admin','scorer')),
  created_at timestamptz not null default now(),
  primary key (tournament_id,user_id)
);

create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  name text not null,
  format text not null check (format in ('singles','doubles')),
  match_format text not null default 'knockout' check (match_format in ('knockout','round_robin','group_knockout')),
  max_entries integer check (max_entries is null or max_entries >= 2),
  min_age integer,
  max_age integer,
  eligibility text,
  best_of integer not null default 3 check (best_of in (1,3,5)),
  points_to_win integer not null default 21 check (points_to_win between 11 and 30),
  created_at timestamptz not null default now(),
  unique(tournament_id,name)
);

create table if not exists public.entries (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.categories(id) on delete cascade,
  display_name text not null,
  team_name text,
  club text,
  seed integer check (seed is null or seed > 0),
  status text not null default 'registered' check (status in ('registered','withdrawn','disqualified')),
  created_at timestamptz not null default now()
);

create table if not exists public.entry_members (
  id uuid primary key default gen_random_uuid(),
  entry_id uuid not null references public.entries(id) on delete cascade,
  full_name text not null,
  member_order smallint not null default 1,
  unique(entry_id,member_order)
);

create table if not exists public.entry_member_private (
  member_id uuid primary key references public.entry_members(id) on delete cascade,
  contact text
);

create table if not exists public.matches (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.categories(id) on delete cascade,
  round_number integer not null,
  match_number integer not null,
  bracket_group text not null default 'main',
  entry_a_id uuid references public.entries(id) on delete set null,
  entry_b_id uuid references public.entries(id) on delete set null,
  winner_entry_id uuid references public.entries(id) on delete set null,
  status text not null default 'scheduled' check (status in ('scheduled','live','completed','bye','walkover','cancelled')),
  court text,
  scheduled_at timestamptz,
  created_at timestamptz not null default now(),
  unique(category_id,round_number,match_number,bracket_group)
);

create table if not exists public.match_games (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  game_number integer not null,
  score_a integer not null default 0 check (score_a >= 0),
  score_b integer not null default 0 check (score_b >= 0),
  winner_entry_id uuid references public.entries(id) on delete set null,
  unique(match_id,game_number)
);

create index if not exists tournaments_public_idx on public.tournaments(visibility,status,start_date);
create index if not exists tournaments_organizer_idx on public.tournaments(organizer_id,created_at desc);
create index if not exists categories_tournament_idx on public.categories(tournament_id);
create index if not exists entries_category_idx on public.entries(category_id,seed);
create index if not exists matches_category_idx on public.matches(category_id,round_number,match_number);

create or replace function public.is_tournament_admin(target_tournament uuid)
returns boolean language sql stable security definer set search_path=public as $$
  select exists (select 1 from public.tournaments t where t.id=target_tournament and t.organizer_id=auth.uid())
  or exists (select 1 from public.tournament_admins ta where ta.tournament_id=target_tournament and ta.user_id=auth.uid());
$$;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  insert into public.profiles(id,display_name) values(new.id,coalesce(new.raw_user_meta_data->>'display_name',split_part(new.email,'@',1))) on conflict(id) do nothing;
  return new;
end; $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

alter table public.profiles enable row level security;
alter table public.tournaments enable row level security;
alter table public.tournament_admins enable row level security;
alter table public.categories enable row level security;
alter table public.entries enable row level security;
alter table public.entry_members enable row level security;
alter table public.entry_member_private enable row level security;
alter table public.matches enable row level security;
alter table public.match_games enable row level security;

drop policy if exists "Profiles visible to self" on public.profiles;
create policy "Profiles visible to self" on public.profiles for select using (id=auth.uid());
drop policy if exists "Profiles public organizer names" on public.profiles;
create policy "Profiles public organizer names" on public.profiles for select using (exists(select 1 from public.tournaments t where t.organizer_id=id and t.visibility='public'));
drop policy if exists "Profiles update self" on public.profiles;
create policy "Profiles update self" on public.profiles for update using (id=auth.uid()) with check (id=auth.uid());

drop policy if exists "Public can view published tournaments" on public.tournaments;
create policy "Public can view published tournaments" on public.tournaments for select using (visibility='public' or organizer_id=auth.uid() or public.is_tournament_admin(id));
drop policy if exists "Organizer creates own tournaments" on public.tournaments;
create policy "Organizer creates own tournaments" on public.tournaments for insert with check (organizer_id=auth.uid());
drop policy if exists "Organizer updates own tournaments" on public.tournaments;
create policy "Organizer updates own tournaments" on public.tournaments for update using (organizer_id=auth.uid() or public.is_tournament_admin(id)) with check (organizer_id=auth.uid() or public.is_tournament_admin(id));
drop policy if exists "Organizer deletes own tournaments" on public.tournaments;
create policy "Organizer deletes own tournaments" on public.tournaments for delete using (organizer_id=auth.uid());

drop policy if exists "Tournament admins view memberships" on public.tournament_admins;
create policy "Tournament admins view memberships" on public.tournament_admins for select using (user_id=auth.uid() or public.is_tournament_admin(tournament_id));
drop policy if exists "Owners manage memberships" on public.tournament_admins;
create policy "Owners manage memberships" on public.tournament_admins for all using (exists(select 1 from public.tournaments t where t.id=tournament_id and t.organizer_id=auth.uid())) with check (exists(select 1 from public.tournaments t where t.id=tournament_id and t.organizer_id=auth.uid()));

-- Child table policies inherit access through the parent tournament.
create policy "Public categories read" on public.categories for select using (exists(select 1 from public.tournaments t where t.id=tournament_id and t.visibility='public') or public.is_tournament_admin(tournament_id));
create policy "Admins manage categories" on public.categories for all using (public.is_tournament_admin(tournament_id)) with check (public.is_tournament_admin(tournament_id));
create policy "Public entries read" on public.entries for select using (exists(select 1 from public.categories c join public.tournaments t on t.id=c.tournament_id where c.id=category_id and t.visibility='public') or exists(select 1 from public.categories c where c.id=category_id and public.is_tournament_admin(c.tournament_id)));
create policy "Admins manage entries" on public.entries for all using (exists(select 1 from public.categories c where c.id=category_id and public.is_tournament_admin(c.tournament_id))) with check (exists(select 1 from public.categories c where c.id=category_id and public.is_tournament_admin(c.tournament_id)));
create policy "Public member names read" on public.entry_members for select using (exists(select 1 from public.entries e join public.categories c on c.id=e.category_id join public.tournaments t on t.id=c.tournament_id where e.id=entry_id and t.visibility='public') or exists(select 1 from public.entries e join public.categories c on c.id=e.category_id where e.id=entry_id and public.is_tournament_admin(c.tournament_id)));
create policy "Admins manage entry members" on public.entry_members for all using (exists(select 1 from public.entries e join public.categories c on c.id=e.category_id where e.id=entry_id and public.is_tournament_admin(c.tournament_id))) with check (exists(select 1 from public.entries e join public.categories c on c.id=e.category_id where e.id=entry_id and public.is_tournament_admin(c.tournament_id)));
create policy "Admins manage private member contacts" on public.entry_member_private for all using (exists(select 1 from public.entry_members em join public.entries e on e.id=em.entry_id join public.categories c on c.id=e.category_id where em.id=member_id and public.is_tournament_admin(c.tournament_id))) with check (exists(select 1 from public.entry_members em join public.entries e on e.id=em.entry_id join public.categories c on c.id=e.category_id where em.id=member_id and public.is_tournament_admin(c.tournament_id))); 
create policy "Public matches read" on public.matches for select using (exists(select 1 from public.categories c join public.tournaments t on t.id=c.tournament_id where c.id=category_id and t.visibility='public') or exists(select 1 from public.categories c where c.id=category_id and public.is_tournament_admin(c.tournament_id)));
create policy "Admins manage matches" on public.matches for all using (exists(select 1 from public.categories c where c.id=category_id and public.is_tournament_admin(c.tournament_id))) with check (exists(select 1 from public.categories c where c.id=category_id and public.is_tournament_admin(c.tournament_id)));
create policy "Public match games read" on public.match_games for select using (exists(select 1 from public.matches m join public.categories c on c.id=m.category_id join public.tournaments t on t.id=c.tournament_id where m.id=match_id and t.visibility='public') or exists(select 1 from public.matches m join public.categories c on c.id=m.category_id where m.id=match_id and public.is_tournament_admin(c.tournament_id)));
create policy "Admins manage match games" on public.match_games for all using (exists(select 1 from public.matches m join public.categories c on c.id=m.category_id where m.id=match_id and public.is_tournament_admin(c.tournament_id))) with check (exists(select 1 from public.matches m join public.categories c on c.id=m.category_id where m.id=match_id and public.is_tournament_admin(c.tournament_id)));

-- Transactional knockout draw. Seeded entries are ordered first; unseeded entries are randomized.
create or replace function public.generate_knockout_draw(p_category_id uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  v_tournament uuid; v_n integer; v_size integer:=1; v_rounds integer:=0; v_round integer; v_i integer; v_a uuid; v_b uuid; v_ids uuid[]; v_match uuid; v_round_count integer; v_byes integer; v_a2 uuid; v_b2 uuid;
begin
  select tournament_id into v_tournament from public.categories where id=p_category_id;
  if v_tournament is null then raise exception 'Category not found'; end if;
  if not public.is_tournament_admin(v_tournament) then raise exception 'Not authorized'; end if;
  select array_agg(id order by seed nulls last, seed, random()),count(*) into v_ids,v_n from public.entries where category_id=p_category_id and status='registered';
  if coalesce(v_n,0)<2 then raise exception 'At least two registered entries are required'; end if;
  while v_size<v_n loop v_size:=v_size*2; end loop;
  delete from public.matches where category_id=p_category_id;
  v_round_count:=v_size/2;
  v_byes:=v_size-v_n;
  for v_i in 1..v_round_count loop
    if v_i<=v_byes then
      v_a:=v_ids[v_i]; v_b:=null;
    else
      v_a:=v_ids[v_byes+(v_i-v_byes)*2-1];
      v_b:=v_ids[v_byes+(v_i-v_byes)*2];
    end if;
    insert into public.matches(category_id,round_number,match_number,entry_a_id,entry_b_id,winner_entry_id,status)
    values(p_category_id,1,v_i,v_a,v_b,case when v_b is null then v_a else null end,case when v_b is null then 'bye' else 'scheduled' end);
  end loop;
  v_round:=2;
  while v_round_count>1 loop
    v_round_count:=v_round_count/2;
    for v_i in 1..v_round_count loop
      select winner_entry_id into v_a2 from public.matches where category_id=p_category_id and round_number=v_round-1 and match_number=(v_i*2)-1;
      select winner_entry_id into v_b2 from public.matches where category_id=p_category_id and round_number=v_round-1 and match_number=(v_i*2);
      insert into public.matches(category_id,round_number,match_number,entry_a_id,entry_b_id,status) values(p_category_id,v_round,v_i,v_a2,v_b2,'scheduled');
    end loop;
    v_round:=v_round+1;
  end loop;
  return jsonb_build_object('category_id',p_category_id,'entries',v_n,'bracket_size',v_size,'byes',v_size-v_n,'rounds',v_round-1);
end; $$;
revoke all on function public.generate_knockout_draw(uuid) from public;
grant execute on function public.generate_knockout_draw(uuid) to authenticated;

create or replace function public.generate_round_robin_draw(p_category_id uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  v_tournament uuid; v_ids uuid[]; v_n integer; v_total integer; v_round integer; v_i integer; v_j integer; v_home uuid; v_away uuid; v_match_no integer:=0;
begin
  select tournament_id into v_tournament from public.categories where id=p_category_id;
  if v_tournament is null then raise exception 'Category not found'; end if;
  if not public.is_tournament_admin(v_tournament) then raise exception 'Not authorized'; end if;
  select array_agg(id order by seed nulls last, seed, random()),count(*) into v_ids,v_n from public.entries where category_id=p_category_id and status='registered';
  if coalesce(v_n,0)<2 then raise exception 'At least two registered entries are required'; end if;
  if v_n%2=1 then v_ids:=array_append(v_ids,null::uuid); end if;
  v_total:=array_length(v_ids,1);
  delete from public.matches where category_id=p_category_id;
  for v_round in 1..(v_total-1) loop
    for v_i in 1..(v_total/2) loop
      v_home:=v_ids[v_i]; v_away:=v_ids[v_total-v_i+1];
      if v_home is not null and v_away is not null then
        v_match_no:=v_match_no+1;
        insert into public.matches(category_id,round_number,match_number,entry_a_id,entry_b_id,status)
        values(p_category_id,v_round,v_match_no,v_home,v_away,'scheduled');
      end if;
    end loop;
    -- Circle method: keep first slot fixed and rotate the remaining slots.
    v_ids:=array[v_ids[1]] || array[v_ids[v_total]] || v_ids[2:v_total-1];
  end loop;
  return jsonb_build_object('category_id',p_category_id,'entries',v_n,'rounds',v_total-1,'matches',v_match_no);
end; $$;
revoke all on function public.generate_round_robin_draw(uuid) from public;
grant execute on function public.generate_round_robin_draw(uuid) to authenticated;
