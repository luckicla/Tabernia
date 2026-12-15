-- Crear campaña con asistente: guarda descripción, portada y reglas en tab_campanas.ajustes y deja la primera escena en datos v2.

alter table public.tab_campanas add column if not exists ajustes jsonb not null default '{}'::jsonb;

-- p_datos (todo opcional):
--   descripcion  text
--   portada      text   archivo del catálogo de fondos (fondo_001_....webp)
--   reglas       {"modo": "oficiales" | "libres", "nivel": 1..20}
--   mapa         {"tipo": "catalogo" | "blanco" | "mundo", "fondo": "<archivo.webp>", "ancho": 4..80, "alto": 4..80}
create or replace function public.tab_crear_campana_v2(p_nombre text, p_datos jsonb default '{}'::jsonb) returns public.tab_campanas
language plpgsql security definer set search_path = public as $$
declare
  r        public.tab_campanas;
  d        jsonb := coalesce(p_datos, '{}'::jsonb);
  mapa     jsonb := coalesce(d->'mapa', '{}'::jsonb);
  reglas   jsonb := coalesce(d->'reglas', '{}'::jsonb);
  tipo     text  := coalesce(nullif(mapa->>'tipo', ''), 'blanco');
  fondo    text  := left(coalesce(mapa->>'fondo', ''), 120);
  ancho    int;
  alto     int;
  modo     text  := case when reglas->>'modo' = 'libres' then 'libres' else 'oficiales' end;
  nivel    int;
  escena   jsonb;
begin
  if auth.uid() is null then raise exception 'sin_sesion'; end if;
  if char_length(trim(coalesce(p_nombre, ''))) = 0 then raise exception 'nombre_vacio'; end if;

  ancho := least(80, greatest(4, coalesce(nullif(mapa->>'ancho', '')::int, 24)));
  alto  := least(80, greatest(4, coalesce(nullif(mapa->>'alto', '')::int, 16)));
  nivel := least(20, greatest(1, coalesce(nullif(reglas->>'nivel', '')::int, 1)));
  if fondo !~ '^[A-Za-z0-9_.-]+\.webp$' then fondo := ''; end if;
  if tipo not in ('catalogo', 'blanco', 'mundo') then tipo := 'blanco'; end if;
  if tipo <> 'catalogo' then fondo := ''; end if;

  insert into public.tab_campanas (nombre, master, codigo, ajustes)
  values (
    left(trim(p_nombre), 80), auth.uid(), public.tab_nuevo_codigo(),
    jsonb_build_object(
      'v', 1,
      'descripcion', left(coalesce(d->>'descripcion', ''), 600),
      'portada', case when coalesce(d->>'portada', '') ~ '^[A-Za-z0-9_.-]+\.webp$' then d->>'portada' else '' end,
      'reglas', jsonb_build_object('modo', modo, 'nivel', nivel),
      'mapa_inicial', tipo
    )
  ) returning * into r;

  insert into public.tab_miembros (campana, usuario, rol) values (r.id, auth.uid(), 'master');

  escena := jsonb_build_object('v', 2, 'ancho', ancho, 'alto', alto, 'casilla_m', 1.5, 'fichas', '{}'::jsonb);
  if fondo <> '' then escena := escena || jsonb_build_object('fondo_catalogo', fondo); end if;
  insert into public.tab_escenas (campana, nombre, datos, version)
  values (r.id, 'Primera escena', escena, 2);

  return r;
end $$;

grant execute on function public.tab_crear_campana_v2(text, jsonb) to authenticated;
