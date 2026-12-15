-- Tabernia 007: la libreta (notas, dibujos, plantillas) sobre tab_notas. No rompe lo anterior: todo con "if not exists".
-- Una fila = una pagina de una libreta. La fila con tipo_pagina = 'meta' guarda las secciones y el marcapaginas de esa libreta.
-- Privacidad: cada uno lee y escribe lo suyo. Lo compartido lo leen solo aquellos con quien se comparte (o todos los miembros
-- si compartida_con lleva el uuid nulo 00000000-0000-0000-0000-000000000000). El master NO lee lo privado de los jugadores.

-- campana ya existe desde 001 (not null); esta linea solo garantiza la columna en instalaciones raras.
alter table public.tab_notas add column if not exists campana uuid references public.tab_campanas (id) on delete cascade;
alter table public.tab_notas add column if not exists libreta        text;                       -- 'personal' | 'master' (null = nota antigua)
alter table public.tab_notas add column if not exists seccion        text    not null default '';  -- id de seccion (definida en la fila meta)
alter table public.tab_notas add column if not exists orden          integer not null default 0;
alter table public.tab_notas add column if not exists tipo_pagina    text    not null default 'lisa';
alter table public.tab_notas add column if not exists datos          jsonb   not null default '{}'::jsonb;
alter table public.tab_notas add column if not exists compartida_con uuid[]  not null default '{}';
alter table public.tab_notas add column if not exists borrada        boolean not null default false;  -- borrado suave para que se propague
alter table public.tab_notas add column if not exists actualizado    timestamptz not null default now();

do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'tab_notas_tipo_pagina_ok') then
    alter table public.tab_notas add constraint tab_notas_tipo_pagina_ok
      check (tipo_pagina in ('lisa','rayada','cuadricula','hexagonos','puntos','mapa','meta'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'tab_notas_libreta_ok') then
    alter table public.tab_notas add constraint tab_notas_libreta_ok
      check (libreta is null or libreta in ('personal','master'));
  end if;
end $$;

create index if not exists tab_notas_libreta     on public.tab_notas (campana, autor, libreta);
create index if not exists tab_notas_cambios     on public.tab_notas (campana, actualizado);
create index if not exists tab_notas_compartida  on public.tab_notas using gin (compartida_con);

-- ---------------------------------------------------------------- disparador: hora del servidor, privada derivada, autor fijo
create or replace function public.tab_notas_antes() returns trigger language plpgsql as $$
begin
  if tg_op = 'UPDATE' then
    new.autor   := old.autor;
    new.campana := old.campana;
  end if;
  new.actualizado := now();
  new.privada := coalesce(cardinality(new.compartida_con), 0) = 0;
  if pg_column_size(new.datos) > 4000000 then raise exception 'pagina_demasiado_grande'; end if;
  return new;
end $$;
drop trigger if exists tab_notas_antes on public.tab_notas;
create trigger tab_notas_antes before insert or update on public.tab_notas
  for each row execute function public.tab_notas_antes();

-- ---------------------------------------------------------------- RLS
-- Se leen: las propias; las compartidas conmigo (o con todos) siendo miembro; y las notas antiguas no privadas.
-- No hay ninguna clausula de master: el master no lee lo privado de nadie.
drop policy if exists tab_notas_leer on public.tab_notas;
create policy tab_notas_leer on public.tab_notas for select to authenticated using (
  autor = auth.uid()
  or (public.tab_es_miembro(campana)
      and compartida_con && array[auth.uid(), '00000000-0000-0000-0000-000000000000'::uuid])
  or (libreta is null and not privada and public.tab_es_miembro(campana))
);
drop policy if exists tab_notas_mias on public.tab_notas;
create policy tab_notas_mias on public.tab_notas for all to authenticated
  using (autor = auth.uid())
  with check (autor = auth.uid() and public.tab_es_miembro(campana));

-- ---------------------------------------------------------------- funciones (security invoker: las politicas de arriba mandan)
-- Guarda (crea o actualiza) una pagina propia. p_nota: {id, campana, titulo, contenido, libreta, seccion, orden, tipo_pagina,
-- datos, compartida_con: [uuid], borrada}. Devuelve la hora del servidor.
create or replace function public.tab_guardar_nota(p_nota jsonb) returns timestamptz
language plpgsql security invoker set search_path = public as $$
declare r public.tab_notas;
begin
  insert into public.tab_notas as n (id, campana, autor, titulo, contenido, libreta, seccion, orden, tipo_pagina, datos, compartida_con, borrada)
  values ((p_nota->>'id')::uuid, (p_nota->>'campana')::uuid, auth.uid(),
          left(coalesce(p_nota->>'titulo', ''), 200), left(coalesce(p_nota->>'contenido', ''), 40000),
          p_nota->>'libreta', coalesce(p_nota->>'seccion', ''), coalesce((p_nota->>'orden')::int, 0),
          coalesce(p_nota->>'tipo_pagina', 'lisa'), coalesce(p_nota->'datos', '{}'::jsonb),
          coalesce(array(select x::uuid from jsonb_array_elements_text(coalesce(p_nota->'compartida_con', '[]'::jsonb)) x), '{}'),
          coalesce((p_nota->>'borrada')::boolean, false))
  on conflict (id) do update set
    titulo = excluded.titulo, contenido = excluded.contenido, libreta = excluded.libreta, seccion = excluded.seccion,
    orden = excluded.orden, tipo_pagina = excluded.tipo_pagina, datos = excluded.datos,
    compartida_con = excluded.compartida_con, borrada = excluded.borrada
    where n.autor = auth.uid()
  returning * into r;
  if r.id is null then raise exception 'sin_permiso'; end if;
  return r.actualizado;
end $$;

-- Cambios para la libreta: mis filas modificadas desde p_desde (null = todas) y todo lo que otros comparten conmigo.
create or replace function public.tab_libreta_cambios(p_campana uuid, p_desde timestamptz default null)
returns setof public.tab_notas language sql stable security invoker set search_path = public as $$
  select * from public.tab_notas
  where campana = p_campana and libreta is not null
    and ( (autor = auth.uid() and (p_desde is null or actualizado > p_desde))
       or (autor <> auth.uid() and not borrada) )
  order by actualizado asc;
$$;

-- Nombres de los miembros de una campana (para elegir con quien compartir). Solo si eres miembro.
create or replace function public.tab_libreta_miembros(p_campana uuid)
returns table (usuario uuid, nombre text, rol text)
language sql stable security definer set search_path = public as $$
  select m.usuario, coalesce(nullif(p.nombre, ''), nullif(p.usuario, ''), 'Jugador'), m.rol
  from public.tab_miembros m left join public.tab_perfiles p on p.id = m.usuario
  where m.campana = p_campana and public.tab_es_miembro(p_campana);
$$;

grant execute on function public.tab_guardar_nota(jsonb), public.tab_libreta_cambios(uuid, timestamptz),
  public.tab_libreta_miembros(uuid) to authenticated;
