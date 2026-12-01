-- Jalankan seluruh SQL ini di Supabase > SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.registry_items (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  description text,
  category text not null default 'Kebutuhan bayi',
  price bigint,
  image_url text,
  purchase_url text,
  status text not null default 'available' check (status in ('available','reserved')),
  created_at timestamptz not null default now()
);

-- Data privat: tidak pernah diberikan ke pengunjung umum.
create table if not exists public.registry_reservations (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null unique references public.registry_items(id) on delete cascade,
  giver_name text not null,
  note text,
  created_at timestamptz not null default now()
);

create table if not exists public.registry_item_suggestions (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 1 and 120),
  description text check (description is null or length(description) <= 500),
  category text not null default 'Kebutuhan bayi' check (length(trim(category)) between 1 and 80),
  price bigint check (price is null or price between 0 and 1000000000),
  image_url text check (image_url is null or (image_url ~* '^https?://' and length(image_url) <= 2000)),
  purchase_url text check (purchase_url is null or (purchase_url ~* '^https?://' and length(purchase_url) <= 2000)),
  submitter_name text check (submitter_name is null or length(submitter_name) <= 100),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);

alter table public.registry_items enable row level security;
alter table public.registry_reservations enable row level security;
alter table public.registry_item_suggestions enable row level security;

-- Pengunjung boleh membaca katalog, tetapi tidak bisa membaca data pemberi kado.
drop policy if exists "Public can view registry items" on public.registry_items;
create policy "Public can view registry items" on public.registry_items
  for select to anon, authenticated using (true);

-- Hanya admin yang login yang dapat mengelola katalog.
drop policy if exists "Admins manage registry items" on public.registry_items;
create policy "Admins manage registry items" on public.registry_items
  for all to authenticated using (true) with check (true);

-- Hanya admin yang login dapat membaca data reservasi.
drop policy if exists "Admins view reservations" on public.registry_reservations;
create policy "Admins view reservations" on public.registry_reservations
  for select to authenticated using (true);
drop policy if exists "Admins manage reservations" on public.registry_reservations;
create policy "Admins manage reservations" on public.registry_reservations
  for all to authenticated using (true) with check (true);

-- Usulan publik hanya dapat dibuat sebagai pending dan tidak dapat dibaca publik.
drop policy if exists "Public can submit pending suggestions" on public.registry_item_suggestions;
create policy "Public can submit pending suggestions" on public.registry_item_suggestions
  for insert to anon, authenticated with check (status = 'pending');
drop policy if exists "Admins view suggestions" on public.registry_item_suggestions;
create policy "Admins view suggestions" on public.registry_item_suggestions
  for select to authenticated using (true);
drop policy if exists "Admins review suggestions" on public.registry_item_suggestions;
create policy "Admins review suggestions" on public.registry_item_suggestions
  for update to authenticated using (true) with check (status in ('pending','approved','rejected'));
drop policy if exists "Admins delete suggestions" on public.registry_item_suggestions;
create policy "Admins delete suggestions" on public.registry_item_suggestions
  for delete to authenticated using (true);

-- Reservasi atomik: penguncian baris mencegah dua orang memilih item yang sama bersamaan.
create or replace function public.reserve_registry_item(
  p_item_id uuid,
  p_giver_name text,
  p_note text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  current_status text;
begin
  if p_giver_name is null or length(trim(p_giver_name)) = 0 then
    return jsonb_build_object('success', false, 'message', 'Nama pemberi kado wajib diisi.');
  end if;

  select status into current_status
  from public.registry_items
  where id = p_item_id
  for update;

  if not found then
    return jsonb_build_object('success', false, 'message', 'Barang tidak ditemukan.');
  end if;

  if current_status <> 'available' then
    return jsonb_build_object('success', false, 'message', 'Maaf, hadiah ini sudah dipilih orang lain.');
  end if;

  insert into public.registry_reservations(item_id, giver_name, note)
  values (p_item_id, trim(p_giver_name), nullif(trim(p_note), ''));

  update public.registry_items set status = 'reserved' where id = p_item_id;
  return jsonb_build_object('success', true, 'message', 'Reservasi berhasil.');
exception when unique_violation then
  return jsonb_build_object('success', false, 'message', 'Maaf, hadiah ini sudah dipilih orang lain.');
end;
$$;

-- Persetujuan memasukkan item katalog sebagai sudah dipilih (dibelikan pengusul) dan menandai usulan dalam satu transaksi.
create or replace function public.approve_registry_suggestion(p_suggestion_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  suggestion_row public.registry_item_suggestions%rowtype;
  new_item_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Admin login diperlukan untuk menyetujui usulan.';
  end if;

  select * into suggestion_row
  from public.registry_item_suggestions
  where id = p_suggestion_id and status = 'pending'
  for update;

  if not found then
    raise exception 'Usulan tidak ditemukan atau sudah ditinjau.';
  end if;

  insert into public.registry_items(name, description, category, price, image_url, purchase_url, status)
  values (suggestion_row.name, suggestion_row.description, suggestion_row.category, suggestion_row.price, suggestion_row.image_url, suggestion_row.purchase_url, 'reserved')
  returning id into new_item_id;

  insert into public.registry_reservations(item_id, giver_name, note)
  values (
    new_item_id,
    coalesce(nullif(trim(suggestion_row.submitter_name), ''), 'Pengusul'),
    'Usulan barang (sudah dibelikan pengusul)'
  );

  update public.registry_item_suggestions
  set status = 'approved', reviewed_at = now()
  where id = suggestion_row.id;
end;
$$;

revoke all on function public.reserve_registry_item(uuid,text,text) from public;
grant execute on function public.reserve_registry_item(uuid,text,text) to anon, authenticated;
revoke all on function public.approve_registry_suggestion(uuid) from public, anon;
grant execute on function public.approve_registry_suggestion(uuid) to authenticated;

grant select on public.registry_items to anon, authenticated;
grant insert, update, delete on public.registry_items to authenticated;
grant select, insert, update, delete on public.registry_reservations to authenticated;
grant insert (name, description, category, price, image_url, purchase_url, submitter_name) on public.registry_item_suggestions to anon, authenticated;
grant select, update, delete on public.registry_item_suggestions to authenticated;

-- Storage bucket foto. Admin login dapat upload; foto bersifat publik untuk ditampilkan di katalog.
insert into storage.buckets (id, name, public) values ('registry-images','registry-images',true)
on conflict (id) do nothing;
drop policy if exists "Public can view registry images" on storage.objects;
create policy "Public can view registry images" on storage.objects for select using (bucket_id = 'registry-images');
drop policy if exists "Admins upload registry images" on storage.objects;
create policy "Admins upload registry images" on storage.objects for insert to authenticated with check (bucket_id = 'registry-images');
drop policy if exists "Admins update registry images" on storage.objects;
create policy "Admins update registry images" on storage.objects for update to authenticated using (bucket_id = 'registry-images') with check (bucket_id = 'registry-images');
drop policy if exists "Admins delete registry images" on storage.objects;
create policy "Admins delete registry images" on storage.objects for delete to authenticated using (bucket_id = 'registry-images');
