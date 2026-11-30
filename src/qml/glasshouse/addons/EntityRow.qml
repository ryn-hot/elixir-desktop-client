import QtQuick
import QtQuick.Controls
import ".."

// One row of a list on an add-on's page, 58 tall: a title, one line under it, perhaps a status
// word, and its own small buttons on the right. It comes in four forms (`form`):
//   entity  a row the server sends in a section (a download in a queue): the server's title,
//           its subtitle as the strong lead, its details joined "  ·  " as the line; its first
//           action as a button (red for a dangerous one), the others in More. A press asks the
//           page to run it (`runAsked(action)`, a copy of the server's action).
//   key     a saved key: a lock, the key's name, the day it was added, "Saved", "Replace…" and
//           "Remove…" (`replaceAsked`, `removeAsked`, with the key's id).
//   extra   a set's extra: a lock, its title, its description, its status word and its button
//           ("Add key", `extraAsked`); an extra that only opens its page presses as a whole
//           (`openAsked`).
//   empty   a quiet grey sentence standing for an empty list ("No servers yet."), 52 tall.
// Every press runs under the row's own Ask (`ask`), which the page hands to the store: the
// pressed button goes busy, then done or back, and the row's own line under it says why it did
// not work, with "Try again", or the server's words for a finished action (`doneWords`), or a
// standing note (`note`). The row grows to make room for that line.
//
// While the page is locked (a save or button is out, or the add-on is gone) the row's buttons
// are off, but for the one pressed; a button that connects an account is off while the page
// waits for the browser. More stays live while its own row is busy, so that the keyboard stays
// on it; its entries are dimmed then and cannot be picked. A title or a line too long for its
// room is cut, and shown whole on hover.
//
//     EntityRow { form: "entity"; sectionId: section.id; rowId: model.id; title: model.title
//                 lead: model.subtitle; details: model.details; actions: model.actions
//                 store: page.store; onRunAsked: function(action) { page.run(ask, action) } }
Item {
    id: root
    property string form: "entity"          // entity | key | extra | empty
    property string sectionId: ""
    property string rowId: ""               // the entity's id, the key's secretId, the extra's extensionId
    property string title: ""
    property string lead: ""                // a short strong word before the line ("Downloading · 18%")
    property string line: ""
    property var details: []                // an entity's details, joined into the line
    property var actions: []                // an entity's actions
    property string statusWords: ""
    property string statusTone: "good"
    property string actionWords: ""         // the extra's button
    property string extraAction: ""         // the extra's own action: "open" makes the row open its page
    property string doneWords: ""           // the server's words for the action that finished
    property string note: ""                // a standing line on the row
    property string noteTone: ""
    property bool last: false
    property var store: null                // the page's AddonStore
    property var words: store !== null && store.text ? store.text : ownWords
    property bool blocked: store !== null && store.locked === true && !ownAsk.busy
    readonly property alias ask: ownAsk
    property string pressedWhich: ""        // action | second | menu: what the last press was

    signal runAsked(var action)
    signal replaceAsked(string secretId)
    signal removeAsked(string secretId)
    signal extraAsked(string extensionId)
    signal openAsked(string extensionId)
    signal actionPressed()
    signal secondActionPressed()
    signal menuPicked(string id)

    AddonsText { id: ownWords }
    Ask { id: ownAsk }

    function said(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function listOf(value) {
        return value !== null && value !== undefined && typeof value === "object" && typeof value.length === "number" ? value : []
    }
    function copy(value) {
        return value === undefined || value === null ? null : JSON.parse(JSON.stringify(value))
    }
    // The page waits for the browser to connect the account this action would connect again.
    function waits(action) {
        return action !== null && action !== undefined && store !== null && typeof store.waitsForAccount === "function"
               && store.waitsForAccount(action) === true
    }
    readonly property bool isEmpty: form === "empty"
    readonly property var actionList: listOf(actions)
    readonly property var firstAction: form === "entity" && actionList.length > 0 ? actionList[0] : null
    readonly property string shownLine: {
        if (form !== "entity" || listOf(details).length === 0) {
            return line
        }
        var parts = []
        var list = listOf(details)
        for (var i = 0; i < list.length; ++i) {
            if (said(list[i]) !== "") {
                parts.push(said(list[i]))
            }
        }
        return parts.join("  ·  ")
    }
    readonly property string shownStatus: form === "key" ? words.savedWords : statusWords
    readonly property string shownTone: form === "key" ? "good" : statusTone
    readonly property string mainWords: form === "entity" ? (firstAction !== null ? said(firstAction.label) : "")
        : form === "key" ? words.removeWords
        : form === "extra" ? actionWords
        : ""
    readonly property string mainVariant: form === "entity" && firstAction !== null && said(firstAction.kind) === "danger" ? "destructive" : "secondary"
    readonly property string secondWords: form === "key" ? words.secretButton("saved") : ""
    readonly property var menuItems: {
        var out = []
        if (form !== "entity") {
            return out
        }
        for (var i = 1; i < actionList.length; ++i) {
            var one = actionList[i]
            if (one) {
                out.push({ id: said(one.id), text: said(one.label), destructive: said(one.kind) === "danger",
                           enabled: !root.blocked && !ownAsk.busy && !root.waits(one) })
            }
        }
        return out
    }
    readonly property string tileIcon: form === "key" || form === "extra" ? "lock" : ""
    readonly property bool opens: form === "extra" && extraAction === "open"

    readonly property string baseName: form === "entity" ? "addonEntity:" + sectionId + ":" + rowId
        : form === "key" ? "addonKey:" + rowId
        : form === "extra" ? "addonExtra:" + rowId
        : form === "empty" && sectionId !== "" ? "addonSectionEmpty:" + sectionId
        : ""
    readonly property string mainName: form === "entity" ? "addonEntityAction:" + sectionId + ":" + rowId
        : form === "key" ? "addonKeyRemove:" + rowId
        : form === "extra" ? "addonExtraAction:" + rowId
        : ""
    readonly property string lineName: form === "entity" ? "addonEntityLine:" + sectionId + ":" + rowId
        : form === "key" ? "addonKeyLine:" + rowId
        : form === "extra" ? "addonExtraLine:" + rowId
        : ""

    objectName: baseName
    implicitWidth: 744
    readonly property real bodyHeight: isEmpty ? 52 : 58
    implicitHeight: bodyHeight + (ownLine.shown ? ownLine.height + 10 : 0)
    height: implicitHeight
    Accessible.role: opens ? Accessible.Button : Accessible.ListItem
    Accessible.name: shownStatus !== "" ? title + ", " + shownStatus : title
    Accessible.description: shownLine
    activeFocusOnTab: opens
    Keys.onReturnPressed: if (opens) openAsked(rowId)
    Keys.onEnterPressed: if (opens) openAsked(rowId)
    Keys.onSpacePressed: if (opens) openAsked(rowId)

    function pressMain() {
        pressedWhich = "action"
        actionPressed()
        if (form === "entity" && firstAction !== null) {
            runAsked(copy(firstAction))
        } else if (form === "key") {
            removeAsked(rowId)
        } else if (form === "extra") {
            extraAsked(rowId)
        }
    }
    function pressSecond() {
        pressedWhich = "second"
        secondActionPressed()
        if (form === "key") {
            replaceAsked(rowId)
        }
    }
    function pick(id) {
        pressedWhich = "menu"
        menuPicked(id)
        for (var i = 0; i < actionList.length; ++i) {
            if (actionList[i] && said(actionList[i].id) === id) {
                runAsked(copy(actionList[i]))
                return
            }
        }
    }

    Rectangle {   // focus ring of a row that opens as a whole
        visible: root.opens && root.activeFocus
        x: 3; y: 3; width: parent.width - 6; height: root.bodyHeight - 6
        radius: Tokens.rControl
        color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
    }
    IconTile {
        visible: root.tileIcon !== "" && !root.isEmpty
        x: 18; y: Math.round((root.bodyHeight - height) / 2)
        size: 32; icon: root.tileIcon; tone: Tokens.grey
    }
    readonly property int textX: tileIcon !== "" ? 62 : 18
    Txt {
        objectName: "entityRowEmpty"
        visible: root.isEmpty
        x: 18; width: parent.width - 36
        y: Math.round((root.bodyHeight - height) / 2)
        text: root.title; font.pixelSize: Tokens.fsControl; color: Tokens.text3
    }
    Column {
        visible: !root.isEmpty
        x: root.textX
        y: Math.round((root.bodyHeight - height) / 2)
        width: trail.x - root.textX - 16
        spacing: 3
        Txt {
            id: titleText
            objectName: "entityRowTitle"
            width: parent.width; text: root.title; font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
            HoverHandler { id: titleHover }
            ToolTip.visible: titleHover.hovered && titleText.truncated
            ToolTip.text: titleText.text
            ToolTip.delay: 700
        }
        Row {
            width: parent.width
            spacing: 8
            visible: leadText.visible || lineText.text !== ""
            Txt {
                id: leadText
                objectName: "entityRowLead"
                visible: root.lead !== ""
                width: Math.min(implicitWidth, parent.width)
                text: root.lead; font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold; color: Tokens.text
            }
            Txt {
                id: lineText
                objectName: "entityRowLine"
                width: Math.max(0, parent.width - (leadText.visible ? leadText.width + 8 : 0))
                text: root.shownLine; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                HoverHandler { id: lineHover }
                ToolTip.visible: lineHover.hovered && lineText.truncated
                ToolTip.text: lineText.text
                ToolTip.delay: 700
            }
        }
    }
    Row {
        id: trail
        visible: !root.isEmpty
        anchors.right: parent.right; anchors.rightMargin: 12
        y: Math.round((root.bodyHeight - height) / 2)
        height: 32
        spacing: 8
        StatusWord {
            objectName: "entityRowStatus"
            visible: root.shownStatus !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.shownStatus; tone: root.shownTone
        }
        Item { visible: root.shownStatus !== "" && (root.mainWords !== "" || root.menuItems.length > 0); width: 8; height: 1 }
        Btn {
            objectName: root.form === "key" ? "addonKeyReplace:" + root.rowId : "entityRowSecond"
            visible: root.secondWords !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.secondWords
            busy: ownAsk.busy && root.pressedWhich === "second"
            done: ownAsk.done && root.pressedWhich === "second"
            enabled: (!root.blocked && !ownAsk.busy) || (ownAsk.busy && root.pressedWhich === "second")
            onClicked: root.pressSecond()
        }
        Btn {
            objectName: root.mainName
            visible: root.mainWords !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.mainWords
            variant: root.mainVariant
            busy: ownAsk.busy && root.pressedWhich === "action"
            done: ownAsk.done && root.pressedWhich === "action"
            enabled: (!root.blocked && !ownAsk.busy && !root.waits(root.firstAction)) || (ownAsk.busy && root.pressedWhich === "action")
            onClicked: root.pressMain()
        }
        Spinner {
            visible: ownAsk.busy && root.pressedWhich === "menu"
            anchors.verticalCenter: parent.verticalCenter
            size: 13; color: Tokens.text2
        }
        MoreMenu {
            objectName: root.form === "entity" ? "addonEntityMore:" + root.sectionId + ":" + root.rowId : "entityRowMore"
            visible: root.menuItems.length > 0
            anchors.verticalCenter: parent.verticalCenter
            size: 32
            items: root.menuItems
            label: root.words.moreFor(root.title)
            onPicked: function(id) { root.pick(id) }
        }
        Icon {
            visible: root.opens
            anchors.verticalCenter: parent.verticalCenter
            name: "chevron-right"; size: 13; strokeWidth: 2.2; color: Tokens.text3
        }
    }
    ActionLine {
        id: ownLine
        objectName: root.lineName
        x: root.textX
        y: root.bodyHeight - 4
        width: parent.width - root.textX - 18
        text: root.words
        ask: ownAsk
        doneWords: root.pressedWhich === "menu" || root.pressedWhich === "action" ? root.doneWords : ""
        words: root.note
        tone: root.noteTone
    }
    Rectangle {
        visible: !root.last
        x: root.isEmpty ? 18 : root.textX
        width: parent.width - x - 18; height: 1
        anchors.bottom: parent.bottom
        color: Tokens.hairline
    }
    HoverHandler { enabled: root.opens; cursorShape: Qt.PointingHandCursor }
    TapHandler {
        enabled: root.opens
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.openAsked(root.rowId)
    }
}
