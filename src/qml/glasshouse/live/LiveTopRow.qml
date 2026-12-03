import QtQuick
import ".."

// The top row of Live TV, 32 tall, as wide as the page's body. Left: the add-on choice (only when
// two or more add-ons bring Live TV; an add-on that cannot be chosen now is greyed and says why
// under its name), then the add-on's lists as a segmented control, or as a choice when they do
// not fit beside the right group. Right: the list's search field and its on/off filter, when the
// list has them, then "Filter" with the count of the panel's filters that are set, when the list
// has filters other than those two.
//
// Every control shows what the store says and asks the store for a change; none changes itself.
// The search field holds what the person typed: it is sent on Return and when the field loses the
// keyboard, if it differs from the value in force, and Escape in a field that holds words empties
// it and sends. It takes the store's value again when the list changes, and when the value in
// force changes while the field does not have the keyboard.
Item {
    id: root
    property var store: null
    property var words: null              // the page's LiveText
    property bool filterOpen: false        // the Filter panel is open: its button is held in
    signal filterAsked()
    readonly property alias filterButton: filterBtn
    // The right and bottom edges of "Filter" in the row, kept as the button's width changes ("Filter"
    // and "Filter · 1") and the right group is laid out again: the Filter panel stands on them.
    readonly property real filterRight: right.x + filterBtn.x + filterBtn.width
    readonly property real filterBottom: right.y + filterBtn.y + filterBtn.height
    // The lists' control shown: the segmented control, or the choice when the lists do not fit.
    readonly property Item listsControl: listSel.visible ? listSel : seg
    readonly property alias addonControl: addonSel

    implicitWidth: 1144
    height: 32

    // ---- what the store holds ----
    readonly property var addons: store ? store.addons : []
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
    function firstOf(type) {
        for (var i = 0; i < definitions.length; ++i) {
            if (definitions[i].type === type) {
                return definitions[i]
            }
        }
        return null
    }
    readonly property var searchFilter: firstOf("search")
    readonly property var toggleFilter: firstOf("toggle")
    readonly property bool hasPanelFilters: {
        for (var i = 0; i < definitions.length; ++i) {
            var d = definitions[i]
            if (!(searchFilter !== null && d.id === searchFilter.id) && !(toggleFilter !== null && d.id === toggleFilter.id)) {
                return true
            }
        }
        return false
    }
    // The value in force: what the person set, else the filter's default.
    function valueOf(filter) {
        if (filter === null) {
            return undefined
        }
        var set = held ? held[filter.id] : undefined
        return set !== undefined ? set : filter["default"]
    }
    readonly property string searchInForce: {
        var v = valueOf(searchFilter)
        return v === undefined || v === null ? "" : String(v)
    }
    readonly property bool toggleInForce: valueOf(toggleFilter) === true
    readonly property var listNames: lists.map(function(one) { return one.name })
    function listIndex() {
        for (var i = 0; i < lists.length; ++i) {
            if (lists[i].catalogId === listId) {
                return i
            }
        }
        return -1
    }

    // ---- the search field: what the person typed, sent when it differs ----
    function sendSearch() {
        if (store === null || searchFilter === null) {
            return
        }
        var typed = search.text.trim()
        if (typed !== searchInForce) {
            store.setFilter(searchFilter.id, typed)
        }
    }
    function takeSearchFromStore() {
        if (!search.focused) {
            search.text = searchInForce
        }
    }
    onListIdChanged: search.text = searchInForce
    onSearchInForceChanged: takeSearchFromStore()
    Component.onCompleted: search.text = searchInForce

    // ---- left: the add-on and its lists ----
    readonly property real leftWidth: (addonSel.visible ? addonSel.width + 10 : 0) + seg.implicitWidth
    readonly property bool listsFit: leftWidth <= width - right.width - 16
    Row {
        id: left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10
        Select {
            id: addonSel
            objectName: "liveAddonSelect"
            visible: root.addons.length >= 2
            width: visible ? Math.max(150, implicitWidth) : 0
            label: root.words !== null ? root.words.addonWords : "Add-on"
            // At the page's left: the menu grows to the right, and when it closes, chosen or not,
            // the keyboard comes back here rather than to whatever the page would give it to.
            menuEdge: "left"
            keyboardBack: true
            options: root.addons.map(function(one) {
                return { value: one.providerId, label: root.words !== null ? root.words.addonName(one.name) : one.name }
            })
            notes: root.addons.map(function(one) { return one.greyed ? String(one.reasonWords || "") : "" })
            disabledRows: {
                var out = []
                for (var i = 0; i < root.addons.length; ++i) {
                    if (root.addons[i].greyed) {
                        out.push(i)
                    }
                }
                return out
            }
            value: root.store ? root.store.addonId : undefined
            onPicked: function(value) { if (root.store) root.store.chooseAddon(String(value)) }
        }
        Item {
            width: root.listsFit ? seg.width : listSel.width
            height: 32
            Segmented {
                id: seg
                objectName: "liveLists"
                visible: root.listsFit && root.lists.length > 0
                label: root.words !== null ? root.words.listsWords : "Lists"
                options: root.listNames
                index: root.listIndex()
                onPicked: function(i) { if (root.store && i >= 0 && i < root.lists.length) root.store.chooseList(root.lists[i].catalogId) }
            }
            Select {
                id: listSel
                objectName: "liveListsSelect"
                visible: !root.listsFit && root.lists.length > 0
                width: visible ? Math.max(170, Math.min(implicitWidth, root.width - right.width - 16 - (addonSel.visible ? addonSel.width + 10 : 0))) : 0
                label: root.words !== null ? root.words.listsWords : "Lists"
                menuEdge: "left"
                keyboardBack: true
                options: root.lists.map(function(one) { return { value: one.catalogId, label: one.name } })
                value: root.listId
                onPicked: function(value) { if (root.store) root.store.chooseList(String(value)) }
            }
        }
    }

    // ---- right: the search, the on/off filter, "Filter" ----
    Row {
        id: right
        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
        spacing: 16
        Field {
            id: search
            objectName: "liveSearch"
            visible: root.searchFilter !== null
            width: visible ? (root.width < 1000 ? 160 : 220) : 0
            anchors.verticalCenter: parent.verticalCenter
            icon: "search"
            clearable: true
            placeholder: root.searchFilter !== null && root.words !== null ? root.words.searchPlaceholder(root.searchFilter) : ""
            name: placeholder
            onAccepted: root.sendSearch()
            onFocusedChanged: if (!focused) root.sendSearch()
            onCancelled: {
                if (text !== "") {
                    text = ""
                    root.sendSearch()
                }
            }
        }
        // The on/off filter: its label and the kit's switch; a press on either asks.
        Item {
            id: toggleRow
            objectName: "liveToggleFilter"
            visible: root.toggleFilter !== null
            width: visible ? togRow.implicitWidth + 12 : 0
            height: 32
            anchors.verticalCenter: parent.verticalCenter
            function ask() {
                if (root.store && root.toggleFilter !== null) {
                    root.store.setFilter(root.toggleFilter.id, !root.toggleInForce)
                }
            }
            Row {
                id: togRow
                x: 6; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                Txt {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.toggleFilter !== null ? String(root.toggleFilter.label || "") : ""
                    elide: Text.ElideNone
                    font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.text2
                }
                Toggle {
                    objectName: "liveToggleFilterSwitch"
                    anchors.verticalCenter: parent.verticalCenter
                    label: root.toggleFilter !== null && root.words !== null ? root.words.filterLabel(root.toggleFilter) : ""
                    checked: root.toggleInForce
                    onAsked: toggleRow.ask()
                }
            }
            // A press anywhere else on the row (its words, the room around them) asks as the
            // switch does, once. The switch takes its own presses, so a press on it asks once too.
            TapHandler {
                objectName: "liveToggleFilterTap"
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: function(point) {
                    var knob = togRow.children[1]
                    var at = knob.mapFromItem(toggleRow, point.position.x, point.position.y)
                    if (!knob.contains(at)) {
                        toggleRow.ask()
                    }
                }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }
        Btn {
            id: filterBtn
            objectName: "liveFilterButton"
            visible: root.hasPanelFilters
            anchors.verticalCenter: parent.verticalCenter
            icon: "sliders"
            text: root.words !== null ? root.words.filterButtonWords(root.store ? root.store.filterCount : 0) : "Filter"
            pressed: root.filterOpen
            onClicked: root.filterAsked()
        }
    }
}
