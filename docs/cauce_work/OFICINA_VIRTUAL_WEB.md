# Oficina virtual de Cauce Work para Web

La oficina tipo Gather es un espacio compartido en pixel art. Cada persona se mueve con su avatar, ve quién está conectado y entra a una llamada al acercarse a alguien o al entrar a una sala. Android y Web deben usar la misma oficina, el mismo canal de presencia y los mismos nombres de llamada.

![Preview aprobado de la oficina en pixel art](../../cauce-work/oficina/previews/PREVIEW_OFICINA_PIXEL_ART.png)

![Preview aprobado de la oficina tipo Gather](../../cauce-work/oficina/previews/PREVIEW_OFICINA_TIPO_GATHER.png)

## Dónde está

Rama `feature/oficina-virtual-gather` del monorepositorio InGe+. La referencia del cliente está en [`cauce-work/oficina/`](../../cauce-work/oficina). [Pull request #2](https://github.com/softrye/Ingema-Consultores/pull/2)

| Cambio | Commit en esta rama | Origen |
| --- | --- | --- |
| Migración de oficina y Realtime | `685a911` | `85017afc` |
| Edge Function de LiveKit | `8efe7f8` | `8928095c` |
| Referencia Qt/Android, recursos y previews | `cc7181e` | Cauce Work `fac2269` y `8906d33` |

`qml/WorkOffice.qml` define presencia, movimiento y llamadas. `qml/OfficeLayout.js` contiene el plano y el algoritmo de rutas. `qml/WorkWorkspace.qml` muestra el punto de montaje de la oficina dentro de Cauce Work. `android/` y `cpp/` sirven para consultar el flujo de conexión y los permisos de medios del cliente Android.

## Supabase DEV

Proyecto `aalmeaqhhlhzwwzsbbxz`. La [migración de la oficina](../../supabase/migrations/20261127150000_work_office_v01.sql) habilita RLS y revoca el acceso directo de `anon` y `authenticated` a estas tablas. Web usa las RPC con la sesión del usuario.

| Tabla | Datos |
| --- | --- |
| `work_offices` | Nombre, logo, plano, tema y decoración automática de la oficina. |
| `work_office_members` | Usuario, oficina y rol `ADMIN`, `GERENCIA`, `COORDINACION`, `EQUIPO` o `INVITADO`. |
| `work_avatars` | Configuración JSON del avatar del usuario. |
| `work_rooms` | Clave y nombre de sala, bloqueo y campos para enlaces de Meet y Teams. |

### RPC

| RPC | Parámetros | Respuesta y comportamiento |
| --- | --- | --- |
| `get_my_work_office_v01()` | Ninguno. | Devuelve `{ office, myRole, me, members, rooms }`. Si no hay oficina, devuelve `{ office: null, canCreate }`. Si la oficina existe y la cuenta está activa, registra a quien aún no sea miembro como `EQUIPO`. Invócala antes de suscribirte a Realtime. |
| `create_work_office_v01` | `p_name` texto, `p_layout` texto, `p_decoration` texto, `p_decoration_auto` booleano, `p_logo` texto o `null`. | Devuelve el UUID creado. La RPC admite una oficina y da rol `ADMIN` a quien la crea. Crea las salas `reunion` y `gerencia`. El servidor verifica el permiso global. |
| `update_work_office_v01` | `p_office` UUID, `p_patch` JSON con las claves de cambio `name`, `layout`, `decoration`, `decorationAuto` o `logo`. | `void`. Guarda cambios para roles de administración de esa oficina. |
| `set_work_member_role_v01` | `p_office` UUID, `p_user` UUID, `p_role` texto. | `void`. Cambia el rol de otro miembro desde una sesión administradora de la oficina. |
| `save_my_work_avatar_v01` | `p_avatar` JSON. | `void`. Guarda el avatar de la sesión actual. |
| `set_work_room_v01` | `p_office` UUID, `p_key` texto, `p_name` texto, `p_meet` texto, `p_teams` texto, `p_locked` booleano o `null`. | `void`. Crea o actualiza una sala. Los miembros sin rol `INVITADO` pueden guardar enlaces. Para cambiar el bloqueo se requiere `ADMIN`, `GERENCIA` o `COORDINACION`. Meet y Teams tienen campos en el servidor y su integración queda pendiente. |

El objeto `office` trae `id`, `name`, `logo`, `layout`, `decoration` y `decorationAuto`. Cada miembro trae `id`, `name`, `photo`, `role`, `position`, `lastSeen` y `avatar`. Cada sala trae `key`, `name`, `meet`, `teams` y `locked`. Los planos admitidos son `abierta`, `equipos` y `mixta`.

## Realtime compatible con Android

**Usa exactamente el topic `work-office:<office_id>` y los eventos de abajo.** Crea el canal con `private: true` y la sesión autenticada. Las políticas de `realtime.messages` permiten Presence y Broadcast a miembros de esa oficina. Registra la presencia con la clave del usuario y el campo `userId` con su UUID, que Android usa para reconocerlo. [Autorización de canales privados de Supabase](https://supabase.com/docs/guides/realtime/authorization)

- Al suscribirte, emite `hello` con `{}` y tu primer `pos`. Al recibir `hello`, responde con tu posición actual.
- `pos` se emite al iniciar y terminar el movimiento, cuando cambia el estado o la mano, y cada 25 segundos. Usa el estado de Presence para decidir qué avatares mostrar e ignora tu propio `pos`.
- `u` es el UUID del usuario. `x`, `y`, `tx` y `ty` son números en baldosas. Los dos últimos indican el destino y, en reposo, son iguales a la posición actual. Android usa el destino de un avatar remoto mientras `m` es verdadero.

```json
{
  "u": "<uuid-del-usuario>",
  "x": 10,
  "y": 19,
  "tx": 11,
  "ty": 19,
  "d": "east",
  "m": true,
  "s": "Disponible",
  "a": { "base": "hombre", "helmet": "", "vest": false, "glasses": false },
  "n": "Nombre visible",
  "h": false
}
```

`d` admite `south`, `north`, `east` y `west`. `m` indica si camina. `s` admite `Disponible`, `Ocupado` y `Ausente`. `a` es el avatar, `n` es el nombre visible y `h` indica si levantó la mano.

## Llamadas con LiveKit

La [Edge Function `work-livekit-token`](../../supabase/functions/work-livekit-token/index.ts) recibe un `POST /functions/v1/work-livekit-token` con `Authorization: Bearer <access_token>`, el `apikey` publicable de Supabase y un JSON `{ "room": "prox:<grupo>" }` o `{ "room": "room:<clave>" }`. Devuelve `{ url, token, room, identity, expiresIn }`. `room` es `work-<office_id>-<room solicitado>`, `identity` es el UUID del usuario y `expiresIn` es 7200 segundos.

- `prox:<grupo>` admite `[a-z0-9-]{3,64}`. Usa el menor UUID en orden lexicográfico entre tu usuario y los avatares conectados a una distancia de hasta **2,6 baldosas**. Con el selector de sala actual, Android espera **700 ms** al entrar o cambiar y **1500 ms** al quedarse sin sala.
- En las zonas de **Sala de reunión** y **Gerencia**, la sala fija tiene prioridad y se pide `room:reunion` o `room:gerencia`. El estado propio `Ocupado` deja vacía la sala deseada.
- El servidor exige membresía, rechaza proximidad para `INVITADO` y reserva salas bloqueadas para `ADMIN`, `GERENCIA` y `COORDINACION`. Maneja `401` por sesión ausente o inválida, `400` por formato incorrecto y `403` por acceso denegado o sala inexistente. Un `500` con `LIVEKIT_NOT_CONFIGURED` indica que falta la configuración de LiveKit.
- En Web usa `livekit-client` y conecta `Room.connect(url, token)` con los valores devueltos. Usa los controles de `localParticipant` para micrófono, cámara y pantalla. Desconecta la sala anterior al cambiar y descarta respuestas de una solicitud anterior si ya cambió la sala deseada. Mantén los tokens en memoria y fuera del registro de eventos. [SDK JavaScript de LiveKit](https://docs.livekit.io/reference/client-sdk-js/)
- La función actual acepta `POST` y carece de respuesta para el preflight CORS. Haz que el navegador llame a una ruta del mismo origen de la Web y que ese backend reenvíe el JWT de la sesión, el `apikey` publicable y el body a la Edge Function. La emisión del token sigue en Supabase.

## Plano y avatar

La rejilla de [`OfficeLayout.js`](../../cauce-work/oficina/qml/OfficeLayout.js) mide **22 × 24 baldosas de 32 px**. Contiene cocina, zona de escritorios o gabinete, reunión, gerencia, descanso o campo y recepción. El plano define pisos y muros, puertas y muebles con huellas de colisión propias. Usa A* en cuatro direcciones, sin movimiento diagonal, y bloquea muros y las huellas de muebles.

La decoración admite `corp`, `navidad`, `halloween` y `playa`. En automático aplica Navidad en diciembre, Halloween del 15 al 31 de octubre y playa de enero a marzo. El resto del año usa el tema guardado.

El avatar tiene `{ base: "hombre" | "mujer", helmet: color | "", vest: boolean, glasses: boolean }`. Los [sprites](../../cauce-work/oficina/qml/pixel/) tienen cuatro direcciones y seis cuadros de caminata por dirección, además de posturas quietas. Conserva la [licencia MIT de OpenOfficeForAll](../../cauce-work/oficina/qml/pixel/LICENSE-OpenOfficeForAll.txt) junto a los recursos redistribuidos.

## Orden de implementación Web

1. Conecta las RPC, carga `get_my_work_office_v01` y habilita la creación solo cuando `canCreate` lo permita.
2. Dibuja el mapa, aplica las colisiones y mueve el avatar con A*.
3. Conecta Presence y los eventos `hello` y `pos`. Prueba que un usuario Web y uno Android se vean y reciban el movimiento.
4. Incorpora el editor y guardado de avatar.
5. Conecta LiveKit para proximidad y salas. Prueba entrada, salida y bloqueo con usuarios de DEV.
6. Agrega cámara y pantalla con controles de usuario. Verifica el apagado de medios al salir.

**Pendientes**. Integración de Meet y Teams, con llaves todavía por configurar, y personalización completa de los colores del avatar. La prueba de LiveKit con dos participantes reales en DEV sigue pendiente de una oficina con miembros de prueba.
