import QtQuick
import ".."
import "../player" as Player

// The Live player's one floating glass bar, built from the film player's pieces.
//   Without a rewind window: one row, 56 tall. "Live" with its blue dot at the left; at the right
//   volume, "Audio, subtitles and picture" (only when there is a choice), "Technical details" and
//   full screen.
//   With a rewind window: 100 tall. Row one is the window's scrubber, whose right end is the live
//   edge, marked by a small dot (blue at the edge, white behind it); nothing moves the picture
//   until the handle is let go. Row two: Pause where the stream can be paused, then "Live" at the
//   edge, or "42 s behind" and "Back to live".
// Tab goes from left to right. Presses on the bar stop here, not on the picture under it.
//
// In:  words (the page's LivePlayerText), pausable, paused, rewind, windowSeconds, position (the
//      picture's place in the window, seconds from its start), target (where the handle was let
//      go, -1 for none), atLive, behindWords, edgeWords (the word at the live edge, "Live" when
//      empty), replayShown (a replay: that word has no dot), volume, muted, showTracks,
//      tracksOpen, infoOpen, fullScreen, controlsShown (false once the page has hidden the controls).
// Out: held (the scrubber is pressed), resting (the pointer is on the bar, or its volume panel is
//      open), keyboardHere, volumeOpen, volumePanelTop (the volume panel's top in the bar's own
//      coordinates), tracksX (the left of the menu button in the bar's coordinates, -1 while
//      hidden), barHeight.
// Signals: pauseRequested(), goLiveRequested(), seekRequested(seconds), stepRequested(seconds),
//      volumeMoved(value), muteToggled(), tracksRequested(), infoRequested(), fullScreenRequested().
Item {
    id: root
    objectName: "livePlayerControls"
    property var words: null
    property bool pausable: false
    property bool paused: false
    property bool rewind: false
    property real windowSeconds: 0
    property real position: 0
    property real target: -1
    property bool atLive: true
    property string behindWords: ""
    property string edgeWords: ""
    property bool replayShown: false
    property int volume: 100
    property bool muted: false
    property bool showTracks: false
    property bool tracksOpen: false
    property bool infoOpen: false
    property bool fullScreen: false
    property bool controlsShown: true
    signal pauseRequested()
    signal goLiveRequested()
    signal seekRequested(real seconds)
    signal stepRequested(real seconds)
    signal volumeMoved(int value)
    signal muteToggled()
    signal tracksRequested()
    signal infoRequested()
    signal fullScreenRequested()

    readonly property real barHeight: rewind ? 100 : 56
    readonly property bool held: rewind && scrubber.held
    readonly property bool resting: barHover.hovered || volumeControl.open
    readonly property bool volumeOpen: volumeControl.open
    readonly property real volumePanelTop: lower.y + right.y + volumeControl.y + volumeControl.panelTop
    readonly property real tracksX: tracks.visible ? lower.x + right.x + tracks.x : -1
    readonly property bool keyboardHere: {
        for (var at = root.Window.activeFocusItem; at; at = at.parent) {
            if (at === root) return true
        }
        return false
    }

    implicitHeight: barHeight
    height: barHeight

    function said(name, fallback) {
        return words && words[name] !== undefined ? words[name] : fallback
    }
    // How far behind the live edge a place in the window is, in words.
    function placeWords(seconds) {
        var behind = Math.max(0, windowSeconds - seconds)
        return words ? words.behindWords(behind) : ""
    }

    // The pointer is over the bar in the volume panel's column, above the button: the bar's own
    // hover sees it there without taking it from the scrubber.
    readonly property real volumeLeft: lower.x + right.x + volumeControl.x
    readonly property real volumeTop: lower.y + right.y + volumeControl.y
    readonly property bool pointerOverVolumeColumn: barHover.hovered && volumeControl.visible
        && barHover.point.position.y < volumeTop
        && Math.abs(barHover.point.position.x - (volumeLeft + volumeControl.width / 2)) <= 26

    PressShield { anchors.fill: parent }
    HoverHandler { id: barHover }
    Player.PlayerGlass { anchors.fill: parent; radius: Tokens.rPanel }

    Player.Scrubber {
        id: scrubber
        objectName: "liveWindowSlider"
        visible: root.rewind
        enabled: root.rewind
        z: 1
        x: Tokens.s4; y: Tokens.s3; width: parent.width - Tokens.s4 * 2
        duration: root.windowSeconds
        position: root.position
        target: root.target
        timeWords: function(seconds) { return root.placeWords(seconds) }
        labelBottom: -Tokens.s3 - 8
        Accessible.name: root.said("rewindWords", "Rewind")
        Accessible.description: root.placeWords(scrubber.shownSeconds)
        onReleased: function(seconds) { root.seekRequested(seconds) }
        onStepRequested: function(seconds) { root.stepRequested(seconds) }
    }
    // The live edge, over the scrubber's right end.
    Rectangle {
        objectName: "liveEdge"
        visible: root.rewind
        z: 1
        width: 10; height: 10; radius: 5
        x: scrubber.x + scrubber.width - width
        y: scrubber.y + (scrubber.height - height) / 2
        color: root.atLive ? Tokens.accent : Qt.rgba(1, 1, 1, 0.86)
        border.width: 1
        border.color: root.atLive ? Qt.rgba(Tokens.accentInk.r, Tokens.accentInk.g, Tokens.accentInk.b, 0.7) : Tokens.edgeDark
    }

    Item {
        id: lower
        x: Tokens.s4; y: root.rewind ? 44 : 6; width: parent.width - Tokens.s4 * 2; height: 44

        // Pause or Play: the film player's light disc with a dark mark.
        Item {
            id: pause
            objectName: "livePauseButton"
            visible: root.pausable
            readonly property bool down: pauseTap.pressed
            width: 44; height: 44
            anchors.verticalCenter: parent.verticalCenter
            activeFocusOnTab: visible
            Accessible.role: Accessible.Button
            Accessible.name: root.words ? root.words.pauseWords(root.paused) : ""
            Accessible.onPressAction: root.pauseRequested()
            Keys.onReturnPressed: root.pauseRequested()
            Keys.onEnterPressed: root.pauseRequested()
            Keys.onSpacePressed: root.pauseRequested()
            scale: down ? 0.93 : 1
            Behavior on scale { NumberAnimation { duration: Tokens.dPress; easing.type: Tokens.ease } }
            Rectangle {   // keyboard focus ring
                visible: pause.activeFocus
                anchors.fill: parent; anchors.margins: -3; radius: width / 2
                color: "transparent"; border.width: 3
                border.color: Qt.rgba(Tokens.accent.r, Tokens.accent.g, Tokens.accent.b, 0.6)
            }
            Rectangle {
                anchors.fill: parent; radius: width / 2
                color: pause.down ? Qt.rgba(1, 1, 1, 0.78) : pauseHover.hovered ? "white" : Qt.rgba(1, 1, 1, 0.92)
                Behavior on color { ColorAnimation { duration: pause.down ? Tokens.dPress : Tokens.dHover; easing.type: Tokens.ease } }
            }
            Icon {
                visible: root.paused
                anchors.centerIn: parent; anchors.horizontalCenterOffset: 20 * 0.07
                name: "play"; size: 20; color: Tokens.base
            }
            Item {   // a solid pause: two rounded bars
                visible: !root.paused
                anchors.centerIn: parent; width: 20; height: 20
                Rectangle { x: 5; y: 3.8; width: 3.6; height: 12.4; radius: 1; color: Tokens.base }
                Rectangle { x: 11.4; y: 3.8; width: 3.6; height: 12.4; radius: 1; color: Tokens.base }
            }
            HoverHandler { id: pauseHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: pauseTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.pauseRequested() }
        }

        Row {
            x: root.pausable ? 44 + 16 : 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14
            Row {   // at the live edge
                objectName: "liveWord"
                visible: root.atLive
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Accessible.role: Accessible.StaticText
                Accessible.name: root.edgeWords !== "" ? root.edgeWords : root.said("liveWords", "Live")
                Rectangle {
                    objectName: "liveWordDot"
                    visible: !root.replayShown
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8; height: 8; radius: 4; color: Tokens.accent
                    border.width: 1; border.color: Qt.rgba(Tokens.accentInk.r, Tokens.accentInk.g, Tokens.accentInk.b, 0.7)
                }
                Txt {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.edgeWords !== "" ? root.edgeWords : root.said("liveWords", "Live"); font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold
                    elide: Text.ElideNone
                }
            }
            Txt {   // behind it
                objectName: "liveBehindWords"
                visible: !root.atLive
                anchors.verticalCenter: parent.verticalCenter
                text: root.behindWords
                font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold; font.features: { "tnum": 1 }
                elide: Text.ElideNone
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }
            Btn {
                objectName: "liveGoLiveButton"
                visible: !root.atLive
                anchors.verticalCenter: parent.verticalCenter
                text: root.said("goLiveWords", "Back to live"); variant: "secondary"
                onClicked: root.goLiveRequested()
            }
        }

        Row {
            id: right
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.s2
            Player.VolumeControl {
                id: volumeControl
                objectName: "liveVolume"
                volume: root.volume; muted: root.muted
                controlsShown: root.controlsShown
                pointerBelow: root.pointerOverVolumeColumn
                gap: 10                                     // between the panel's foot and the bar
                panelBottom: -(lower.y + right.y) - volumeControl.gap
                onVolumeMoved: function(value) { root.volumeMoved(value) }
                onMuteToggled: root.muteToggled()
            }
            IconBtn {
                id: tracks
                objectName: "liveTracksButton"
                visible: root.showTracks
                size: 36; iconSize: 19
                icon: "subtitles"; label: root.said("menuWords", "Audio, subtitles and picture")
                tabStop: true
                Accessible.checkable: true
                Accessible.checked: root.tracksOpen
                onClicked: root.tracksRequested()
                Rectangle {   // marked while the menu is open
                    z: -1
                    visible: root.tracksOpen
                    anchors.fill: parent; radius: Tokens.rControl
                    color: Qt.rgba(1, 1, 1, 0.20)
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
                }
            }
            IconBtn {
                id: info
                objectName: "liveInfoButton"
                size: 36; iconSize: 19
                icon: "info"; label: root.said("infoWords", "Technical details")
                tabStop: true
                Accessible.checkable: true
                Accessible.checked: root.infoOpen
                onClicked: root.infoRequested()
                Rectangle {   // marked while the panel is open
                    z: -1
                    visible: root.infoOpen
                    anchors.fill: parent; radius: Tokens.rControl
                    color: Qt.rgba(1, 1, 1, 0.20)
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
                }
            }
            IconBtn {
                id: full
                objectName: "liveFullscreenButton"
                size: 36; iconSize: 18
                icon: root.fullScreen ? "fullscreen-exit" : "fullscreen"
                label: root.words ? root.words.fullScreenWords(root.fullScreen) : ""
                tabStop: true
                onClicked: root.fullScreenRequested()
            }
        }
    }
}
