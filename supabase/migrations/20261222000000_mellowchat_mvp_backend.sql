-- MellowChat MVP backend: profiles, friend requests, friendships, direct chats, messages.
-- All client access is protected by RLS; privileged mutations go through narrow RPCs.

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9_]{3,24}$'),
  display_name text not null check (char_length(btrim(display_name)) between 1 and 40),
  avatar_emoji text not null default '🙂',
  avatar_color text not null default '#83AD91' check (avatar_color ~ '^#[0-9A-Fa-f]{6}$'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.friend_requests (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles (id) on delete cascade,
  addressee_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  unique (requester_id, addressee_id),
  check (requester_id <> addressee_id)
);

create table public.friendships (
  user_id uuid not null references public.profiles (id) on delete cascade,
  friend_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, friend_id),
  check (user_id <> friend_id)
);

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null references public.profiles (id) on delete cascade,
  direct_key text unique,
  created_at timestamptz not null default now()
);

create table public.conversation_members (
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade default auth.uid(),
  body text not null check (char_length(btrim(body)) between 1 and 4000),
  created_at timestamptz not null default now()
);

create index friend_requests_addressee_status_idx on public.friend_requests (addressee_id, status, created_at desc);
create index friend_requests_requester_status_idx on public.friend_requests (requester_id, status, created_at desc);
create index friendships_friend_idx on public.friendships (friend_id, user_id);
create index conversation_members_user_idx on public.conversation_members (user_id, conversation_id);
create index messages_conversation_created_idx on public.messages (conversation_id, created_at desc);

alter table public.profiles enable row level security;
alter table public.friend_requests enable row level security;
alter table public.friendships enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.messages enable row level security;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_display_name text;
  v_username text;
begin
  v_display_name := left(coalesce(nullif(btrim(new.raw_user_meta_data ->> 'display_name'), ''), 'ユーザー'), 40);
  v_username := 'u' || left(replace(new.id::text, '-', ''), 12);
  insert into public.profiles (id, username, display_name)
  values (new.id, v_username, v_display_name);
  return new;
end;
$$;

create trigger on_auth_user_created_create_profile
after insert on auth.users
for each row execute procedure public.handle_new_user();

