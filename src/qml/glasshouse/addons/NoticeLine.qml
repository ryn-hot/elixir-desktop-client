import QtQuick
import ".."

// One notice of a section of the server's page, as a row of its group: a small mark by how
// serious it is (info; warning in orange; an error in red), the notice's title and message as
// the server sends them, and its action as a button when it has one (red for a dangerous one).
// A press asks the page to run the action (`runAsked`, a copy of it) under the row's own Ask
// (`ask`): the button goes busy, then done or back, and the row's own line says why it did not
// work, with "Try again". The button is off while the page is locked (a save or button is out,
// or the add-on is gone), and, for a button that connects an account, while the page waits for
// the browser.
//
//     NoticeLine { sectionId: section.id; code: model.code; severity: model.severity
//                  title: model.title; message: model.message; action: model.action
//                  store: page.store; onRunAsked: function(action) { page.run(ask, action) } }
Item {
    id: root
    property string sectionId: ""
    property string code: ""
    property string severity: "info"
    property string title: ""
    property string message: ""
    property var action: null               // the server's action, or null
    property string doneWords: ""
    property bool last: false
    property var store: null                // the page's AddonStore
    property var words: store !== null && store.text ? store.text : ownWords
    property bool blocked: store !== null && store.locked === true && !ownAsk.busy
    readonly property bool waits: hasAction && store !== null && typeof store.waitsForAccount === "function"
                                  && store.waitsForAccount(action) === true
    readonly property alias ask: ownAsk
    signal runAsked(var action)

    AddonsText { id: ownWords }
    Ask { id: ownAsk }

    function said(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    readonly property bool hasAction: action !== null && action !== undefined && typeof action === "object" && said(action.label) !== ""
    readonly property bool serious: severity === "error" || severity === "danger"
    readonly property bool warned: severity === "warning" || severity === "attention"

    objectName: "addonNotice:" + sectionId + ":" + code
    implicitWidth: 744
    implicitHeight: Math.max(58, Math.max(texts.height, button.visible ? button.height : 0) + 28)
                    + (ownLine.shown ? ownLine.height + 6 : 0)
    height: implicitHeight
    Accessible.role: Accessible.StaticText
    Accessible.name: title
    Accessible.description: message

    Icon {
        objectName: "noticeIcon"
        x: 18; y: 17
        name: root.serious || root.warned ? "warning" : "info"
        size: 14; strokeWidth: 2.0
        color: root.serious ? Tokens.redText : root.warned ? Tokens.orange : Tokens.text2
    }
    Column {
        id: texts
        x: 42; y: 14
        width: Math.max(0, (button.visible ? button.x - 16 : root.width - 18) - x)
        spacing: 3
        Txt {
            objectName: "noticeTitle"
            width: parent.width; text: root.title
            font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
        Txt {
            objectName: "noticeMessage"
            visible: root.message !== ""
            width: parent.width; text: root.message
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
    }
    Btn {
        id: button
        objectName: "addonNoticeAction:" + root.sectionId + ":" + root.code
        visible: root.hasAction
        anchors.right: parent.right; anchors.rightMargin: 12
        y: 13
        text: root.hasAction ? root.said(root.action.label) : ""
        variant: root.hasAction && root.said(root.action.kind) === "danger" ? "destructive" : "secondary"
        busy: ownAsk.busy
        done: ownAsk.done
        enabled: (!root.blocked && !root.waits) || ownAsk.busy
        onClicked: root.runAsked(JSON.parse(JSON.stringify(root.action)))
    }
    ActionLine {
        id: ownLine
        x: 42
        y: Math.max(texts.y + texts.height, button.visible ? button.y + button.height : 0) + 8
        width: parent.width - x - 18
        text: root.words
        ask: ownAsk
        doneWords: root.doneWords
    }
    Rectangle {
        visible: !root.last
        x: 18; width: parent.width - 36; height: 1
        anchors.bottom: parent.bottom
        color: Tokens.hairline
    }
}
