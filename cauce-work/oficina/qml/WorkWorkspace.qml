import QtQuick
import QtCore
import InGe 1.0
import InGe.CoreFlow 3.0 as Motion
import "../finanzas" as Fin

// Cauce Work (diseño aprobado 27/11/2026: AppRendicionesDemo/docs/cauce_work/PREVIEW_INTERFAZ_CAUCE_WORK.png).
// Oficina virtual del equipo: Oficina (salas y presencia), Tablero (notas por proyecto), Chat y Avisos de
// gerencia. Rendiciones es la pestaña «home» (RendsHomePage). Los Avisos son REALES (list_my_company_notices_v01
// + ack_company_notice_v01); Oficina, Tablero y Chat guardan en el teléfono hasta tener su servidor (marcado
// sin datos de ejemplo: la presencia y el chat compartido llegan con su servidor).
Item {
    id: wk
    property var app
    readonly property var ui: app ? app.ui : null
    readonly property real u: ui ? ui.u : 1
    property string tab: "office"
    property real bottomReserve: 105
    property real kbLift: 0
    signal openTab(string t)
    // API que usa RendsHomeLayer (antes FinanceWorkspace)
    property bool quickOpen: false
    readonly property bool editorOpen: Qt.inputMethod.visible && (chatInput.activeFocus || noteEdit.activeFocus)
    readonly property string haikuLabel: "Oficina"
    function handleBack() { if (editing >= 0) { editing = -1; return true } return false }
    function closeAllSystems() { editing = -1 }
    readonly property real topPad: (ui ? ui.topInset : 36 * u) + 8 * u
    readonly property real side: 18 * u
    readonly property int dur: ui && ui.reducedMotion ? 0 : Motion.InGeCoreFlow.normalDuration
    readonly property color green: "#15803D"
    readonly property color lime: "#4ADE80"
    readonly property var authObj: (typeof auth !== "undefined" && auth) ? auth : null
    readonly property string userName: {
        if (!authObj) return ""
        var n = String(authObj.fullName || "").trim()
        if (!n.length) n = (String(authObj.nombre || "") + " " + String(authObj.apellido || "")).trim()
        return n.replace(/\b([a-záéíóúñ])/g, function(m) { return m.toUpperCase() })   // solo visual
    }
    readonly property string userInitials: { var w = userName.split(/\s+/).filter(function(x) { return x.length }); return w.length ? (w[0][0] + (w.length > 1 ? w[1][0] : "")).toUpperCase() : "Tú" }
    readonly property string avatarSource: authObj ? String(authObj.avatarUrl || "") : ""
    property int peruHour: (new Date().getUTCHours() + 19) % 24
    Timer { interval: 600000; repeat: true; running: wk.visible; onTriggered: wk.peruHour = (new Date().getUTCHours() + 19) % 24 }
    readonly property string greeting: peruHour >= 5 && peruHour < 12 ? "Buenos días" : peruHour >= 12 && peruHour < 19 ? "Buenas tardes" : "Buenas noches"
    function haptic(k) { if (app && app.haptic) app.haptic(k) }
    function toast(t) { if (app && app.toast) app.toast(t, "info") }

    Fin.FinancePane { id: th; ui: wk.ui; visible: false; width: 0; height: 0 }
    FontLoader { id: f7; source: "../fonts/Framework7Icons-Regular.ttf" }
    Settings { id: store; category: "caucework"
        property string notesJson: ""
        property string chatJson: ""
        property string myRoom: "Gabinete" }

    component Glyph: Text { property string n: ""; property real s: 18; text: n; font.family: f7.name; font.pixelSize: Math.round(s * wk.u); color: th.ink }
    component Txt: Text { property real s: 14; property bool m: false; font.family: "Rubik"; font.pixelSize: Math.round(s * wk.u); color: m ? th.muted : th.ink; wrapMode: Text.WordWrap }
    component Av: Rectangle {
        property string t: ""; property color c: "#5B7DB1"; property bool on: true; property real sz: 36
        width: sz * wk.u; height: width; radius: width / 2; color: c; border.width: 2; border.color: th.card
        Text { anchors.centerIn: parent; text: parent.t; color: "white"; font.family: "Rubik"; font.pixelSize: Math.round(parent.width * 0.36) }
        Rectangle { visible: parent.on; width: parent.width * 0.3; height: width; radius: width / 2; color: "#34C759"; border.width: 2; border.color: th.card
                    anchors.right: parent.right; anchors.bottom: parent.bottom }
    }
    component Page: Item {
        id: pg
        property string key: ""
        readonly property bool shown: wk.tab === key
        property real enter: 0
        anchors.fill: parent
        visible: opacity > 0.01; opacity: shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: wk.dur } }
        onShownChanged: if (shown) { enter = 0; anim.restart() }
        NumberAnimation { id: anim; target: pg; property: "enter"; from: 0; to: 1; duration: Motion.InGeCoreFlow.pageInDuration; easing.type: Easing.OutCubic }
    }
    component Pill: Rectangle {
        property string t: ""; property bool on: false; signal tapped()
        height: 30 * wk.u; radius: height / 2; width: pt.implicitWidth + 22 * wk.u; color: on ? wk.green : th.chip
        Behavior on color { ColorAnimation { duration: wk.dur } }
        Txt { id: pt; anchors.centerIn: parent; text: parent.t; s: 12; color: parent.on ? "white" : th.ink; wrapMode: Text.NoWrap }
        MouseArea { anchors.fill: parent; onClicked: { wk.haptic("selection"); parent.tapped() } }
    }
    Rectangle { anchors.fill: parent; color: th.bg }

    // ===================== OFICINA (tipo Gather, pixel art) — WorkOffice.qml
    Page {
        key: "office"
        WorkOffice { anchors.fill: parent; app: wk.app; u: wk.u; topPad: wk.topPad; bottomReserve: wk.bottomReserve
                     greeting: wk.greeting; userName: wk.userName; userInitials: wk.userInitials; avatarSource: wk.avatarSource; shown: wk.tab === "office" }
    }

    // ===================== TABLERO (tipo Miro) — notas guardadas en el teléfono
    readonly property var noteColors: ["#FEF08A", "#BBF7D0", "#FBCFE8", "#BFDBFE", "#FED7AA"]
    property var notes: []
    property int editing: -1
    Component.onCompleted: {
        try { notes = JSON.parse(store.notesJson || "[]") } catch (e) { notes = [] }
        try { chat = JSON.parse(store.chatJson || "[]") } catch (e2) { chat = [] }
        loadNotices()
    }
    function saveNotes() { store.notesJson = JSON.stringify(notes) }
    function addNote() { var n = notes.slice(); n.push({ x: 0.3 + Math.random() * 0.2, y: 0.3 + Math.random() * 0.2, c: n.length % 5, t: "", r: Math.round(Math.random() * 6 - 3) })
        notes = n; editing = n.length - 1; saveNotes(); haptic("light"); noteEdit.text = ""; noteEdit.forceActiveFocus() }
    function setNote(i, patch) { var n = notes.slice(); n[i] = Object.assign({}, n[i], patch); notes = n; saveNotes() }
    function removeNote(i) { var n = notes.slice(); n.splice(i, 1); notes = n; editing = -1; saveNotes(); haptic("light") }
    Page {
        key: "board"
        Item { x: wk.side; y: wk.topPad; width: wk.width - 2 * wk.side; height: 44 * wk.u
            Column { Txt { text: "Tablero · Chivay"; s: 20 } Txt { text: wk.notes.length + " notas · toca para editar, arrastra para mover"; s: 11; m: true } }
            Rectangle { anchors.right: parent.right; width: 40 * wk.u; height: width; radius: width / 2; color: wk.green
                Glyph { anchors.centerIn: parent; n: "plus"; s: 18; color: "white" }
                MouseArea { anchors.fill: parent; onClicked: wk.addNote() } } }
        Rectangle {
            id: board
            y: wk.topPad + 56 * wk.u; width: wk.width; height: wk.height - y - wk.bottomReserve; color: th.dark ? "#141412" : "#FBFAF7"; clip: true
            Canvas { anchors.fill: parent; onPaint: { var c = getContext("2d"); c.fillStyle = th.dark ? "#2C2C2A" : "#E5E2DA"
                for (var x = 10; x < width; x += 22) for (var y = 10; y < height; y += 22) c.fillRect(x, y, 2, 2) } }
            MouseArea { anchors.fill: parent; onClicked: { wk.editing = -1; Qt.inputMethod.hide() } }
            Repeater { model: wk.notes
                delegate: Rectangle {
                    id: note
                    required property var modelData
                    required property int index
                    width: 132 * wk.u; height: 104 * wk.u; color: wk.noteColors[modelData.c % 5]; rotation: noteMouse.drag.active ? 0 : modelData.r
                    x: modelData.x * (board.width - width); y: modelData.y * (board.height - height)
                    scale: noteMouse.drag.active ? 1.06 : (wk.editing === index ? 1.04 : 1)
                    z: noteMouse.drag.active || wk.editing === index ? 5 : 1
                    Behavior on scale { NumberAnimation { duration: Motion.InGeCoreFlow.fastDuration; easing.type: Easing.OutBack } }
                    Behavior on rotation { NumberAnimation { duration: wk.dur } }
                    Text { x: 10 * wk.u; y: 10 * wk.u; width: parent.width - 20 * wk.u; height: parent.height - 20 * wk.u; visible: wk.editing !== index
                           text: modelData.t.length ? modelData.t : "Nota nueva"; wrapMode: Text.WordWrap; elide: Text.ElideRight
                           font.family: "Rubik"; font.pixelSize: Math.round(13 * wk.u); color: modelData.t.length ? "#1C1C1E" : "#8E8E93" }
                    MouseArea { id: noteMouse; anchors.fill: parent
                        drag.target: note; drag.minimumX: 0; drag.minimumY: 0; drag.maximumX: board.width - note.width; drag.maximumY: board.height - note.height
                        onClicked: { wk.editing = note.index; noteEdit.text = note.modelData.t; noteEdit.forceActiveFocus() }
                        onReleased: if (noteMouse.drag.active || note.x !== note.modelData.x * (board.width - note.width))
                            wk.setNote(note.index, { x: note.x / Math.max(1, board.width - note.width), y: note.y / Math.max(1, board.height - note.height) }) }
                } }
        }
        // barra de edición de la nota
        Rectangle {
            visible: wk.editing >= 0; x: wk.side; width: wk.width - 2 * wk.side; height: 104 * wk.u; radius: 20 * wk.u; color: th.card
            y: wk.height - height - 10 * wk.u - (wk.kbLift > 0 ? wk.kbLift : wk.bottomReserve)
            border.width: 1; border.color: th.chip
            TextInput { id: noteEdit; x: 14 * wk.u; y: 12 * wk.u; width: parent.width - 28 * wk.u; font.family: "Rubik"; font.pixelSize: Math.round(15 * wk.u); color: th.ink
                        maximumLength: 120; onTextChanged: if (wk.editing >= 0 && activeFocus) wk.setNote(wk.editing, { t: text })
                        Txt { visible: !noteEdit.text.length; text: "Escribe la nota…"; s: 15; m: true } }
            Row { x: 12 * wk.u; y: 54 * wk.u; spacing: 8 * wk.u
                Repeater { model: 5
                    delegate: Rectangle { required property int index; width: 34 * wk.u; height: width; radius: width / 2; color: wk.noteColors[index]
                        border.width: wk.editing >= 0 && wk.notes[wk.editing] && wk.notes[wk.editing].c === index ? 3 : 0; border.color: wk.green
                        MouseArea { anchors.fill: parent; onClicked: wk.setNote(wk.editing, { c: index }) } } }
                Rectangle { width: 74 * wk.u; height: 34 * wk.u; radius: height / 2; color: th.dark ? "#3A1F1F" : "#FBE6E3"
                    Txt { anchors.centerIn: parent; text: "Borrar"; s: 12; color: "#D93025" }
                    MouseArea { anchors.fill: parent; onClicked: wk.removeNote(wk.editing) } } }
        }
    }

    // ===================== CHAT por proyecto — mensajes del equipo (ejemplo) + los tuyos guardados
    property var chat: []
    readonly property var seedChat: []
    readonly property var seedChatSample: [
        { who: "Fernando", av: "FQ", c: "#C2410C", t: "Ya estamos en C-04, hay neblina." },
        { who: "Juan", av: "JR", c: "#0E7490", t: "Subo las fotos al tablero." },
        { who: "Gerencia", av: "PR", c: "#5B7DB1", t: "Compras pausadas hasta revisar campo. Cualquier gasto, pídanlo aquí." } ]
    function send() {
        var t = chatInput.text.trim(); if (!t.length) return
        var c = chat.slice(); c.push({ who: "Tú", av: "Tú", c: "#3F3DC8", t: t, mine: true }); chat = c.slice(-60)
        store.chatJson = JSON.stringify(chat); chatInput.text = ""; haptic("light"); chatList.positionViewAtEnd()
    }
    Page {
        key: "chat"
        Item { x: wk.side; y: wk.topPad; width: wk.width - 2 * wk.side; height: 44 * wk.u
            Column { Txt { text: "# chivay-campo"; s: 20 } Txt { text: "Mensajes guardados en este teléfono"; s: 11; m: true } } }
        ListView {
            id: chatList
            x: wk.side; y: wk.topPad + 60 * wk.u; width: wk.width - 2 * wk.side; height: chatBar.y - y - 10 * wk.u
            clip: true; spacing: 10 * wk.u
            model: wk.seedChat.concat(wk.chat)
            add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: wk.dur } }
            delegate: Item {
                required property var modelData
                width: chatList.width; height: bub.height
                Av { visible: !modelData.mine; t: modelData.av; c: modelData.c; sz: 34 }
                Rectangle { id: bub; x: modelData.mine ? parent.width - width : 44 * wk.u; width: Math.min(bt.implicitWidth + 24 * wk.u, parent.width * 0.78); height: bt.height + 34 * wk.u
                    radius: 16 * wk.u; color: modelData.mine ? wk.green : th.card
                    Txt { x: 12 * wk.u; y: 8 * wk.u; text: modelData.who; s: 11; color: modelData.mine ? Qt.rgba(1, 1, 1, 0.75) : th.muted }
                    Txt { id: bt; x: 12 * wk.u; y: 24 * wk.u; width: Math.min(implicitWidth, chatList.width * 0.78 - 24 * wk.u); text: modelData.t; s: 13; color: modelData.mine ? "white" : th.ink } } }
        }
        Rectangle {
            id: chatBar
            x: wk.side; width: wk.width - 2 * wk.side; height: 50 * wk.u; radius: height / 2; color: th.card; border.width: 1; border.color: th.chip
            y: wk.height - wk.bottomReserve - height - 6 * wk.u
            TextInput { id: chatInput; x: 18 * wk.u; width: parent.width - 70 * wk.u; anchors.verticalCenter: parent.verticalCenter
                        font.family: "Rubik"; font.pixelSize: Math.round(14 * wk.u); color: th.ink; clip: true; onAccepted: wk.send()
                        Txt { visible: !chatInput.text.length; text: "Escribe al equipo…"; s: 14; m: true } }
            Rectangle { anchors.right: parent.right; anchors.rightMargin: 6 * wk.u; anchors.verticalCenter: parent.verticalCenter; width: 38 * wk.u; height: width; radius: width / 2; color: wk.green
                Glyph { anchors.centerIn: parent; n: "arrow_up"; s: 16; color: "white" }
                MouseArea { anchors.fill: parent; onClicked: wk.send() } }
        }
    }

    // ===================== AVISOS de gerencia (REALES desde Cauce)
    property var notices: []
    property bool noticesLoading: false
    property string noticesError: ""
    property int seq: 0
    property var pending: ({})
    function rpc(name, params, cb) { var tag = "wk" + (++seq); var m = Object.assign({}, pending); m[tag] = cb; pending = m; Finance.call(tag, name, params || {}) }
    Connections {
        target: Finance
        ignoreUnknownSignals: true
        function onCallFinished(tag, ok, result, message) {
            var cb = wk.pending[tag]; if (!cb) return
            var m = Object.assign({}, wk.pending); delete m[tag]; wk.pending = m
            cb(ok, result, message)
        }
    }
    function loadNotices() {
        noticesLoading = true; noticesError = ""
        rpc("list_my_company_notices_v01", { p_limit: 50 }, function(ok, rows, message) {
            noticesLoading = false
            if (!ok) { noticesError = message; return }
            notices = rows || []
        })
    }
    function ack(n) {
        var list = notices.map(function(x) { return x.id === n.id ? Object.assign({}, x, { acknowledged_at: new Date().toISOString() }) : x })
        notices = list; haptic("success")
        rpc("ack_company_notice_v01", { p_notice_id: n.id, p_acknowledge: true }, function(ok, r, message) { if (!ok) { wk.toast(message); wk.loadNotices() } })
    }
    readonly property int unread: notices.filter(function(n) { return !n.acknowledged_at }).length
    onTabChanged: if (tab === "notices") loadNotices()
    function prioColor(p) { p = String(p || "").toUpperCase(); return p === "URGENTE" || p === "ALTA" ? "#FF3B30" : p === "IMPORTANTE" || p === "MEDIA" ? "#FF9500" : "#34C759" }
    function when(iso) { var d = new Date(iso); if (isNaN(d)) return ""; var m = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "set", "oct", "nov", "dic"]
        return d.getDate() + " " + m[d.getMonth()] + " · " + ("0" + d.getHours()).slice(-2) + ":" + ("0" + d.getMinutes()).slice(-2) }
    Page {
        key: "notices"
        Txt { x: wk.side; y: wk.topPad; text: "Avisos"; s: 28 }
        Txt { x: wk.side; y: wk.topPad + 40 * wk.u; text: wk.noticesLoading ? "Actualizando…" : "Decisiones de gerencia desde Cauce" + (wk.unread ? " · " + wk.unread + " sin confirmar" : ""); s: 13; m: true }
        Rectangle { anchors.right: parent.right; anchors.rightMargin: wk.side; y: wk.topPad + 4 * wk.u; width: 40 * wk.u; height: width; radius: width / 2; color: th.chip
            Glyph { anchors.centerIn: parent; n: "arrow_clockwise"; s: 16
                RotationAnimation on rotation { running: wk.noticesLoading; loops: Animation.Infinite; from: 0; to: 360; duration: 900 } }
            MouseArea { anchors.fill: parent; onClicked: wk.loadNotices() } }
        ListView {
            x: wk.side; y: wk.topPad + 74 * wk.u; width: wk.width - 2 * wk.side; height: wk.height - y - wk.bottomReserve
            clip: true; spacing: 12 * wk.u; model: wk.notices
            header: Column { width: parent ? parent.width : 300
                Txt { visible: wk.noticesError.length > 0; width: parent.width; text: "⚠ " + wk.noticesError; s: 13; color: "#B26A00"; bottomPadding: 10 * wk.u }
                Txt { visible: !wk.noticesLoading && !wk.noticesError.length && !wk.notices.length; width: parent.width; text: "No tienes avisos de gerencia."; s: 14; m: true } }
            delegate: Rectangle {
                id: card
                required property var modelData
                required property int index
                width: ListView.view.width; height: cCol.implicitHeight + 32 * wk.u; radius: 22 * wk.u; color: th.card
                readonly property bool done: !!modelData.acknowledged_at
                opacity: 0; Component.onCompleted: appear.start()
                NumberAnimation { id: appear; target: card; property: "opacity"; to: 1; duration: wk.dur; easing.type: Easing.OutCubic }
                Column { id: cCol; x: 16 * wk.u; y: 16 * wk.u; width: parent.width - 32 * wk.u; spacing: 6 * wk.u
                    Row { spacing: 8 * wk.u
                        Rectangle { height: 22 * wk.u; radius: height / 2; width: pr.implicitWidth + 18 * wk.u; color: "transparent"; border.width: 1; border.color: wk.prioColor(card.modelData.priority)
                            Txt { id: pr; anchors.centerIn: parent; text: String(card.modelData.priority || "INFO").toUpperCase(); s: 10; color: wk.prioColor(card.modelData.priority); wrapMode: Text.NoWrap } }
                        Txt { anchors.verticalCenter: parent.verticalCenter; text: card.modelData.project_label || ""; s: 11; m: true; wrapMode: Text.NoWrap } }
                    Txt { width: parent.width; text: card.modelData.title || ""; s: 16 }
                    Txt { width: parent.width; text: card.modelData.body || ""; s: 12; m: true }
                    Item { width: parent.width; height: 34 * wk.u
                        Txt { anchors.verticalCenter: parent.verticalCenter; text: wk.when(card.modelData.created_at); s: 11; m: true }
                        Rectangle { anchors.right: parent.right; height: 32 * wk.u; radius: height / 2; width: 110 * wk.u
                            color: card.done ? (th.dark ? "#16301F" : "#E5F3EA") : wk.green
                            Behavior on color { ColorAnimation { duration: wk.dur } }
                            Txt { anchors.centerIn: parent; text: card.done ? "✓ Entendido" : "Entendido"; s: 12; color: card.done ? wk.green : "white" }
                            MouseArea { anchors.fill: parent; enabled: !card.done; onClicked: wk.ack(card.modelData) } } } }
            }
        }
    }
}
