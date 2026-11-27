.pragma library
// Plano de la oficina de Cauce Work (rejilla de 22 × 24 baldosas de 32 px) y búsqueda de caminos A*.
// Pixel art: OpenOfficeForAll (MIT, ver pixel/LICENSE-OpenOfficeForAll.txt).
var W = 22, H = 24, T = 32

// Zonas: clave de sala (la de reunión y gerencia existen en el servidor) y nombre según el tipo de oficina.
var zoneNames = {
    abierta: { cocina: "Cocina", trabajo: "Escritorios", reunion: "Sala de reunión", gerencia: "Gerencia", descanso: "Descanso", recepcion: "Recepción" },
    equipos: { cocina: "Cocina", trabajo: "Gabinete", reunion: "Sala de reunión", gerencia: "Gerencia", descanso: "Campo", recepcion: "Recepción" },
    mixta:   { cocina: "Cocina", trabajo: "Gabinete", reunion: "Sala de reunión", gerencia: "Gerencia", descanso: "Base de campo", recepcion: "Recepción" } }
var zones = [
    { key: "cocina", x: 1, y: 1, w: 6, h: 6 }, { key: "reunion", x: 15, y: 1, w: 6, h: 7 },
    { key: "gerencia", x: 1, y: 16, w: 6, h: 7 }, { key: "descanso", x: 15, y: 16, w: 6, h: 7 },
    { key: "recepcion", x: 8, y: 16, w: 6, h: 7 }, { key: "trabajo", x: 1, y: 1, w: 20, h: 22 } ]

// tipos de piso: 0 madera, 1 baldosa cocina, 2 alfombra reunión, 3 alfombra gerencia, 4 lounge, 9 pared
function grid() {
    var g = []
    for (var y = 0; y < H; ++y) { var row = []; for (var x = 0; x < W; ++x) row.push((x === 0 || y === 0 || x === W - 1 || y === H - 1) ? 9 : 0); g.push(row) }
    function fill(x0, y0, w, h, v) { for (var y = y0; y < y0 + h; ++y) for (var x = x0; x < x0 + w; ++x) g[y][x] = v }
    function wall(x0, y0, w, h) { fill(x0, y0, w, h, 9) }
    fill(1, 1, 6, 6, 1); wall(7, 1, 1, 6); wall(1, 7, 7, 1); g[4][7] = 1; g[7][3] = 1          // cocina con 2 puertas
    fill(15, 1, 6, 7, 2); wall(14, 1, 1, 7); wall(14, 8, 7, 1); g[4][14] = 2; g[8][17] = 2      // sala de reunión
    fill(1, 16, 6, 7, 3); wall(1, 15, 7, 1); wall(7, 15, 1, 8); g[15][3] = 3; g[19][7] = 3      // gerencia
    fill(15, 16, 6, 7, 4); wall(14, 15, 7, 1); wall(14, 15, 1, 8); g[15][17] = 4; g[19][14] = 4 // descanso / campo
    return g
}

// Muebles: sprite (pixel/obj), posición en baldosas, escala y baldosas que bloquea [x, y, w, h].
var furniture = [
    { s: "kitchen-cabinet-large-grey-down", x: 1, y: 1, b: [1, 1, 3, 1] }, { s: "espresso-machine", x: 4.2, y: 1, b: [4, 1, 1, 1] },
    { s: "mini-fridge-white-down", x: 5.3, y: 1, b: [5, 1, 1, 1] }, { s: "round-table-grey-down", x: 2.6, y: 3.6, b: [3, 4, 1, 1] },
    { s: "simple-chair-coffee-right", x: 1.8, y: 3.7, b: [] }, { s: "simple-chair-coffee-left", x: 4.2, y: 3.7, b: [] },
    { s: "water-cooler", x: 6, y: 5.6, b: [6, 6, 1, 1] },
    { s: "office-desk-white-down", x: 8.1, y: 2, b: [8, 2, 3, 1] }, { s: "office-desk-white-down", x: 11.1, y: 2, b: [11, 2, 3, 1] },
    { s: "office-desk-white-down", x: 8.1, y: 5.5, b: [8, 5, 3, 1] }, { s: "office-desk-white-down", x: 11.1, y: 5.5, b: [11, 5, 3, 1] },
    { s: "office-desk-white-down", x: 1.6, y: 10.5, b: [2, 10, 3, 1] }, { s: "office-desk-white-down", x: 4.6, y: 10.5, b: [5, 10, 3, 1] },
    { s: "office-desk-white-down", x: 14.4, y: 10.5, b: [14, 10, 3, 1] }, { s: "office-desk-white-down", x: 17.4, y: 10.5, b: [17, 10, 3, 1] },
    { s: "oval-desk-white-down", x: 16.4, y: 3.3, b: [16, 3, 3, 2] }, { s: "pp501-chair-blue-down", x: 16.5, y: 2.3, b: [] },
    { s: "pp501-chair-blue-down", x: 18.1, y: 2.3, b: [] }, { s: "pp501-chair-blue-up", x: 16.5, y: 5, b: [] }, { s: "pp501-chair-blue-up", x: 18.1, y: 5, b: [] },
    { s: "whiteboard", x: 19.4, y: 1, b: [19, 1, 2, 1] },
    { s: "bookcase-tall-white-down", x: 1, y: 16, b: [1, 16, 1, 1] }, { s: "bookcase-tall-black-down", x: 2.2, y: 16, b: [2, 16, 1, 1] },
    { s: "globe", x: 5.4, y: 16.4, b: [5, 16, 1, 1] }, { s: "mid-century-leather-couch-brown-down", x: 2, y: 18.6, b: [2, 18, 2, 1] },
    { s: "round-coffee-table-coffee-down", x: 2.5, y: 20, b: [2, 20, 2, 1] }, { s: "mid-century-leather-couch-brown-up", x: 2, y: 21.2, b: [2, 21, 2, 1] },
    { s: "modular-couch-corner-blue-down", x: 15.2, y: 16.2, b: [15, 16, 2, 2] }, { s: "beanbag-chair-blue-left", x: 18.3, y: 18.5, b: [18, 18, 1, 1] },
    { s: "beanbag-chair-pink-right", x: 16.2, y: 20.5, b: [16, 20, 1, 1] }, { s: "arcade-machine", x: 19.8, y: 16, b: [20, 16, 1, 1] },
    { s: "fern", x: 13.3, y: 1.1, b: [] }, { s: "ficus", x: 7.4, y: 8.6, b: [7, 9, 1, 1] }, { s: "philodendron", x: 13.4, y: 13.4, b: [13, 14, 1, 1] },
    { s: "bird-of-paradise-green", x: 20.2, y: 8.8, b: [20, 9, 1, 1] }, { s: "aloe-vera", x: 8.3, y: 21.4, b: [] }, { s: "fiddle-leaf-fig", x: 20.2, y: 6.2, b: [20, 6, 1, 1] } ]

