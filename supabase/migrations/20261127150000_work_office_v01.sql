-- Cauce Work · Oficina virtual (27/11/2026)
-- Una oficina por empresa: nombre, logo (data URL pequeña), tipo, decoración; miembros con rol;
-- avatar por persona; salas con enlace de Google Meet / Microsoft Teams. Presencia y movimiento
-- van por Realtime privado «work-office:<id>» (solo miembros). Sin grants a tablas: todo por RPC.

create table if not exists public.work_offices (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 80),
  logo_data text check (logo_data is null or (logo_data like 'data:image/%' and octet_length(logo_data) <= 300000)),
  layout text not null default 'abierta' check (layout in ('abierta', 'equipos', 'mixta')),
  decoration text not null default 'corp' check (decoration in ('corp', 'navidad', 'halloween', 'playa')),
  decoration_auto boolean not null default true,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.work_office_members (
  office_id uuid not null references public.work_offices(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'EQUIPO' check (role in ('ADMIN', 'GERENCIA', 'COORDINACION', 'EQUIPO', 'INVITADO')),
  joined_at timestamptz not null default now(),
  last_seen_at timestamptz,
  primary key (office_id, user_id)
);
create table if not exists public.work_avatars (
  user_id uuid primary key references auth.users(id) on delete cascade,
  avatar jsonb not null default '{}'::jsonb check (octet_length(avatar::text) <= 4000),
  updated_at timestamptz not null default now()
);
create table if not exists public.work_rooms (
  office_id uuid not null references public.work_offices(id) on delete cascade,
  key text not null check (key ~ '^[a-z0-9_-]{2,40}$'),
  name text not null check (char_length(name) between 2 and 60),
  meet_url text check (meet_url is null or meet_url ~ '^https://meet\.google\.com/[a-z0-9-]+$'),
  teams_url text check (teams_url is null or teams_url ~ '^https://teams\.(microsoft|live)\.com/'),
  locked boolean not null default false,
  updated_by uuid references auth.users(id),
  updated_at timestamptz not null default now(),
  primary key (office_id, key)
);
alter table public.work_offices enable row level security;
alter table public.work_office_members enable row level security;
alter table public.work_avatars enable row level security;
alter table public.work_rooms enable row level security;
revoke all on public.work_offices, public.work_office_members, public.work_avatars, public.work_rooms from anon, authenticated;

-- ¿puede administrar la oficina? (ADMIN/GERENCIA/COORDINACION de la oficina, o gerencia global)
create or replace function private.work_can_manage_v01(p_office uuid)
returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.work_office_members m where m.office_id = p_office and m.user_id = auth.uid()
                  and m.role in ('ADMIN', 'GERENCIA', 'COORDINACION'))
$$;

-- Oficina del usuario (la única de la empresa). Si existe y aún no es miembro, entra como EQUIPO
-- (cuenta ACTIVA). Devuelve oficina, mi rol, miembros con nombre/foto/rol/avatar y salas.
create or replace function public.get_my_work_office_v01()
returns jsonb language plpgsql security definer set search_path to '' as $$
declare v_office public.work_offices; v_uid uuid := auth.uid(); v_role text;
begin
  if v_uid is null then raise exception using errcode = '42501', message = 'WORK_AUTH_REQUIRED'; end if;
  select * into v_office from public.work_offices order by created_at limit 1;
  if v_office.id is null then
    return jsonb_build_object('office', null, 'canCreate', exists (select 1 from public.profiles p where p.id = v_uid
             and p.global_role::text in ('GERENCIA', 'ADMINISTRADOR_GENERAL', 'ADMINISTRADOR')));
  end if;
  if not exists (select 1 from public.work_office_members where office_id = v_office.id and user_id = v_uid) then
    if not exists (select 1 from public.profiles p where p.id = v_uid and p.status::text = 'ACTIVO') then
      raise exception using errcode = '42501', message = 'WORK_ACCOUNT_NOT_ACTIVE';
    end if;
    insert into public.work_office_members(office_id, user_id, role) values (v_office.id, v_uid, 'EQUIPO');
  end if;
  update public.work_office_members set last_seen_at = now() where office_id = v_office.id and user_id = v_uid returning role into v_role;
  return jsonb_build_object(
    'office', jsonb_build_object('id', v_office.id, 'name', v_office.name, 'logo', v_office.logo_data, 'layout', v_office.layout,
                                 'decoration', v_office.decoration, 'decorationAuto', v_office.decoration_auto),
    'myRole', v_role, 'me', v_uid,
    'members', coalesce((select jsonb_agg(jsonb_build_object('id', m.user_id, 'name', coalesce(nullif(p.full_name, ''), p.email), 'photo', p.avatar_url,
                                  'role', m.role, 'position', p.position, 'lastSeen', m.last_seen_at, 'avatar', coalesce(a.avatar, '{}'::jsonb))
                                  order by m.role, p.full_name)
                         from public.work_office_members m join public.profiles p on p.id = m.user_id
                         left join public.work_avatars a on a.user_id = m.user_id where m.office_id = v_office.id), '[]'::jsonb),
    'rooms', coalesce((select jsonb_agg(jsonb_build_object('key', r.key, 'name', r.name, 'meet', r.meet_url, 'teams', r.teams_url, 'locked', r.locked))
                       from public.work_rooms r where r.office_id = v_office.id), '[]'::jsonb));
end $$;

