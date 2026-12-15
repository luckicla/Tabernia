-- Preparación del master: varias escenas por campaña, una activa (la ven todos) y el resto preparadas (solo el master).
-- No rompe nada de 001-003: las escenas que ya existen siguen funcionando.

alter table public.tab_escenas add column if not exists orden    int     not null default 0;
alter table public.tab_escenas add column if not exists activa   boolean not null default false;
alter table public.tab_escenas add column if not exists preparada boolean not null default true;

-- Escenas anteriores: la más antigua de cada campaña (la que cargaba el juego) pasa a ser la activa; el resto, preparadas.
with primera as (
  select distinct on (campana) id from public.tab_escenas order by campana, actualizado asc, id
)
update public.tab_escenas e
   set activa = (e.id in (select id from primera)),
       preparada = not (e.id in (select id from primera))
 where not exists (select 1 from public.tab_escenas x where x.campana = e.campana and x.activa);

with n as (
  select id, row_number() over (partition by campana order by actualizado asc, id) as r from public.tab_escenas
)
update public.tab_escenas e set orden = n.r from n where n.id = e.id and e.orden = 0;

alter table public.tab_escenas drop constraint if exists tab_escenas_estado_ck;
alter table public.tab_escenas add constraint tab_escenas_estado_ck check (not (activa and preparada));
create unique index if not exists tab_escenas_una_activa on public.tab_escenas (campana) where activa;
create index if not exists tab_escenas_campana_orden on public.tab_escenas (campana, orden);

-- La primera escena de una campaña nace activa (así tab_crear_campana y tab_crear_campana_v2 siguen valiendo);
-- las siguientes nacen preparadas y con el orden al final.
create or replace function public.tab_escena_antes_de_insertar() returns trigger
language plpgsql as $$
begin
  if not exists (select 1 from public.tab_escenas where campana = new.campana) then
    new.activa := true;
    new.preparada := false;
    new.orden := 1;
  else
    if new.activa then
      new.preparada := false;
    elsif new.orden = 0 then
      new.orden := (select coalesce(max(orden), 0) + 1 from public.tab_escenas where campana = new.campana);
    end if;
  end if;
  return new;
end $$;

drop trigger if exists tab_escena_antes_de_insertar on public.tab_escenas;
create trigger tab_escena_antes_de_insertar before insert on public.tab_escenas
  for each row execute function public.tab_escena_antes_de_insertar();

-- Política de lectura: el master lee todas; los jugadores, solo la activa de su campaña.
-- (tab_escenas_master, "for all" solo para el master, no cambia.)
drop policy if exists tab_escenas_leer on public.tab_escenas;
create policy tab_escenas_leer on public.tab_escenas for select to authenticated
  using (public.tab_es_master(campana) or (activa and public.tab_es_miembro(campana)));

-- tab_mover_ficha (jugadores) solo sobre la escena activa; el master, sobre cualquiera.
create or replace function public.tab_mover_ficha(p_escena uuid, p_ficha text, p_x int, p_y int) returns void
language plpgsql security definer set search_path = public as $$
declare e public.tab_escenas;
begin
  select * into e from public.tab_escenas where id = p_escena;
  if e.id is null or not public.tab_es_miembro(e.campana) then raise exception 'no_eres_miembro'; end if;
  if not public.tab_es_master(e.campana) then
    if not e.activa then raise exception 'escena_no_activa'; end if;
    if p_ficha <> auth.uid()::text then raise exception 'no_es_tu_ficha'; end if;
  end if;
  update public.tab_escenas
     set datos = jsonb_set(coalesce(datos, '{}'::jsonb), array['fichas', p_ficha],
                   coalesce(datos #> array['fichas', p_ficha], '{}'::jsonb) || jsonb_build_object('x', p_x, 'y', p_y), true),
         actualizado = now()
   where id = p_escena;
end $$;

-- Lo que ve un jugador de la escena activa: sin encuentros ni preparación (notas, secretos, enemigos por llegar).
-- El juego debe leer la escena con esta función y no con select directo (una política no puede ocultar claves de un jsonb).
create or replace function public.tab_escena_activa(p_campana uuid) returns table (id uuid, nombre text, datos jsonb, orden int)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.tab_es_miembro(p_campana) then raise exception 'no_eres_miembro'; end if;
  return query
    select e.id, e.nombre,
           case when public.tab_es_master(p_campana) then e.datos else coalesce(e.datos, '{}'::jsonb) - 'encuentros' - 'preparado' end,
           e.orden
      from public.tab_escenas e
     where e.campana = p_campana and e.activa
     limit 1;
end $$;

-- ---------------------------------------------------------------- funciones del master
create or replace function public.tab_crear_escena(p_campana uuid, p_nombre text, p_datos jsonb default null) returns public.tab_escenas
language plpgsql security definer set search_path = public as $$
declare r public.tab_escenas;
begin
  if not public.tab_es_master(p_campana) then raise exception 'solo_master'; end if;
  insert into public.tab_escenas (campana, nombre, datos, activa, preparada, orden)
  values (p_campana,
          left(coalesce(nullif(trim(p_nombre), ''), 'Escena nueva'), 80),
          coalesce(p_datos, jsonb_build_object('v', 2, 'ancho', 24, 'alto', 16, 'casilla_m', 1.5, 'fichas', '{}'::jsonb)),
          false, true,
          (select coalesce(max(orden), 0) + 1 from public.tab_escenas where campana = p_campana))
  returning * into r;
  return r;   -- si es la primera de la campaña, el trigger la deja activa
end $$;

-- La escena elegida pasa a ser la que ven todos; la anterior queda preparada. El master manda después el evento "escena {id}".
create or replace function public.tab_activar_escena(p_escena uuid) returns void
language plpgsql security definer set search_path = public as $$
declare e public.tab_escenas;
begin
  select * into e from public.tab_escenas where id = p_escena;
  if e.id is null or not public.tab_es_master(e.campana) then raise exception 'solo_master'; end if;
  update public.tab_escenas set activa = false, preparada = true where campana = e.campana and activa and id <> p_escena;
  update public.tab_escenas set activa = true, preparada = false, actualizado = now() where id = p_escena;
end $$;

create or replace function public.tab_borrar_escena(p_escena uuid) returns void
language plpgsql security definer set search_path = public as $$
declare e public.tab_escenas;
begin
  select * into e from public.tab_escenas where id = p_escena;
  if e.id is null or not public.tab_es_master(e.campana) then raise exception 'solo_master'; end if;
  if e.activa then raise exception 'escena_activa'; end if;
  delete from public.tab_escenas where id = p_escena;
end $$;

-- p_ids: ids de la campaña en el orden nuevo (los que falten van al final, en su orden actual).
create or replace function public.tab_ordenar_escenas(p_campana uuid, p_ids uuid[]) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.tab_es_master(p_campana) then raise exception 'solo_master'; end if;
  update public.tab_escenas e
     set orden = coalesce(array_position(p_ids, e.id), cardinality(p_ids) + e.orden)
   where e.campana = p_campana;
end $$;

grant execute on function public.tab_crear_escena(uuid, text, jsonb), public.tab_activar_escena(uuid),
  public.tab_borrar_escena(uuid), public.tab_ordenar_escenas(uuid, uuid[]), public.tab_escena_activa(uuid),
  public.tab_mover_ficha(uuid, text, int, int) to authenticated;
