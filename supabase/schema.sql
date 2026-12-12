-- QueueZero database. Run once in Supabase > SQL Editor.

create table public.places (
  id text primary key check (id ~ '^(node|way|relation)_[0-9]+$'),
  owner_id uuid not null default auth.uid() references auth.users on delete cascade,
  name text not null check (char_length(name) between 1 and 200),
  avg_min int not null default 5 check (avg_min between 1 and 120),
  photo_url text
);

create table public.tickets (
  place_id text not null check (place_id ~ '^(node|way|relation)_[0-9]+$'),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (place_id, user_id)
);

alter table public.places enable row level security;
alter table public.tickets enable row level security;

-- joined_at cannot be sent by the app, so nobody can jump the queue.
revoke all on public.places, public.tickets from anon, authenticated;
grant select, delete on public.tickets to authenticated;
grant insert (place_id, user_id) on public.tickets to authenticated;
grant select on public.places to authenticated;
grant insert (id, name, owner_id) on public.places to authenticated;
grant update (avg_min, photo_url) on public.places to authenticated;

create policy "signed-in users see places" on public.places
  for select to authenticated using (true);
create policy "claim a place for yourself" on public.places
  for insert to authenticated with check (owner_id = (select auth.uid()));
create policy "owner updates the place" on public.places
  for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

create policy "signed-in users see queues" on public.tickets
  for select to authenticated using (true);
create policy "join as yourself" on public.tickets
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy "leave, or be served by the owner" on public.tickets
  for delete to authenticated using (
    user_id = (select auth.uid())
    or exists (
      select 1 from public.places p
      where p.id = tickets.place_id and p.owner_id = (select auth.uid())
    )
  );

-- Live updates
alter publication supabase_realtime add table public.places, public.tickets;

-- Photos: anyone can view, only the place owner can upload. Path: <place id>/photo.jpg
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', true, 5242880, array['image/jpeg', 'image/png']);

create policy "owner manages the place photo" on storage.objects
  for all to authenticated
  using (
    bucket_id = 'photos' and exists (
      select 1 from public.places p
      where p.id = (storage.foldername(objects.name))[1]
        and p.owner_id = (select auth.uid())
    )
  )
  with check (
    bucket_id = 'photos' and exists (
      select 1 from public.places p
      where p.id = (storage.foldername(objects.name))[1]
        and p.owner_id = (select auth.uid())
    )
  );