// Decoración por temporada (encima del plano). Afuera = margen de 3 baldosas alrededor.
var decor = {
    corp: [ { s: "maple-tree-green", x: -3, y: 2 }, { s: "maple-tree-lightgreen", x: 22.2, y: 3 }, { s: "pine-tree-large", x: 22.4, y: 14 },
            { s: "koi-pond", x: -3.2, y: 16 }, { s: "hedge-green", x: 9, y: 24.4 }, { s: "flower-bed-pink", x: 13, y: 24.5 } ],
    navidad: [ { s: "pine-tree-large", x: -3, y: 2 }, { s: "pine-tree-large", x: 22.4, y: 4 }, { s: "pine-tree-small", x: 22.6, y: 15 },
               { s: "pine-tree-small", x: 12.5, y: 17.2 }, { s: "pine-tree-small", x: 6, y: 9.2 } ],
    halloween: [ { s: "maple-tree-green", x: -3, y: 2 }, { s: "pine-tree-large", x: 22.4, y: 14 } ],
    playa: [ { s: "palm-tree-green", x: -3, y: 2 }, { s: "palm-tree-green", x: 22.3, y: 3 }, { s: "beach-umbrella-red", x: 22.4, y: 14 },
             { s: "surfboard-white", x: -2.6, y: 15 }, { s: "sun-lounger-white", x: -3, y: 19 }, { s: "beach-ball-red", x: 12.5, y: 17.6 } ] }

function blocked() {
    var g = grid(), b = []
    for (var y = 0; y < H; ++y) { var row = []; for (var x = 0; x < W; ++x) row.push(g[y][x] === 9); b.push(row) }
    for (var i = 0; i < furniture.length; ++i) { var f = furniture[i].b
        if (f.length) for (var yy = f[1]; yy < f[1] + f[3]; ++yy) for (var xx = f[0]; xx < f[0] + f[2]; ++xx) if (yy < H && xx < W) b[yy][xx] = true }
    return b
}

function zoneAt(x, y) {
    for (var i = 0; i < zones.length; ++i) { var z = zones[i]
        if (x >= z.x && x < z.x + z.w && y >= z.y && y < z.y + z.h) return z.key }
    return "trabajo"
}

// A* en 4 direcciones. Devuelve [[x,y], …] sin el origen; [] si no hay camino.
function path(b, sx, sy, tx, ty) {
    sx = Math.round(sx); sy = Math.round(sy); tx = Math.round(tx); ty = Math.round(ty)
    if (tx < 0 || ty < 0 || tx >= W || ty >= H || b[ty][tx]) return []
    var key = function(x, y) { return y * W + x }
    var open = [[sx, sy]], came = {}, gs = {}, fs = {}
    gs[key(sx, sy)] = 0; fs[key(sx, sy)] = Math.abs(tx - sx) + Math.abs(ty - sy)
    var guard = 0
    while (open.length && guard++ < 4000) {
        var bi = 0
        for (var i = 1; i < open.length; ++i) if (fs[key(open[i][0], open[i][1])] < fs[key(open[bi][0], open[bi][1])]) bi = i
        var cur = open.splice(bi, 1)[0], ck = key(cur[0], cur[1])
        if (cur[0] === tx && cur[1] === ty) {
            var out = [], k = ck
            while (came[k] !== undefined) { out.unshift([k % W, Math.floor(k / W)]); k = came[k] }
            return out
        }
        var nb = [[1, 0], [-1, 0], [0, 1], [0, -1]]
        for (var n = 0; n < 4; ++n) {
            var nx = cur[0] + nb[n][0], ny = cur[1] + nb[n][1]
            if (nx < 0 || ny < 0 || nx >= W || ny >= H || b[ny][nx]) continue
            var nk = key(nx, ny), g = gs[ck] + 1
            if (gs[nk] === undefined || g < gs[nk]) {
                came[nk] = ck; gs[nk] = g; fs[nk] = g + Math.abs(tx - nx) + Math.abs(ty - ny)
                if (!open.some(function(o) { return o[0] === nx && o[1] === ny })) open.push([nx, ny])
            }
        }
    }
    return []
}

// Decoración automática: diciembre Navidad, 15–31 octubre Halloween, enero–marzo verano (Perú).
function autoDecoration(chosen) {
    var d = new Date(), m = d.getMonth()
    if (m === 11) return "navidad"
    if (m === 9 && d.getDate() >= 15) return "halloween"
    if (m <= 2) return "playa"
    return chosen || "corp"
}
