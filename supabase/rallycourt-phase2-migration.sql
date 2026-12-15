-- RallyCourt Phase 2 migration. Run AFTER the original supabase/schema.sql.
-- Safe to re-run: uses IF NOT EXISTS / CREATE OR REPLACE / DROP POLICY IF EXISTS.
create extension if not exists pgcrypto;

alter table public.entries add column if not exists registered_by uuid references auth.users(id) on delete set null;
alter table public.entries add column if not exists registration_source text not null default 'organizer' check (registration_source in ('organizer','player','csv'));

create table if not exists public.tournament_admin_invitations (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  email text not null,
  role text not null default 'admin' check (role in ('admin','scorer')),
  token uuid not null unique default gen_random_uuid(),
  invited_by uuid not null references auth.users(id) on delete cascade,
  expires_at timestamptz not null default now() + interval '7 days',
  accepted_at timestamptz,
  created_at timestamptz not null default now(),
  unique(tournament_id,email)
);
create index if not exists tournament_admin_invites_token_idx on public.tournament_admin_invitations(token);
create unique index if not exists entries_one_registration_per_user_idx on public.entries(category_id,registered_by) where registered_by is not null and status='registered';
alter table public.tournament_admin_invitations enable row level security;
drop policy if exists "Invitation recipient can view own invitation" on public.tournament_admin_invitations;
create policy "Invitation recipient can view own invitation" on public.tournament_admin_invitations
  for select to authenticated using (lower(email)=lower(auth.jwt()->>'email'));
drop policy if exists "Owners manage invitations" on public.tournament_admin_invitations;
create policy "Owners manage invitations" on public.tournament_admin_invitations
  for all to authenticated using (exists(select 1 from public.tournaments t where t.id=tournament_id and t.organizer_id=auth.uid()))
  with check (exists(select 1 from public.tournaments t where t.id=tournament_id and t.organizer_id=auth.uid()));

create or replace function public.accept_tournament_invitation(p_token uuid)
returns uuid language plpgsql security definer set search_path=public,auth as $$
declare v_inv public.tournament_admin_invitations%rowtype; v_email text;
begin
  if auth.uid() is null then raise exception 'Please sign in before accepting this invitation'; end if;
  select lower(email) into v_email from auth.users where id=auth.uid();
  select * into v_inv from public.tournament_admin_invitations where token=p_token for update;
  if not found then raise exception 'Invitation link is invalid'; end if;
  if v_inv.accepted_at is not null then raise exception 'This invitation has already been accepted'; end if;
  if v_inv.expires_at < now() then raise exception 'This invitation has expired'; end if;
  if lower(v_inv.email) <> v_email then raise exception 'Sign in with the email address that received this invitation'; end if;
  insert into public.tournament_admins(tournament_id,user_id,role)
  values(v_inv.tournament_id,auth.uid(),v_inv.role)
  on conflict(tournament_id,user_id) do update set role=excluded.role;
  update public.tournament_admin_invitations set accepted_at=now() where id=v_inv.id;
  return v_inv.tournament_id;
end; $$;
revoke all on function public.accept_tournament_invitation(uuid) from public;
grant execute on function public.accept_tournament_invitation(uuid) to authenticated;

-- Role-aware authorization: admins manage setup; scorers can only record results.
create or replace function public.can_manage_tournament(target_tournament uuid)
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.tournaments t where t.id=target_tournament and t.organizer_id=auth.uid())
  or exists(select 1 from public.tournament_admins ta where ta.tournament_id=target_tournament and ta.user_id=auth.uid() and ta.role='admin');
$$;
create or replace function public.can_score_tournament(target_tournament uuid)
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.tournaments t where t.id=target_tournament and t.organizer_id=auth.uid())
  or exists(select 1 from public.tournament_admins ta where ta.tournament_id=target_tournament and ta.user_id=auth.uid() and ta.role in ('admin','scorer'));
$$;
revoke all on function public.can_manage_tournament(uuid) from public;
revoke all on function public.can_score_tournament(uuid) from public;
grant execute on function public.can_manage_tournament(uuid) to authenticated;
grant execute on function public.can_score_tournament(uuid) to authenticated;

