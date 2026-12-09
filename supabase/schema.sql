-- Iceify multi-server chat schema. Safe upgrade from the original GuildChat schema.
-- Run the entire file in Supabase Dashboard > SQL Editor.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null check (char_length(username) between 1 and 24),
  created_at timestamptz not null default now()
);
alter table public.profiles add column if not exists avatar_color text not null default '#8795ff';

create table if not exists public.servers (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 40),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  invite_code text not null unique default upper(substr(encode(gen_random_bytes(8),'hex'),1,10)),
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);
create unique index if not exists one_default_iceify_server on public.servers(is_default) where is_default=true;

create table if not exists public.server_members (
  server_id uuid not null references public.servers(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'member' check(role in ('owner','admin','member')),
  joined_at timestamptz not null default now(),
  primary key(server_id,user_id)
);
create index if not exists server_members_user_idx on public.server_members(user_id);

create table if not exists public.channels (
  id uuid primary key default gen_random_uuid(),
  server_id uuid not null references public.servers(id) on delete cascade,
  name text not null check(char_length(name) between 1 and 40),
  topic text not null default '',
  position integer not null default 0,
  created_at timestamptz not null default now(),
  unique(server_id,name)
);
create index if not exists channels_server_position_idx on public.channels(server_id,position);

-- Keep existing messages. channel_id is nullable temporarily so old rows can be migrated.
create table if not exists public.messages (
  id bigint generated always as identity primary key,
  channel_id uuid references public.channels(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  content text not null check(char_length(content) between 1 and 1000),
  created_at timestamptz not null default now(),
  edited_at timestamptz
);
alter table public.messages add column if not exists channel_id uuid references public.channels(id) on delete cascade;
alter table public.messages add column if not exists edited_at timestamptz;

create or replace function public.is_server_member(p_server_id uuid)
returns boolean language sql stable security definer
set search_path=''
as $$
  select exists(select 1 from public.server_members
    where server_id=p_server_id and user_id=auth.uid());
$$;

create or replace function public.is_server_admin(p_server_id uuid)
returns boolean language sql stable security definer
set search_path=''
as $
  select exists(select 1 from public.server_members
    where server_id=p_server_id and user_id=auth.uid() and role in ('owner','admin'));
$;

create or replace function public.can_view_profile(p_profile_id uuid)
returns boolean language sql stable security definer
set search_path=''
as $
  select p_profile_id=(select auth.uid()) or exists(
    select 1 from public.server_members mine
    join public.server_members theirs on theirs.server_id=mine.server_id
    where mine.user_id=(select auth.uid()) and theirs.user_id=p_profile_id
  );
$;

create or replace function public.create_server_defaults()
returns trigger language plpgsql security definer
set search_path=''
as $$
begin
  insert into public.server_members(server_id,user_id,role)
  values(new.id,new.owner_id,'owner') on conflict(server_id,user_id) do nothing;
  insert into public.channels(server_id,name,topic,position)
  values(new.id,'general','A place to chat with your community.',0)
  on conflict(server_id,name) do nothing;
  return new;
end;
$$;
drop trigger if exists create_server_defaults_trigger on public.servers;
create trigger create_server_defaults_trigger after insert on public.servers
for each row execute function public.create_server_defaults();

-- Migrate existing accounts into the shared starter community.
do $$
declare v_owner uuid; v_server uuid; v_channel uuid;
begin
  select id into v_owner from public.profiles order by created_at limit 1;
  if v_owner is not null then
    insert into public.servers(name,owner_id,is_default)
    values('Campfire Club',v_owner,true) on conflict do nothing;
    select id into v_server from public.servers where is_default=true limit 1;
    if v_server is not null then
      insert into public.server_members(server_id,user_id,role)
      select v_server,p.id,case when p.id=v_owner then 'owner' else 'member' end
      from public.profiles p on conflict(server_id,user_id) do nothing;
      select id into v_channel from public.channels where server_id=v_server and name='general' limit 1;
      if v_channel is not null then
        update public.messages set channel_id=v_channel where channel_id is null;
      end if;
    end if;
  end if;
end;
$$;

do $$
declare v_channel uuid;
begin
  select c.id into v_channel from public.channels c
  join public.servers s on s.id=c.server_id
  where s.is_default=true and c.name='general' limit 1;
  if v_channel is not null then
    update public.messages set channel_id=v_channel where channel_id is null;
  end if;
end;
$$;
alter table public.messages alter column channel_id set not null;

create or replace function public.create_profile_for_new_user()
returns trigger language plpgsql security definer
set search_path=''
as $$
declare v_username text; v_server uuid;
begin
  v_username := left(coalesce(
    nullif(trim(new.raw_user_meta_data ->> 'username'),''),
    nullif(split_part(coalesce(new.email,''),'@',1),''),
    'member'),24);
  insert into public.profiles(id,username) values(new.id,v_username)
  on conflict(id) do nothing;

  select id into v_server from public.servers where is_default=true limit 1;
  if v_server is null then
    insert into public.servers(name,owner_id,is_default)
    values('Campfire Club',new.id,true) on conflict do nothing returning id into v_server;
    if v_server is null then select id into v_server from public.servers where is_default=true limit 1; end if;
  end if;
  if v_server is not null then
    insert into public.server_members(server_id,user_id,role)
    values(v_server,new.id,'member') on conflict(server_id,user_id) do nothing;
  end if;
  return new;
end;
$$;
drop trigger if exists create_profile_after_signup on auth.users;
create trigger create_profile_after_signup after insert on auth.users
for each row execute function public.create_profile_for_new_user();

create or replace function public.join_server_by_code(p_code text)
returns uuid language plpgsql security definer
set search_path=''
as $$
declare v_server uuid; v_user uuid;
begin
  v_user:=auth.uid();
  if v_user is null then raise exception 'You must be signed in to join a server.'; end if;
  select id into v_server from public.servers
  where upper(invite_code)=upper(trim(p_code)) limit 1;
  if v_server is null then raise exception 'That invite code is not valid.'; end if;
  insert into public.server_members(server_id,user_id,role)
  values(v_server,v_user,'member') on conflict(server_id,user_id) do nothing;
  return v_server;
end;
$$;

alter table public.profiles enable row level security;
alter table public.servers enable row level security;
alter table public.server_members enable row level security;
alter table public.channels enable row level security;
alter table public.messages enable row level security;

drop policy if exists "Profiles are visible to community members" on public.profiles;
drop policy if exists "Users can create their own profile" on public.profiles;
drop policy if exists "Users can edit their own profile" on public.profiles;
drop policy if exists profiles_read_authenticated on public.profiles;
drop policy if exists profiles_update_own on public.profiles;
create policy profiles_read_authenticated on public.profiles
for select to authenticated using(public.can_view_profile(id));
create policy profiles_update_own on public.profiles
for update to authenticated using(auth.uid()=id) with check(auth.uid()=id);

drop policy if exists servers_read_members on public.servers;
drop policy if exists servers_create_self on public.servers;
drop policy if exists servers_update_admin on public.servers;
drop policy if exists servers_delete_owner on public.servers;
create policy servers_read_members on public.servers
for select to authenticated using(public.is_server_member(id));
create policy servers_create_self on public.servers
for insert to authenticated with check(owner_id=auth.uid() and is_default=false);
create policy servers_update_admin on public.servers
for update to authenticated using(public.is_server_admin(id)) with check(public.is_server_admin(id));
create policy servers_delete_owner on public.servers
for delete to authenticated using(owner_id=auth.uid());

drop policy if exists server_members_read_members on public.server_members;
create policy server_members_read_members on public.server_members
for select to authenticated using(public.is_server_member(server_id));

drop policy if exists channels_read_members on public.channels;
drop policy if exists channels_create_admin on public.channels;
drop policy if exists channels_update_admin on public.channels;
drop policy if exists channels_delete_admin on public.channels;
create policy channels_read_members on public.channels
for select to authenticated using(public.is_server_member(server_id));
create policy channels_create_admin on public.channels
for insert to authenticated with check(public.is_server_admin(server_id));
create policy channels_update_admin on public.channels
for update to authenticated using(public.is_server_admin(server_id)) with check(public.is_server_admin(server_id));
create policy channels_delete_admin on public.channels
for delete to authenticated using(public.is_server_admin(server_id));

drop policy if exists "Signed-in members can read messages" on public.messages;
drop policy if exists "Members can send messages as themselves" on public.messages;
drop policy if exists messages_read_members on public.messages;
drop policy if exists messages_insert_as_self on public.messages;
drop policy if exists messages_update_own on public.messages;
drop policy if exists messages_delete_own_or_admin on public.messages;
create policy messages_read_members on public.messages
for select to authenticated using(
 exists(select 1 from public.channels c where c.id=messages.channel_id and public.is_server_member(c.server_id))
);
create policy messages_insert_as_self on public.messages
for insert to authenticated with check(
 author_id=auth.uid() and exists(
  select 1 from public.channels c where c.id=messages.channel_id and public.is_server_member(c.server_id))
);
create policy messages_update_own on public.messages
for update to authenticated using(author_id=auth.uid()) with check(author_id=auth.uid());
create policy messages_delete_own_or_admin on public.messages
for delete to authenticated using(
 author_id=auth.uid() or exists(
  select 1 from public.channels c where c.id=messages.channel_id and public.is_server_admin(c.server_id))
);

grant usage on schema public to authenticated;
grant select,update on public.profiles to authenticated;
grant select,insert,update,delete on public.servers to authenticated;
grant select on public.server_members to authenticated;
grant select,insert,update,delete on public.channels to authenticated;
grant select,insert,update,delete on public.messages to authenticated;
grant execute on function public.is_server_member(uuid) to authenticated;
grant execute on function public.is_server_admin(uuid) to authenticated;
revoke all on function public.is_server_member(uuid) from public,anon;
revoke all on function public.is_server_admin(uuid) from public,anon;
revoke all on function public.can_view_profile(uuid) from public,anon;
revoke all on function public.create_server_defaults() from public,anon,authenticated;
revoke all on function public.create_profile_for_new_user() from public,anon,authenticated;
revoke all on function public.join_server_by_code(text) from public,anon;
grant execute on function public.is_server_member(uuid) to authenticated;
grant execute on function public.is_server_admin(uuid) to authenticated;
grant execute on function public.can_view_profile(uuid) to authenticated;
grant execute on function public.join_server_by_code(text) to authenticated;
grant usage,select on all sequences in schema public to authenticated;

do $$
begin
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='messages') then
  alter publication supabase_realtime add table public.messages;
 end if;
end
$$;