import QtQuick
import ".."

// "What's wrong": the first block of an add-on's page when the add-on needs the person, is not
// working, is not set up or is off. A small label, one sentence in large type, a quieter line,
// and the one button that mends it (the page's only blue), with the button's own line under it:
// busy, done, or why it did not work with "Try again".
//
// Orange when the add-on needs the person, red when it is not working, a brighter grey when it is
// only not set up or off. The words are the words file's (whatsWrongOf); with no button the block
// says its sentence alone. A button that opens the page for finding a fault ("For fixing
// problems") sends nothing: the page's store opens that page.
//
//     WhatsWrong { tone: wrong.tone; text: wrong.text; line: wrong.line; buttonWords: wrong.buttonWords
//                  onPressed: page.runWhatsWrong(ask) }
Item {
    id: root
    objectName: "addonWhatsWrong"
    property var words: ownWords               // the page's AddonsText
    property string tone: "calm"               // orange | red | calm
    property string text: ""
    property string line: ""
    property string buttonWords: ""
    property string doneWords: ""              // the server's words for the button's finished action
    property bool blocked: false               // another save or button of the page is out, or it is gone
    readonly property alias ask: ownAsk
    readonly property alias button: button
    signal pressed()

    AddonsText { id: ownWords }
    Ask { id: ownAsk }

    readonly property color hue: tone === "orange" ? Tokens.orange : tone === "red" ? Tokens.red : Tokens.accent
    implicitWidth: 744
    implicitHeight: Math.max(column.implicitHeight + 44, 120)
    height: implicitHeight
    Accessible.role: Accessible.Grouping
    Accessible.name: words.whatsWrongLabel + ": " + text

    Rectangle {
        anchors.fill: parent; radius: Tokens.rGroup
        color: root.tone === "calm" ? Qt.rgba(1, 1, 1, 0.075) : Qt.rgba(root.hue.r, root.hue.g, root.hue.b, 0.08)
        border.width: 1
        border.color: root.tone === "calm" ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(root.hue.r, root.hue.g, root.hue.b, 0.30)
    }
    IconTile {
        x: 22; y: 22; size: 40
        icon: root.tone === "calm" ? "info" : "warning"
        tone: root.tone === "calm" ? Tokens.grey : root.hue
    }
    Column {
        id: column
        x: 78; y: 22
        width: Math.max(0, root.width - 100)
        spacing: 0
        Txt {
            objectName: "addonWhatsWrongLabel"
            text: root.words.whatsWrongLabel
            font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold
            color: root.tone === "orange" ? Tokens.orange : root.tone === "red" ? Tokens.redText : Tokens.text2
        }
        Item { width: 1; height: 4 }
        Txt {
            objectName: "addonWhatsWrongText"
            width: parent.width
            text: root.text
            font.pixelSize: Tokens.fsTitle3; font.weight: Font.DemiBold
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
        Item { visible: root.line !== ""; width: 1; height: 4 }
        Txt {
            objectName: "addonWhatsWrongSentenceLine"
            visible: root.line !== ""
            width: parent.width
            text: root.line
            font.pixelSize: Tokens.fsControl; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
        Item { visible: root.buttonWords !== ""; width: 1; height: 16 }
        Btn {
            id: button
            objectName: "addonWhatsWrongAction"
            visible: root.buttonWords !== ""
            text: root.buttonWords
            variant: "primary"
            busy: ownAsk.busy
            done: ownAsk.done
            enabled: !root.blocked || ownAsk.busy
            onClicked: root.pressed()
        }
        Item { visible: whyLine.shown; width: 1; height: 8 }
        ActionLine {
            id: whyLine
            objectName: "addonWhatsWrongLine"
            width: parent.width
            text: root.words
            ask: ownAsk
            doneWords: root.doneWords
        }
    }
}
