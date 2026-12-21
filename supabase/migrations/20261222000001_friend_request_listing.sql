-- List only requests involving the authenticated user, with the other participant's public profile fields.
create or replace function public.list_friend_requests()
returns table (
  request_id uuid,
  requester_id uuid,
  addressee_id uuid,
  status text,
  created_at timestamptz,
  requester_username text,
  requester_display_name text,
  requester_avatar_emoji text,
  requester_avatar_color text,
  addressee_username text,
  addressee_display_name text,
  addressee_avatar_emoji text,
  addressee_avatar_color text
)
language sql
stable
security definer
set search_path = ''
as $$
  select fr.id,
         fr.requester_id,
         fr.addressee_id,
         fr.status,
         fr.created_at,
         requester.username,
         requester.display_name,
         requester.avatar_emoji,
         requester.avatar_color,
         addressee.username,
         addressee.display_name,
         addressee.avatar_emoji,
         addressee.avatar_color
  from public.friend_requests fr
  join public.profiles requester on requester.id = fr.requester_id
  join public.profiles addressee on addressee.id = fr.addressee_id
  where auth.uid() is not null
    and (fr.requester_id = auth.uid() or fr.addressee_id = auth.uid())
  order by fr.created_at desc
  limit 100;
$$;

revoke all on function public.list_friend_requests() from public, anon;
grant execute on function public.list_friend_requests() to authenticated;
