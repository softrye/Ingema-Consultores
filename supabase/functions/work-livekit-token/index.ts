import { AccessToken, TrackSource } from "npm:livekit-server-sdk@2.20.1";
import postgres from "npm:postgres@3.4.8";

const expiresIn = 7200;
const managementRoles = new Set(["ADMIN", "GERENCIA", "COORDINACION"]);
const officeRoles = new Set([...managementRoles, "EQUIPO", "INVITADO"]);

type User = { id: string; email?: string };
type Membership = {
  office_id: string;
  role: string;
  full_name: string | null;
  locked: boolean | null;
};

const databaseUrl = Deno.env.get("SUPABASE_DB_URL");
const sql = databaseUrl
  ? postgres(databaseUrl, {
    max: 1,
    prepare: false,
    ssl: "require",
    connect_timeout: 5,
    idle_timeout: 20,
    onnotice: () => {},
  })
  : null;

async function authenticatedUser(jwt: string): Promise<User | null> {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_ANON_KEY");
  if (!url || !key) throw new Error("Supabase Auth no está configurado");

  const response = await fetch(new URL("/auth/v1/user", url), {
    headers: { apikey: key, Authorization: `Bearer ${jwt}` },
    redirect: "error",
    signal: AbortSignal.timeout(5000),
  });
  if ([400, 401, 403].includes(response.status)) return null;
  if (!response.ok) throw new Error("Supabase Auth no disponible");

  const user: Partial<User> = await response.json();
  if (
    typeof user?.id !== "string" ||
    !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(
      user.id,
    )
  ) return null;

  return {
    id: user.id,
    email: typeof user.email === "string" ? user.email : undefined,
  };
}

async function findMembership(
  userId: string,
  roomKey: string | null,
): Promise<Membership | null> {
  if (!sql) throw new Error("Conexión de oficina no disponible");
  // Las tablas de oficina no tienen permisos SELECT para los roles de la API.
  // La consulta de servidor usa exclusivamente el ID ya validado por Auth.
  const memberships = await sql<Membership[]>`
    select m.office_id::text as office_id, m.role, p.full_name, r.locked
    from public.work_office_members as m
    left join public.profiles as p on p.id = m.user_id
    left join public.work_rooms as r
      on r.office_id = m.office_id and r.key = ${roomKey}
    where m.user_id = ${userId}::uuid
    limit 2
  `;
  // La oficina actual es única y el contrato no permite elegir entre varias.
  return memberships.length === 1 ? memberships[0] : null;
}

function reply(status: number, body: Record<string, unknown>): Response {
  return Response.json(body, {
    status,
    headers: { "Cache-Control": "no-store" },
  });
}

const services = {
  authenticatedUser,
  findMembership,
  env: (name: string) => Deno.env.get(name)?.trim(),
};

export async function handleTokenRequest(
  request: Request,
  dependencies: typeof services,
): Promise<Response> {
  if (request.method !== "POST") {
    return reply(405, { error: "METHOD_NOT_ALLOWED" });
  }
  const jwt = /^Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/i
    .exec(request.headers.get("Authorization") ?? "")?.[1];
  if (!jwt) return reply(401, { error: "WORK_AUTH_REQUIRED" });

  try {
    const user = await dependencies.authenticatedUser(jwt);
    if (!user) return reply(401, { error: "WORK_AUTH_REQUIRED" });

    const body = await request.json().catch(() => null);
    const room = body?.room;
    if (
      typeof room !== "string" ||
      !/^(?:prox:[a-z0-9-]{3,64}|room:[a-z0-9_-]{2,40})$/.test(room)
    ) return reply(400, { error: "WORK_INVALID_ROOM" });

    const isProximity = room.startsWith("prox:");
    const membership = await dependencies.findMembership(
      user.id,
      isProximity ? null : room.slice(5),
    );
    if (!membership || !officeRoles.has(membership.role)) {
      return reply(403, { error: "WORK_OFFICE_FORBIDDEN" });
    }
    if (isProximity && membership.role === "INVITADO") {
      return reply(403, { error: "WORK_PROXIMITY_FORBIDDEN" });
    }
    if (!isProximity) {
      if (membership.locked === null) {
        return reply(403, { error: "WORK_ROOM_FORBIDDEN" });
      }
      if (membership.locked && !managementRoles.has(membership.role)) {
        return reply(403, { error: "WORK_ROOM_LOCKED" });
      }
    }

    const url = dependencies.env("LIVEKIT_URL");
    const apiKey = dependencies.env("LIVEKIT_API_KEY");
    const apiSecret = dependencies.env("LIVEKIT_API_SECRET");
    if (
      !url || !/^wss:\/\/[a-z0-9-]+\.livekit\.cloud\/?$/i.test(url) ||
      !apiKey || !apiSecret
    ) {
      return reply(500, { error: "LIVEKIT_NOT_CONFIGURED" });
    }

    const livekitRoom = `work-${membership.office_id}-${room}`;
    const access = new AccessToken(apiKey, apiSecret, {
      identity: user.id,
      name: membership.full_name?.trim() || user.email || user.id,
      ttl: expiresIn,
      metadata: JSON.stringify({ role: membership.role }),
    });
    access.addGrant({
      room: livekitRoom,
      roomJoin: true,
      canPublish: true,
      canPublishSources: [
        TrackSource.MICROPHONE,
        TrackSource.CAMERA,
        TrackSource.SCREEN_SHARE,
      ],
      canSubscribe: true,
      canPublishData: true,
    });

    return reply(200, {
      url,
      token: await access.toJwt(),
      room: livekitRoom,
      identity: user.id,
      expiresIn,
    });
  } catch {
    // La excepción del SDK puede contener datos de conexión o de la sesión.
    return reply(500, { error: "WORK_TOKEN_UNAVAILABLE" });
  }
}

if (import.meta.main) {
  Deno.serve((request) => handleTokenRequest(request, services));
}
