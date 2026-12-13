-- Push notifications. Run once, after schema.sql.

create extension if not exists pg_net;

-- One phone token per user. The app reaches it only through the functions below.
create table public.push_tokens (
  user_id uuid primary key references auth.users on delete cascade,
  token text not null unique check (char_length(token) between 20 and 4096)
);
alter table public.push_tokens enable row level security;
revoke all on public.push_tokens from anon, authenticated;

-- Last message sent for a ticket: 'near' or 'turn'. Only the server writes it.
alter table public.tickets add column notified text
  check (notified in ('near', 'turn'));

grant select on public.places, public.push_tokens to service_role;
grant select, update on public.tickets to service_role;
grant delete on public.push_tokens to service_role;

-- A phone that changes hands stops receiving the previous user's messages.
create function public.save_push_token(new_token text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in first';
  end if;
  delete from public.push_tokens
    where token = new_token and user_id <> auth.uid();
  insert into public.push_tokens (user_id, token)
    values (auth.uid(), new_token)
    on conflict (user_id) do update set token = excluded.token;
end $$;

create function public.clear_push_token() returns void
language sql security definer set search_path = '' as $$
  delete from public.push_tokens where user_id = auth.uid();
$$;

revoke execute on function
  public.save_push_token(text), public.clear_push_token() from public, anon;
grant execute on function
  public.save_push_token(text), public.clear_push_token() to authenticated;

-- Whenever someone leaves or is served, ask the Edge Function to notify the
-- people whose turn is near. A push problem must never block the queue.
create function public.queue_moved() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform net.http_post(
    url := 'https://lorivksxiqmhkoqcvneq.supabase.co/functions/v1/queuezero',
    body := jsonb_build_object('placeId', old.place_id)
  );
  return null;
exception when others then
  raise warning 'Push request failed: %', sqlerrm;
  return null;
end $$;
revoke execute on function public.queue_moved() from public, anon, authenticated;

create trigger queue_moved after delete on public.tickets
  for each row execute function public.queue_moved();
