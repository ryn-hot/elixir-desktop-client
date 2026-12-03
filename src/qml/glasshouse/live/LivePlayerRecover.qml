import QtQuick
import ".."
import "../player" as Player

// The Live player getting the picture back by itself: the spinning glass disc over the last
// picture, and under it one glass card with what is happening, when the next try is, and the two
// things a person can do: "Try now" (live only while the player waits to try again) and "Stop
// trying". Presses on the card stop there, not on the picture under it.
//
// In:  heading ("Connecting again…"), countdown ("Trying again in 4 s"), tryNowText,
//      stopText, tryNowLive (whether "Try now" can be pressed).
// Signals: tryNowRequested(), stopRequested().
// The keyboard: when "Try now" turns not live while it holds the keyboard (pressed from the
// keyboard, or the wait ending by itself), the keyboard goes to "Stop trying", so it is not lost.
Item {
    id: root
    objectName: "liveRecover"
    property string heading: ""
    property string countdown: ""
    property string tryNowText: "Try now"
    property string stopText: "Stop trying"
    property bool tryNowLive: true
    signal tryNowRequested()
    signal stopRequested()
    // "Try now" holds the keyboard, or held it when it turned not live.
    property bool keysOnTryNow: false

    readonly property real disc: 72
    width: Math.max(disc, card.width)
    height: disc + 12 + card.height
    Accessible.role: Accessible.AlertMessage
    Accessible.name: countdown !== "" ? heading + " " + countdown : heading

    Item {
        width: root.disc; height: root.disc
        anchors.horizontalCenter: parent.horizontalCenter
        Player.PlayerGlass { anchors.fill: parent; radius: width / 2 }
        Spinner { anchors.centerIn: parent; size: 32; color: "white"; running: root.visible }
    }
    Item {
        id: card
        y: root.disc + 12
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(column.implicitWidth, buttons.implicitWidth) + 40
        height: column.implicitHeight + 36
        PressShield { anchors.fill: parent }
        Player.PlayerGlass { anchors.fill: parent; radius: Tokens.rGroup; strong: true }
        Column {
            id: column
            anchors.horizontalCenter: parent.horizontalCenter
            y: 18
            spacing: 0
            Txt {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.heading; font.pixelSize: Tokens.fsHeadline; font.weight: Font.DemiBold
                elide: Text.ElideNone
            }
            Item { width: 1; height: 4 }
            Txt {
                objectName: "liveReconnectCountdown"
                visible: root.countdown !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.countdown; font.pixelSize: Tokens.fsControl; color: Tokens.text2
                font.features: { "tnum": 1 }
                elide: Text.ElideNone
            }
            Item { width: 1; height: 16 }
            Row {
                id: buttons
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                Btn {
                    objectName: "liveRecoveryRetryNow"
                    text: root.tryNowText; variant: "primary"
                    enabled: root.tryNowLive
                    onClicked: root.tryNowRequested()
                    // A button that turns not live loses the keyboard while already not live:
                    // that loss is remembered, any other is not.
                    onActiveFocusChanged: {
                        if (activeFocus) {
                            root.keysOnTryNow = true
                        } else if (enabled) {
                            root.keysOnTryNow = false
                        }
                    }
                    onEnabledChanged: {
                        if (enabled) {
                            root.keysOnTryNow = activeFocus
                        } else if (activeFocus || root.keysOnTryNow) {
                            root.keysOnTryNow = false
                            stopButton.forceActiveFocus()
                        }
                    }
                }
                Btn {
                    id: stopButton
                    objectName: "liveRecoveryCancel"
                    text: root.stopText; variant: "secondary"
                    onClicked: root.stopRequested()
                }
            }
        }
    }
}
