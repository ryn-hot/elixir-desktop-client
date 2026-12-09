import QtQuick
import ".."

// The player's one floating glass bar, 100 tall. Row one is the scrubber over the whole width;
// row two is Play or Pause, the time, and at the right volume, "Audio and subtitles" (only when
// there is a choice) and full screen. Tab goes from left to right: the scrubber, Play or Pause,
// volume, "Audio and subtitles", full screen.
// While the page itself holds the picture (a seek or a restart) Play or Pause shows busy and
// takes no press. While the scrubber is held the time shows the pointer's time.
//
// In:  position, duration (seconds), paused, pauseOffered, target (where the clock is going,
//      -1 for none), volume (0 to 100), muted, showVolume, showTracks, showFullScreen,
//      fullScreen, tracksOpen, narrow, clockText (the page's words, "18:20 / 48:00"),
//      timeWords (the page's function from seconds to words, for the pointer's time),
//      controlsShown (false once the page has hidden the controls; true by default; passed to
//      the volume control).
// Out: held (the scrubber is pressed), resting (the pointer is on the bar, or its volume panel
//      is open; the keyboard alone does not hold the controls), keyboardHere (the keyboard is on
//      something inside the bar), tracksX (the left of the "Audio and subtitles" button in the
//      bar's own coordinates, -1 while it is hidden), tracksButton, volumeOpen (the volume panel
//      is open), volumePanelTop (the y of the volume panel's top edge in the bar's own
//      coordinates, where it stands when open), so the page can keep clear of the panel.
// Signals: playPauseRequested(), seekRequested(seconds), stepRequested(seconds),
//      volumeMoved(value), muteToggled(), tracksRequested(), fullScreenRequested().
Item {
    id: root
    objectName: "playerBar"
    property real position: 0
    property real duration: 0
    property bool paused: false
    property bool pauseOffered: true
    property real target: -1
    property int volume: 100
    property bool muted: false
    property bool showVolume: true
    property bool showTracks: false
    property bool showFullScreen: true
    property bool fullScreen: false
    property bool tracksOpen: false
    property bool narrow: false
    property string clockText: ""
    property var timeWords: null
    property bool controlsShown: true
    property var previewTile: null
    property real previewRightEdge: width
    signal playPauseRequested()
    signal seekRequested(real seconds)
    signal stepRequested(real seconds)
    signal volumeMoved(int value)
    signal muteToggled()
    signal tracksRequested()
    signal fullScreenRequested()

    readonly property bool held: scrubber.held
    readonly property real previewSeconds: scrubber.pointerSeconds
    readonly property real scrubberPopupTop: Math.min(0, scrubber.y + scrubber.popupTop)
    readonly property bool resting: barHover.hovered || volumeControl.open
    readonly property real tracksX: tracks.visible ? right.x + tracks.x + lower.x : -1
    readonly property Item tracksButton: tracks
    readonly property bool volumeOpen: volumeControl.open
    readonly property real volumePanelTop: lower.y + right.y + volumeControl.y + volumeControl.panelTop
    // Whether the keyboard is on something inside the bar.
    readonly property bool keyboardHere: {
        for (var at = root.Window.activeFocusItem; at; at = at.parent) {
            if (at === root) return true
        }
        return false
    }

    implicitHeight: 100
    height: 100

    // The pointer is on the bar in the volume panel's column (52 wide over the 36 wide button),
    // above the button. The bar's own hover sees it there without taking it from the scrubber.
    readonly property real volumeLeft: lower.x + right.x + volumeControl.x
    readonly property real volumeTop: lower.y + right.y + volumeControl.y
    readonly property bool pointerOverVolumeColumn: barHover.hovered && volumeControl.visible
        && barHover.point.position.y < volumeTop
        && Math.abs(barHover.point.position.x - (volumeLeft + volumeControl.width / 2)) <= 26

    // The time: the page's words, or the pointer's time over the length while the scrubber is held.
    readonly property int cut: clockText.indexOf(" / ")
    readonly property string elapsedWords: held ? scrubber.words(scrubber.pointerSeconds)
                                          : cut >= 0 ? clockText.substring(0, cut) : clockText
    readonly property string totalWords: cut >= 0 ? clockText.substring(cut + 3) : ""

    // Presses on the bar's glass stop here, not on the picture under it.
    PressShield { anchors.fill: parent }
    HoverHandler { id: barHover }
    PlayerGlass { anchors.fill: parent; radius: Tokens.rPanel }

    Scrubber {
        id: scrubber
        // Drawn over the lower row, so the time under the pointer stays readable over the open
        // volume panel. The two rows do not meet, so no press changes hands.
        z: 1
        x: Tokens.s4; y: Tokens.s3; width: parent.width - Tokens.s4 * 2
        position: root.position; duration: root.duration; target: root.target
        timeWords: root.timeWords
        previewTile: root.previewTile
        previewRightEdge: root.previewRightEdge - x
        labelBottom: -Tokens.s3 - 8            // 8 above the bar's top edge
        onReleased: function(seconds) { root.seekRequested(seconds) }
        onStepRequested: function(seconds) { root.stepRequested(seconds) }
    }

    Item {
        id: lower
        x: Tokens.s4; y: 44; width: parent.width - Tokens.s4 * 2; height: 44

        // Play or Pause: a light disc with a dark icon. Busy while the page holds the picture.
        Item {
            id: play
            objectName: "playerPlayPause"
            readonly property bool offered: root.pauseOffered
            readonly property bool down: tap.pressed && offered
            width: 44; height: 44
            anchors.verticalCenter: parent.verticalCenter
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: !offered ? "Busy" : root.paused ? "Play" : "Pause"
            Accessible.onPressAction: if (offered) root.playPauseRequested()
            Keys.onReturnPressed: if (offered) root.playPauseRequested()
            Keys.onEnterPressed: if (offered) root.playPauseRequested()
            Keys.onSpacePressed: if (offered) root.playPauseRequested()
            scale: down ? 0.93 : 1
            Behavior on scale { NumberAnimation { duration: Tokens.dPress; easing.type: Tokens.ease } }
            Rectangle {   // keyboard focus ring
                visible: play.activeFocus
                anchors.fill: parent; anchors.margins: -3; radius: width / 2
                color: "transparent"; border.width: 3; border.color: Qt.rgba(Tokens.accent.r, Tokens.accent.g, Tokens.accent.b, 0.6)
            }
            Rectangle {
                anchors.fill: parent; radius: width / 2
                color: play.down ? Qt.rgba(1, 1, 1, 0.78) : playHover.hovered && play.offered ? "white" : Qt.rgba(1, 1, 1, 0.92)
                Behavior on color { ColorAnimation { duration: play.down ? Tokens.dPress : Tokens.dHover; easing.type: Tokens.ease } }
            }
            Icon {
                objectName: "playIcon"
                visible: play.offered && root.paused
                anchors.centerIn: parent; anchors.horizontalCenterOffset: 20 * 0.07
                name: "play"; size: 20; color: Tokens.base
            }
            Item {   // a solid pause: two rounded bars, the weight of the solid play triangle
                objectName: "pauseIcon"
                visible: play.offered && !root.paused
                anchors.centerIn: parent; width: 20; height: 20
                Rectangle { x: 5; y: 3.8; width: 3.6; height: 12.4; radius: 1; color: Tokens.base }
                Rectangle { x: 11.4; y: 3.8; width: 3.6; height: 12.4; radius: 1; color: Tokens.base }
            }
            Spinner {
                objectName: "playBusy"
                visible: !play.offered
                anchors.centerIn: parent; size: 20; color: Tokens.base
            }
            HoverHandler { id: playHover; enabled: play.offered; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                id: tap
                enabled: play.offered
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.playPauseRequested()
            }
        }

        Row {
            id: clock
            objectName: "playerClock"
            readonly property string text: root.totalWords !== "" ? root.elapsedWords + " / " + root.totalWords : root.elapsedWords
            x: play.width + Tokens.s4; anchors.verticalCenter: parent.verticalCenter
            Accessible.role: Accessible.StaticText
            Accessible.name: text
            Txt {
                text: root.elapsedWords
                font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold; font.features: { "tnum": 1 }
            }
            Txt {
                visible: root.totalWords !== ""
                text: "  /  " + root.totalWords
                font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.text2; font.features: { "tnum": 1 }
            }
        }

        Row {
            id: right
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.s2
            VolumeControl {
                id: volumeControl
                visible: root.showVolume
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
                objectName: "playerTracks"
                visible: root.showTracks
                size: 36; iconSize: 19
                icon: "subtitles"; label: "Audio and subtitles"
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
                id: full
                objectName: "playerFullScreen"
                visible: root.showFullScreen
                size: 36; iconSize: 18
                icon: root.fullScreen ? "fullscreen-exit" : "fullscreen"
                label: root.fullScreen ? "Leave full screen" : "Full screen"
                tabStop: true
                onClicked: root.fullScreenRequested()
            }
        }
    }
}
