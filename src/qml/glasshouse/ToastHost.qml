import QtQuick

// Where toasts appear: one at a time, rising at the bottom edge of the window and leaving on
// their own. A screen calls show("Saved") or show("Removed", "The Long Tide", { action: "Undo",
// onAction: function() { ... } }).
// options.stay: how long it stays, in milliseconds; without it four seconds, seven with an action.
Item {
    id: root
    property Item source: null
    readonly property bool showing: toast.shown
    readonly property string text: toast.text
    anchors.fill: parent

    // tone: "good" (a green tick), "info" (blue), "warn" (orange), "bad" (red)
    function show(text, detail, options) {
        var o = options || {}
        var tones = {
            "good": { color: Tokens.green, ink: "#04260E", icon: "check" },
            "info": { color: Tokens.accent, ink: "#FFFFFF", icon: "info" },
            "warn": { color: Tokens.orange, ink: "#2B1A00", icon: "warning" },
            "bad": { color: Tokens.red, ink: "#FFFFFF", icon: "warning" }
        }
        var tone = tones[o.tone || "good"] || tones["good"]
        toast.text = String(text || "")
        toast.detail = String(detail || "")
        toast.tone = tone.color
        toast.ink = tone.ink
        toast.icon = tone.icon
        toast.action = String(o.action || "")
        toast.actionHandler = o.onAction || null
        toast.shown = toast.text !== ""
        leave.interval = o.stay > 0 ? o.stay : (toast.action !== "" ? 7000 : 4000)
        leave.restart()
    }
    function dismiss() { toast.shown = false; leave.stop() }

    Timer { id: leave; objectName: "toastLeave"; interval: 4000; onTriggered: toast.shown = false }

    Toast {
        id: toast
        objectName: "glasshouseToast"
        property bool shown: false
        property var actionHandler: null
        source: root.source
        maxWidth: Math.max(0, root.width - 64)
        anchors.horizontalCenter: parent.horizontalCenter
        y: shown ? parent.height - height - 28 : parent.height + 12
        opacity: shown ? 1 : 0
        visible: opacity > 0
        Behavior on y { NumberAnimation { duration: Tokens.dPage; easing.type: Tokens.easePage } }
        Behavior on opacity { NumberAnimation { duration: Tokens.dState; easing.type: Tokens.ease } }
        onActed: {
            var act = actionHandler
            root.dismiss()
            if (act) act()
        }
    }
}