drop policy if exists "Organizer updates own tournaments" on public.tournaments;
create policy "Organizer updates own tournaments" on public.tournaments for update using (public.can_manage_tournament(id)) with check (public.can_manage_tournament(id));
drop policy if exists "Admins manage categories" on public.categories;
create policy "Admins manage categories" on public.categories for all using (public.can_manage_tournament(tournament_id)) with check (public.can_manage_tournament(tournament_id));
drop policy if exists "Admins manage entries" on public.entries;
create policy "Admins manage entries" on public.entries for all using (exists(select 1 from public.categories c where c.id=category_id and public.can_manage_tournament(c.tournament_id))) with check (exists(select 1 from public.categories c where c.id=category_id and public.can_manage_tournament(c.tournament_id)));
drop policy if exists "Admins manage entry members" on public.entry_members;
create policy "Admins manage entry members" on public.entry_members for all using (exists(select 1 from public.entries e join public.categories c on c.id=e.category_id where e.id=entry_id and public.can_manage_tournament(c.tournament_id))) with check (exists(select 1 from public.entries e join public.categories c on c.id=e.category_id where e.id=entry_id and public.can_manage_tournament(c.tournament_id)));
drop policy if exists "Admins manage private member contacts" on public.entry_member_private;
create policy "Admins manage private member contacts" on public.entry_member_private for all using (exists(select 1 from public.entry_members em join public.entries e on e.id=em.entry_id join public.categories c on c.id=e.category_id where em.id=member_id and public.can_manage_tournament(c.tournament_id))) with check (exists(select 1 from public.entry_members em join public.entries e on e.id=em.entry_id join public.categories c on c.id=e.category_id where em.id=member_id and public.can_manage_tournament(c.tournament_id)));
drop policy if exists "Admins manage matches" on public.matches;
create policy "Admins manage matches" on public.matches for all using (exists(select 1 from public.categories c where c.id=category_id and public.can_score_tournament(c.tournament_id))) with check (exists(select 1 from public.categories c where c.id=category_id and public.can_score_tournament(c.tournament_id)));
drop policy if exists "Admins manage match games" on public.match_games;
create policy "Admins manage match games" on public.match_games for all using (exists(select 1 from public.matches m join public.categories c on c.id=m.category_id where m.id=match_id and public.can_score_tournament(c.tournament_id))) with check (exists(select 1 from public.matches m join public.categories c on c.id=m.category_id where m.id=match_id and public.can_score_tournament(c.tournament_id)));

-- Registration is authenticated; contact details remain in the private table.
create or replace function public.register_for_tournament(
  p_slug text, p_category_id uuid, p_display_name text, p_member_names text[], p_club text default null, p_contact text default null
) returns uuid language plpgsql security definer set search_path=public,auth as $$
declare v_t public.tournaments%rowtype; v_c public.categories%rowtype; v_entry uuid; v_name text; v_order integer:=0; v_member uuid;
begin
  if auth.uid() is null then raise exception 'Create an account or sign in to register'; end if;
  select * into v_t from public.tournaments where slug=p_slug and visibility='public';
  if not found then raise exception 'Tournament not found'; end if;
  if v_t.status <> 'registration_open' then raise exception 'Registration is not open for this tournament'; end if;
  if v_t.registration_deadline is not null and v_t.registration_deadline < current_date then raise exception 'Registration deadline has passed'; end if;
  select * into v_c from public.categories where id=p_category_id and tournament_id=v_t.id for update;
  if not found then raise exception 'Invalid tournament category'; end if;
  if p_display_name is null or length(trim(p_display_name))=0 then raise exception 'Enter a player or team name'; end if;
  if coalesce(array_length(p_member_names, 1), 0) <> (case when v_c.format = 'doubles' then 2 else 1 end) then raise exception 'This category requires the correct number of player names'; end if;
  if exists(select 1 from unnest(p_member_names) n where nullif(trim(n),'') is null) then raise exception 'Player names cannot be empty'; end if;
  if v_c.max_entries is not null and (select count(*) from public.entries where category_id=v_c.id and status='registered') >= v_c.max_entries then raise exception 'This category is full'; end if;
  if exists(select 1 from public.entries where category_id=v_c.id and registered_by=auth.uid() and status='registered') then raise exception 'You have already registered for this category'; end if;
  insert into public.entries(category_id,display_name,club,status,registered_by,registration_source)
  values(v_c.id,trim(p_display_name),nullif(trim(coalesce(p_club,'')),''),'registered',auth.uid(),'player') returning id into v_entry;
  foreach v_name in array p_member_names loop
    v_order:=v_order+1;
    insert into public.entry_members(entry_id,full_name,member_order) values(v_entry,trim(v_name),v_order) returning id into v_member;
    if p_contact is not null and length(trim(p_contact))>0 then insert into public.entry_member_private(member_id,contact) values(v_member,trim(p_contact)); end if;
  end loop;
  return v_entry;
end; $$;
revoke all on function public.register_for_tournament(text,uuid,text,text[],text,text) from public;
grant execute on function public.register_for_tournament(text,uuid,text,text[],text,text) to authenticated;

