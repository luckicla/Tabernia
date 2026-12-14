-- Tabernia: tablas en el mismo proyecto de Supabase que Vesperial.
-- Todo lleva el prefijo tab_ para no mezclarse con las tablas de Vesperial.
-- Regla principal: una campaña solo existe para quien es miembro. Se entra con invitación o con el código.

create extension if not exists pgcrypto with schema extensions;

-- ---------------------------------------------------------------- perfiles (cuenta de Discord)
create table if not exists public.tab_perfiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  usuario     text not null default '',
  nombre      text not null default '',
  avatar_url  text not null default '',
  discord_id  text not null default '',
  visto       timestamptz not null default now(),
  creado      timestamptz not null default now()
);
create index if not exists tab_perfiles_usuario on public.tab_perfiles (lower(usuario));

-- ---------------------------------------------------------------- amistades
create table if not exists public.tab_amistades (
  de      uuid not null references auth.users (id) on delete cascade,
  para    uuid not null references auth.users (id) on delete cascade,
  estado  text not null default 'pendiente' check (estado in ('pendiente','aceptada')),
  creada  timestamptz not null default now(),
  primary key (de, para),
  check (de <> para)
);

-- ---------------------------------------------------------------- campañas
create table if not exists public.tab_campanas (
  id          uuid primary key default gen_random_uuid(),
  nombre      text not null check (char_length(nombre) between 1 and 80),
  master      uuid not null references auth.users (id) on delete cascade,
  codigo      text not null unique,
  portada_url text not null default '',
  datos       jsonb not null default '{}'::jsonb,
  creada      timestamptz not null default now(),
  jugada      timestamptz not null default now()
);

create table if not exists public.tab_miembros (
  campana  uuid not null references public.tab_campanas (id) on delete cascade,
  usuario  uuid not null references auth.users (id) on delete cascade,
  rol      text not null default 'jugador' check (rol in ('master','jugador')),
  unido    timestamptz not null default now(),
  primary key (campana, usuario)
);
create index if not exists tab_miembros_usuario on public.tab_miembros (usuario);

create table if not exists public.tab_invitaciones (
  id       uuid primary key default gen_random_uuid(),
  campana  uuid not null references public.tab_campanas (id) on delete cascade,
  de       uuid not null references auth.users (id) on delete cascade,
  para     uuid not null references auth.users (id) on delete cascade,
  estado   text not null default 'pendiente' check (estado in ('pendiente','aceptada','rechazada')),
  campana_nombre text not null default '',
  creada   timestamptz not null default now(),
  unique (campana, para)
);

-- ---------------------------------------------------------------- lo que hay en la mesa
create table if not exists public.tab_personajes (
  id          uuid primary key default gen_random_uuid(),
  campana     uuid not null references public.tab_campanas (id) on delete cascade,
  usuario     uuid not null references auth.users (id) on delete cascade,
  nombre      text not null default '',
  retrato_url text not null default '',
  datos       jsonb not null default '{}'::jsonb,
  actualizado timestamptz not null default now(),
  unique (campana, usuario)
);

create table if not exists public.tab_escenas (
  id          uuid primary key default gen_random_uuid(),
  campana     uuid not null references public.tab_campanas (id) on delete cascade,
  nombre      text not null default 'Escena',
  datos       jsonb not null default '{}'::jsonb,
  version     int not null default 1,
  actualizado timestamptz not null default now()
);

create table if not exists public.tab_notas (
  id          uuid primary key default gen_random_uuid(),
  campana     uuid not null references public.tab_campanas (id) on delete cascade,
  autor       uuid not null references auth.users (id) on delete cascade,
  titulo      text not null default '',
  contenido   text not null default '',
  privada     boolean not null default true,
  actualizado timestamptz not null default now()
);

-- ---------------------------------------------------------------- ayudas
create or replace function public.tab_es_miembro(c uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.tab_miembros where campana = c and usuario = auth.uid());
$$;

