import QtQuick
import QtQuick.Effects

// A title in the library: its poster and, underneath, its name, year and kind. Hover lifts the
// poster and shows a round Play button. A click on that button plays; a click anywhere else on
// the card opens the title. The row or grid the card is in says when the keyboard is on it.
Item {
    id: root
    property string mediaId: ""
    property string title: ""
    property int year: 0
    property string kindLabel: ""            // "Movie", "TV show", "Anime"
    property url source                      // the poster
    property real progress: 0                // how much of it has been watched, 0 to 1
    property Item mask: null                 // the rounded shape shared by the row's posters
    property bool showCaption: true
    property real posterW: 129
    readonly property real posterH: Math.round(posterW * 1.5)
    property bool hovered: hover.hovered
    property bool pressed: tap.pressed
    property bool focused: false
    property bool busy: false                // playback is being started from this card
    signal clicked()
    signal playClicked()
    readonly property string caption: (year > 0 ? String(year) : "") + (year > 0 && kindLabel !== "" ? " · " : "") + kindLabel
    readonly property bool lifted: hovered || busy
    implicitWidth: posterW
    implicitHeight: posterH + (showCaption ? 44 : 0)
    Accessible.role: Accessible.Button
    Accessible.name: title

    Item {
        id: frame
        width: root.posterW; height: root.posterH
        scale: root.pressed ? 0.98 : root.lifted ? 1.035 : 1
        Behavior on scale { NumberAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }

        Rectangle {   // keyboard focus ring
            visible: root.focused
            anchors.fill: parent; anchors.margins: -5; radius: Tokens.rCard + 5
            color: "transparent"; border.width: 3; border.color: Tokens.accent
        }
        Loader {      // soft shadow, only under the poster the pointer is on: a hundred posters do not each carry one
            anchors.fill: parent
            active: root.lifted && GraphicsInfo.api !== GraphicsInfo.Software
            sourceComponent: Rectangle {
                radius: Tokens.rCard; color: "black"
                layer.enabled: true
                layer.effect: MultiEffect {
                    shadowEnabled: true; shadowColor: "black"; blurMax: 36
                    shadowOpacity: 0.62; shadowBlur: 1.0; shadowVerticalOffset: 14
                }
            }
        }
        Art { anchors.fill: parent; source: root.source; title: root.title; mask: root.mask; decodeWidth: 400 }
        Rectangle {   // hairline frame: keeps dark artwork from melting into the page
            anchors.fill: parent; radius: Tokens.rCard; color: "transparent"
            border.width: 1; border.color: Qt.rgba(1, 1, 1, root.lifted ? 0.28 : 0.14)
        }
        Rectangle {   // hover scrim
            anchors.fill: parent; radius: Tokens.rCard; color: Qt.rgba(0, 0, 0, 0.30)
            opacity: root.lifted ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
        }
        Rectangle {   // part-watched: a bar along the foot, on a band dark enough for any poster
            visible: watchBar.visible
            anchors.bottom: parent.bottom; width: parent.width; height: 30; radius: Tokens.rCard
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.78) }
            }
        }
        ProgressBar {
            id: watchBar
            objectName: "cardProgress"
            visible: root.progress > 0 && root.progress < 0.98
            x: 9; width: parent.width - 18; height: 3
            anchors.bottom: parent.bottom; anchors.bottomMargin: 9
            value: root.progress; color: "white"; trackColor: Qt.rgba(1, 1, 1, 0.32)
        }
        // Play. Made when the pointer comes onto the card and gone shortly after it leaves: a
        // row of posters at rest carries no buttons.
        Timer { id: playLingers; interval: Tokens.dHover + 20 }
        Loader {
            anchors.centerIn: parent
            active: root.lifted || playLingers.running
            sourceComponent: Rectangle {
                objectName: "cardPlay"
                width: Math.min(46, root.posterW * 0.36); height: width; radius: width / 2
                color: Qt.rgba(1, 1, 1, playTap.pressed ? 0.78 : 0.94)
                property bool shown: false
                Component.onCompleted: shown = true
                opacity: shown && root.lifted ? 1 : 0
                scale: shown && root.lifted ? (playTap.pressed ? 0.94 : 1) : 0.8
                Behavior on opacity { NumberAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
                Behavior on scale { NumberAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
                Icon {
                    visible: !root.busy
                    anchors.centerIn: parent; anchors.horizontalCenterOffset: 1
                    name: "play"; size: parent.width * 0.5; color: "#10131A"
                }
                Spinner { visible: root.busy; running: root.busy; anchors.centerIn: parent; size: parent.width * 0.46; color: "#10131A" }
                // while it is starting the button still takes the click, so the click does not open the title instead
                TapHandler { id: playTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: if (!root.busy) root.playClicked() }
            }
        }
    }
    onLiftedChanged: if (!lifted) playLingers.restart()
    Txt {
        visible: root.showCaption
        y: root.posterH + 9; width: root.posterW
        text: root.title; font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold
    }
    Txt {
        visible: root.showCaption
        y: root.posterH + 27; width: root.posterW
        text: root.caption
        font.pixelSize: Tokens.fsSmall; color: Tokens.text3
    }
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: tap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.clicked() }
}
