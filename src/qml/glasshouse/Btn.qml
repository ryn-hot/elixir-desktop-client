import QtQuick
import QtQuick.Effects

// Push button. variant: primary | secondary | quiet | destructive. size: small | regular | large.
// hovered / pressed follow the pointer by default and can be forced for a component sheet.
// Pressing pushes the button in: it shrinks to 97%, its fill drops darker and a shadow falls
// inside the top edge. busy shows the spinner, done shows a tick; a disabled button keeps its
// outline so it never vanishes. Tab reaches it; Return, Enter and Space press it, once each.
Item {
    id: root
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: if (live) clicked()
    Keys.onReturnPressed: function(event) { keyPressed(event) }
    Keys.onEnterPressed: function(event) { keyPressed(event) }
    Keys.onSpacePressed: function(event) { keyPressed(event) }
    property string text: ""
    property string icon: ""
    property string detail: ""             // lighter trailing text, e.g. "23 min left"
    property string variant: "secondary"
    property string size: "regular"
    property bool onArt: false             // sits on artwork: the same frosted fill, a step brighter so it holds on a picture
    property bool glow: false              // soft coloured shadow, for the one hero action
    property bool hovered: hover.hovered
    property bool pressed: tap.pressed
    property bool busy: false
    property bool done: false
    property bool focused: activeFocus
    signal clicked()

    readonly property int h: size === "large" ? 44 : size === "small" ? 26 : 32
    readonly property int padH: size === "large" ? 22 : size === "small" ? 11 : 14
    readonly property int fs: size === "large" ? Tokens.fsHeadline : size === "small" ? Tokens.fsSmall : Tokens.fsControl
    readonly property int iconPx: size === "large" ? 17 : size === "small" ? 13 : 15
    readonly property real r: size === "large" ? 12 : size === "small" ? 7 : Tokens.rControl
    readonly property bool live: enabled && !busy
    readonly property bool down: pressed && live

    readonly property color bgColor: {
        if (!enabled) return variant === "quiet" ? Qt.rgba(1, 1, 1, 0.0) : Qt.rgba(1, 1, 1, 0.045)
        if (variant === "primary") {
            if (done) return Tokens.green
            if (down) return Tokens.accentPressed
            if (hovered && live) return Tokens.accentHover
            return Tokens.accent
        }
        if (variant === "destructive") {
            if (done) return Qt.rgba(1, 1, 1, 0.12)             // the thing is gone: calm grey, no longer a warning
            if (down) return Qt.rgba(0.36, 0.05, 0.04, 0.62)
            if (hovered && live) return Qt.rgba(1, 0.27, 0.23, 0.30)
            return Qt.rgba(1, 0.27, 0.23, 0.20)
        }
        if (down) return Tokens.fillPressed                    // secondary and quiet press into the same dark well
        if (variant === "quiet") {
            if (hovered && live) return Qt.rgba(1, 1, 1, onArt ? 0.14 : 0.08)
            return Qt.rgba(1, 1, 1, 0.0)
        }
        if (hovered && live) return onArt ? Qt.rgba(1, 1, 1, 0.27) : Tokens.fillHover
        return onArt ? Qt.rgba(1, 1, 1, 0.18) : Tokens.fill
    }
    readonly property color fgColor: {
        if (!enabled) return Qt.rgba(1, 1, 1, 0.40)
        if (variant === "primary") return done ? "#04260E" : "white"
        if (variant === "destructive") return done ? Tokens.text : Tokens.redText
        if (variant === "quiet") return onArt ? Tokens.text : Tokens.accentText
        return Tokens.text
    }
    readonly property color edgeColor: {
        if (!enabled) return variant === "quiet" ? Qt.rgba(1, 1, 1, 0.0) : Qt.rgba(1, 1, 1, 0.15)
        if (variant === "primary") return down ? Qt.rgba(0, 0, 0, 0.30) : Qt.rgba(1, 1, 1, 0.16)
        if (variant === "destructive") return done ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 0.27, 0.23, down ? 0.34 : 0.22)
        if (down) return Qt.rgba(1, 1, 1, 0.13)
        if (variant === "quiet") return Qt.rgba(1, 1, 1, 0.0)
        return Qt.rgba(1, 1, 1, onArt ? 0.12 : 0.08)
    }

    implicitHeight: h
    // `sizeFor` is the longest words the button will ever show ("Checking…"), so that it keeps
    // one width while its words change and what stands beside it does not shift.
    property string sizeFor: ""
    readonly property real steadyWidth: sizeFor === "" ? 0 : Math.ceil(sizeMetrics.advanceWidth(sizeFor)) + iconPx + 6
    implicitWidth: Math.round(Math.max(row.implicitWidth, steadyWidth) + padH * 2)

    FontMetrics { id: sizeMetrics; font.family: Tokens.fontFamily; font.pixelSize: root.fs; font.weight: Font.DemiBold }
    // keyboard focus ring
    Rectangle {
        visible: root.focused
        anchors.fill: parent; anchors.margins: -3; radius: root.r + 3
        color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
    }
    // The body shrinks to 97% when pressed; the words stay put and stay sharp.
    Item {
        id: body
        anchors.fill: parent
        scale: root.down ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: Tokens.dPress; easing.type: Tokens.ease } }
        Rectangle {
            id: bg
            anchors.fill: parent; radius: root.r
            color: root.bgColor
            Behavior on color { ColorAnimation { duration: root.down ? Tokens.dPress : Tokens.dHover; easing.type: Tokens.ease } }
            border.width: 1
            border.color: root.edgeColor
            layer.enabled: root.glow && root.enabled && GraphicsInfo.api !== GraphicsInfo.Software   // the glow needs the graphics card
            layer.effect: MultiEffect {
                shadowEnabled: true; shadowColor: root.done ? Tokens.green : Tokens.accent
                shadowOpacity: root.down ? 0.22 : root.hovered ? 0.6 : 0.42; shadowBlur: 0.9; blurMax: 28
                shadowVerticalOffset: root.down ? 2 : 6
            }
        }
        // sheen on the filled button: lighter at the top edge. It goes when the button is pushed in.
        Rectangle {
            anchors.fill: parent; radius: root.r
            opacity: root.variant === "primary" && root.enabled && !root.down ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Tokens.dPress; easing.type: Tokens.ease } }
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.14) }
                GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0.0) }
            }
        }
        // pushed in: a shadow falls inside the top edge
        Rectangle {
            anchors.fill: parent; radius: root.r
            opacity: root.down ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Tokens.dPress; easing.type: Tokens.ease } }
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.34) }
                GradientStop { position: 0.30; color: Qt.rgba(0, 0, 0, 0.10) }
                GradientStop { position: 0.60; color: Qt.rgba(0, 0, 0, 0.0) }
            }
        }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: root.size === "large" ? 8 : 6
        opacity: root.down ? 0.80 : 1
        Behavior on opacity { NumberAnimation { duration: Tokens.dPress; easing.type: Tokens.ease } }
        Item {
            visible: root.busy || root.done || root.icon !== ""
            width: root.iconPx; height: root.iconPx
            anchors.verticalCenter: parent.verticalCenter
            Spinner { anchors.centerIn: parent; visible: root.busy; size: root.iconPx; color: root.fgColor }
            Icon {
                anchors.centerIn: parent; visible: root.done && !root.busy
                name: "check"; size: root.iconPx; strokeWidth: 2.4
                color: root.variant === "primary" || root.variant === "destructive" ? root.fgColor : Tokens.green
            }
            Icon {
                anchors.centerIn: parent; visible: !root.busy && !root.done && root.icon !== ""
                name: root.icon; size: root.iconPx; color: root.fgColor; strokeWidth: 1.9
            }
        }
        Txt {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text; color: root.fgColor; elide: Text.ElideNone
            opacity: root.busy ? 0.82 : 1
            font.pixelSize: root.fs
            font.weight: root.variant === "primary" || root.size === "large" ? Font.DemiBold : Font.Medium
        }
        Rectangle {
            visible: root.detail !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: 1; height: root.h * 0.42; color: Qt.rgba(1, 1, 1, 0.32)
        }
        Txt {
            visible: root.detail !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.detail; color: Qt.rgba(1, 1, 1, 0.86); elide: Text.ElideNone
            font.pixelSize: root.fs - 1; font.weight: Font.Medium
        }
    }
    HoverHandler { id: hover; enabled: root.live; cursorShape: Qt.PointingHandCursor }
    // The press is the button's own: nothing under it reacts to the same click, and it does not
    // react to a click that something over it (a menu, a panel) has taken.
    TapHandler { id: tap; enabled: root.live; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.clicked() }

    // Return, Enter and Space press the button once. The keyboard's own repeats of a held key are
    // taken and press nothing, so holding a key does not press again and again.
    function keyPressed(event) {
        event.accepted = true
        if (!event.isAutoRepeat && live) {
            clicked()
        }
    }
}
