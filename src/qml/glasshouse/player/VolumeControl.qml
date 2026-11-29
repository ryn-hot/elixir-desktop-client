import QtQuick
import ".."

// The volume control of the player's bar: the speaker button, and over it a small upright glass
// panel with a slider and the level in words. The button's icon shows off, low or full; a press
// mutes or unmutes. Hovering or focusing the button opens the panel; it stays open while the
// pointer or the keyboard is on the button or the panel, and closes a moment after both leave,
// so the pointer can travel from the button up to the panel. Up and Down move the level by 5.
// Once the page has hidden the controls, the keyboard on the button or on the slider no longer
// keeps it open, so a control left with the keyboard does not hold the controls on screen.
//
// In:  volume (0 to 100), muted, panelBottom (the y of the panel's foot in this control's own
//      coordinates; the bar sets it so the panel stands clear above the bar), gap (the height
//      under the panel's foot that lies above the bar; only this much of the way down to the
//      button takes presses), controlsShown (false once the page has hidden the controls; true
//      by default), pointerBelow (the bar says the pointer is over it in the panel's column,
//      above the button; it keeps the panel open on the way up, as the gap does).
// Out: open (the panel is showing), panelTop (the y of the panel's top edge in this control's
//      own coordinates, where it stands when open).
// Signals: volumeMoved(value), muteToggled().
Item {
    id: root
    property int volume: 100
    property bool muted: false
    property real panelBottom: -10
    property real gap: 10
    property bool controlsShown: true
    property bool pointerBelow: false
    signal volumeMoved(int value)
    signal muteToggled()

    readonly property bool open: keeper.shown
    readonly property real panelTop: panelBottom - 168
    // The pointer or the keyboard is on the button or the panel, or the slider is held. The
    // keyboard on the button counts only while the controls show.
    readonly property bool wanted: button.hovered || (button.activeFocus && controlsShown)
                                   || (panelLoader.item !== null && panelLoader.item.wanted)

    implicitWidth: 36; implicitHeight: 36
    width: 36; height: 36

    function step(by) {
        volumeMoved(Math.max(0, Math.min(100, volume + by)))
    }

    QtObject {
        id: keeper
        property bool shown: false
    }
    onWantedChanged: {
        if (wanted) {
            closer.stop()
            keeper.shown = true
        } else {
            closer.restart()
        }
    }
    Timer { id: closer; interval: 300; onTriggered: keeper.shown = root.wanted }

    IconBtn {
        id: button
        objectName: "playerVolume"
        anchors.fill: parent
        size: 36; iconSize: 19
        tabStop: true
        icon: root.muted || root.volume <= 0 ? "volume-off" : root.volume < 40 ? "volume-low" : "volume"
        label: root.muted ? "Unmute" : "Mute"
        onClicked: root.muteToggled()
        Keys.onUpPressed: root.step(5)
        Keys.onDownPressed: root.step(-5)
        Rectangle {   // marked while the panel is open
            z: -1
            visible: root.open
            anchors.fill: parent; radius: Tokens.rControl
            color: Qt.rgba(1, 1, 1, 0.20)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
        }
    }

    Loader {
        id: panelLoader
        active: root.open
        x: (root.width - 52) / 2
        y: root.panelTop
        width: 52; height: 168
        sourceComponent: Item {
            id: panel
            objectName: "playerVolumePanel"
            // The keyboard on the slider counts only while the controls show, as on the button.
            readonly property bool wanted: panelHover.hovered || bridgeHover.hovered || root.pointerBelow
                                           || (slider.activeFocus && root.controlsShown) || sliderTap.pressed
            // Presses on the panel stop here, not on the picture under it.
            PressShield { anchors.fill: parent }
            HoverHandler { id: panelHover }
            // The gap between the panel and the bar counts as the panel, so the pointer can cross
            // it without the panel closing, and a press in it stops here, not on the picture
            // under it. The rest of the way down lies over the bar's own controls: a hover here
            // would hide the scrubber's, so the bar tells that part instead (pointerBelow).
            Item {
                y: parent.height; width: parent.width
                height: Math.max(0, Math.min(root.gap, -root.panelBottom))
                PressShield { anchors.fill: parent }
                HoverHandler { id: bridgeHover }
            }
            PlayerGlass { anchors.fill: parent; radius: Tokens.rGroup }
            Item {
                id: slider
                objectName: "playerVolumeSlider"
                y: 8; width: parent.width; height: 124
                activeFocusOnTab: true
                Accessible.role: Accessible.Slider
                Accessible.name: "Volume"
                Accessible.description: level.text
                Keys.onUpPressed: root.step(5)
                Keys.onDownPressed: root.step(-5)
                readonly property real shown: root.muted ? 0 : Math.max(0, Math.min(100, root.volume)) / 100
                function valueAt(y) {
                    return Math.round(Math.max(0, Math.min(1, (track.y + track.height - y) / track.height)) * 100)
                }
                Rectangle {   // keyboard focus ring
                    visible: slider.activeFocus
                    x: 4; width: parent.width - 8; height: parent.height; radius: Tokens.rControl
                    color: "transparent"; border.width: 3; border.color: Qt.rgba(Tokens.accent.r, Tokens.accent.g, Tokens.accent.b, 0.6)
                }
                Item {
                    id: track
                    x: (parent.width - 6) / 2; y: 8; width: 6; height: 108
                    Rectangle { anchors.fill: parent; radius: 3; color: Qt.rgba(1, 1, 1, 0.24) }
                    Rectangle {
                        anchors.bottom: parent.bottom; width: parent.width; radius: 3; color: "white"
                        height: parent.height * slider.shown
                    }
                    Rectangle {
                        width: 16; height: 16; radius: 8; color: "white"; border.width: 1; border.color: Tokens.edgeDark
                        x: (parent.width - width) / 2
                        y: parent.height - parent.height * slider.shown - height / 2
                    }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                // A press sets the level under the pointer, and a drag follows it.
                TapHandler {
                    id: sliderTap
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    grabPermissions: PointerHandler.TakeOverForbidden
                    onPressedChanged: if (pressed) slider.moveTo(point.position.y)
                    onPointChanged: if (pressed) slider.moveTo(point.position.y)
                }
                function moveTo(y) {
                    var value = valueAt(y)
                    if (value !== root.volume || root.muted) root.volumeMoved(value)
                }
            }
            Txt {
                id: level
                anchors.horizontalCenter: parent.horizontalCenter; y: 136
                text: root.muted ? "Muted" : Math.round(Math.max(0, Math.min(100, root.volume))) + "%"
                font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; font.features: { "tnum": 1 }
                color: Tokens.text
            }
        }
    }
}
