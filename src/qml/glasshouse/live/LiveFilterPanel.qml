import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import ".."

// The panel "Filter" opens on Live TV: a glass panel under the button, right-aligned with it,
// holding the list's filters by the add-on's own labels and in its order, each drawn with the
// kit's control for its kind. The list's first search and first on/off filter stand in the top
// row and are not repeated here.
//   single choice   its label, then "All" and one round tick per choice
//   several choices its label, then one tick per choice
//   on/off          a row: its label and the kit's switch
//   search          its label, then a search field
//   date            its label, then a field that takes any day written as 2026-12-24
// Each change asks the store at once (the list is read again from its start) and the panel stays
// open. A field holds what the person typed and sends it on Return or when it loses the keyboard;
// a date that is not one is not sent and the field says how to write it. "Clear filters" at the
// foot sets every filter of the list back. Escape in a field that holds words empties it and sends
// the empty value, as the top row's field does, and the panel stays open; Escape anywhere else
// (an empty field included) asks the page to close the panel.
//
// The keyboard stays inside the panel while it is shown: Tab and Shift+Tab go round its controls,
// and Tab from anywhere else in the window goes into it. "Clear filters" pressed from the keyboard
// turns itself off, so the keyboard goes to the panel's first control.
Item {
    id: root
    property var store: null
    property var words: null               // the page's LiveText
    property Item source: null             // what the glass blurs, if anything
    property real maxHeight: 600           // the room the page has under the panel
    signal closeAsked()

    // Gives the keyboard to the panel's first control.
    function takeKeyboard() {
        var all = controls()
        if (all.length > 0) {
            give(all[0], Qt.TabFocusReason)
        } else {
            root.forceActiveFocus()
        }
    }
    // The panel's round: every control the keyboard can reach, in the order Tab takes them. It is
    // the one place that decides where Tab and Shift+Tab go while the panel is shown.
    function controls() {
        var out = []
        collect(column, out)
        return out
    }
    function collect(item, out) {
        for (var i = 0; i < item.children.length; ++i) {
            var child = item.children[i]
            if (!child.visible) {
                continue
            }
            if (child.editor !== undefined && child.editor !== null) {
                // a text field of the panel: one control, given the keyboard through its words
                if (child.enabled) {
                    out.push(child)
                }
            } else if (child.activeFocusOnTab && child.enabled) {
                out.push(child)
            } else {
                collect(child, out)
            }
        }
    }
    function give(control, reason) {
        if (control.editor !== undefined && control.editor !== null) {
            control.editor.forceActiveFocus(reason)
        } else {
            control.forceActiveFocus(reason)
        }
    }
    // The control of the round that holds the item (the control itself, or the words of a field),
    // or null.
    function controlOf(item) {
        var all = controls()
        for (var at = item; at !== null && at !== undefined; at = at.parent) {
            if (all.indexOf(at) >= 0) {
                return at
            }
            if (at === root) {
                break
            }
        }
        return null
    }
    // One step of Tab (forward) or Shift+Tab, going round; from outside the panel, into it.
    function focusStep(forward) {
        var all = controls()
        if (all.length === 0) {
            return
        }
        var window = root.Window ? root.Window.window : null
        var at = -1
        for (var item = window ? window.activeFocusItem : null; item !== null && item !== undefined && at < 0; item = item.parent) {
            at = all.indexOf(item)
        }
        var next = at < 0 ? (forward ? 0 : all.length - 1) : (at + (forward ? 1 : all.length - 1)) % all.length
        give(all[next], forward ? Qt.TabFocusReason : Qt.BacktabFocusReason)
    }
    // Tab or Shift+Tab pressed in a control of the panel, handed to the control itself: the same
    // step of the panel's round. Every control of the panel takes the key this way, before the
    // window's own Tab order can move the keyboard: a text field is handed Tab as a key press
    // before a Shortcut can take it, and on a Mac whose keyboard navigation is off the window's
    // own order goes from a field straight to the next text field in the window, outside the
    // panel. With Control or Option held the key is left to the window, as everywhere else.
    function tabPressed(event) {
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier)) {
            event.accepted = false
            return
        }
        event.accepted = true
        root.focusStep(event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier))
    }
    // The kit's text field holds its words in a text input that takes Tab itself (it moves the
    // keyboard along the window's own order before the key goes on to the field). In the panel
    // that input is taken out of the window's order, so Tab and Shift+Tab pressed in it go on to
    // the field, where the panel's round takes them; the round gives the field the keyboard
    // through the input. Found by what it is, a text input, whether the panel is shown yet or not.
    function editorOf(item) {
        for (var i = 0; i < item.children.length; ++i) {
            var child = item.children[i]
            if (child.cursorPosition !== undefined && child.activeFocusOnTab !== undefined) {
                return child
            }
            var inner = editorOf(child)
            if (inner !== null) {
                return inner
            }
        }
        return null
    }
    // The Shortcuts take Tab and Shift+Tab where they reach first (a control that is not a text
    // field) and from anywhere else in the window, so Tab from under the open panel goes into it.
    Shortcut {
        enabled: root.visible
        sequence: "Tab"
        onActivated: root.focusStep(true)
    }
    Shortcut {
        enabled: root.visible
        sequences: ["Shift+Tab", "Backtab", "Shift+Backtab"]
        onActivated: root.focusStep(false)
    }

    // ---- what the store holds ----
    readonly property var lists: store ? store.lists : []
    readonly property string listId: store ? store.listId : ""
    readonly property var held: store ? store.filters : ({})
    readonly property var definitions: {
        for (var i = 0; i < lists.length; ++i) {
            if (lists[i].catalogId === listId) {
                return lists[i].filters || []
            }
        }
        return []
    }
    // Every filter but the first search and the first on/off filter, which the top row holds.
    readonly property var shownFilters: {
        var search = "", toggle = ""
        for (var i = 0; i < definitions.length; ++i) {
            if (search === "" && definitions[i].type === "search") search = definitions[i].id
            if (toggle === "" && definitions[i].type === "toggle") toggle = definitions[i].id
        }
        return definitions.filter(function(one) { return one.id !== search && one.id !== toggle })
    }
    // The value in force: what the person set, else the filter's default.
    function valueOf(filter) {
        var set = held ? held[filter.id] : undefined
        return set !== undefined ? set : filter["default"]
    }
    function listValue(filter) {
        var v = valueOf(filter)
        var out = []
        for (var i = 0; v !== null && v !== undefined && typeof v === "object" && i < v.length; ++i) {
            out.push(String(v[i]))
        }
        return out
    }
    function ask(id, value) {
        if (store) {
            store.setFilter(id, value)
        }
    }
    function isDate(text) {
        var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(text)
        if (m === null) {
            return false
        }
        var d = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]))
        return d.getFullYear() === Number(m[1]) && d.getMonth() === Number(m[2]) - 1 && d.getDate() === Number(m[3])
    }

    width: 300
    height: Math.min(column.implicitHeight + 24, Math.max(120, maxHeight))
    // A field that took this Escape to empty itself says so; the key still comes here after it.
    property bool escapeTaken: false
    Keys.onEscapePressed: function(event) {
        event.accepted = true
        if (escapeTaken) {
            escapeTaken = false
            return
        }
        root.closeAsked()
    }
    Accessible.role: Accessible.Pane
    Accessible.name: words !== null ? words.filterWords : "Filter"

    // A press on the panel's edge or between its rows stops here.
    PressShield { anchors.fill: parent }
    Rectangle {   // shadow
        anchors.fill: parent; radius: Tokens.rPanel; color: "black"; opacity: 0.9
        visible: GraphicsInfo.api !== GraphicsInfo.Software      // the shadow needs the graphics card
        layer.enabled: visible
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.55; shadowBlur: 1.0; blurMax: 40; shadowVerticalOffset: 10 }
    }
    Glass { anchors.fill: parent; source: root.source; radius: Tokens.rPanel; tint: Qt.rgba(0.13, 0.135, 0.165, 0.84); downscale: 3 }

    Flickable {
        id: scroller
        anchors.fill: parent
        anchors.topMargin: 12; anchors.bottomMargin: 12
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: contentHeight > height
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: scroller.contentHeight > scroller.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

        Column {
            id: column
            x: 8; width: root.width - 16
            spacing: 0
            Repeater {
                model: root.shownFilters
                Column {
                    id: block
                    required property var modelData
                    required property int index
                    readonly property var f: modelData
                    readonly property string type: String(f.type)
                    objectName: "liveFilter:" + f.id
                    width: column.width
                    // a hairline between filters
                    Rectangle { visible: block.index > 0; x: 8; width: parent.width - 16; height: 1; color: Tokens.hairline }
                    Item { visible: block.index > 0; width: 1; height: 8 }
                    Txt {
                        visible: block.type !== "toggle"
                        x: 8; height: 24; verticalAlignment: Text.AlignVCenter
                        width: parent.width - 16
                        text: root.words !== null ? root.words.filterLabel(block.f) : String(block.f.label)
                        font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold; color: Tokens.text3
                    }
                    // A single choice: "All" first (nothing sent), then one round tick per choice.
                    Item {
                        visible: block.type === "single_select"
                        width: block.width; height: visible ? 32 : 0
                        Check {
                            objectName: block.type === "single_select" ? "liveFilterOption:" + block.f.id + "/" : ""
                            x: 8; anchors.verticalCenter: parent.verticalCenter
                            radio: true
                            text: root.words !== null ? root.words.allWords : "All"
                            checked: { var v = root.valueOf(block.f); return v === undefined || v === null || v === "" }
                            onAsked: root.ask(block.f.id, undefined)
                            Keys.onTabPressed: function(event) { root.tabPressed(event) }
                            Keys.onBacktabPressed: function(event) { root.tabPressed(event) }
                        }
                    }
                    Repeater {
                        model: block.type === "single_select" || block.type === "multi_select" ? (block.f.options || []) : []
                        Item {
                            id: choice
                            required property var modelData
                            readonly property string value: String(modelData.value)
                            width: block.width; height: 32
                            Check {
                                objectName: "liveFilterOption:" + block.f.id + "/" + choice.value
                                x: 8; anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, block.width - 16)
                                radio: block.type === "single_select"
                                text: root.words !== null ? root.words.optionLabel(choice.modelData) : choice.value
                                checked: block.type === "single_select" ? String(root.valueOf(block.f)) === choice.value
                                                                        : root.listValue(block.f).indexOf(choice.value) >= 0
                                onAsked: function(wanted) {
                                    if (block.type === "single_select") {
                                        root.ask(block.f.id, choice.value)
                                        return
                                    }
                                    var now = root.listValue(block.f).filter(function(one) { return one !== choice.value })
                                    if (wanted) {
                                        now.push(choice.value)
                                    }
                                    root.ask(block.f.id, now)
                                }
                                Keys.onTabPressed: function(event) { root.tabPressed(event) }
                                Keys.onBacktabPressed: function(event) { root.tabPressed(event) }
                            }
                        }
                    }
                    // On or off: the label and the switch in one row.
                    Item {
                        visible: block.type === "toggle"
                        width: block.width; height: visible ? 40 : 0
                        Txt {
                            x: 8; anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 16 - 42 - 12
                            text: root.words !== null ? root.words.filterLabel(block.f) : String(block.f.label)
                            font.pixelSize: Tokens.fsControl; font.weight: Font.Medium
                        }
                        Toggle {
                            objectName: block.type === "toggle" ? "liveFilterOption:" + block.f.id + "/" : ""
                            visible: block.type === "toggle"
                            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                            label: root.words !== null ? root.words.filterLabel(block.f) : String(block.f.label)
                            checked: root.valueOf(block.f) === true
                            onAsked: function(wanted) { root.ask(block.f.id, wanted) }
                            Keys.onTabPressed: function(event) { root.tabPressed(event) }
                            Keys.onBacktabPressed: function(event) { root.tabPressed(event) }
                        }
                    }
                    // Search and date: a field that holds what the person typed.
                    Field {
                        id: field
                        objectName: "liveFilterField:" + block.f.id
                        visible: block.type === "search" || block.type === "date"
                        x: 8; width: block.width - 16
                        icon: block.type === "search" ? "search" : "clock"
                        placeholder: block.type === "date" ? (root.words !== null ? root.words.anyDayWords : "Any day")
                                                           : (root.words !== null ? root.words.searchWords : "Search")
                        name: root.words !== null ? root.words.filterLabel(block.f) : ""
                        clearable: block.type === "search"
                        readonly property string inForce: {
                            var v = root.valueOf(block.f)
                            return v === undefined || v === null || typeof v === "object" ? "" : String(v)
                        }
                        onInForceChanged: if (!focused) text = inForce
                        // the text input the field holds its words in, out of the window's own Tab order
                        property Item editor: null
                        Component.onCompleted: {
                            text = inForce
                            editor = root.editorOf(field)
                            if (editor !== null) {
                                editor.activeFocusOnTab = false
                            }
                        }
                        function send() {
                            var typed = text.trim()
                            if (block.type === "date" && typed !== "" && !root.isDate(typed)) {
                                error = root.words !== null ? root.words.dateHelpWords : ""
                                return
                            }
                            error = ""
                            if (typed !== inForce) {
                                root.ask(block.f.id, typed === "" ? undefined : typed)
                            }
                        }
                        onAccepted: send()
                        Keys.onTabPressed: function(event) { root.tabPressed(event) }
                        Keys.onBacktabPressed: function(event) { root.tabPressed(event) }
                        onFocusedChanged: if (!focused && visible) send()
                        onCancelled: {
                            if (text !== "") {
                                root.escapeTaken = true
                                text = ""
                                send()
                                // Cleared if the key never comes on to the panel.
                                Qt.callLater(function() { root.escapeTaken = false })
                            }
                        }
                        onEdited: function(typed) {
                            if (error !== "" && (typed.trim() === "" || root.isDate(typed.trim()))) {
                                error = ""
                            }
                        }
                    }
                    Item { width: 1; height: 8 }
                }
            }
            Rectangle { x: 8; width: parent.width - 16; height: 1; color: Tokens.hairline }
            Item { width: 1; height: 8 }
            Btn {
                objectName: "liveClearFilters"
                x: 2
                variant: "quiet"
                text: root.words !== null ? root.words.clearFiltersWords : "Clear filters"
                enabled: root.store ? root.store.anyFilterSet === true : false
                Keys.onTabPressed: function(event) { root.tabPressed(event) }
                Keys.onBacktabPressed: function(event) { root.tabPressed(event) }
                onClicked: {
                    var hadKeyboard = activeFocus
                    if (root.store) {
                        root.store.clearFilters()
                    }
                    if (hadKeyboard) {
                        root.takeKeyboard()
                    }
                }
            }
        }
    }
}
