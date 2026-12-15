-- 005: imágenes subidas (Storage) y retrato del jugador.
-- Bucket privado "tab_imagenes". Rutas:
--   <campana>/<uuid>.webp      leen los miembros de la campaña, suben y borran solo los masters
--   perfiles/<uid>/<archivo>   cada usuario sube lo suyo; cualquiera con sesión lee
-- Referencia que se guarda en los datos: "sb://tab_imagenes/<ruta>".
-- Nota: la API de gestión ejecuta esto como "postgres"; crear políticas sobre storage.objects funciona con ese rol
-- en Supabase. Si algún día fallase por permisos, basta pegar el bloque de políticas en el editor SQL del panel.

alter table public.tab_perfiles add column if not exists retrato text not null default '';

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('tab_imagenes', 'tab_imagenes', false, 8388608, array['image/webp', 'image/png', 'image/jpeg'])
on conflict (id) do nothing;

-- Si el bucket ya existía (otro intento), se dejan los límites correctos.
update storage.buckets
   set public = false, file_size_limit = 8388608, allowed_mime_types = array['image/webp', 'image/png', 'image/jpeg']
 where id = 'tab_imagenes';

-- Primera carpeta de la ruta como uuid de campaña, o null si no lo es (evita errores de cast dentro de las políticas).
create or replace function public.tab_ruta_campana(p_nombre text) returns uuid
language sql immutable set search_path = public as $$
  select case when split_part(p_nombre, '/', 1) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
              then split_part(p_nombre, '/', 1)::uuid else null end;
$$;

-- Segunda carpeta de perfiles/<uid>/... (solo si la primera es "perfiles").
create or replace function public.tab_ruta_perfil(p_nombre text) returns text
language sql immutable set search_path = public as $$
  select case when split_part(p_nombre, '/', 1) = 'perfiles' and split_part(p_nombre, '/', 3) <> ''
              then split_part(p_nombre, '/', 2) else null end;
$$;

grant execute on function public.tab_ruta_campana(text), public.tab_ruta_perfil(text) to authenticated;

drop policy if exists tab_imagenes_leer on storage.objects;
create policy tab_imagenes_leer on storage.objects for select to authenticated
  using (bucket_id = 'tab_imagenes' and (
    split_part(name, '/', 1) = 'perfiles'
    or (public.tab_ruta_campana(name) is not null and public.tab_es_miembro(public.tab_ruta_campana(name)))
  ));

drop policy if exists tab_imagenes_subir on storage.objects;
create policy tab_imagenes_subir on storage.objects for insert to authenticated
  with check (bucket_id = 'tab_imagenes' and (
    public.tab_ruta_perfil(name) = auth.uid()::text
    or (public.tab_ruta_campana(name) is not null and public.tab_es_master(public.tab_ruta_campana(name)))
  ));

-- update: necesario para sobrescribir (upsert), por ejemplo el retrato.
drop policy if exists tab_imagenes_cambiar on storage.objects;
create policy tab_imagenes_cambiar on storage.objects for update to authenticated
  using (bucket_id = 'tab_imagenes' and (
    public.tab_ruta_perfil(name) = auth.uid()::text
    or (public.tab_ruta_campana(name) is not null and public.tab_es_master(public.tab_ruta_campana(name)))
  ))
  with check (bucket_id = 'tab_imagenes' and (
    public.tab_ruta_perfil(name) = auth.uid()::text
    or (public.tab_ruta_campana(name) is not null and public.tab_es_master(public.tab_ruta_campana(name)))
  ));

drop policy if exists tab_imagenes_borrar on storage.objects;
create policy tab_imagenes_borrar on storage.objects for delete to authenticated
  using (bucket_id = 'tab_imagenes' and (
    public.tab_ruta_perfil(name) = auth.uid()::text
    or (public.tab_ruta_campana(name) is not null and public.tab_es_master(public.tab_ruta_campana(name)))
  ));
