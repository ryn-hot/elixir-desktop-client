import QtQuick
import Elixir 1.0
import ".."

// One section of the server's page for an add-on, as a group of the page, set as Settings sets
// its groups: the section's title as sent (with the count of its rows), its own buttons as quiet
// buttons on the title's right, then the kit's group holding, in this order, its notices, its
// settings and its rows; an empty section says so in one quiet row ("No servers yet."). Under the
// group, the line of the section's own buttons (busy, done, why not with "Try again") and the
// section's note ("Changes are saved as you make them."). The section's description is not drawn.
// A title too long for the room the buttons leave it is cut before them.
//
// The section's buttons are off while the page is locked (another save or button is out, or the
// add-on is gone), and a button that connects an account is off while the page waits for the
// browser.
//
// The account section is drawn as the account form (AccountGroup). A section of links alone goes
// on the right of the page (`links`): its buttons, each with an arrow, in a padded group.
//
// The section owns four keyed lists, fed from its row whenever the row changes: its settings, its
// rows, its notices and its buttons. Nothing inside it is drawn from a plain list, so an answer
// that changes one row's words keeps every other row's object, its typed words and the keyboard.
//
//     AddonSection { sectionId: model.id; title: model.title; fields: model.fields; ...
//                    store: page.store; onRunAsked: function(action, ask) { page.run(ask, action) } }
Column {
    id: root
    property string sectionId: ""
    property string title: ""
    property bool isAccount: false
    property var fields: []
    property var entities: []
    property var notices: []
    property var actions: []
    property string emptyWords: ""
    property string countWords: ""
    property string note: ""
    property bool links: false                 // a section of links alone, drawn on the right
    property var store: null                   // the page's AddonStore
    property var words: store !== null && store.text ? store.text : ownWords
    readonly property bool blocked: store !== null && store.locked === true
    // The page waits for the browser to connect the account this action would connect again.
    function waits(action) {
        return action !== null && action !== undefined && store !== null && typeof store.waitsForAccount === "function"
               && store.waitsForAccount(action) === true
    }
    // The Ask the line under the group speaks for: the section's button pressed last.
    property Item lineAsk: null
    property string lineActionId: ""
    signal runAsked(var action, Item ask)
    signal secretAsked(var field, Item ask)

    AddonsText { id: ownWords }

    objectName: sectionId !== "" ? "addonSection:" + sectionId : ""
    width: 744
    spacing: 0

    // ---- the section's own keyed lists ----

    KeyedListModel { id: fieldList; keyFields: ["id"]; fields: ["id", "field"] }
    KeyedListModel { id: entityList; keyFields: ["id"]; fields: ["id", "title", "subtitle", "details", "actions"] }
    KeyedListModel { id: noticeList; keyFields: ["code"]; fields: ["code", "severity", "title", "message", "action"] }
    KeyedListModel { id: actionList; keyFields: ["id"]; fields: ["id", "label", "kind", "action"] }
    readonly property alias fieldRows: fieldList
    readonly property alias entityRows: entityList
    readonly property alias noticeRows: noticeList
    readonly property alias actionRows: actionList

    function said(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function listOf(value) {
        return value !== null && value !== undefined && typeof value === "object" && typeof value.length === "number" ? value : []
    }
    function copy(value) {
        return value === undefined || value === null ? null : JSON.parse(JSON.stringify(value))
    }
    function feedFields() {
        var given = listOf(fields), rows = []
        for (var i = 0; i < given.length; ++i) {
            if (given[i]) {
                rows.push({ id: said(given[i].id), field: copy(given[i]) })
            }
        }
        fieldList.setItems(rows)
    }
    function feedEntities() {
        var given = listOf(entities), rows = []
        for (var i = 0; i < given.length; ++i) {
            var one = given[i]
            if (one) {
                rows.push({ id: said(one.id), title: said(one.title), subtitle: said(one.subtitle),
                            details: copy(listOf(one.details).slice()) || [], actions: copy(listOf(one.actions).slice()) || [] })
            }
        }
        entityList.setItems(rows)
    }
    function feedNotices() {
        var given = listOf(notices), rows = []
        for (var i = 0; i < given.length; ++i) {
            var one = given[i]
            if (one) {
                rows.push({ code: said(one.code) !== "" ? said(one.code) : "notice" + i, severity: said(one.severity),
                            title: said(one.title), message: said(one.message), action: copy(one.action) })
            }
        }
        noticeList.setItems(rows)
    }
    function feedActions() {
        var given = listOf(actions), rows = []
        for (var i = 0; i < given.length; ++i) {
            var one = given[i]
            if (one) {
                rows.push({ id: said(one.id), label: said(one.label), kind: said(one.kind), action: copy(one) })
            }
        }
        actionList.setItems(rows)
    }
    onFieldsChanged: feedFields()
    onEntitiesChanged: feedEntities()
    onNoticesChanged: feedNotices()
    onActionsChanged: feedActions()
    Component.onCompleted: {
        feedFields()
        feedEntities()
        feedNotices()
        feedActions()
    }

    readonly property int rowCount: noticeList.count + (isAccount ? (fieldList.count > 0 ? 1 : 0) : fieldList.count) + entityList.count
    readonly property bool empty: rowCount === 0

    function pressed(action, ask, id) {
        lineAsk = ask
        lineActionId = id
        runAsked(copy(action), ask)
    }

    // ---- the title, and the section's own buttons on its right ----
    Item {
        width: parent.width; height: 32
        SectionHeader {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - (sectionButtons.visible && sectionButtons.width > 0 ? sectionButtons.width + 12 : 0)
            small: true
            title: root.title
            detail: root.countWords
        }
        Row {
            id: sectionButtons
            visible: !root.links
            anchors.right: parent.right; anchors.rightMargin: -6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Repeater {
                model: root.links ? null : actionList
                Btn {
                    id: sectionButton
                    required property var model
                    readonly property var action: model.action
                    objectName: "addonSectionAction:" + root.sectionId + ":" + String(model.id)
                    text: String(model.label)
                    variant: "quiet"
                    busy: buttonAsk.busy
                    done: buttonAsk.done
                    enabled: (!root.blocked && !root.waits(sectionButton.action)) || buttonAsk.busy
                    Ask { id: buttonAsk }
                    onClicked: root.pressed(sectionButton.action, buttonAsk, String(model.id))
                }
            }
        }
    }
    Item { width: 1; height: 4 }

    // ---- a section of links: its buttons in a padded group ----
    Group {
        visible: root.links
        width: parent.width
        Item {
            width: parent.width
            height: visible ? linkColumn.implicitHeight + 36 : 0
            visible: root.links
            Column {
                id: linkColumn
                x: 18; y: 18
                width: parent.width - 36
                spacing: 14
                Repeater {
                    model: root.links ? actionList : null
                    Column {
                        id: linkHolder
                        required property var model
                        readonly property var action: model.action
                        width: linkColumn.width
                        spacing: 6
                        Ask { id: linkAsk }
                        Btn {
                            objectName: "addonRightAction:" + root.sectionId + ":" + String(linkHolder.model.id)
                            icon: "arrow-right"
                            text: String(linkHolder.model.label)
                            busy: linkAsk.busy
                            done: linkAsk.done
                            enabled: !root.blocked || linkAsk.busy
                            onClicked: root.runAsked(root.copy(linkHolder.action), linkAsk)
                        }
                        ActionLine {
                            width: parent.width
                            text: root.words
                            ask: linkAsk
                        }
                    }
                }
            }
        }
    }

    // ---- the rows: notices, settings (or the account form), list rows ----
    Group {
        id: group
        visible: !root.links
        width: parent.width
        Repeater {
            model: root.links ? null : noticeList
            NoticeLine {
                id: noticeRow
                required property var model
                required property int index
                width: group.width
                sectionId: root.sectionId
                code: String(model.code)
                severity: String(model.severity)
                title: String(model.title)
                message: String(model.message)
                action: model.action === undefined ? null : model.action
                store: root.store
                words: root.words
                last: index === noticeList.count - 1 && fieldList.count === 0 && entityList.count === 0
                doneWords: noticeRow.action && root.store ? root.store.doneWordsFor(root.said(noticeRow.action.id)) : ""
                onRunAsked: function(action) { root.runAsked(action, noticeRow.ask) }
            }
        }
        Repeater {
            model: root.links || root.isAccount ? null : fieldList
            FieldRow {
                id: fieldRow
                required property var model
                required property int index
                width: group.width
                field: model.field
                sectionId: root.sectionId
                store: root.store
                words: root.words
                last: index === fieldList.count - 1 && entityList.count === 0
                onSecretAsked: function(field, ask) { root.secretAsked(field, ask) }
            }
        }
        Loader {
            active: !root.links && root.isAccount && fieldList.count > 0
            visible: active
            width: group.width
            sourceComponent: AccountGroup {
                width: group.width
                sectionId: root.sectionId
                fieldRows: fieldList
                fields: root.fields
                store: root.store
                words: root.words
                last: entityList.count === 0
                onSecretAsked: function(field, ask) { root.secretAsked(field, ask) }
            }
        }
        Repeater {
            model: root.links ? null : entityList
            EntityRow {
                id: entityRow
                required property var model
                required property int index
                property string ranId: ""
                width: group.width
                form: "entity"
                sectionId: root.sectionId
                rowId: String(model.id)
                title: String(model.title)
                lead: String(model.subtitle)
                details: model.details
                actions: model.actions
                store: root.store
                words: root.words
                last: index === entityList.count - 1
                doneWords: root.store && entityRow.ranId !== "" ? root.store.doneWordsFor(entityRow.ranId) : ""
                onRunAsked: function(action) {
                    entityRow.ranId = root.said(action ? action.id : "")
                    root.runAsked(action, entityRow.ask)
                }
            }
        }
        EntityRow {
            visible: root.empty && !root.links
            width: group.width
            form: "empty"
            sectionId: visible ? root.sectionId : ""
            title: root.emptyWords
            words: root.words
            last: true
        }
    }

    // ---- the section buttons' line, and the note ----
    Item { visible: sectionLine.shown; width: 1; height: 8 }
    ActionLine {
        id: sectionLine
        objectName: "addonSectionLine:" + root.sectionId
        x: 2
        width: parent.width - 4
        text: root.words
        ask: root.lineAsk
        doneWords: root.store && root.lineActionId !== "" ? root.store.doneWordsFor(root.lineActionId) : ""
    }
    Item { visible: root.note !== "" && !root.links; width: 1; height: 10 }
    Row {
        visible: root.note !== "" && !root.links
        x: 2
        spacing: 7
        Icon { name: "check-circle"; size: 14; color: Tokens.text3; anchors.verticalCenter: parent.verticalCenter }
        Txt {
            objectName: "addonSectionNote"
            anchors.verticalCenter: parent.verticalCenter
            text: root.note
            font.pixelSize: Tokens.fsSmall; color: Tokens.text3
        }
    }
}
