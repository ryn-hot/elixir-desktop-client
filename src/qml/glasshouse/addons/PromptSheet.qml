import QtQuick
import ".."

// The sheet for the values an action of the server's page asks for before it runs (the action's
// `params.promptFields`): its title and its button are the server's words as sent
// (`promptTitle`, `submitLabel`), else the action's label. One row per field, in order: words
// and numbers in a field (the server's value to start), a password or secret in the key field
// (dots, the eye), a switch (it flips at once here: nothing is sent until the button), a choice.
//
//     promptSheet.start({ action: copy, ask: button.ask,
//                         send: function(ask, values) {
//                             return store.continueAction(ask, copy, store.mergeParams(copy, values)).road !== ""
//                         } })
//
// On the button: a required field left empty says so under it (a required choice left empty,
// under them all: "Choose <name>.") and nothing is sent; else the
// values are read ({ fieldId: value }, a number field as a number when it reads as one), every
// hidden field is emptied at once, and `send(ask, values)` is called. The first answer ending
// well closes the sheet; otherwise it stays, the hidden fields empty, the reason under them all.
Sheet {
    id: root
    objectName: "promptSheet"
    width: 560

    property var words: ownWords            // the page's AddonsText
    property var action: null               // a copy of the server's action
    property var send: null                 // function(ask, values): true when something was sent
    property bool blocked: false            // another save of the page is out
    property Item ask: ownAsk
    property Item ownAsk: Ask { canRetry: false }
    property string problem: ""
    signal sent()                           // the first answer to a press ended well

    AddonsText { id: ownWords }

    function said(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function listOf(value) {
        return value !== null && value !== undefined && typeof value === "object" && typeof value.length === "number" ? value : []
    }
    readonly property var params: action && action.params ? action.params : ({})
    readonly property var fields: listOf(params.promptFields)
    readonly property string submitWords: said(params.submitLabel) !== "" ? said(params.submitLabel) : said(action ? action.label : "")
    readonly property bool asking: ask !== null && ask.busy === true
    readonly property bool submitLive: !asking && !blocked && typeof send === "function" && rows.count > 0

    busy: asking
    title: said(params.promptTitle) !== "" ? said(params.promptTitle) : said(action ? action.label : "")

    function start(config) {
        var c = config || ({})
        action = c.action ? JSON.parse(JSON.stringify(c.action)) : null
        send = typeof c.send === "function" ? c.send : null
        ask = c.ask ? c.ask : ownAsk
        problem = ""
        open()
    }
    function rowAt(i) {
        var holder = rows.itemAt(i)
        return holder !== null ? holder.item : null
    }
    function emptyHidden() {
        for (var i = 0; i < rows.count; ++i) {
            var row = rowAt(i)
            if (row !== null && row.hidden === true) {
                row.empty()
            }
        }
    }

    function submit() {
        if (!submitLive) {
            return false
        }
        var missing = false
        for (var r = 0; r < rows.count; ++r) {
            var checked = rowAt(r)
            if (checked !== null && checked.isMissing()) {
                checked.markMissing()
                missing = true
            }
        }
        if (missing) {
            return false
        }
        var values = {}
        for (var i = 0; i < rows.count; ++i) {
            var row = rowAt(i)
            if (row !== null) {
                values[row.fieldId] = row.valueOf()
            }
        }
        emptyHidden()
        problem = ""
        var pressing = ask
        var went = send(pressing, values) === true
        values = null
        if (went && pressing.busy) {
            watch(pressing)
        } else if (said(pressing.error) !== "") {
            problem = pressing.error
        }
        return went
    }
    function watch(pressing) {
        var handler = function(worked, result) {
            pressing.finished.disconnect(handler)
            if (!root.opened) {
                return
            }
            if (worked) {
                root.sent()
                root.close()
            } else {
                root.problem = root.said(pressing.error)
            }
        }
        pressing.finished.connect(handler)
    }

    onOpened: {
        var first = rowAt(0)
        if (first !== null) {
            first.takeKeyboard()
        }
    }
    onClosed: {
        emptyHidden()
        problem = ""
        send = null
        ask = ownAsk
        action = null
    }

    Column {
        width: root.innerWidth
        spacing: 14
        Repeater {
            id: rows
            model: root.fields
            Loader {
                id: holder
                required property var modelData
                readonly property var field: modelData
                readonly property string kind: root.said(field.fieldType)
                readonly property bool hidden: field.secret === true || kind === "password"
                width: root.innerWidth
                sourceComponent: hidden ? secretRow : kind === "toggle" ? toggleRow : kind === "select" ? choiceRow : wordsRow
            }
        }
    }
    Item { width: 1; height: 6 }

    // Words or a number.
    Component {
        id: wordsRow
        Field {
            property var field: parent ? parent.field : ({})
            readonly property string fieldId: root.said(field.id)
            readonly property bool hidden: false
            objectName: "promptField:" + fieldId
            errorName: "promptError:" + fieldId
            width: root.innerWidth
            fieldH: 32
            label: root.said(field.label)
            helper: root.said(field.description)
            enabled: !root.asking
            Component.onCompleted: text = root.said(field.value)
            onEdited: error = ""
            onAccepted: root.submit()
            function takeKeyboard() { takeFocus() }
            function isMissing() { return field.required === true && text.trim() === "" }
            function markMissing() { error = root.words.enterWords(field.label) }
            function empty() { clear() }
            function valueOf() {
                if (root.said(field.fieldType) === "number") {
                    var typed = text.trim()
                    var number = Number(typed)
                    return typed !== "" && !isNaN(number) ? number : typed
                }
                return text
            }
        }
    }
    // A password or a secret: dots and the eye, emptied the moment it is sent.
    Component {
        id: secretRow
        KeyField {
            property var field: parent ? parent.field : ({})
            readonly property string fieldId: root.said(field.id)
            readonly property bool hidden: true
            objectName: "promptField:" + fieldId
            revealName: "promptReveal:" + fieldId
            errorName: "promptError:" + fieldId
            width: root.innerWidth
            words: root.words
            label: root.said(field.label)
            lockLine: root.said(field.description)
            enabled: !root.asking
            onEdited: error = ""
            onAccepted: root.submit()
            function takeKeyboard() { takeFocus() }
            function isMissing() { return field.required === true && !holdsSomething }
            function markMissing() { error = root.words.enterWords(field.label) }
            function valueOf() { return text }
        }
    }
    // A switch: it flips here at once, as nothing is saved until the button.
    Component {
        id: toggleRow
        SettingsRow {
            id: switchRow
            property var field: parent ? parent.field : ({})
            readonly property string fieldId: root.said(field.id)
            readonly property bool hidden: false
            property bool on: field.value === true
            width: root.innerWidth
            title: root.said(field.label)
            help: root.said(field.description)
            last: true
            Toggle {
                objectName: "promptField:" + switchRow.fieldId
                checked: switchRow.on
                label: switchRow.title
                enabled: !root.asking
                onAsked: function(wanted) { switchRow.on = wanted }
            }
            function takeKeyboard() { forceActiveFocus() }
            function isMissing() { return false }
            function markMissing() {}
            function empty() {}
            function valueOf() { return on }
        }
    }
    // A choice: the same.
    Component {
        id: choiceRow
        SettingsRow {
            id: pickRow
            property var field: parent ? parent.field : ({})
            readonly property string fieldId: root.said(field.id)
            readonly property bool hidden: false
            property var chosen: field.value
            width: root.innerWidth
            title: root.said(field.label)
            help: root.said(field.description)
            last: true
            Select {
                objectName: "promptField:" + pickRow.fieldId
                width: 150
                options: root.listOf(pickRow.field.options)
                value: pickRow.chosen
                label: pickRow.title
                enabled: !root.asking
                onPicked: function(wanted) { pickRow.chosen = wanted }
            }
            function takeKeyboard() { forceActiveFocus() }
            function isMissing() { return pickRow.field.required === true && (chosen === null || chosen === undefined || root.said(chosen) === "") }
            function markMissing() { root.problem = root.words.chooseWords(pickRow.field.label) }
            function empty() {}
            function valueOf() { return chosen }
        }
    }

    summary: [
        Txt {
            objectName: "promptProblem"
            visible: root.problem !== ""
            width: root.innerWidth
            topPadding: 4; bottomPadding: 12
            text: root.problem
            font.pixelSize: Tokens.fsSmall; color: Tokens.redText
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
    ]
    footer: [
        Btn {
            objectName: "promptCancel"
            text: root.words.cancelWords
            variant: "secondary"
            width: 110
            enabled: !root.asking
            onClicked: root.close()
        },
        Btn {
            objectName: "promptSubmit"
            text: root.submitWords
            variant: "primary"
            width: Math.max(110, implicitWidth)
            busy: root.asking
            enabled: root.submitLive || root.asking
            onClicked: root.submit()
        }
    ]
}