create or replace function public.tab_es_master(c uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.tab_miembros where campana = c and usuario = auth.uid() and rol = 'master');
$$;

-- ---------------------------------------------------------------- seguridad (RLS)
alter table public.tab_perfiles     enable row level security;
alter table public.tab_amistades    enable row level security;
alter table public.tab_campanas     enable row level security;
alter table public.tab_miembros     enable row level security;
alter table public.tab_invitaciones enable row level security;
alter table public.tab_personajes   enable row level security;
alter table public.tab_escenas      enable row level security;
alter table public.tab_notas        enable row level security;

drop policy if exists tab_perfiles_leer on public.tab_perfiles;
create policy tab_perfiles_leer on public.tab_perfiles for select to authenticated using (true);
drop policy if exists tab_perfiles_mio on public.tab_perfiles;
create policy tab_perfiles_mio on public.tab_perfiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists tab_amistades_mias on public.tab_amistades;
create policy tab_amistades_mias on public.tab_amistades for select to authenticated using (de = auth.uid() or para = auth.uid());
drop policy if exists tab_amistades_borrar on public.tab_amistades;
create policy tab_amistades_borrar on public.tab_amistades for delete to authenticated using (de = auth.uid() or para = auth.uid());

drop policy if exists tab_campanas_leer on public.tab_campanas;
create policy tab_campanas_leer on public.tab_campanas for select to authenticated using (public.tab_es_miembro(id));
drop policy if exists tab_campanas_editar on public.tab_campanas;
create policy tab_campanas_editar on public.tab_campanas for update to authenticated using (public.tab_es_master(id)) with check (public.tab_es_master(id));
drop policy if exists tab_campanas_borrar on public.tab_campanas;
create policy tab_campanas_borrar on public.tab_campanas for delete to authenticated using (master = auth.uid());

drop policy if exists tab_miembros_leer on public.tab_miembros;
create policy tab_miembros_leer on public.tab_miembros for select to authenticated using (public.tab_es_miembro(campana));
drop policy if exists tab_miembros_salir on public.tab_miembros;
create policy tab_miembros_salir on public.tab_miembros for delete to authenticated using (usuario = auth.uid() or public.tab_es_master(campana));

drop policy if exists tab_invitaciones_leer on public.tab_invitaciones;
create policy tab_invitaciones_leer on public.tab_invitaciones for select to authenticated using (para = auth.uid() or de = auth.uid());

drop policy if exists tab_personajes_leer on public.tab_personajes;
create policy tab_personajes_leer on public.tab_personajes for select to authenticated using (public.tab_es_miembro(campana));
drop policy if exists tab_personajes_crear on public.tab_personajes;
create policy tab_personajes_crear on public.tab_personajes for insert to authenticated with check (public.tab_es_miembro(campana) and (usuario = auth.uid() or public.tab_es_master(campana)));
drop policy if exists tab_personajes_editar on public.tab_personajes;
create policy tab_personajes_editar on public.tab_personajes for update to authenticated using (usuario = auth.uid() or public.tab_es_master(campana));
drop policy if exists tab_personajes_borrar on public.tab_personajes;
create policy tab_personajes_borrar on public.tab_personajes for delete to authenticated using (usuario = auth.uid() or public.tab_es_master(campana));

drop policy if exists tab_escenas_leer on public.tab_escenas;
create policy tab_escenas_leer on public.tab_escenas for select to authenticated using (public.tab_es_miembro(campana));
drop policy if exists tab_escenas_master on public.tab_escenas;
create policy tab_escenas_master on public.tab_escenas for all to authenticated using (public.tab_es_master(campana)) with check (public.tab_es_master(campana));

drop policy if exists tab_notas_leer on public.tab_notas;
create policy tab_notas_leer on public.tab_notas for select to authenticated using (autor = auth.uid() or (not privada and public.tab_es_miembro(campana)));
drop policy if exists tab_notas_mias on public.tab_notas;
create policy tab_notas_mias on public.tab_notas for all to authenticated using (autor = auth.uid()) with check (autor = auth.uid() and public.tab_es_miembro(campana));