create or replace function public.is_conversation_member(
  p_conversation_id uuid,
  p_user_id uuid default auth.uid()
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or p_user_id is distinct from auth.uid() then
    return false;
  end if;
  return exists (
    select 1
    from public.conversation_members cm
    where cm.conversation_id = p_conversation_id
      and cm.user_id = p_user_id
  );
end;
$$;

create or replace function public.search_profiles(search_term text)
returns table (
  id uuid,
  username text,
  display_name text,
  avatar_emoji text,
  avatar_color text
)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.username, p.display_name, p.avatar_emoji, p.avatar_color
  from public.profiles p
  where auth.uid() is not null
    and char_length(btrim(coalesce(search_term, ''))) >= 2
    and (
      p.username ilike '%' || btrim(search_term) || '%'
      or p.display_name ilike '%' || btrim(search_term) || '%'
    )
    and p.id <> auth.uid()
  order by case when lower(p.username) = lower(btrim(search_term)) then 0 else 1 end,
           p.display_name
  limit 20;
$$;

create or replace function public.send_friend_request(target_user_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_request_id uuid;
  v_status text;
begin
  if v_actor is null then raise exception 'authentication_required'; end if;
  if target_user_id is null or target_user_id = v_actor then raise exception 'invalid_target'; end if;
  if not exists (select 1 from public.profiles p where p.id = target_user_id) then
    raise exception 'user_not_found';
  end if;
  if exists (
    select 1 from public.friendships f
    where f.user_id = v_actor and f.friend_id = target_user_id
  ) then raise exception 'already_friends'; end if;
  if exists (
    select 1 from public.friend_requests fr
    where fr.requester_id = target_user_id
      and fr.addressee_id = v_actor
      and fr.status = 'pending'
  ) then raise exception 'incoming_request_exists'; end if;

  select fr.id, fr.status into v_request_id, v_status
  from public.friend_requests fr
  where fr.requester_id = v_actor and fr.addressee_id = target_user_id
  for update;

  if found then
    if v_status = 'pending' then return v_request_id; end if;
    update public.friend_requests
      set status = 'pending', created_at = now(), responded_at = null
      where id = v_request_id;
    return v_request_id;
  end if;

  insert into public.friend_requests (requester_id, addressee_id)
  values (v_actor, target_user_id)
  returning id into v_request_id;
  return v_request_id;
end;
$$;

create or replace function public.respond_to_friend_request(request_id uuid, accept_request boolean)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_request public.friend_requests%rowtype;
begin
  if v_actor is null then raise exception 'authentication_required'; end if;
  select * into v_request
  from public.friend_requests fr
  where fr.id = request_id
  for update;
  if not found then raise exception 'request_not_found'; end if;
  if v_request.addressee_id <> v_actor then raise exception 'not_request_recipient'; end if;
  if v_request.status <> 'pending' then raise exception 'request_already_resolved'; end if;

  update public.friend_requests
    set status = case when accept_request then 'accepted' else 'declined' end,
        responded_at = now()
    where id = request_id;

  if accept_request then
    insert into public.friendships (user_id, friend_id)
      values (v_request.requester_id, v_request.addressee_id),
             (v_request.addressee_id, v_request.requester_id)
      on conflict do nothing;
  end if;
  return case when accept_request then 'accepted' else 'declined' end;
end;
$$;

create or replace function public.remove_friend(target_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
begin
  if v_actor is null then raise exception 'authentication_required'; end if;
  if target_user_id is null or target_user_id = v_actor then raise exception 'invalid_target'; end if;
  delete from public.friendships f
  where (f.user_id = v_actor and f.friend_id = target_user_id)
     or (f.user_id = target_user_id and f.friend_id = v_actor);
end;
$$;

create or replace function public.create_direct_conversation(target_user_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_key text;
  v_conversation_id uuid;
begin
  if v_actor is null then raise exception 'authentication_required'; end if;
  if target_user_id is null or target_user_id = v_actor then raise exception 'invalid_target'; end if;
  if not exists (
    select 1 from public.friendships f
    where f.user_id = v_actor and f.friend_id = target_user_id
  ) then raise exception 'friendship_required'; end if;

  v_key := least(v_actor::text, target_user_id::text) || ':' || greatest(v_actor::text, target_user_id::text);
  insert into public.conversations (created_by, direct_key)
  values (v_actor, v_key)
  on conflict (direct_key) do nothing;
  select c.id into v_conversation_id
  from public.conversations c
  where c.direct_key = v_key;
  insert into public.conversation_members (conversation_id, user_id)
    values (v_conversation_id, v_actor), (v_conversation_id, target_user_id)
    on conflict do nothing;
  return v_conversation_id;
end;
$$;

create policy profiles_select_self_or_friends
  on public.profiles for select to authenticated
  using (
    id = (select auth.uid())
    or exists (
      select 1 from public.friendships f
      where f.user_id = (select auth.uid()) and f.friend_id = profiles.id
    )
  );
create policy profiles_update_self
  on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

create policy friend_requests_select_participant
  on public.friend_requests for select to authenticated
  using (requester_id = (select auth.uid()) or addressee_id = (select auth.uid()));
create policy friendships_select_owner
  on public.friendships for select to authenticated
  using (user_id = (select auth.uid()));
create policy conversations_select_member
  on public.conversations for select to authenticated
  using (public.is_conversation_member(id, (select auth.uid())));
create policy conversation_members_select_member
  on public.conversation_members for select to authenticated
  using (public.is_conversation_member(conversation_id, (select auth.uid())));
create policy messages_select_member
  on public.messages for select to authenticated
  using (public.is_conversation_member(conversation_id, (select auth.uid())));
create policy messages_insert_member
  on public.messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and public.is_conversation_member(conversation_id, (select auth.uid()))
  );

-- Grant only the table operations used by clients; RLS remains the row-level boundary.
grant usage on schema public to authenticated;
grant select, update on public.profiles to authenticated;
grant select on public.friend_requests, public.friendships, public.conversations, public.conversation_members to authenticated;
grant select, insert on public.messages to authenticated;

revoke all on function public.is_conversation_member(uuid, uuid) from public, anon;
revoke all on function public.search_profiles(text) from public, anon;
revoke all on function public.send_friend_request(uuid) from public, anon;
revoke all on function public.respond_to_friend_request(uuid, boolean) from public, anon;
revoke all on function public.remove_friend(uuid) from public, anon;
revoke all on function public.create_direct_conversation(uuid) from public, anon;
grant execute on function public.is_conversation_member(uuid, uuid) to authenticated;
grant execute on function public.search_profiles(text) to authenticated;
grant execute on function public.send_friend_request(uuid) to authenticated;
grant execute on function public.respond_to_friend_request(uuid, boolean) to authenticated;
grant execute on function public.remove_friend(uuid) to authenticated;
grant execute on function public.create_direct_conversation(uuid) to authenticated;

-- Add only the tables needed for live conversation and friend-request updates.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'messages') then
      execute 'alter publication supabase_realtime add table public.messages';
    end if;
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'friend_requests') then
      execute 'alter publication supabase_realtime add table public.friend_requests';
    end if;
  end if;
end;
$$;
