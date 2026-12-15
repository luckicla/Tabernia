-- 006: criaturas (enemigos) creadas por los usuarios en el launcher.
-- tab_criaturas: las edita su autor; las de una campaña las leen sus miembros. Los archivos (modelo GLB e imagen) van al
-- bucket tab_imagenes bajo criaturas/<uid>/<id>.glb|webp (leen el autor y los miembros de la campaña de la criatura).
-- "datos" es jsonb con el mismo formato que Bestiario.criatura() del juego, más {modelo, imagen, escala}; "version" permite migrarlo.

create table if not exists public.tab_criaturas (
  id uuid primary key default gen_random_uuid(),
  autor uuid not null references auth.users (id) on delete cascade,
  campana uuid references public.tab_campanas (id) on delete cascade,
  nombre text not null check (char_length(nombre) between 1 and 60),
  datos jsonb not null,
  version int not null default 1,
  modelo text not null default '',
  imagen text not null default '',
  archivos text[] not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists tab_criaturas_autor_idx on public.tab_criaturas (autor);
create index if not exists tab_criaturas_campana_idx on public.tab_criaturas (campana) where campana is not null;

create or replace function public.tab_criaturas_tocar() returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;
drop trigger if exists tab_criaturas_tocar on public.tab_criaturas;
create trigger tab_criaturas_tocar before update on public.tab_criaturas for each row execute function public.tab_criaturas_tocar();

alter table public.tab_criaturas enable row level security;

drop policy if exists tab_criaturas_leer on public.tab_criaturas;
create policy tab_criaturas_leer on public.tab_criaturas for select to authenticated
  using (autor = auth.uid() or (campana is not null and public.tab_es_miembro(campana)));

drop policy if exists tab_criaturas_crear on public.tab_criaturas;
create policy tab_criaturas_crear on public.tab_criaturas for insert to authenticated
  with check (autor = auth.uid() and (campana is null or public.tab_es_miembro(campana)));

drop policy if exists tab_criaturas_cambiar on public.tab_criaturas;
create policy tab_criaturas_cambiar on public.tab_criaturas for update to authenticated
  using (autor = auth.uid())
  with check (autor = auth.uid() and (campana is null or public.tab_es_miembro(campana)));

drop policy if exists tab_criaturas_borrar on public.tab_criaturas;
create policy tab_criaturas_borrar on public.tab_criaturas for delete to authenticated
  using (autor = auth.uid());

grant select, insert, update, delete on public.tab_criaturas to authenticated;

-- Storage: el bucket admite también GLB (hasta 25 MB). Las imágenes siguen limitadas a 8 MB desde el cliente.
update storage.buckets
   set file_size_limit = 26214400,
       allowed_mime_types = array['image/webp', 'image/png', 'image/jpeg', 'model/gltf-binary', 'application/octet-stream']
 where id = 'tab_imagenes';

-- criaturas/<uid>/<archivo>: segunda carpeta = uid del autor (solo si la primera es "criaturas").
create or replace function public.tab_ruta_criatura(p_nombre text) returns text
language sql immutable set search_path = public as $$
  select case when split_part(p_nombre, '/', 1) = 'criaturas' and split_part(p_nombre, '/', 3) <> ''
              then split_part(p_nombre, '/', 2) else null end;
$$;
grant execute on function public.tab_ruta_criatura(text) to authenticated;

-- ¿Algún miembro de una campaña puede ver este archivo? (hay una criatura de esa campaña que lo usa)
create or replace function public.tab_archivo_criatura_visible(p_nombre text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.tab_criaturas c
     where p_nombre = any (c.archivos) and c.campana is not null and public.tab_es_miembro(c.campana)
  );
$$;
grant execute on function public.tab_archivo_criatura_visible(text) to authenticated;

drop policy if exists tab_criaturas_archivos_leer on storage.objects;
create policy tab_criaturas_archivos_leer on storage.objects for select to authenticated
  using (bucket_id = 'tab_imagenes' and split_part(name, '/', 1) = 'criaturas' and (
    public.tab_ruta_criatura(name) = auth.uid()::text or public.tab_archivo_criatura_visible(name)));

drop policy if exists tab_criaturas_archivos_subir on storage.objects;
create policy tab_criaturas_archivos_subir on storage.objects for insert to authenticated
  with check (bucket_id = 'tab_imagenes' and public.tab_ruta_criatura(name) = auth.uid()::text);

drop policy if exists tab_criaturas_archivos_cambiar on storage.objects;
create policy tab_criaturas_archivos_cambiar on storage.objects for update to authenticated
  using (bucket_id = 'tab_imagenes' and public.tab_ruta_criatura(name) = auth.uid()::text)
  with check (bucket_id = 'tab_imagenes' and public.tab_ruta_criatura(name) = auth.uid()::text);

drop policy if exists tab_criaturas_archivos_borrar on storage.objects;
create policy tab_criaturas_archivos_borrar on storage.objects for delete to authenticated
  using (bucket_id = 'tab_imagenes' and public.tab_ruta_criatura(name) = auth.uid()::text);