-- ---------------------------------------------------------------- funciones que llama el launcher

-- Crea o refresca el perfil con los datos de Discord. Se llama tras cada inicio de sesión.
create or replace function public.tab_asegurar_perfil() returns public.tab_perfiles
language plpgsql security definer set search_path = public as $$
declare
  m  jsonb;
  r  public.tab_perfiles;
  u  text;
  n  text;
begin
  if auth.uid() is null then raise exception 'sin_sesion'; end if;
  select coalesce(raw_user_meta_data, '{}'::jsonb) into m from auth.users where id = auth.uid();
  u := regexp_replace(coalesce(m->>'name', m->>'user_name', m->>'full_name', ''), '#0$', '');
  n := coalesce(nullif(m->'custom_claims'->>'global_name', ''), nullif(m->>'full_name', ''), u, 'Aventurero');
  insert into public.tab_perfiles (id, usuario, nombre, avatar_url, discord_id, visto)
  values (auth.uid(), u, n, coalesce(m->>'avatar_url', ''), coalesce(m->>'provider_id', m->>'sub', ''), now())
  on conflict (id) do update set
    usuario = excluded.usuario, nombre = excluded.nombre, avatar_url = excluded.avatar_url,
    discord_id = excluded.discord_id, visto = now()
  returning * into r;
  return r;
end $$;

create or replace function public.tab_nuevo_codigo() returns text
language plpgsql volatile set search_path = public as $$
declare
  letras text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  c text;
begin
  loop
    c := '';
    for i in 1..6 loop
      c := c || substr(letras, 1 + floor(random() * length(letras))::int, 1);
      if i = 3 then c := c || '-'; end if;
    end loop;
    exit when not exists (select 1 from public.tab_campanas where codigo = c);
  end loop;
  return c;
end $$;

create or replace function public.tab_crear_campana(p_nombre text) returns public.tab_campanas
language plpgsql security definer set search_path = public as $$
declare r public.tab_campanas;
begin
  if auth.uid() is null then raise exception 'sin_sesion'; end if;
  insert into public.tab_campanas (nombre, master, codigo)
  values (left(trim(p_nombre), 80), auth.uid(), public.tab_nuevo_codigo()) returning * into r;
  insert into public.tab_miembros (campana, usuario, rol) values (r.id, auth.uid(), 'master');
  insert into public.tab_escenas (campana, nombre, datos)
  values (r.id, 'Primera escena', jsonb_build_object('ancho', 24, 'alto', 16, 'casilla_m', 1.5, 'fichas', '{}'::jsonb));
  return r;
end $$;

create or replace function public.tab_unirse_con_codigo(p_codigo text) returns uuid
language plpgsql security definer set search_path = public as $$
declare c uuid;
begin
  if auth.uid() is null then raise exception 'sin_sesion'; end if;
  select id into c from public.tab_campanas where codigo = upper(trim(p_codigo));
  if c is null then raise exception 'codigo_no_existe'; end if;
  insert into public.tab_miembros (campana, usuario) values (c, auth.uid()) on conflict do nothing;
  update public.tab_invitaciones set estado = 'aceptada' where campana = c and para = auth.uid();
  return c;
end $$;

