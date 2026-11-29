import QtQuick
import ".."

// The next-episode card: "Next episode", the title, "S2 · E5", the words under them and its two
// buttons, with a small picture when the page has one. Bottom right, 360 wide (the page makes it
// 320 in a narrow window). It stays on screen when the controls hide. A press on the card's
// body stops here, so it does not also pause the film under it.
//
//   title, line         the episode's title and its number ("S2 · E5")
//   status              the words under them ("Plays in 8 seconds", "Autoplay is off", "Paused")
//   art                 a picture's address, "" for none
//   countdown           the seconds left before it plays, -1 for none
//   countdownFrom       the count's start; with both, a ring beside the words fills as the
//                       seconds go, as drawn
//   canPlay             false greys "Play now" out
//   showCancel          whether the second button shows: the page says when
//   cancelText          the second button's words, "Cancel" by default ("Hide" when no
//                       countdown runs: the page says)
//   playRequested()     "Play now"
//   cancelRequested()   the second button
Item {
    id: root
    objectName: "playerNextCard"
    property string title: ""
    property string line: ""
    property string status: ""
    property string art: ""
    property int countdown: -1
    property int countdownFrom: -1
    property bool canPlay: true
    property bool showCancel: false
    property string cancelText: "Cancel"
    signal playRequested()
    signal cancelRequested()

    width: 360
    height: 16 + 63 + 14 + 32 + 16
    Accessible.role: Accessible.Grouping
    Accessible.name: "Next episode: " + [title, line, status].filter(function(w) { return w !== "" }).join(", ")

    readonly property bool hasArt: art !== ""
    readonly property bool counting: countdown >= 0 && countdownFrom > 0

    PressShield { anchors.fill: parent }
    PlayerGlass { anchors.fill: parent; radius: Tokens.rPanel }

    // The picture is built only when there is one.
    Loader {
        active: root.hasArt
        visible: active
        x: 16; y: 16; width: 112; height: 63
        sourceComponent: Item {
            objectName: "playerNextArt"
            Art { anchors.fill: parent; radius: 6; source: root.art; title: root.title; decodeWidth: 224 }
            Rectangle { anchors.fill: parent; radius: 6; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10) }
        }
    }
    Column {
        x: root.hasArt ? 16 + 112 + 14 : 16; y: 16; width: root.width - x - 16
        spacing: 2
        Txt { text: "Next episode"; font.pixelSize: Tokens.fsCaption; font.weight: Font.DemiBold; color: Tokens.text2; height: 16 }
        Txt { objectName: "playerNextTitle"; width: parent.width; text: root.title; font.pixelSize: Tokens.fsHeadline; font.weight: Font.DemiBold }
        Txt { objectName: "playerNextLine"; width: parent.width; text: root.line; font.pixelSize: Tokens.fsSmall; color: Tokens.text2 }
    }
    Item {
        x: 16; y: 16 + 63 + 14; width: root.width - 32; height: 32
        ProgressRing {
            id: ring
            objectName: "playerNextRing"
            visible: root.counting
            anchors.verticalCenter: parent.verticalCenter
            size: 22; thickness: 2.5
            value: root.counting ? Math.max(0, Math.min(1, 1 - root.countdown / root.countdownFrom)) : 0
            color: Tokens.text; trackColor: Tokens.text4
        }
        Txt {
            objectName: "playerNextStatus"
            x: root.counting ? ring.width + 8 : 0
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, parent.width - buttons.width - 10 - x)
            text: root.status
            font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium
            font.features: { "tnum": 1 }
            // Bright only while a countdown runs; the second button shows for other reasons too.
            color: root.countdown >= 0 ? Tokens.text : Tokens.text2
            wrapMode: Text.WordWrap; maximumLineCount: 2
        }
        Row {
            id: buttons
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Btn {
                objectName: "playerNextPlay"
                text: "Play now"; variant: "primary"
                enabled: root.canPlay
                onClicked: root.playRequested()
            }
            Btn {
                objectName: "playerNextCancel"
                visible: root.showCancel
                text: root.cancelText; variant: "secondary"
                onClicked: root.cancelRequested()
            }
        }
    }
}
