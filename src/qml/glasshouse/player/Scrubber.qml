import QtQuick
import ".."

// The player's scrubber, across the top of the bar. Its hit area is 32 tall over the whole
// track; a press anywhere jumps there.
//   at rest:  a 4 px track, the played part in blue, no thumb.
//   hovered:  the track grows to 6 px, a white thumb (14) at the play place, a thin marker at the
//             pointer, the stretch up to the pointer a shade lighter, and the time under the
//             pointer in a small glass label above.
//   held:     the thumb (16) and the played part follow the pointer; the label shows the held
//             time. Nothing moves the picture until the press is let go: then `released`.
// With no length known (duration 0) it is shown empty and takes no press.
//
// In:  position, duration (seconds), enabled, target (where the clock is going, -1 for none:
//      while it is 0 or more the played part is drawn to it), timeWords (a function from
//      seconds to words, for the label), labelBottom (the y of the label's foot).
// Out: held, hovering, pointerSeconds (the time under the pointer, -1 for none), shownSeconds
//      (the pointer's time while held, else the target or the position).
// Signals: released(seconds), stepRequested(seconds) (Left and Right, 10 s, with the keyboard).
Item {
    id: root
    objectName: "playerScrubber"
    property real position: 0
    property real duration: 0
    property real target: -1
    property var timeWords: null
    property real labelBottom: NaN
    property var previewTile: null
    property real previewRightEdge: width
    signal released(real seconds)
    signal stepRequested(real seconds)

    readonly property bool live: enabled && duration > 0
    readonly property bool held: live && tap.pressed
    readonly property bool hovering: live && hover.hovered
    readonly property real pointerSeconds: held ? secondsAt(tap.point.position.x)
                                         : hovering ? secondsAt(hover.point.position.x) : -1
    readonly property real shownSeconds: held ? pointerSeconds : target >= 0 ? target : position
    readonly property real popupTop: preview.visible ? preview.y : label.visible ? label.y : 0
    readonly property bool thick: held || hovering || activeFocus
    readonly property real trackH: thick ? 6 : 4

    implicitHeight: 32
    height: 32
    activeFocusOnTab: live

    Accessible.role: Accessible.Slider
    Accessible.name: "Playback position"
    Accessible.description: live ? words(shownSeconds) + " of " + words(duration) : ""
    Keys.onLeftPressed: if (live) stepRequested(-10)
    Keys.onRightPressed: if (live) stepRequested(10)

    function frac(s) { return duration > 0 ? Math.max(0, Math.min(1, s / duration)) : 0 }
    function secondsAt(x) { return width > 0 ? Math.max(0, Math.min(1, x / width)) * duration : 0 }
    // The page's own words for a time when it gives them; the classic player's format otherwise.
    function words(s) {
        if (typeof timeWords === "function") return timeWords(s)
        var t = Math.max(0, Math.floor(isFinite(s) ? s : 0))
        var h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), x = t % 60
        var ss = (x < 10 ? "0" : "") + x
        return h > 0 ? h + ":" + (m < 10 ? "0" : "") + m + ":" + ss : m + ":" + ss
    }
    readonly property real playedX: frac(shownSeconds) * width
    readonly property real pointerX: frac(pointerSeconds) * width

    // keyboard focus ring
    Rectangle {
        visible: root.activeFocus
        x: -6; y: 2; width: parent.width + 12; height: parent.height - 4; radius: Tokens.rControl
        color: "transparent"; border.width: 3; border.color: Qt.rgba(Tokens.accent.r, Tokens.accent.g, Tokens.accent.b, 0.6)
    }
    Item {
        id: track
        width: parent.width; height: root.trackH
        anchors.verticalCenter: parent.verticalCenter
        Behavior on height { NumberAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
        Rectangle { anchors.fill: parent; radius: height / 2; color: Qt.rgba(1, 1, 1, 0.24) }
        Rectangle {   // hovered: the stretch up to the pointer, a shade lighter
            visible: root.hovering && !root.held && root.pointerSeconds > root.shownSeconds
            height: parent.height; radius: height / 2; color: Qt.rgba(1, 1, 1, 0.42)
            width: root.pointerX
        }
        Rectangle {
            objectName: "scrubberPlayed"
            visible: root.live
            height: parent.height; radius: height / 2; color: Tokens.accent
            width: Math.max(height, root.playedX)
        }
        Rectangle {   // the pointer's marker
            visible: root.hovering && !root.held
            x: root.pointerX - 1; y: -3; width: 2; height: parent.height + 6; radius: 1
            color: "white"
        }
    }
    Rectangle {
        id: thumb
        objectName: "scrubberThumb"
        visible: root.live && root.thick
        readonly property real d: root.held ? 16 : 14
        width: d; height: d; radius: d / 2
        x: root.playedX - d / 2; anchors.verticalCenter: parent.verticalCenter
        color: "white"
        border.width: 1; border.color: Tokens.edgeDark
        Rectangle {   // held: a soft blue halo
            visible: root.held
            anchors.centerIn: parent; width: parent.width + 12; height: width; radius: width / 2
            color: Qt.rgba(Tokens.accent.r, Tokens.accent.g, Tokens.accent.b, 0.28); z: -1
        }
    }
    // the time under the pointer
    Item {
        id: label
        objectName: "scrubberLabel"
        visible: (root.hovering || root.held) && root.pointerSeconds >= 0
        readonly property string text: root.pointerSeconds >= 0 ? root.words(root.pointerSeconds) : ""
        readonly property real cx: root.held ? root.playedX : root.pointerX
        width: labelText.implicitWidth + 20; height: 28
        x: Math.max(-6, Math.min(root.width - width + 6, cx - width / 2))
        y: (isNaN(root.labelBottom) ? root.height / 2 - root.trackH / 2 - 10 : root.labelBottom) - height
        PlayerGlass { anchors.fill: parent; radius: Tokens.rControl; strong: true }
        Txt {
            id: labelText
            anchors.centerIn: parent
            text: label.text
            font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
    }

    Item {
        id: preview
        objectName: "scrubberPreview"
        readonly property var tile: root.previewTile
        readonly property real room: Math.max(0, Math.min(root.width, root.previewRightEdge))
        readonly property real cropScale: tile ? width / tile.width : 0
        width: Math.min(160, room)
        height: tile ? Math.round(tile.height * cropScale) : 0
        x: Math.max(0, Math.min(room - width, label.cx - width / 2))
        y: label.y - height - 6
        visible: label.visible && room >= 72 && tile !== null && sprite.status === Image.Ready
        clip: true

        Image {
            id: sprite
            objectName: "scrubberPreviewSprite"
            x: preview.tile ? -preview.tile.x * preview.cropScale : 0
            y: preview.tile ? -preview.tile.y * preview.cropScale : 0
            width: preview.tile ? preview.tile.pageWidth * preview.cropScale : 0
            height: preview.tile ? preview.tile.pageHeight * preview.cropScale : 0
            source: label.visible && preview.tile && preview.room >= 72 ? preview.tile.url : ""
            fillMode: Image.Stretch
            cache: false
            asynchronous: true
        }
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.color: Qt.rgba(1, 1, 1, 0.30)
        }
    }

    HoverHandler { id: hover; enabled: root.live; cursorShape: Qt.PointingHandCursor }
    // The press is the scrubber's own and nothing takes it away mid-drag. Letting go anywhere,
    // inside or outside, moves the picture to the time under the pointer, as a slider does.
    TapHandler {
        id: tap
        enabled: root.live
        gesturePolicy: TapHandler.ReleaseWithinBounds
        grabPermissions: PointerHandler.TakeOverForbidden
        onPressedChanged: if (!pressed && root.live) root.released(root.secondsAt(point.position.x))
    }
}
