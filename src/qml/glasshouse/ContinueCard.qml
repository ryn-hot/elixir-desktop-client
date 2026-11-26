import QtQuick
import QtQuick.Effects

// Continue watching: a wide still with the time left and a progress bar on a dark band at its
// foot, so both read on any picture. The name sits underneath, and under it what it is: for a
// film the year, for a series the episode it stopped in ("S2 · E4  The Night Market"). The round
// Play button, shown on hover, picks up where you stopped; a click anywhere else opens the title.
Item {
    id: root
    property string mediaId: ""
    property string title: ""
    property string sub: ""
    property string spoken: ""               // the whole card in words, for a screen reader; the title alone when empty
    property string timeLeft: ""             // "23 min left"; empty when the app cannot tell
    property real progress: 0
    property url source                      // a wide still: the backdrop, or the poster cropped
    property Item mask: null
    property real cardW: 216
    readonly property real cardH: Math.round(cardW * 9 / 16)
    property bool hovered: hover.hovered
    property bool pressed: tap.pressed
    property bool focused: false
    property bool busy: false                // playback is being started from this card
    signal clicked()
    signal playClicked()
    readonly property bool lifted: hovered || busy
    implicitWidth: cardW
    implicitHeight: cardH + 44
    Accessible.role: Accessible.Button
    Accessible.name: spoken !== "" ? spoken : title

    Item {
        id: frame
        width: root.cardW; height: root.cardH
        scale: root.pressed ? 0.98 : root.lifted ? 1.03 : 1
        Behavior on scale { NumberAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
        Rectangle {
            visible: root.focused
            anchors.fill: parent; anchors.margins: -5; radius: Tokens.rCard + 5
            color: "transparent"; border.width: 3; border.color: Tokens.accent
        }
        Loader {      // soft shadow, only under the card the pointer is on
            anchors.fill: parent
            active: root.lifted && GraphicsInfo.api !== GraphicsInfo.Software
            sourceComponent: Rectangle {
                radius: Tokens.rCard; color: "black"
                layer.enabled: true
                layer.effect: MultiEffect {
                    shadowEnabled: true; shadowColor: "black"; blurMax: 36
                    shadowOpacity: 0.6; shadowBlur: 1.0; shadowVerticalOffset: 12
                }
            }
        }
        Art { anchors.fill: parent; source: root.source; title: root.title; mask: root.mask; verticalAlignment: Image.AlignTop; decodeWidth: 640 }
        Rectangle {   // dark band behind the label and bar: deep enough that white reads on the brightest picture
            anchors.bottom: parent.bottom; width: parent.width; height: Math.round(parent.height * 0.64); radius: Tokens.rCard
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
                GradientStop { position: 0.34; color: Qt.rgba(0, 0, 0, 0.40) }
                GradientStop { position: 0.60; color: Qt.rgba(0, 0, 0, 0.72) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.88) }
            }
        }
        Rectangle {
            anchors.fill: parent; radius: Tokens.rCard; color: "transparent"
            border.width: 1; border.color: Qt.rgba(1, 1, 1, root.lifted ? 0.28 : 0.14)
        }
        // Play, on hover: made when the pointer comes onto the card, gone shortly after it leaves.
        Timer { id: playLingers; interval: Tokens.dHover + 20 }
        Loader {
            anchors.centerIn: parent; anchors.verticalCenterOffset: -10
            active: root.lifted || playLingers.running
            sourceComponent: Rectangle {
                objectName: "cardPlay"
                width: 42; height: 42; radius: 21
                color: Qt.rgba(1, 1, 1, playTap.pressed ? 0.78 : 0.94)
                property bool shown: false
                Component.onCompleted: shown = true
                opacity: shown && root.lifted ? 1 : 0
                scale: shown && root.lifted ? (playTap.pressed ? 0.94 : 1) : 0.8
                Behavior on opacity { NumberAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
                Behavior on scale { NumberAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
                Icon { visible: !root.busy; anchors.centerIn: parent; anchors.horizontalCenterOffset: 1; name: "play"; size: 21; color: "#10131A" }
                Spinner { visible: root.busy; running: root.busy; anchors.centerIn: parent; size: 20; color: "#10131A" }
                TapHandler { id: playTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: if (!root.busy) root.playClicked() }
            }
        }
        Row {
            visible: root.timeLeft !== ""
            x: 12; anchors.bottom: bar.top; anchors.bottomMargin: 7; spacing: 5
            Icon { name: "play"; size: 11; color: "white"; anchors.verticalCenter: parent.verticalCenter }
            Txt {
                objectName: "cardTimeLeft"
                // never wider than the card: long words are cut, not run past its edge
                width: Math.min(Math.ceil(implicitWidth), root.cardW - 24 - 11 - 5)
                text: root.timeLeft; color: "white"; font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        ProgressBar {
            id: bar
            x: 12; width: parent.width - 24; height: 4
            anchors.bottom: parent.bottom; anchors.bottomMargin: 11
            value: root.progress; color: "white"; trackColor: Qt.rgba(1, 1, 1, 0.32)
        }
    }
    Txt { y: root.cardH + 9; width: root.cardW; text: root.title; font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold }
    Txt { objectName: "cardSub"; y: root.cardH + 27; width: root.cardW; text: root.sub; maximumLineCount: 1; font.pixelSize: Tokens.fsSmall; color: Tokens.text2 }
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: tap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.clicked() }
    onLiftedChanged: if (!lifted) playLingers.restart()
}
