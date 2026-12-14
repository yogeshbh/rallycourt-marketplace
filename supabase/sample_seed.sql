-- Optional demo data. Run AFTER schema.sql and AFTER creating your first organizer account.
do $$
declare
  owner_id uuid;
  t1 uuid; t2 uuid;
  c1 uuid; c2 uuid; c3 uuid; c4 uuid;
  e uuid;
begin
  select id into owner_id from auth.users order by created_at limit 1;
  if owner_id is null then raise exception 'Create an organizer account before running sample_seed.sql'; end if;
  insert into public.profiles(id,display_name) values(owner_id,'RallyCourt Demo Organizer') on conflict(id) do update set display_name=excluded.display_name;
  insert into public.tournaments(organizer_id,title,slug,description,venue,city,start_date,end_date,entry_fee,format,status,visibility)
  values(owner_id,'Pune Open Badminton Championship','pune-open-demo','A sample city championship with singles and doubles categories.','Balewadi Sports Complex','Pune, Maharashtra',current_date+7,current_date+9,500,'knockout','registration_open','public') returning id into t1;
  insert into public.tournaments(organizer_id,title,slug,description,venue,city,start_date,end_date,entry_fee,format,status,visibility)
  values(owner_id,'Junior Smash Cup','junior-smash-demo','A junior development tournament for emerging players.','District Indoor Stadium','Nashik, Maharashtra',current_date+14,current_date+15,250,'knockout','upcoming','public') returning id into t2;
  insert into public.categories(tournament_id,name,format,match_format) values(t1,'Men Singles','singles','knockout') returning id into c1;
  insert into public.categories(tournament_id,name,format,match_format) values(t1,'Women Singles','singles','knockout') returning id into c2;
  insert into public.categories(tournament_id,name,format,match_format) values(t1,'Men Doubles','doubles','knockout') returning id into c3;
  insert into public.categories(tournament_id,name,format,match_format) values(t2,'Boys U-15 Singles','singles','knockout') returning id into c4;
  insert into public.entries(category_id,display_name,club,seed) values
    (c1,'Aarav Mehta','Pune Shuttle Club',1),(c1,'Rohan Kulkarni','Ace Academy',2),(c1,'Kabir Shah','Independent',null),(c1,'Ishaan Patil','Pune Shuttle Club',null),
    (c2,'Ananya Rao','Ace Academy',1),(c2,'Saanvi Deshmukh','Independent',2),(c2,'Mira Joshi','Pune Shuttle Club',null),(c2,'Diya Shah','Ace Academy',null),
    (c3,'Smash Brothers','Pune Shuttle Club',1),(c3,'Court Kings','Ace Academy',2),
    (c4,'Vihaan Patil','Junior Ace',1),(c4,'Arjun Shah','Junior Ace',2),(c4,'Reyansh Kulkarni','Independent',null),(c4,'Atharv Rao','District Academy',null);
end $$;
