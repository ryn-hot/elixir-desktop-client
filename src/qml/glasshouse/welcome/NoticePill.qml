import QtQuick
import ".."

// A calm note under the line of welcome: not a problem, so not red. A soft blue pill, a blue mark
// at the start and the words, which wrap at the card's width. It takes no press.
//
//   text   the words; "" hides it
//   icon   the mark: "info", or "check" for a thing that worked
Item {
    id: root
    objectName: "welcomeNotice"
    property string text: ""
    property string icon: "info"

    visible: text !== ""
    implicitWidth: 340
    implicitHeight: words.height + 20
    Accessible.role: Accessible.AlertMessage
    Accessible.name: text

    Rectangle {
        objectName: "welcomeNoticePill"
        anchors.fill: parent; radius: Tokens.rControl
        color: Tokens.accentSoft
        border.width: 1; border.color: Qt.rgba(Tokens.accent.r, Tokens.accent.g, Tokens.accent.b, 0.22)
    }
    Icon {
        objectName: "welcomeNoticeIcon"
        x: 12; y: 11
        name: root.icon; size: 14; color: Tokens.accentText; strokeWidth: 2.0
    }
    Txt {
        id: words
        objectName: "welcomeNoticeText"
        x: 12 + 14 + 8; y: 10
        width: Math.max(0, root.width - x - 12)
        text: root.text
        font.pixelSize: Tokens.fsControl
        wrapMode: Text.WordWrap; elide: Text.ElideNone
        lineHeight: 1.08
    }
}