create or replace function public.tab_invitar(p_campana uuid, p_usuario uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.tab_es_miembro(p_campana) then raise exception 'no_eres_miembro'; end if;
  if exists (select 1 from public.tab_miembros where campana = p_campana and usuario = p_usuario) then raise exception 'ya_esta_dentro'; end if;
  insert into public.tab_invitaciones (campana, de, para, campana_nombre)
  values (p_campana, auth.uid(), p_usuario, (select nombre from public.tab_campanas where id = p_campana))
  on conflict (campana, para) do update set estado = 'pendiente', de = auth.uid(), creada = now(), campana_nombre = excluded.campana_nombre;
end $$;

create or replace function public.tab_responder_invitacion(p_id uuid, p_aceptar boolean) returns uuid
language plpgsql security definer set search_path = public as $$
declare i public.tab_invitaciones;
begin
  select * into i from public.tab_invitaciones where id = p_id and para = auth.uid();
  if i.id is null then raise exception 'no_existe'; end if;
  update public.tab_invitaciones set estado = case when p_aceptar then 'aceptada' else 'rechazada' end where id = p_id;
  if p_aceptar then
    insert into public.tab_miembros (campana, usuario) values (i.campana, auth.uid()) on conflict do nothing;
  end if;
  return i.campana;
end $$;

-- Pide amistad por nombre de usuario de Discord (o por nombre visible, si solo hay uno así).
create or replace function public.tab_pedir_amistad(p_nombre text) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  o uuid;
  t text := lower(trim(p_nombre));
begin
  if auth.uid() is null then raise exception 'sin_sesion'; end if;
  select id into o from public.tab_perfiles where lower(usuario) = t;
  if o is null then
    if (select count(*) from public.tab_perfiles where lower(nombre) = t) = 1 then
      select id into o from public.tab_perfiles where lower(nombre) = t;
    end if;
  end if;
  if o is null then raise exception 'no_existe'; end if;
  if o = auth.uid() then raise exception 'eres_tu'; end if;
  -- si el otro ya me la había pedido, se acepta directamente
  if exists (select 1 from public.tab_amistades where de = o and para = auth.uid()) then
    update public.tab_amistades set estado = 'aceptada' where de = o and para = auth.uid();
  else
    insert into public.tab_amistades (de, para) values (auth.uid(), o) on conflict do nothing;
  end if;
  return o;
end $$;

create or replace function public.tab_responder_amistad(p_de uuid, p_aceptar boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_aceptar then
    update public.tab_amistades set estado = 'aceptada' where de = p_de and para = auth.uid();
  else
    delete from public.tab_amistades where de = p_de and para = auth.uid();
  end if;
end $$;

-- Mueve una ficha en la escena: cualquier miembro mueve la suya; el master, todas.
create or replace function public.tab_mover_ficha(p_escena uuid, p_ficha text, p_x int, p_y int) returns void
language plpgsql security definer set search_path = public as $$
declare e public.tab_escenas;
begin
  select * into e from public.tab_escenas where id = p_escena;
  if e.id is null or not public.tab_es_miembro(e.campana) then raise exception 'no_eres_miembro'; end if;
  if not public.tab_es_master(e.campana) and p_ficha <> auth.uid()::text then raise exception 'no_es_tu_ficha'; end if;
  update public.tab_escenas
     set datos = jsonb_set(coalesce(datos, '{}'::jsonb), array['fichas', p_ficha], jsonb_build_object('x', p_x, 'y', p_y), true),
         actualizado = now()
   where id = p_escena;
end $$;

revoke all on function public.tab_nuevo_codigo() from public, anon, authenticated;
grant execute on function public.tab_asegurar_perfil(), public.tab_crear_campana(text), public.tab_unirse_con_codigo(text),
  public.tab_invitar(uuid, uuid), public.tab_responder_invitacion(uuid, boolean), public.tab_pedir_amistad(text),
  public.tab_responder_amistad(uuid, boolean), public.tab_mover_ficha(uuid, text, int, int),
  public.tab_es_miembro(uuid), public.tab_es_master(uuid) to authenticated;
grant select, update, delete on public.tab_campanas to authenticated;
grant select, update on public.tab_perfiles to authenticated;
grant select, delete on public.tab_amistades, public.tab_miembros to authenticated;
grant select on public.tab_invitaciones to authenticated;
grant select, insert, update, delete on public.tab_personajes, public.tab_escenas, public.tab_notas to authenticated;
