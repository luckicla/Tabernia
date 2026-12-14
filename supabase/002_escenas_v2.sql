-- Escenas v2: el master guarda la escena completa; mover ficha conserva el resto de sus datos (PG, estados...).

create or replace function public.tab_mover_ficha(p_escena uuid, p_ficha text, p_x int, p_y int) returns void
language plpgsql security definer set search_path = public as $$
declare e public.tab_escenas;
begin
  select * into e from public.tab_escenas where id = p_escena;
  if e.id is null or not public.tab_es_miembro(e.campana) then raise exception 'no_eres_miembro'; end if;
  if not public.tab_es_master(e.campana) and p_ficha <> auth.uid()::text then raise exception 'no_es_tu_ficha'; end if;
  update public.tab_escenas
     set datos = jsonb_set(coalesce(datos, '{}'::jsonb), array['fichas', p_ficha],
                   coalesce(datos #> array['fichas', p_ficha], '{}'::jsonb) || jsonb_build_object('x', p_x, 'y', p_y), true),
         actualizado = now()
   where id = p_escena;
end $$;

create or replace function public.tab_guardar_escena(p_escena uuid, p_datos jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare e public.tab_escenas;
begin
  select * into e from public.tab_escenas where id = p_escena;
  if e.id is null or not public.tab_es_master(e.campana) then raise exception 'solo_master'; end if;
  update public.tab_escenas set datos = p_datos, version = coalesce((p_datos->>'v')::int, version), actualizado = now()
   where id = p_escena;
end $$;

grant execute on function public.tab_guardar_escena(uuid, jsonb) to authenticated;