create or replace function public.create_work_office_v01(p_name text, p_layout text, p_decoration text, p_decoration_auto boolean, p_logo text)
returns uuid language plpgsql security definer set search_path to '' as $$
declare v_id uuid; v_uid uuid := auth.uid();
begin
  if not exists (select 1 from public.profiles p where p.id = v_uid and p.global_role::text in ('GERENCIA', 'ADMINISTRADOR_GENERAL', 'ADMINISTRADOR')) then
    raise exception using errcode = '42501', message = 'WORK_FORBIDDEN';
  end if;
  if exists (select 1 from public.work_offices) then raise exception using errcode = '23505', message = 'WORK_OFFICE_EXISTS'; end if;
  insert into public.work_offices(name, layout, decoration, decoration_auto, logo_data, created_by)
  values (trim(p_name), coalesce(p_layout, 'abierta'), coalesce(p_decoration, 'corp'), coalesce(p_decoration_auto, true), nullif(p_logo, ''), v_uid)
  returning id into v_id;
  insert into public.work_office_members(office_id, user_id, role) values (v_id, v_uid, 'ADMIN');
  insert into public.work_rooms(office_id, key, name) values (v_id, 'reunion', 'Sala de reunión'), (v_id, 'gerencia', 'Gerencia');
  return v_id;
end $$;

create or replace function public.update_work_office_v01(p_office uuid, p_patch jsonb)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not private.work_can_manage_v01(p_office) then raise exception using errcode = '42501', message = 'WORK_FORBIDDEN'; end if;
  update public.work_offices o set
    name = coalesce(nullif(trim(p_patch->>'name'), ''), o.name),
    layout = coalesce(p_patch->>'layout', o.layout),
    decoration = coalesce(p_patch->>'decoration', o.decoration),
    decoration_auto = coalesce((p_patch->>'decorationAuto')::boolean, o.decoration_auto),
    logo_data = case when p_patch ? 'logo' then nullif(p_patch->>'logo', '') else o.logo_data end,
    updated_at = now()
  where o.id = p_office;
end $$;

create or replace function public.set_work_member_role_v01(p_office uuid, p_user uuid, p_role text)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not private.work_can_manage_v01(p_office) then raise exception using errcode = '42501', message = 'WORK_FORBIDDEN'; end if;
  if p_user = auth.uid() then raise exception using errcode = '22023', message = 'WORK_CANNOT_CHANGE_OWN_ROLE'; end if;
  update public.work_office_members set role = p_role where office_id = p_office and user_id = p_user;
end $$;

create or replace function public.save_my_work_avatar_v01(p_avatar jsonb)
returns void language sql security definer set search_path to '' as $$
  insert into public.work_avatars(user_id, avatar, updated_at) values (auth.uid(), p_avatar, now())
  on conflict (user_id) do update set avatar = excluded.avatar, updated_at = now()
$$;

create or replace function public.set_work_room_v01(p_office uuid, p_key text, p_name text, p_meet text, p_teams text, p_locked boolean)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not exists (select 1 from public.work_office_members where office_id = p_office and user_id = auth.uid() and role <> 'INVITADO') then
    raise exception using errcode = '42501', message = 'WORK_FORBIDDEN';
  end if;
  if p_locked is not null and not private.work_can_manage_v01(p_office) then raise exception using errcode = '42501', message = 'WORK_FORBIDDEN'; end if;
  insert into public.work_rooms(office_id, key, name, meet_url, teams_url, locked, updated_by)
  values (p_office, p_key, coalesce(nullif(trim(p_name), ''), p_key), nullif(p_meet, ''), nullif(p_teams, ''), coalesce(p_locked, false), auth.uid())
  on conflict (office_id, key) do update set name = coalesce(nullif(trim(p_name), ''), public.work_rooms.name),
     meet_url = nullif(p_meet, ''), teams_url = nullif(p_teams, ''), locked = coalesce(p_locked, public.work_rooms.locked),
     updated_by = auth.uid(), updated_at = now();
end $$;

-- Realtime privado: solo miembros de la oficina entran a «work-office:<id>».
create or replace function private.can_join_work_office_v01(p_topic text)
returns boolean language sql stable security definer set search_path to '' as $$
  select p_topic like 'work-office:%' and exists (
    select 1 from public.work_office_members m
     where m.user_id = auth.uid() and m.office_id::text = substr(p_topic, char_length('work-office:') + 1))
$$;
drop policy if exists work_office_live_read on realtime.messages;
create policy work_office_live_read on realtime.messages for select to authenticated
  using (extension in ('presence', 'broadcast') and private.can_join_work_office_v01(realtime.topic()));
drop policy if exists work_office_live_write on realtime.messages;
create policy work_office_live_write on realtime.messages for insert to authenticated
  with check (extension in ('presence', 'broadcast') and private.can_join_work_office_v01(realtime.topic()));

revoke all on function public.get_my_work_office_v01(), public.create_work_office_v01(text, text, text, boolean, text),
  public.update_work_office_v01(uuid, jsonb), public.set_work_member_role_v01(uuid, uuid, text), public.save_my_work_avatar_v01(jsonb),
  public.set_work_room_v01(uuid, text, text, text, text, boolean) from public, anon;
grant execute on function public.get_my_work_office_v01(), public.create_work_office_v01(text, text, text, boolean, text),
  public.update_work_office_v01(uuid, jsonb), public.set_work_member_role_v01(uuid, uuid, text), public.save_my_work_avatar_v01(jsonb),
  public.set_work_room_v01(uuid, text, text, text, text, boolean) to authenticated;
revoke all on function private.work_can_manage_v01(uuid), private.can_join_work_office_v01(text) from public, anon;
grant execute on function private.can_join_work_office_v01(text) to authenticated;
