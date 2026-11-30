import QtQuick
import Elixir 1.0
import ".."

// "Details for fixing problems" at the foot of an add-on's page: closed, a chevron, the words and
// the add-on's version beside them. Opened, a quiet group of what someone fixing a problem looks
// for: the version, the kind, where it came from, the ids of its copies, each section's policy,
// what the server says about it, and the server's own sections about its inner workings, as sent;
// their buttons as quiet buttons; and the row "For fixing problems", which leads on to today's
// page of tools (`fixingAsked`).
//
// The inside is built only once opened, and opening it is when the copies are read (`opened`).
// Its rows come from a keyed list, so a later answer keeps them in place. A value the server
// leaves empty says "Not set". A part of a set came with its set. The buttons' line says the
// server's sentence once the button's action has finished. The buttons are off while the page is
// locked (a save or button is out, or the add-on is gone).
Column {
    id: root
    objectName: "addonDetails"
    property var store: null                   // the page's AddonStore
    property var words: store !== null && store.text ? store.text : ownWords
    property bool open: false
    readonly property bool blocked: store !== null && store.locked === true
    property Item lineAsk: null
    property string lineActionId: ""           // the action of the button pressed last
    signal opened()
    signal fixingAsked()
    signal runAsked(var action, Item ask)

    AddonsText { id: ownWords }

    function said(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function listOf(value) {
        return value !== null && value !== undefined && typeof value === "object" && typeof value.length === "number" ? value : []
    }
    function copy(value) {
        return value === undefined || value === null ? null : JSON.parse(JSON.stringify(value))
    }
    readonly property var surface: store !== null ? store.surface : null
    readonly property var item: store !== null ? store.item : null
    readonly property string version: surface && said(surface.version) !== "" ? said(surface.version)
                                    : item ? said(item.version) : ""
    // The page waits for the browser to connect the account this action would connect again.
    function waits(action) {
        return action !== null && action !== undefined && store !== null && typeof store.waitsForAccount === "function"
               && store.waitsForAccount(action) === true
    }
    // Where it came from. A part says its set, by the name the status gives the set.
    function cameFromWords() {
        var held = item
        var set = held ? said(held.bundleId) : ""
        if (set === store.extensionId) {
            set = ""
        }
        var setName = set !== "" && typeof store.setNameOf === "function" ? said(store.setNameOf(held)) : ""
        return root.words.cameFrom(store.extensionId, copy(apiClient.extensionsCore) || [], set, setName)
    }
    // Nothing to say: null, which a value row says as "Not set".
    function orNull(value) {
        return value === undefined || value === null || value === "" ? null : value
    }

    KeyedListModel { id: rowList; keyFields: ["id"]; fields: ["id", "label", "value", "options", "help"] }
    KeyedListModel { id: buttonList; keyFields: ["id"]; fields: ["id", "label", "kind", "action"] }
    readonly property alias rows: rowList

    // Everything the inside shows, worked out again from the store's copies.
    function feed() {
        if (!open || store === null) {
            return
        }
        var held = surface
        var out = []
        out.push({ id: "version", label: root.words.versionLabel, value: orNull(version), options: [], help: "" })
        var kind = held && said(held.kind) !== "" ? said(held.kind) : item ? said(item.kind) : ""
        out.push({ id: "kind", label: root.words.kindLabel, value: orNull(root.words.kindWords(kind)), options: [], help: "" })
        // How far the server trusts it, when the server says: the row is left out otherwise.
        var trust = root.words.trustWords(item ? item.trustLevel : "")
        if (trust !== "") {
            out.push({ id: "trust", label: root.words.trustLabel, value: trust, options: [], help: "" })
        }
        out.push({ id: "cameFrom", label: root.words.cameFromLabel, value: cameFromWords(), options: [], help: "" })
        var copies = listOf(store.instanceIds)
        if (copies.length === 0) {
            out.push({ id: "copies", label: root.words.copiesLabel, value: root.words.noCopies, options: [], help: "" })
        }
        for (var c = 0; c < copies.length; ++c) {
            out.push({ id: "copy:" + said(copies[c]), label: c === 0 ? root.words.copiesLabel : "", value: said(copies[c]), options: [], help: "" })
        }
        var sections = held ? listOf(held.sections) : []
        for (var s = 0; s < sections.length; ++s) {
            var policy = sections[s] ? sections[s].policy : null
            if (policy && said(policy.label) !== "") {
                out.push({ id: "policy:" + said(sections[s].id), label: said(sections[s].title), value: said(policy.label),
                           options: [], help: said(policy.description) })
            }
        }
        if (held && held.status) {
            var says = [said(held.status.summary)].concat(listOf(held.status.details).slice().map(function(one) { return root.said(one) }))
            says = says.filter(function(one) { return one !== "" })
            if (says.length > 0) {
                out.push({ id: "serverSays", label: root.words.serverSaysLabel, value: "", options: [], help: says.join("\n") })
            }
        }
        var buttons = []
        var top = listOf(store.detailActions)
        for (var t = 0; t < top.length; ++t) {
            if (top[t]) {
                buttons.push({ id: said(top[t].id), label: said(top[t].label), kind: said(top[t].kind), action: copy(top[t]) })
            }
        }
        for (var d = 0; d < sections.length; ++d) {
            var section = sections[d]
            var id = section ? said(section.id) : ""
            if (id !== "service" && id !== "overview") {
                continue
            }
            var fields = listOf(section.fields)
            for (var f = 0; f < fields.length; ++f) {
                // The version and the trust are said above from what the page knows itself: the
                // server's own overview does not say them a second time.
                var fieldId = fields[f] ? said(fields[f].id) : ""
                var saidAbove = id === "overview" && ((fieldId === "version" && version !== "") || (fieldId === "trustLevel" && trust !== ""))
                if (fields[f] && !saidAbove) {
                    out.push({ id: "field:" + id + ":" + said(fields[f].id), label: said(fields[f].label), value: orNull(copy(fields[f].value)),
                               options: copy(listOf(fields[f].options).slice()) || [], help: "" })
                }
            }
            var own = listOf(section.actions)
            for (var a = 0; a < own.length; ++a) {
                if (own[a]) {
                    buttons.push({ id: id + ":" + said(own[a].id), label: said(own[a].label), kind: said(own[a].kind), action: copy(own[a]) })
                }
            }
        }
        rowList.setItems(out)
        buttonList.setItems(buttons)
    }
    onSurfaceChanged: feed()
    Connections {
        target: root.store
        ignoreUnknownSignals: true
        function onInstanceIdsChanged() { root.feed() }
        function onDetailActionsChanged() { root.feed() }
        function onItemChanged() { root.feed() }
        function onStatusItemsChanged() { root.feed() }
    }
    function toggle() {
        open = !open
        if (open) {
            feed()
            opened()
        }
    }

    width: 744
    spacing: 0

    Item {
        id: toggleRow
        objectName: "addonDetailsToggle"
        width: Math.min(parent.width, toggleWords.implicitWidth + 24)
        height: 40
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: root.words.detailsWords
        // Whether it is open. This Qt has no state for a control that opens something, so it is
        // told as a button that is on while the details are open.
        Accessible.checkable: true
        Accessible.checked: root.open
        Accessible.onPressAction: root.toggle()
        Keys.onReturnPressed: root.toggle()
        Keys.onEnterPressed: root.toggle()
        Keys.onSpacePressed: root.toggle()
        Rectangle {
            visible: toggleRow.activeFocus
            anchors.fill: parent; anchors.margins: 2; radius: Tokens.rControl
            color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
        }
        Row {
            id: toggleWords
            x: 4; anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Icon {
                name: root.open ? "chevron-down" : "chevron-right"
                size: 12; strokeWidth: 2.4; color: Tokens.text3
                anchors.verticalCenter: parent.verticalCenter
            }
            Txt {
                anchors.verticalCenter: parent.verticalCenter
                text: root.words.detailsWords
                font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.text2
            }
            Txt {
                objectName: "addonDetailsVersion"
                visible: !root.open && root.version !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: root.words.versionWords(root.version)
                font.pixelSize: Tokens.fsControl; color: Tokens.text3
            }
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.toggle() }
    }

    Loader {
        id: inside
        active: root.open
        visible: active
        width: parent.width
        sourceComponent: Column {
            objectName: "addonDetailsBody"
            width: root.width
            spacing: 0
            Group {
                width: parent.width
                Repeater {
                    model: rowList
                    ValueRow {
                        required property var model
                        required property int index
                        width: root.width
                        valueId: "detail:" + String(model.id)
                        label: String(model.label)
                        // "" stays blank (the server's words stand under the label); null says "Not set".
                        value: model.value === undefined ? null : model.value
                        options: model.options === undefined || model.options === null ? [] : model.options
                        help: String(model.help)
                        words: root.words
                        last: index === rowList.count - 1
                    }
                }
            }
            Item { visible: buttonList.count > 0; width: 1; height: visible ? 10 : 0 }
            Flow {
                visible: buttonList.count > 0
                width: parent.width
                spacing: 2
                Repeater {
                    model: buttonList
                    Btn {
                        id: detailButton
                        required property var model
                        readonly property var action: model.action
                        objectName: "addonDetailsAction:" + String(model.id)
                        text: String(model.label)
                        variant: "quiet"
                        busy: detailAsk.busy
                        done: detailAsk.done
                        enabled: (!root.blocked && !root.waits(detailButton.action)) || detailAsk.busy
                        Ask { id: detailAsk }
                        onClicked: {
                            root.lineAsk = detailAsk
                            root.lineActionId = detailButton.action ? root.said(detailButton.action.id) : ""
                            root.runAsked(root.copy(detailButton.action), detailAsk)
                        }
                    }
                }
            }
            ActionLine {
                objectName: "addonDetailsLine"
                width: parent.width
                text: root.words
                ask: root.lineAsk
                doneWords: root.store !== null && root.lineActionId !== "" ? root.store.doneWordsFor(root.lineActionId) : ""
            }
            Item { width: 1; height: 10 }
            ListRow {
                objectName: "addonFixingProblems"
                width: Math.min(parent.width, 360)
                icon: "sliders"
                tone: Tokens.grey
                title: root.words.forFixing
                summary: root.words.forFixingLine
                chevron: true
                onClicked: root.fixingAsked()
            }
        }
    }
}
