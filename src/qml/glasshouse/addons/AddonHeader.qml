import QtQuick
import Elixir 1.0
import ".."

// The head of one add-on's page: its tile, its name in large type, and under the name its status
// word and its own line. On the right, the page's own buttons as the server words them ("Test
// connection"; a calm page has no blue) and More. Under the name, when a press of the head has
// something to say: its own line (busy, done, why it did not work with "Try again").
//
// The buttons come from a keyed list (`actions`, one row per action, keyed by its id), so an
// answer that changes nothing of a button keeps it, and keeps its press under way. Each button
// owns its Ask; More has one of its own (`menuAsk`) for Check again, Turn off, Turn on and Remove.
// The line under the name speaks for whichever was pressed last. With no status word (the add-on
// is gone) none is drawn. The buttons are off while the page is locked (`blocked`), and a button
// that connects an account is off while the page waits for the browser (`waitsFor`).
//
//     AddonHeader { name: store.name; statusWords: store.status.words; actions: headerActions
//                   menuItems: store.menu; onActionAsked: function(action, ask) { page.run(ask, action) }
//                   onMenuPicked: function(id) { page.pickMore(id) } }
Item {
    id: root
    objectName: "addonHeader"
    property var words: ownWords               // the page's AddonsText
    property string icon: "grid"
    property color tone: Tokens.indigo
    property string name: ""
    property string statusWords: ""
    property string statusTone: "quiet"
    property string line: ""
    property var actions: null                 // a keyed list of the page's own buttons: id, label, kind, action
    property var menuItems: []                 // More: { id, text, destructive, enabled }
    property bool blocked: false               // another save or button of the page is out, or it is gone
    property var doneWordsFor: null            // function(actionId): the server's words for a finished button
    property var waitsFor: null                // function(action): true while that action's account is being connected
    readonly property alias menuAsk: ownMenuAsk
    property Item lineAsk: ownMenuAsk          // the Ask the line under the name speaks for
    property string lineActionId: ""           // the button that was pressed last, "" for More
    readonly property alias more: moreMenu
    signal actionAsked(var action, Item ask)
    signal menuPicked(string id)

    AddonsText { id: ownWords }
    Ask { id: ownMenuAsk }

    // The first button, for the keyboard on opening.
    function firstButton() {
        return buttons.count > 0 ? buttons.itemAt(0) : null
    }

    implicitWidth: 1144
    implicitHeight: 72 + (headLine.shown ? headLine.height + 8 : 0)
    height: implicitHeight

    IconTile {
        objectName: "addonHeaderTile"
        x: 0; y: 8
        size: 56; icon: root.icon; tone: root.tone
    }
    Column {
        id: naming
        x: 72; y: 36 - Math.round(height / 2)
        width: Math.max(0, trail.x - 72 - 16)
        spacing: 6
        Txt {
            objectName: "addonHeaderName"
            width: parent.width
            text: root.name
            font.pixelSize: 26; font.weight: Font.Bold; font.letterSpacing: -0.4
        }
        Row {
            width: parent.width
            spacing: 10
            StatusWord {
                id: statusWord
                objectName: "addonHeaderStatus"
                visible: root.statusWords !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: root.statusWords; tone: root.statusTone
            }
            Rectangle {
                visible: root.line !== "" && statusWord.visible
                width: 1; height: 14
                color: Tokens.hairlineStrong
                anchors.verticalCenter: parent.verticalCenter
            }
            Txt {
                objectName: "addonHeaderLineWords"
                visible: root.line !== ""
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - (statusWord.visible ? statusWord.width + 21 : 0))
                text: root.line
                font.pixelSize: Tokens.fsControl; color: Tokens.text2
            }
        }
    }
    Row {
        id: trail
        anchors.right: parent.right
        y: 20
        height: 32
        spacing: 8
        Repeater {
            id: buttons
            model: root.actions
            Btn {
                id: button
                required property var model
                readonly property var action: model.action
                objectName: "addonHeaderAction:" + String(model.id)
                anchors.verticalCenter: parent.verticalCenter
                text: String(model.label)
                variant: String(model.kind) === "danger" ? "destructive" : "secondary"
                busy: buttonAsk.busy
                done: buttonAsk.done
                enabled: (!root.blocked && !(typeof root.waitsFor === "function" && root.waitsFor(button.action) === true))
                         || buttonAsk.busy
                Ask { id: buttonAsk }
                onClicked: {
                    root.lineAsk = buttonAsk
                    root.lineActionId = String(model.id)
                    root.actionAsked(JSON.parse(JSON.stringify(button.action)), buttonAsk)
                }
            }
        }
        MoreMenu {
            id: moreMenu
            objectName: "addonMore"
            anchors.verticalCenter: parent.verticalCenter
            size: 32
            variant: "filled"
            items: root.menuItems
            label: root.words.moreFor(root.name)
            onPicked: function(id) {
                root.lineAsk = ownMenuAsk
                root.lineActionId = ""
                root.menuPicked(id)
            }
        }
    }
    ActionLine {
        id: headLine
        objectName: "addonHeaderLine"
        x: 72; y: 80
        width: Math.max(0, root.width - 72)
        text: root.words
        ask: root.lineAsk
        doneWords: root.lineActionId !== "" && typeof root.doneWordsFor === "function" ? root.doneWordsFor(root.lineActionId) : ""
    }
}