-- Server-side score validation and atomic knockout winner advancement.
create or replace function public.record_match_result(p_match_id uuid, p_games jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  v_m public.matches%rowtype; v_c public.categories%rowtype; v_t uuid; v_best integer; v_target integer;
  v_need integer; v_wins_a integer:=0; v_wins_b integer:=0; v_game jsonb; v_a integer; v_b integer; v_g integer:=0;
  v_game_winner uuid; v_winner uuid; v_next public.matches%rowtype; v_slot text; v_old uuid;
begin
  select * into v_m from public.matches where id=p_match_id for update;
  if not found then raise exception 'Match not found'; end if;
  select * into v_c from public.categories where id=v_m.category_id;
  v_t:=v_c.tournament_id;
  if not public.can_score_tournament(v_t) then raise exception 'Not authorized to score this match'; end if;
  if v_m.entry_a_id is null or v_m.entry_b_id is null then raise exception 'Both players or teams must be assigned before scoring'; end if;
  if p_games is null or jsonb_typeof(p_games) <> 'array' then raise exception 'Scores must be submitted as a list of games'; end if;
  v_best:=v_c.best_of; v_target:=v_c.points_to_win; v_need:=(v_best/2)+1;
  if jsonb_array_length(p_games) < v_need or jsonb_array_length(p_games) > v_best then raise exception 'Submit a valid number of games'; end if;
  delete from public.match_games where match_id=p_match_id;
  for v_game in select value from jsonb_array_elements(p_games) loop
    v_g:=v_g+1; v_a:=(v_game->>'score_a')::integer; v_b:=(v_game->>'score_b')::integer;
    if v_a < 0 or v_b < 0 or v_a=v_b then raise exception 'Each game must have non-negative scores and a winner'; end if;
    if not ((greatest(v_a,v_b)>=v_target and abs(v_a-v_b)>=2) or (greatest(v_a,v_b)=30 and least(v_a,v_b)=29)) then
      raise exception 'Game % must reach % points with a 2-point lead (maximum 30)',v_g,v_target;
    end if;
    if v_wins_a>=v_need or v_wins_b>=v_need then raise exception 'Do not submit games after the match is decided'; end if;
    v_game_winner:=case when v_a>v_b then v_m.entry_a_id else v_m.entry_b_id end;
    if v_game_winner=v_m.entry_a_id then v_wins_a:=v_wins_a+1; else v_wins_b:=v_wins_b+1; end if;
    insert into public.match_games(match_id,game_number,score_a,score_b,winner_entry_id) values(p_match_id,v_g,v_a,v_b,v_game_winner);
  end loop;
  if greatest(v_wins_a,v_wins_b) <> v_need then raise exception 'The submitted games do not produce a match winner'; end if;
  v_winner:=case when v_wins_a>v_wins_b then v_m.entry_a_id else v_m.entry_b_id end;
  update public.matches set winner_entry_id=v_winner,status='completed' where id=p_match_id;
  if v_c.match_format='knockout' and v_m.bracket_group='main' then
    select * into v_next from public.matches where category_id=v_m.category_id and bracket_group=v_m.bracket_group and round_number=v_m.round_number+1 and match_number=ceil(v_m.match_number::numeric/2)::integer for update;
    if found then
      v_slot:=case when mod(v_m.match_number,2)=1 then 'entry_a_id' else 'entry_b_id' end;
      v_old:=case when v_slot='entry_a_id' then v_next.entry_a_id else v_next.entry_b_id end;
      if v_next.status in ('live','completed') and v_old is distinct from v_winner then raise exception 'A later-round match has started. Correct or reset that match before changing this result'; end if;
      if v_slot='entry_a_id' then update public.matches set entry_a_id=v_winner where id=v_next.id; else update public.matches set entry_b_id=v_winner where id=v_next.id; end if;
    end if;
  end if;
  return jsonb_build_object('match_id',p_match_id,'winner_entry_id',v_winner,'games_a',v_wins_a,'games_b',v_wins_b);
end; $$;
revoke all on function public.record_match_result(uuid,jsonb) from public;
grant execute on function public.record_match_result(uuid,jsonb) to authenticated;

create or replace function public.clear_match_result(p_match_id uuid)
returns void language plpgsql security definer set search_path=public as $$
declare v_m public.matches%rowtype; v_c public.categories%rowtype; v_t uuid; v_next public.matches%rowtype; v_slot text;
begin
  select * into v_m from public.matches where id=p_match_id for update;
  if not found then raise exception 'Match not found'; end if;
  select * into v_c from public.categories where id=v_m.category_id; v_t:=v_c.tournament_id;
  if not public.can_score_tournament(v_t) then raise exception 'Not authorized'; end if;
  if v_c.match_format='knockout' and v_m.bracket_group='main' then
    select * into v_next from public.matches where category_id=v_m.category_id and bracket_group=v_m.bracket_group and round_number=v_m.round_number+1 and match_number=ceil(v_m.match_number::numeric/2)::integer for update;
    if found and v_next.status in ('live','completed') then raise exception 'Cannot clear this result because the next-round match has started'; end if;
    if found then v_slot:=case when mod(v_m.match_number,2)=1 then 'entry_a_id' else 'entry_b_id' end;
      if v_slot='entry_a_id' then update public.matches set entry_a_id=null where id=v_next.id; else update public.matches set entry_b_id=null where id=v_next.id; end if;
    end if;
  end if;
  delete from public.match_games where match_id=p_match_id;
  update public.matches set winner_entry_id=null,status='scheduled' where id=p_match_id;
end; $$;
revoke all on function public.clear_match_result(uuid) from public;
grant execute on function public.clear_match_result(uuid) to authenticated;

-- Public match reads are already enabled by Phase 1 RLS. Registration inserts are intentionally RPC-only.

-- Restrict draw generation to the owner/admin role; scorers must not rebuild fixtures.
create or replace function public.generate_knockout_draw(p_category_id uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  v_tournament uuid; v_n integer; v_size integer:=1; v_round integer; v_i integer; v_a uuid; v_b uuid; v_ids uuid[]; v_round_count integer; v_byes integer; v_a2 uuid; v_b2 uuid;
begin
  select tournament_id into v_tournament from public.categories where id=p_category_id;
  if v_tournament is null then raise exception 'Category not found'; end if;
  if not public.can_manage_tournament(v_tournament) then raise exception 'Not authorized to generate draws'; end if;
  select array_agg(id order by seed nulls last, seed, random()),count(*) into v_ids,v_n from public.entries where category_id=p_category_id and status='registered';
  if coalesce(v_n,0)<2 then raise exception 'At least two registered entries are required'; end if;
  while v_size<v_n loop v_size:=v_size*2; end loop;
  if exists(select 1 from public.matches where category_id=p_category_id and status in ('live','completed','walkover')) then raise exception 'Cannot regenerate a draw after play has started'; end if;
  delete from public.matches where category_id=p_category_id;
  v_round_count:=v_size/2; v_byes:=v_size-v_n;
  for v_i in 1..v_round_count loop
    if v_i<=v_byes then v_a:=v_ids[v_i]; v_b:=null;
    else v_a:=v_ids[v_byes+(v_i-v_byes)*2-1]; v_b:=v_ids[v_byes+(v_i-v_byes)*2]; end if;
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
  v_tournament uuid; v_ids uuid[]; v_n integer; v_total integer; v_round integer; v_i integer; v_home uuid; v_away uuid; v_match_no integer:=0;
begin
  select tournament_id into v_tournament from public.categories where id=p_category_id;
  if v_tournament is null then raise exception 'Category not found'; end if;
  if not public.can_manage_tournament(v_tournament) then raise exception 'Not authorized to generate draws'; end if;
  select array_agg(id order by seed nulls last, seed, random()),count(*) into v_ids,v_n from public.entries where category_id=p_category_id and status='registered';
  if coalesce(v_n,0)<2 then raise exception 'At least two registered entries are required'; end if;
  if exists(select 1 from public.matches where category_id=p_category_id and status in ('live','completed','walkover')) then raise exception 'Cannot regenerate a draw after play has started'; end if;
  if v_n%2=1 then v_ids:=array_append(v_ids,null::uuid); end if;
  v_total:=array_length(v_ids,1);
  delete from public.matches where category_id=p_category_id;
  for v_round in 1..(v_total-1) loop
    for v_i in 1..(v_total/2) loop
      v_home:=v_ids[v_i]; v_away:=v_ids[v_total-v_i+1];
      if v_home is not null and v_away is not null then
        v_match_no:=v_match_no+1;
        insert into public.matches(category_id,round_number,match_number,entry_a_id,entry_b_id,status) values(p_category_id,v_round,v_match_no,v_home,v_away,'scheduled');
      end if;
    end loop;
    v_ids:=array[v_ids[1]] || array[v_ids[v_total]] || v_ids[2:v_total-1];
  end loop;
  return jsonb_build_object('category_id',p_category_id,'entries',v_n,'rounds',v_total-1,'matches',v_match_no);
end; $$;
revoke all on function public.generate_round_robin_draw(uuid) from public;
grant execute on function public.generate_round_robin_draw(uuid) to authenticated;
