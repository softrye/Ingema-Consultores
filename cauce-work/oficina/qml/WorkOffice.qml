import QtQuick
import QtQuick.Dialogs
import QtQuick.Window
import QtCore
import InGe 1.0
import InGe.CoreFlow 3.0 as Motion
import "OfficeLayout.js" as L

// Oficina virtual de Cauce Work (aprobada 27/11/2026: docs/cauce_work/PREVIEW_OFICINA_PIXEL_ART.png).
// Servidor: get_my_work_office_v01 y compañía (Supabase). Presencia y movimiento en vivo por Realtime
// privado «work-office:<id>» (presencia = quién está; broadcast «pos» = dónde y cómo se mueve).
// Pixel art: OpenOfficeForAll (MIT). Voz, cámara y pantalla: LiveKit (permiso por la Edge Function
// work-livekit-token): cerca de alguien = llamada por cercanía; en la Sala de reunión o Gerencia = la sala.
Item {
    id: of
    property var app
    property real u: 1
    property real topPad: 44
    property real bottomReserve: 100
    property string greeting: ""
    property string userName: ""
    property string userInitials: ""
    property string avatarSource: ""
    property bool shown: true
    readonly property int dur: Motion.InGeCoreFlow.normalDuration
    readonly property color green: "#15803D"
    function haptic(k) { if (app && app.haptic) app.haptic(k) }
    function toast(t, k) { if (app && app.toast) app.toast(t, k || "info") }
    FontLoader { id: f7; source: "../fonts/Framework7Icons-Regular.ttf" }
    component Glyph: Text { property string n: ""; property real s: 18; text: n; font.family: f7.name; font.pixelSize: Math.round(s * of.u); color: "white" }
    component Txt: Text { property real s: 14; property bool m: false; property bool w: false; font.family: "Rubik"; font.pixelSize: Math.round(s * of.u); wrapMode: Text.WordWrap
        color: w ? (m ? Qt.rgba(1, 1, 1, 0.7) : "white") : (m ? "#7A7A80" : "#1C1C1E") }
    component RoundBtn: Rectangle { property string n: ""; property bool on: false; signal tapped()
        width: 46 * of.u; height: width; radius: width / 2; color: on ? of.green : Qt.rgba(0.11, 0.11, 0.12, 0.86)
        scale: rbTap.pressed ? 0.9 : 1; Behavior on scale { NumberAnimation { duration: Motion.InGeCoreFlow.fastDuration } }
        Glyph { anchors.centerIn: parent; n: parent.n; s: 18 }
        MouseArea { id: rbTap; anchors.fill: parent; onClicked: { of.haptic("selection"); parent.tapped() } } }
    component Pill: Rectangle { property string t: ""; property bool on: false; signal tapped()
        height: 32 * of.u; radius: height / 2; width: pt.implicitWidth + 24 * of.u; color: on ? of.green : "#ECECF0"
        Behavior on color { ColorAnimation { duration: of.dur } }
        Txt { id: pt; anchors.centerIn: parent; text: parent.t; s: 12; color: parent.on ? "white" : "#1C1C1E"; wrapMode: Text.NoWrap }
        MouseArea { anchors.fill: parent; onClicked: { of.haptic("selection"); parent.tapped() } } }
    // Avatar en pixel art (base hombre/mujer, 4 direcciones, 6 cuadros al caminar) + casco, chaleco y lentes.
    component Avatar: Item {
        id: av
        property var look: ({})
        property string dir: "south"
        property bool moving: false
        property int frame: 0
        property string name: ""
        property bool online: true
        property string status: "Disponible"
        property bool me: false
        property bool hand: false
        property real k: 1
        width: 92 * k; height: 92 * k
        readonly property string base: look && look.base === "mujer" ? "mujer" : "hombre"
        Image { anchors.fill: parent; smooth: false
                source: "pixel/" + av.base + "/" + (av.moving ? "walk-" + av.dir + "-" + av.frame : av.dir) + ".png"; opacity: av.online ? 1 : 0.45 }
        Rectangle { visible: !!av.look && !!av.look.vest; x: 37 * av.k; y: 46 * av.k; width: 18 * av.k; height: 15 * av.k; radius: 2 * av.k; color: "#F97316"; opacity: 0.85
            Rectangle { y: 5 * av.k; width: parent.width; height: 2 * av.k; color: "#F5F5F5" } Rectangle { y: 10 * av.k; width: parent.width; height: 2 * av.k; color: "#F5F5F5" } }
        Rectangle { visible: !!av.look && !!av.look.helmet; x: 34 * av.k; y: 19 * av.k; width: 24 * av.k; height: 10 * av.k; radius: 5 * av.k
                    color: av.look && av.look.helmet ? av.look.helmet : "#FACC15"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.35) }
        Rectangle { visible: !!av.look && !!av.look.glasses && av.dir !== "north"; x: 38 * av.k; y: 33 * av.k; width: 16 * av.k; height: 3 * av.k; color: "#1C1C1E" }
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 6 * av.k; height: 16 * av.k; radius: height / 2; width: nm.implicitWidth + 20 * av.k
            color: av.me ? "#3F3DC8" : av.online ? "#5B4BDB" : "#55555B"
            Rectangle { x: 5 * av.k; anchors.verticalCenter: parent.verticalCenter; width: 6 * av.k; height: width; radius: width / 2
                color: !av.online ? "#9A9AA0" : av.status === "Ocupado" ? "#FF3B30" : av.status === "Ausente" ? "#FFCC00" : "#4ADE80" }
            Text { id: nm; x: 14 * av.k; anchors.verticalCenter: parent.verticalCenter; text: (av.hand ? "✋ " : "") + av.name; color: "white"; font.family: "Rubik"; font.pixelSize: Math.max(8, Math.round(9 * av.k)) } }
    }

    // ===================== datos del servidor
    property var office: null
    property string myRole: ""
    property string me: ""
    property var members: []
    property var rooms: []
    property bool canCreate: false
    property string loadState: "loading"     // loading · ready · none · error
    property string loadError: ""
    property int seq: 0
    property var pending: ({})
    function rpc(name, params, cb) { var tag = "of" + (++seq); var m = Object.assign({}, pending); m[tag] = cb; pending = m; Finance.call(tag, name, params || {}) }
    Connections {
        target: Finance
        ignoreUnknownSignals: true
        function onCallFinished(tag, ok, result, message) {
            var cb = of.pending[tag]; if (!cb) return
            var m = Object.assign({}, of.pending); delete m[tag]; of.pending = m
            cb(ok, result, message)
        }
    }
    function load() {
        rpc("get_my_work_office_v01", {}, function(ok, r, msg) {
            if (!ok) { loadState = "error"; loadError = msg; return }
            canCreate = r && r.canCreate === true
            if (!r || !r.office) { office = null; loadState = "none"; return }
            office = r.office; myRole = r.myRole || ""; me = String(r.me || ""); members = r.members || []; rooms = r.rooms || []
            var mine = members.filter(function(x) { return x.id === me })[0]
            if (mine && mine.avatar && mine.avatar.base) myLook = mine.avatar
            loadState = "ready"
            openChannel()
        })
    }
    Component.onCompleted: load()
    readonly property bool canManage: myRole === "ADMIN" || myRole === "GERENCIA" || myRole === "COORDINACION"
    readonly property string decoration: office ? (office.decorationAuto ? L.autoDecoration(office.decoration) : office.decoration) : "corp"
    readonly property var names: L.zoneNames[office && office.layout ? office.layout : "abierta"] || L.zoneNames.abierta

    // ===================== yo
    property real myX: 10
    property real myY: 19
    property string myDir: "south"
    property bool myMoving: false
    property int frame: 0
    property string myStatus: "Disponible"
    property var myLook: ({ base: "hombre", helmet: "", vest: false, glasses: false })
    property var route: []
    readonly property var walls: L.blocked()
    readonly property string myZone: L.zoneAt(Math.round(myX), Math.round(myY))
    Timer { interval: 95; repeat: true; running: of.myMoving || of.othersMoving; onTriggered: of.frame = (of.frame + 1) % 6 }
    function walkTo(tx, ty) {
        var p = L.path(walls, myX, myY, tx, ty)
        if (!p.length) { haptic("warning"); return }
        route = p; marker.mx = tx; marker.my = ty; marker.show = true
        broadcastPos(true, tx, ty)
        stepNext()
    }
    function stepNext() {
        if (!route.length) { myMoving = false; marker.show = false; broadcastPos(false); return }
        var n = route[0], r = route.slice(1); route = r
        myDir = n[0] > Math.round(myX) ? "east" : n[0] < Math.round(myX) ? "west" : n[1] > Math.round(myY) ? "south" : "north"
        myMoving = true
        stepAnim.toX = n[0]; stepAnim.toY = n[1]; stepAnim.restart()
    }
    ParallelAnimation {
        id: stepAnim
        property real toX: 0
        property real toY: 0
        NumberAnimation { target: of; property: "myX"; to: stepAnim.toX; duration: 170 }
        NumberAnimation { target: of; property: "myY"; to: stepAnim.toY; duration: 170 }
        onFinished: of.stepNext()
    }

    // ===================== en vivo: presencia (quién) + broadcast «pos» (dónde)
    property var channel: null
    property var others: ({})                 // userId → { x, y, d, m, s, a, n, tx, ty }
    readonly property var onlineIds: {
        var ids = {}; if (channel && channel.members) channel.members.forEach(function(m) { ids[String(m.userId)] = true }); return ids
    }
    readonly property bool othersMoving: Object.keys(others).some(function(k) { return others[k].m })
    function openChannel() {
        if (channel || !office) return
        try { channel = Qt.createQmlObject("import InGe.Mobile 1.0 as Native; Native.SupabaseRealtimeChannel {}", of, "workOffice") }
        catch (e) { console.warn("WORK_OFFICE_REALTIME_UNAVAILABLE", String(e)); toast("La oficina en vivo no está disponible en esta versión.", "error"); return }
        channel.broadcastReceived.connect(onBroadcast)
        channel.stateChanged.connect(function() { if (channel.state === "JOINED") { channel.broadcast("hello", {}); broadcastPos(false) } })
        channel.topic = "work-office:" + office.id
        channel.active = true
    }
    function broadcastPos(moving, tx, ty) {
        if (!channel || channel.state !== "JOINED") return
        channel.broadcast("pos", { u: me, x: myX, y: myY, tx: tx === undefined ? myX : tx, ty: ty === undefined ? myY : ty,
                                   d: myDir, m: !!moving, s: myStatus, a: myLook, n: userName, h: hand })
    }
    function onBroadcast(ev, p) {
        if (ev === "hello") { broadcastPos(myMoving); return }
        if (ev !== "pos" || !p || !p.u || p.u === me) return
        var o = Object.assign({}, others)
        o[p.u] = { x: p.m ? Number(p.tx) : Number(p.x), y: p.m ? Number(p.ty) : Number(p.y), d: p.d || "south", m: !!p.m, s: p.s || "Disponible",
                   a: p.a || {}, n: p.n || "", h: !!p.h }
        others = o
    }
    Timer { interval: 25000; repeat: true; running: of.loadState === "ready"; onTriggered: of.broadcastPos(of.myMoving) }
    onMyStatusChanged: broadcastPos(myMoving)
    onHandChanged: broadcastPos(myMoving)
    readonly property var otherList: Object.keys(others).filter(function(k) { return !!onlineIds[k] }).map(function(k) { return Object.assign({ id: k }, others[k]) })
    readonly property real nearRadius: 2.6        // baldosas (≈ 5 cm en la pantalla con el zoom normal)
    readonly property var near: otherList.filter(function(p) { var dx = p.x - of.myX, dy = p.y - of.myY; return Math.sqrt(dx * dx + dy * dy) <= of.nearRadius })
    function memberName(id) { var m = members.filter(function(x) { return x.id === id })[0]; return m ? m.name : "" }

    // ===================== llamada (LiveKit)
    property string callRoom: ""          // sala pedida («prox:…» / «room:…»)
    property string callState: "OFF"      // OFF · CONNECTING · CONNECTED
    property bool callMic: true
    property bool callCam: false
    property bool callScreen: false
    property bool hand: false
    property var callPeople: []
    property int callTry: 0
    readonly property string wantedRoom: {
        if (loadState !== "ready" || myStatus === "Ocupado") return ""
        if (myZone === "reunion" || myZone === "gerencia") return "room:" + myZone
        if (!near.length) return ""
        var ids = near.map(function(p) { return p.id }).concat([me]).sort()
        return "prox:" + ids[0]
    }
    onWantedRoomChanged: roomSwitch.restart()
    Timer { id: roomSwitch; interval: of.wantedRoom.length ? 700 : 1500; onTriggered: of.applyRoom() }   // al alejarse espera 1.5 s (sin cortes en el borde)
    function applyRoom() {
        var want = wantedRoom
        if (want === callRoom) return
        if (!want.length) { callRoom = ""; Finance.workCallLeave(); return }
        callRoom = want
        var myTry = ++callTry
        rpcToken(want, function(ok, r, msg) {
            if (myTry !== of.callTry || of.callRoom !== want) return
            if (!ok) { of.toast(msg, "error"); return }
            if (mic.status !== Qt.Granted) of.callMic = false
            if (!Finance.workCallConnect(String(r.url), String(r.token), String(r.room), of.callMic)) of.toast("Las llamadas funcionan en el teléfono (Android).", "error")
        })
    }
    function rpcToken(room, cb) { var tag = "ok" + (++seq); var m = Object.assign({}, pending); m[tag] = cb; pending = m; Finance.workCallToken(tag, room) }
    Connections {
        target: Finance
        ignoreUnknownSignals: true
        function onWorkCall(kind, json) {
            var d = {}; try { d = JSON.parse(json) } catch (e) { return }
            if (kind === 0) { of.callState = d.state; of.callMic = !!d.mic; of.callCam = !!d.cam; of.callScreen = !!d.screen; if (d.state === "OFF") of.callPeople = [] }
            else if (kind === 1) of.callPeople = d
            else if (kind === 2) of.toast(({ connect: "No se pudo conectar a la llamada.", mic: "No se pudo usar el micrófono.", camera: "No se pudo encender la cámara.",
                                            screen: "No se pudo compartir la pantalla.", screen_denied: "No se dio permiso para compartir la pantalla.",
                                            nocall: "Acércate a alguien o entra a una sala para usar la cámara o la pantalla." })[d.error] || "Error en la llamada.", "error")
        }
    }
    readonly property bool anyVideo: callCam || callPeople.some(function(p) { return p.cam || p.screen })
    onAnyVideoChanged: Finance.workCallVideoPanel(anyVideo && shown, Math.round((topPad + 66 * u) * Screen.devicePixelRatio))
    onShownChanged: Finance.workCallVideoPanel(anyVideo && shown, Math.round((topPad + 66 * u) * Screen.devicePixelRatio))
    MicrophonePermission { id: mic; onStatusChanged: if (status === Qt.Granted) Finance.workOfficeService(true) }
    CameraPermission { id: camPerm; onStatusChanged: if (status === Qt.Granted) Finance.workCallCamera(true) }
    onLoadStateChanged: if (loadState === "ready") { if (mic.status === Qt.Granted) Finance.workOfficeService(true); else mic.request() }
    Component.onDestruction: { Finance.workCallLeave(); Finance.workOfficeService(false) }
    function toggleMic() {
        if (mic.status !== Qt.Granted) { mic.request(); return }
        callMic = !callMic; Finance.workCallMic(callMic)
    }
    function toggleCam() {
        if (callState !== "CONNECTED") { toast("Acércate a alguien o entra a una sala para usar la cámara."); return }
        if (!callCam && camPerm.status !== Qt.Granted) { camPerm.request(); return }
        Finance.workCallCamera(!callCam)
    }
    function toggleScreen() {
        if (callState !== "CONNECTED") { toast("Acércate a alguien o entra a una sala para compartir tu pantalla."); return }
        Finance.workCallScreen(!callScreen)
    }

    // ===================== mapa
    property real zoom: 1.4
    property bool follow: true
    Rectangle { anchors.fill: parent; color: of.decoration === "playa" ? "#E9D7A5" : of.decoration === "halloween" ? "#2B2338" : of.decoration === "navidad" ? "#E8EEF3" : "#5E9E45" }
    Flickable {
        id: cam
        anchors.fill: parent
        visible: of.loadState === "ready"
        contentWidth: (L.W + 6) * L.T * of.zoom; contentHeight: (L.H + 6) * L.T * of.zoom
        boundsBehavior: Flickable.StopAtBounds
        onMovementStarted: of.follow = false
        readonly property real cx: ((of.myX + 3.5) * L.T) * of.zoom - width / 2
        readonly property real cy: ((of.myY + 3.5) * L.T) * of.zoom - height / 2
        Binding on contentX { when: of.follow && !cam.moving; value: Math.max(0, Math.min(cam.contentWidth - cam.width, cam.cx)) }
        Binding on contentY { when: of.follow && !cam.moving; value: Math.max(0, Math.min(cam.contentHeight - cam.height, cam.cy)) }
        Item {
            id: world
            width: (L.W + 6) * L.T; height: (L.H + 6) * L.T
            scale: of.zoom; transformOrigin: Item.TopLeft
            Behavior on scale { NumberAnimation { duration: of.dur; easing.type: Easing.OutCubic } }
            Item { id: plan; x: 3 * L.T; y: 3 * L.T; width: L.W * L.T; height: L.H * L.T
                Repeater { model: L.H * L.W
                    delegate: Rectangle {
                        required property int index
                        readonly property int gx: index % L.W
                        readonly property int gy: Math.floor(index / L.W)
                        readonly property int v: of.cells[gy][gx]
                        x: gx * L.T; y: gy * L.T; width: L.T; height: L.T
                        color: v === 9 ? "#2B2A3A" : v === 1 ? ((gx + gy) % 2 ? "#9599A6" : "#7F8391") : v === 2 ? "#7D8DB6" : v === 3 ? "#8E6C8F" : v === 4 ? "#5C6273"
                               : (gy % 2 ? "#B98A5E" : "#B08158")
                        Rectangle { visible: v === 0; x: ((gx * 13 + gy * 7) % 3) * 10; width: 1; height: parent.height; color: "#9E7350" }
                        Rectangle { visible: v === 9 && gy === 0 && gx % 4 === 2; x: 4; y: 8; width: L.T - 8; height: 10; color: "#9CD4F5" } } }
                // logo de la oficina en la recepción
                Rectangle { x: 8.5 * L.T; y: 16.2 * L.T; width: 5 * L.T; height: 1.4 * L.T; radius: 4; color: "#1E3A5F"
                    Image { id: logoImg; anchors.verticalCenter: parent.verticalCenter; x: 6; width: 34; height: 34; source: of.office && of.office.logo ? of.office.logo : ""; visible: source != ""; fillMode: Image.PreserveAspectFit }
                    Text { anchors.verticalCenter: parent.verticalCenter; x: logoImg.visible ? 46 : 0; width: parent.width - x; horizontalAlignment: logoImg.visible ? Text.AlignLeft : Text.AlignHCenter
                           text: of.office ? of.office.name : ""; color: "#4ADE80"; font.family: "Rubik"; font.pixelSize: 13; font.bold: true; elide: Text.ElideRight } }
                // nombres de las salas
                Repeater { model: L.zones.filter(function(z) { return z.key !== "trabajo" })
                    delegate: Text { required property var modelData; x: modelData.x * L.T + 4; y: modelData.y * L.T + 2; text: of.names[modelData.key] || ""
                                     color: Qt.rgba(1, 1, 1, 0.85); font.family: "Rubik"; font.pixelSize: 10; style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, 0.4) } }
                Repeater { model: L.furniture
                    delegate: Image { required property var modelData; x: modelData.x * L.T; y: modelData.y * L.T; smooth: false; source: "pixel/obj/" + modelData.s + ".png" } }
                // escritorios: laptops y sillas
                Repeater { model: L.furniture.filter(function(f) { return f.s === "office-desk-white-down" })
                    delegate: Item { required property var modelData; x: modelData.x * L.T; y: modelData.y * L.T
                        Image { x: 34; y: 2; smooth: false; source: "pixel/obj/laptop-computer-white-down.png" }
                        Image { x: 34; y: 42; smooth: false; source: "pixel/obj/aeron-chair-black-up.png" } } }
                // adornos de Halloween (dibujados: no hay sprites)
                Repeater { model: of.decoration === "halloween" ? [[3, 9], [12.5, 15.2], [19, 13.5], [7.5, 21.5]] : []
                    delegate: Rectangle { required property var modelData; x: modelData[0] * L.T; y: modelData[1] * L.T; width: 20; height: 16; radius: 8; color: "#F97316"
                        Rectangle { x: 9; y: -4; width: 3; height: 5; color: "#3F6212" } } }
                Repeater { model: of.decoration === "navidad" ? 18 : 0
                    delegate: Rectangle { required property int index; x: (1 + index * 1.15) * L.T; y: 1.2; width: 5; height: 5; radius: 3; color: ["#DC2626", "#FACC15", "#16A34A"][index % 3] } }
                // destino del toque
                Rectangle { id: marker; property real mx: 0; property real my: 0; property bool show: false
                    visible: show; x: mx * L.T + 6; y: my * L.T + 6; width: 20; height: 20; radius: 10; color: "transparent"; border.width: 2; border.color: "white"
                    SequentialAnimation on scale { running: marker.show; loops: Animation.Infinite; NumberAnimation { to: 1.25; duration: 400 } NumberAnimation { to: 1; duration: 400 } } }
                // zona de voz alrededor mío
                Rectangle { x: (of.myX + 0.5 - of.nearRadius) * L.T; y: (of.myY + 0.5 - of.nearRadius) * L.T; width: of.nearRadius * 2 * L.T; height: width; radius: width / 2
                            color: Qt.rgba(0.29, 0.87, 0.5, of.near.length ? 0.2 : 0.08); border.width: 2; border.color: of.near.length ? "#4ADE80" : Qt.rgba(1, 1, 1, 0.35)
                            Behavior on color { ColorAnimation { duration: of.dur } } }
                // personas
                Repeater { model: of.otherList
                    delegate: Avatar { required property var modelData
                        k: 0.9; look: modelData.a; dir: modelData.d; moving: modelData.m; frame: of.frame; name: modelData.n || of.memberName(modelData.id); status: modelData.s; hand: !!modelData.h
                        x: (modelData.x + 0.5) * L.T - width / 2; y: (modelData.y + 0.5) * L.T - height * 0.72
                        Behavior on x { NumberAnimation { duration: 900; easing.type: Easing.Linear } }
                        Behavior on y { NumberAnimation { duration: 900; easing.type: Easing.Linear } } } }
                Avatar { k: 0.9; me: true; look: of.myLook; dir: of.myDir; moving: of.myMoving; frame: of.frame; name: "Tú"; status: of.myStatus; hand: of.hand
                         x: (of.myX + 0.5) * L.T - width / 2; y: (of.myY + 0.5) * L.T - height * 0.72; z: 2 }
            }
            Repeater { model: L.decor[of.decoration] || []
                delegate: Image { required property var modelData; x: (modelData.x + 3) * L.T; y: (modelData.y + 3) * L.T; smooth: false; source: "pixel/obj/" + modelData.s + ".png" } }
            MouseArea { anchors.fill: parent; z: -1
                onClicked: function(m) { var tx = Math.floor(m.x / L.T) - 3, ty = Math.floor(m.y / L.T) - 3; of.follow = true; of.walkTo(tx, ty) } }
        }
    }
    readonly property var cells: L.grid()

    // ===================== encabezado, cercanía y controles
    Rectangle {
        visible: of.loadState === "ready"
        x: 12 * of.u; y: of.topPad; width: parent.width - 24 * of.u; height: 58 * of.u; radius: 29 * of.u; color: Qt.rgba(0.11, 0.11, 0.12, 0.88)
        Rectangle { id: hav; x: 8 * of.u; anchors.verticalCenter: parent.verticalCenter; width: 42 * of.u; height: width; radius: width / 2; color: "#3F3DC8"; clip: true
            Text { anchors.centerIn: parent; visible: hph.status !== Image.Ready; text: of.userInitials || "Tú"; color: "white"; font.family: "Rubik"; font.pixelSize: Math.round(14 * of.u) }
            Image { id: hph; anchors.fill: parent; source: of.avatarSource; fillMode: Image.PreserveAspectCrop; asynchronous: true; visible: status === Image.Ready } }
        Column { x: 58 * of.u; width: parent.width - 170 * of.u; anchors.verticalCenter: parent.verticalCenter
            Txt { text: of.greeting + (of.userName.length ? ", " + of.userName.split(" ")[0] : ""); s: 14; w: true; elide: Text.ElideRight; wrapMode: Text.NoWrap; width: parent.width }
            Txt { width: parent.width; s: 11; w: true; m: true; elide: Text.ElideRight; wrapMode: Text.NoWrap
                  text: of.callState === "CONNECTED" ? "🔊 En llamada" + (of.callPeople.length ? " con " + of.callPeople.map(function(p) { return (p.speaking ? "🗣 " : "") + String(p.name).split(" ")[0] }).join(", ") : " · esperando")
                        : of.callState === "CONNECTING" ? "Conectando la voz…"
                        : of.near.length ? "Cerca: " + of.near.map(function(p) { return (p.n || of.memberName(p.id)).split(" ")[0] }).join(", ")
                                       : (of.names[of.myZone] || "") + " · " + (Object.keys(of.onlineIds).length || 1) + " conectados" } }
        Rectangle { anchors.right: parent.right; anchors.rightMargin: 8 * of.u; anchors.verticalCenter: parent.verticalCenter; height: 34 * of.u; radius: height / 2; width: 92 * of.u
            color: of.myStatus === "Disponible" ? "#16A34A" : of.myStatus === "Ocupado" ? "#DC2626" : "#CA8A04"
            Txt { anchors.centerIn: parent; text: of.myStatus; s: 12; w: true }
            MouseArea { anchors.fill: parent; onClicked: of.myStatus = of.myStatus === "Disponible" ? "Ocupado" : of.myStatus === "Ocupado" ? "Ausente" : "Disponible" } }
    }
    Column {
        visible: of.loadState === "ready"
        anchors.right: parent.right; anchors.rightMargin: 12 * of.u; anchors.verticalCenter: parent.verticalCenter; spacing: 8 * of.u
        RoundBtn { n: "plus"; onTapped: of.zoom = Math.min(2.6, of.zoom + 0.3) }
        RoundBtn { n: "minus"; onTapped: of.zoom = Math.max(0.5, of.zoom - 0.3) }
        RoundBtn { n: "location_fill"; on: of.follow; onTapped: of.follow = true }
        RoundBtn { n: "person_2_fill"; on: people.open; onTapped: people.open = !people.open }
        RoundBtn { n: "person_crop_circle_fill"; on: avatarSheet.open; onTapped: { avatarSheet.draft = Object.assign({}, of.myLook); avatarSheet.open = true } }
        RoundBtn { visible: of.canManage; n: "paintbrush_fill"; on: decoSheet.open; onTapped: decoSheet.open = !decoSheet.open }
    }
    Rectangle {
        visible: of.loadState === "ready"
        x: 12 * of.u; width: parent.width - 24 * of.u; height: 70 * of.u; radius: 26 * of.u; color: Qt.rgba(0.11, 0.11, 0.12, 0.9)
        y: parent.height - of.bottomReserve - height - 6 * of.u
        Row { anchors.centerIn: parent; spacing: 12 * of.u
            RoundBtn { width: 50 * of.u; n: of.callMic ? "mic_fill" : "mic_slash_fill"; on: of.callMic && mic.status === Qt.Granted; onTapped: of.toggleMic() }
            RoundBtn { width: 50 * of.u; n: "videocam_fill"; on: of.callCam; onTapped: of.toggleCam() }
            RoundBtn { width: 50 * of.u; n: "rectangle_on_rectangle"; on: of.callScreen; onTapped: of.toggleScreen() }
            RoundBtn { width: 50 * of.u; n: "hand_raised_fill"; on: of.hand; onTapped: of.hand = !of.hand } }
    }

    // ===================== personas y roles
    Rectangle {
        id: people
        property bool open: false
        visible: y < of.height
        x: 0; width: parent.width; height: Math.min(parent.height * 0.62, 520 * of.u); radius: 26 * of.u; color: "white"
        y: open ? parent.height - height : parent.height + 10
        Behavior on y { NumberAnimation { duration: of.dur * 1.3; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent }
        Txt { x: 18 * of.u; y: 18 * of.u; text: "Personas"; s: 20 }
        Txt { x: 18 * of.u; y: 46 * of.u; text: Object.keys(of.onlineIds).length + " conectados · " + of.members.length + " en la oficina"; s: 12; m: true }
        RoundBtn { anchors.right: parent.right; anchors.rightMargin: 14 * of.u; y: 14 * of.u; n: "xmark"; onTapped: people.open = false }
        ListView {
            x: 12 * of.u; y: 76 * of.u; width: parent.width - 24 * of.u; height: parent.height - y - 12 * of.u; clip: true; spacing: 6 * of.u
            model: of.members.slice().sort(function(a, b) { return (of.onlineIds[b.id] ? 1 : 0) - (of.onlineIds[a.id] ? 1 : 0) })
            delegate: Rectangle {
                required property var modelData
                readonly property bool online: !!of.onlineIds[modelData.id] || modelData.id === of.me
                width: ListView.view.width; height: 60 * of.u; radius: 16 * of.u; color: "#F6F6F8"; opacity: online ? 1 : 0.6
                Rectangle { x: 10 * of.u; anchors.verticalCenter: parent.verticalCenter; width: 40 * of.u; height: width; radius: width / 2; color: "#5B4BDB"; clip: true
                    Text { anchors.centerIn: parent; text: String(parent.parent.modelData.name || "?").split(" ").map(function(w) { return w.charAt(0) }).slice(0, 2).join("").toUpperCase()
                           color: "white"; font.family: "Rubik"; font.pixelSize: Math.round(13 * of.u) }
                    Image { anchors.fill: parent; source: parent.parent.modelData.photo || ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; visible: status === Image.Ready }
                    Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: 12 * of.u; height: width; radius: width / 2; border.width: 2; border.color: "white"
                                color: parent.parent.online ? "#34C759" : "#8E8E93" } }
                Column { x: 60 * of.u; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 170 * of.u
                    Txt { width: parent.width; text: parent.parent.modelData.id === of.me ? "Tú" : parent.parent.modelData.name; s: 14; elide: Text.ElideRight; wrapMode: Text.NoWrap }
                    Txt { width: parent.width; s: 11; m: true; elide: Text.ElideRight; wrapMode: Text.NoWrap
                          text: parent.parent.online ? ((of.others[parent.parent.modelData.id] || {}).s || "Disponible") : "Desconectado" } }
                Rectangle { anchors.right: parent.right; anchors.rightMargin: 10 * of.u; anchors.verticalCenter: parent.verticalCenter; height: 26 * of.u; radius: height / 2
                    width: rl.implicitWidth + 18 * of.u; color: ({ ADMIN: "#E0E7FF", GERENCIA: "#FBE6F0", COORDINACION: "#EDE7FB", INVITADO: "#FFF4E5" })[parent.modelData.role] || "#E5F3EA"
                    Txt { id: rl; anchors.centerIn: parent; s: 11; wrapMode: Text.NoWrap
                          text: ({ ADMIN: "Admin", GERENCIA: "Gerencia", COORDINACION: "Coordinación", EQUIPO: "Equipo", INVITADO: "Invitado" })[parent.parent.modelData.role] || parent.parent.modelData.role }
                    MouseArea { anchors.fill: parent; enabled: of.canManage && parent.parent.modelData.id !== of.me
                        onClicked: { var order = ["EQUIPO", "COORDINACION", "GERENCIA", "INVITADO"], cur = parent.parent.modelData.role
                            var next = order[(order.indexOf(cur) + 1) % order.length], who = parent.parent.modelData
                            of.rpc("set_work_member_role_v01", { p_office: of.office.id, p_user: who.id, p_role: next }, function(ok, r, msg) { if (!ok) of.toast(msg, "error"); of.load() }) } } }
            }
        }
    }

    // ===================== avatar
    Rectangle {
        id: avatarSheet
        property bool open: false
        property var draft: ({})
        visible: y < of.height
        width: parent.width; height: 470 * of.u; radius: 26 * of.u; color: "white"
        y: open ? parent.height - height : parent.height + 10
        Behavior on y { NumberAnimation { duration: of.dur * 1.3; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent }
        function set(k, v) { var d = Object.assign({}, draft); d[k] = v; draft = d }
        Txt { x: 18 * of.u; y: 18 * of.u; text: "Tu avatar"; s: 20 }
        RoundBtn { anchors.right: parent.right; anchors.rightMargin: 14 * of.u; y: 14 * of.u; n: "xmark"; onTapped: avatarSheet.open = false }
        Rectangle { x: 18 * of.u; y: 60 * of.u; width: parent.width - 36 * of.u; height: 150 * of.u; radius: 20 * of.u; color: "#B98A5E"
            Row { anchors.centerIn: parent; spacing: 4 * of.u
                Repeater { model: ["west", "south", "east", "north"]
                    delegate: Avatar { required property string modelData; k: 1.3 * of.u; look: avatarSheet.draft; dir: modelData; moving: true; frame: of.frame; name: "" } } } }
        Timer { interval: 110; repeat: true; running: avatarSheet.open; onTriggered: of.frame = (of.frame + 1) % 6 }
        Column { x: 18 * of.u; y: 222 * of.u; width: parent.width - 36 * of.u; spacing: 10 * of.u
            Row { spacing: 8 * of.u
                Pill { t: "Hombre"; on: avatarSheet.draft.base !== "mujer"; onTapped: avatarSheet.set("base", "hombre") }
                Pill { t: "Mujer"; on: avatarSheet.draft.base === "mujer"; onTapped: avatarSheet.set("base", "mujer") } }
            Txt { text: "Casco de obra"; s: 12; m: true }
            Row { spacing: 10 * of.u
                Repeater { model: ["", "#FACC15", "#FFFFFF", "#F97316", "#3B82F6", "#16A34A"]
                    delegate: Rectangle { required property string modelData; width: 38 * of.u; height: width; radius: width / 2; color: modelData === "" ? "#ECECF0" : modelData
                        border.width: (avatarSheet.draft.helmet || "") === modelData ? 3 : 1; border.color: (avatarSheet.draft.helmet || "") === modelData ? of.green : "#D1D1D6"
                        Txt { visible: modelData === ""; anchors.centerIn: parent; text: "—"; s: 14 }
                        MouseArea { anchors.fill: parent; onClicked: avatarSheet.set("helmet", parent.modelData) } } } }
            Row { spacing: 8 * of.u
                Pill { t: "Chaleco reflectivo"; on: !!avatarSheet.draft.vest; onTapped: avatarSheet.set("vest", !avatarSheet.draft.vest) }
                Pill { t: "Lentes"; on: !!avatarSheet.draft.glasses; onTapped: avatarSheet.set("glasses", !avatarSheet.draft.glasses) } }
            Rectangle { width: parent.width; height: 50 * of.u; radius: 25 * of.u; color: "#1C1C1E"
                Txt { anchors.centerIn: parent; text: "Guardar avatar"; s: 15; w: true }
                MouseArea { anchors.fill: parent
                    onClicked: { of.myLook = avatarSheet.draft; avatarSheet.open = false; of.broadcastPos(of.myMoving)
                        of.rpc("save_my_work_avatar_v01", { p_avatar: of.myLook }, function(ok, r, msg) { if (!ok) of.toast(msg, "error") }) } } } }
    }

    // ===================== decoración (gerencia / coordinación)
    Rectangle {
        id: decoSheet
        property bool open: false
        visible: y < of.height
        width: parent.width; height: 300 * of.u; radius: 26 * of.u; color: "white"
        y: open ? parent.height - height : parent.height + 10
        Behavior on y { NumberAnimation { duration: of.dur * 1.3; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent }
        function save(patch) { of.rpc("update_work_office_v01", { p_office: of.office.id, p_patch: patch }, function(ok, r, msg) { if (!ok) of.toast(msg, "error"); of.load() }) }
        Txt { x: 18 * of.u; y: 18 * of.u; text: "Decoración de la oficina"; s: 20 }
        RoundBtn { anchors.right: parent.right; anchors.rightMargin: 14 * of.u; y: 14 * of.u; n: "xmark"; onTapped: decoSheet.open = false }
        Flow { x: 18 * of.u; y: 64 * of.u; width: parent.width - 36 * of.u; spacing: 8 * of.u
            Repeater { model: [["corp", "Corporativa"], ["navidad", "Navidad"], ["halloween", "Halloween"], ["playa", "Verano · playa"]]
                delegate: Pill { required property var modelData; t: modelData[1]; on: of.office && of.office.decoration === modelData[0]; onTapped: decoSheet.save({ decoration: modelData[0], decorationAuto: false }) } } }
        Pill { x: 18 * of.u; y: 150 * of.u; t: of.office && of.office.decorationAuto ? "✓ Cambio automático por fecha" : "Cambio automático por fecha"; on: of.office && of.office.decorationAuto
               onTapped: decoSheet.save({ decorationAuto: !(of.office && of.office.decorationAuto) }) }
        Txt { x: 18 * of.u; y: 196 * of.u; width: parent.width - 36 * of.u; s: 11; m: true; text: "Automático: Navidad en diciembre, Halloween del 15 al 31 de octubre y verano de enero a marzo." }
    }

    // ===================== crear la oficina (primera vez, gerencia)
    property int step: 1
    property string newName: "INGEMA Consultores"
    property string newLayout: "abierta"
    property string newDeco: "corp"
    property bool newAuto: true
    property string newLogo: ""
    property bool creating: false
    FileDialog { id: logoPicker; title: "Logo de la empresa"; nameFilters: ["Imágenes (*.png *.jpg *.jpeg *.webp)"]
                 onAccepted: { of.newLogo = Finance.imageToDataUrl(String(selectedFile), 256); if (!of.newLogo.length) of.toast("No se pudo leer esa imagen.", "error") } }
    Rectangle {
        anchors.fill: parent; color: "#F6F6F8"; visible: of.loadState !== "ready"
        Txt { visible: of.loadState === "loading"; anchors.centerIn: parent; text: "Entrando a la oficina…"; s: 15; m: true }
        Column { visible: of.loadState === "error"; anchors.centerIn: parent; width: parent.width - 60 * of.u; spacing: 12 * of.u
            Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: of.loadError; s: 14 }
            Pill { anchors.horizontalCenter: parent.horizontalCenter; t: "Reintentar"; on: true; onTapped: { of.loadState = "loading"; of.load() } } }
        Txt { visible: of.loadState === "none" && !of.canCreate; anchors.centerIn: parent; width: parent.width - 60 * of.u; horizontalAlignment: Text.AlignHCenter; s: 15; m: true
              text: "Gerencia aún no crea la oficina. Cuando la cree, entrarás aquí con tu equipo." }
        Item { visible: of.loadState === "none" && of.canCreate; anchors.fill: parent
            Txt { x: 20 * of.u; y: of.topPad + 8 * of.u; text: "Crea tu oficina"; s: 26 }
            Txt { x: 20 * of.u; y: of.topPad + 44 * of.u; text: "Paso " + of.step + " de 2 · se hace una sola vez"; s: 12; m: true }
            Column { visible: of.step === 1; x: 18 * of.u; y: of.topPad + 80 * of.u; width: parent.width - 36 * of.u; spacing: 12 * of.u
                Rectangle { width: parent.width; height: 60 * of.u; radius: 16 * of.u; color: "white"
                    Txt { x: 14 * of.u; y: 9 * of.u; text: "Nombre de la oficina"; s: 10; m: true }
                    TextInput { x: 14 * of.u; y: 27 * of.u; width: parent.width - 28 * of.u; text: of.newName; font.family: "Rubik"; font.pixelSize: Math.round(17 * of.u); maximumLength: 80
                                onTextChanged: of.newName = text } }
                Rectangle { width: parent.width; height: 96 * of.u; radius: 16 * of.u; color: "white"
                    Rectangle { x: 14 * of.u; y: 14 * of.u; width: 68 * of.u; height: width; radius: 16 * of.u; color: "#ECECF0"; clip: true
                        Image { anchors.fill: parent; anchors.margins: 6; source: of.newLogo; fillMode: Image.PreserveAspectFit }
                        Txt { visible: !of.newLogo.length; anchors.centerIn: parent; text: "Logo"; s: 12; m: true } }
                    Column { x: 96 * of.u; anchors.verticalCenter: parent.verticalCenter; spacing: 6 * of.u
                        Txt { text: "Logo de la empresa"; s: 15 } Txt { text: "Sale en la recepción de la oficina"; s: 11; m: true }
                        Pill { t: of.newLogo.length ? "Cambiar logo" : "Elegir logo"; onTapped: logoPicker.open() } } }
                Txt { text: "Tipo de oficina"; s: 13; m: true }
                Repeater { model: [["abierta", "Abierta", "Escritorios juntos, cocina, sala y gerencia"], ["equipos", "Por equipos", "Gabinete y Campo separados"], ["mixta", "Mixta", "Oficina + base de campo"]]
                    delegate: Rectangle { required property var modelData; width: parent.width; height: 62 * of.u; radius: 16 * of.u; color: "white"
                        border.width: of.newLayout === modelData[0] ? 2 : 0; border.color: of.green
                        Column { x: 16 * of.u; anchors.verticalCenter: parent.verticalCenter; Txt { text: modelData[1]; s: 15 } Txt { text: modelData[2]; s: 11; m: true } }
                        MouseArea { anchors.fill: parent; onClicked: of.newLayout = parent.modelData[0] } } } }
            Column { visible: of.step === 2; x: 18 * of.u; y: of.topPad + 80 * of.u; width: parent.width - 36 * of.u; spacing: 12 * of.u
                Txt { text: "Decoración"; s: 13; m: true }
                Flow { width: parent.width; spacing: 8 * of.u
                    Repeater { model: [["corp", "Corporativa"], ["navidad", "Navidad"], ["halloween", "Halloween"], ["playa", "Verano · playa"]]
                        delegate: Pill { required property var modelData; t: modelData[1]; on: of.newDeco === modelData[0]; onTapped: of.newDeco = modelData[0] } } }
                Pill { t: of.newAuto ? "✓ Cambio automático por fecha" : "Cambio automático por fecha"; on: of.newAuto; onTapped: of.newAuto = !of.newAuto }
                Txt { width: parent.width; s: 12; m: true; text: "Tu equipo entra solo con su cuenta de InGe+. Desde «Personas» puedes darles rol de Coordinación, Gerencia o Invitado." } }
            Row { x: 18 * of.u; y: parent.height - 76 * of.u - of.bottomReserve; spacing: 10 * of.u
                Rectangle { visible: of.step === 2; width: 110 * of.u; height: 52 * of.u; radius: 26 * of.u; color: "#ECECF0"
                    Txt { anchors.centerIn: parent; text: "Atrás"; s: 15 } MouseArea { anchors.fill: parent; onClicked: of.step = 1 } }
                Rectangle { width: of.width - 36 * of.u - (of.step === 2 ? 120 * of.u : 0); height: 52 * of.u; radius: 26 * of.u; color: "#1C1C1E"; opacity: of.creating ? 0.5 : 1
                    Txt { anchors.centerIn: parent; text: of.step === 1 ? "Siguiente: decoración" : of.creating ? "Creando…" : "Crear la oficina"; s: 15; w: true }
                    MouseArea { anchors.fill: parent; enabled: !of.creating && of.newName.trim().length >= 2
                        onClicked: {
                            if (of.step === 1) { of.step = 2; return }
                            of.creating = true
                            of.rpc("create_work_office_v01", { p_name: of.newName.trim(), p_layout: of.newLayout, p_decoration: of.newDeco, p_decoration_auto: of.newAuto, p_logo: of.newLogo },
                                   function(ok, r, msg) { of.creating = false; if (!ok) { of.toast(msg, "error"); return } of.haptic("success"); of.load() })
                        } } } }
        }
    }
}
