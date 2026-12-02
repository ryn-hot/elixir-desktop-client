import QtQuick
import Elixir 1.0
import ".."

// What the step "Allow what it needs" shows while it waits for the person.
//
// For an add-on from the add-on store: what it will be able to do and what it asks for, in the
// app's words (from the server's review), then "Details" (closed at first; its rows are built only
// when it is opened: the version, what kind of add-on it is, the limits it asks for), then the
// tick for updates by itself, which only says what the person wants: nothing is sent until
// "Allow and continue".
//
// For a set from one of the server's lists: the apps its plan will set up, or what it needs
// first, then "Details" (closed at first, its closed line how many steps the plan has; opened,
// one line of plain words for each stage of the plan).
//
// Rows come from keyed lists, so an answer that changes nothing rebuilds nothing. A key is the
// row's own value plus how many rows before it had the same value, so two needs that read alike,
// or two copies of one app, still each have a key of their own.
//
// Words that come from the server or from an add-on (a key's name, an app's name, a version) can
// be of any length: in a row they wrap inside the group, and the closed Details line is cut, its
// whole words being in Details itself.
Column {
    id: root
    objectName: "installReview"
    property var store: null                 // the install's store
    readonly property var words: store !== null ? store.words : null
    readonly property bool fromList: store !== null && store.kind === "listSet"
    readonly property bool hasPlan: fromList && store.plan !== null && store.plan !== undefined
    readonly property bool needsFirst: hasPlan && store.plan.needs.length > 0
    property bool detailsOpen: false

    width: 478
    spacing: 0

    KeyedListModel { id: abilityRows; keyFields: ["name"]; fields: ["name", "words", "icon"] }
    KeyedListModel { id: askRows; keyFields: ["key"]; fields: ["key", "label"] }
    KeyedListModel { id: detailRows; keyFields: ["id"]; fields: ["id", "label", "value"] }
    KeyedListModel { id: appRows; objectName: "installAppRows"; keyFields: ["n"]; fields: ["n", "id", "name"] }
    KeyedListModel { id: needRows; objectName: "installNeedRows"; keyFields: ["n"]; fields: ["n", "words"] }
    KeyedListModel { id: stageRows; objectName: "installStageRows"; keyFields: ["n"]; fields: ["n", "words"] }

    function rowsOf(list, make) {
        var out = []
        var given = list || []
        for (var i = 0; i < given.length; ++i) {
            out.push(make(given[i]))
        }
        return out
    }
    // A key for each row: its value, then how many rows before it had the same value.
    function keyed(rows, valueOf) {
        var seen = ({})
        for (var i = 0; i < rows.length; ++i) {
            var value = valueOf(rows[i])
            var before = Object.prototype.hasOwnProperty.call(seen, value) ? seen[value] : 0
            seen[value] = before + 1
            rows[i].n = value + "|" + before
        }
        return rows
    }
    function feed() {
        if (store === null) {
            return
        }
        var review = store.review || ({ abilities: [], keys: [], details: [] })
        abilityRows.setItems(rowsOf(review.abilities, function(one) {
            return { name: String(one.name), words: String(one.words), icon: String(one.icon) }
        }))
        askRows.setItems(rowsOf(review.keys, function(one) { return { key: String(one.key), label: String(one.label) } }))
        detailRows.setItems(rowsOf(review.details, function(one) {
            return { id: String(one.id), label: String(one.label), value: String(one.value) }
        }))
        var plan = store.plan
        appRows.setItems(plan ? keyed(rowsOf(plan.apps, function(one) { return { id: String(one.id), name: String(one.name) } }),
                                      function(row) { return row.id }) : [])
        needRows.setItems(plan ? keyed(rowsOf(plan.needs, function(one) { return { words: String(one.words) } }),
                                       function(row) { return row.words }) : [])
        // The stages by their place in the plan, each in the app's words.
        var stageIds = plan ? (plan.stageIds || []) : []
        var stages = []
        for (var s = 0; s < stageIds.length; ++s) {
            stages.push({ n: String(s), words: words.stageWords(String(stageIds[s])) })
        }
        stageRows.setItems(stages)
    }
    Component.onCompleted: feed()
    Connections {
        target: root.store
        function onReviewChanged() { root.feed() }
        function onPlanChanged() { root.feed() }
    }

    // The first control of the step, for the keyboard when the one that held it has gone.
    function firstControl() {
        return detailsToggle.visible ? detailsToggle : tick.visible ? tick : null
    }

    // One row of words from the server or an add-on, after its icon: the words wrap inside the
    // row's width and the row grows with them, the icon on the first line.
    component WrapRow: Item {
        id: wrapRow
        property string icon: ""
        property color iconColor: Tokens.text
        property string words: ""
        property string wordsName: ""
        height: Math.max(26, rowWords.implicitHeight + 6)
        Accessible.role: Accessible.StaticText
        Accessible.name: words
        Icon { y: 5; name: wrapRow.icon; size: 16; strokeWidth: 2.0; color: wrapRow.iconColor }
        Txt {
            id: rowWords
            objectName: wrapRow.wordsName
            x: 26; y: 3
            width: Math.max(0, wrapRow.width - 26)
            text: wrapRow.words
            font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
            wrapMode: Text.Wrap; elide: Text.ElideNone
        }
    }

    Item { width: 1; height: 4 }

    // ---- what it will be able to do, and what it asks for ----
    Group {
        objectName: "installAbilities"
        visible: !root.fromList
        width: root.width
        Item {
            width: parent.width; height: inner.implicitHeight + 28
            Column {
                id: inner
                x: 16; y: 14; width: parent.width - 32; spacing: 0
                Txt {
                    text: root.words.ableToLabel
                    font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold; color: Tokens.text2
                }
                Item { width: 1; height: 8 }
                Repeater {
                    model: abilityRows
                    Row {
                        required property var model
                        objectName: "installAbility:" + model.name
                        height: 26; spacing: 10
                        Accessible.role: Accessible.StaticText
                        Accessible.name: model.words
                        Icon { name: model.icon; size: 16; strokeWidth: 2.0; color: Tokens.text; anchors.verticalCenter: parent.verticalCenter }
                        Txt { text: model.words; font.pixelSize: Tokens.fsBody; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                    }
                }
                Txt {
                    visible: abilityRows.count === 0
                    height: 26; verticalAlignment: Text.AlignVCenter
                    text: root.words.nothingMore
                    font.pixelSize: Tokens.fsBody; font.weight: Font.Medium; color: Tokens.text2
                }
                Item { width: 1; height: 10 }
                Rectangle { width: parent.width; height: 1; color: Tokens.hairline }
                Item { width: 1; height: 12 }
                Txt {
                    objectName: "installAsksFor"
                    text: root.words.asksForLabel
                    font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold; color: Tokens.text2
                }
                Item { width: 1; height: 8 }
                Repeater {
                    model: askRows
                    WrapRow {
                        required property var model
                        objectName: "installAsk:" + model.key
                        width: inner.width
                        icon: "lock"
                        wordsName: "installAskWords:" + model.key
                        words: model.label
                    }
                }
                Row {
                    visible: askRows.count === 0
                    height: 26; spacing: 10
                    Icon { name: "lock"; size: 16; strokeWidth: 2.0; color: Tokens.text; anchors.verticalCenter: parent.verticalCenter }
                    Txt { text: root.words.asksForNothing; font.pixelSize: Tokens.fsBody; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                }
            }
        }
    }

    // ---- a set from a list: its plan ----
    Group {
        objectName: "installPlanApps"
        visible: root.hasPlan
        width: root.width
        Item {
            width: parent.width; height: planInner.implicitHeight + 28
            Column {
                id: planInner
                x: 16; y: 14; width: parent.width - 32; spacing: 0
                Txt {
                    objectName: "installPlanNeeds"
                    visible: root.needsFirst
                    text: root.words.planNeeds
                    font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold; color: Tokens.text2
                }
                Item { visible: root.needsFirst; width: 1; height: 8 }
                Repeater {
                    model: root.needsFirst ? needRows : null
                    WrapRow {
                        required property var model
                        objectName: "installNeed:" + model.n
                        width: planInner.width
                        icon: "warning"
                        iconColor: Tokens.orange
                        wordsName: "installNeedWords:" + model.n
                        words: model.words
                    }
                }
                Item { visible: root.needsFirst; width: 1; height: 8 }
                Txt {
                    visible: root.needsFirst
                    width: parent.width
                    text: root.words.planNeedsLine
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
                Txt {
                    visible: !root.needsFirst
                    text: root.words.planApps
                    font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold; color: Tokens.text2
                }
                Item { visible: !root.needsFirst; width: 1; height: 8 }
                Repeater {
                    model: root.needsFirst ? null : appRows
                    WrapRow {
                        required property var model
                        objectName: "installPlanApp:" + model.id
                        width: planInner.width
                        icon: "grid"
                        wordsName: "installPlanAppWords:" + model.n
                        words: model.name
                    }
                }
                Item { visible: !root.needsFirst; width: 1; height: 8 }
                Txt {
                    visible: !root.needsFirst
                    width: parent.width
                    text: root.words.planThen
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
            }
        }
    }
    // ---- Details: closed at first, built when opened ----
    Item {
        id: detailsToggle
        objectName: "installDetails"
        visible: !root.fromList || root.hasPlan
        width: root.width; height: 40
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: root.words.detailsWords
        Accessible.description: root.detailsOpen ? root.words.detailsOpenSpoken : root.words.detailsClosedSpoken
        Accessible.onPressAction: root.detailsOpen = !root.detailsOpen
        Keys.onSpacePressed: root.detailsOpen = !root.detailsOpen
        Keys.onReturnPressed: root.detailsOpen = !root.detailsOpen
        Keys.onEnterPressed: root.detailsOpen = !root.detailsOpen
        Rectangle {
            visible: detailsToggle.activeFocus
            x: -3; y: 4; width: detailsRow.width + 14; height: parent.height - 8; radius: Tokens.rControl
            color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
        }
        Row {
            id: detailsRow
            x: 4; anchors.verticalCenter: parent.verticalCenter; spacing: 8
            Icon {
                name: root.detailsOpen ? "chevron-down" : "chevron-right"
                size: 12; strokeWidth: 2.4; color: Tokens.text3; anchors.verticalCenter: parent.verticalCenter
            }
            Txt {
                text: root.words.detailsWords
                font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.text2
                anchors.verticalCenter: parent.verticalCenter
            }
            // Cut at the review's edge; opening Details shows its words whole.
            Txt {
                id: detailsLine
                objectName: "installDetailsLine"
                visible: !root.detailsOpen
                width: Math.max(0, Math.min(implicitWidth, root.width - detailsRow.x - x - 8))
                text: root.fromList ? (root.hasPlan ? root.words.planCount(root.store.plan.stepCount, root.store.plan.stageCount) : "")
                                    : root.words.detailsLine(root.store.review ? root.store.review.version : "")
                font.pixelSize: Tokens.fsControl; color: Tokens.text3
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.detailsOpen = !root.detailsOpen }
    }
    Loader {
        width: root.width
        active: root.detailsOpen && root.fromList && root.hasPlan
        visible: active
        // A set's stages, one line of plain words each.
        sourceComponent: Group {
            objectName: "installDetailsStages"
            width: root.width
            Repeater {
                model: stageRows
                Item {
                    required property var model
                    required property int index
                    width: root.width; height: 40
                    Accessible.role: Accessible.StaticText
                    Accessible.name: stageWords.text
                    Txt {
                        id: stageWords
                        objectName: "installDetailsStage:" + parent.index
                        x: 18; width: parent.width - 36
                        anchors.verticalCenter: parent.verticalCenter
                        text: parent.model.words
                        font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    }
                    Rectangle {
                        visible: parent.index < stageRows.count - 1
                        x: 18; width: parent.width - 36; height: 1
                        anchors.bottom: parent.bottom
                        color: Tokens.hairline
                    }
                }
            }
        }
    }
    Loader {
        width: root.width
        active: root.detailsOpen && !root.fromList
        visible: active
        sourceComponent: Column {
            width: root.width
            spacing: 0
            Group {
                objectName: "installDetailsBody"
                width: root.width
                Repeater {
                    model: detailRows
                    ValueRow {
                        required property var model
                        required property int index
                        objectName: "installDetailsRow:" + model.id
                        width: root.width
                        words: root.words.addons
                        label: model.label
                        value: model.value
                        last: index === detailRows.count - 1
                    }
                }
            }
            Txt {
                width: root.width
                topPadding: 8; bottomPadding: 4
                text: root.words.detailsFoot
                font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        }
    }

    // ---- updates by itself: a choice, sent with "Allow and continue" ----
    Item {
        visible: !root.fromList
        width: root.width; height: 32
        Check {
            id: tick
            objectName: "installAutoUpdates"
            x: 2; anchors.verticalCenter: parent.verticalCenter
            text: root.words.autoUpdates
            checked: root.store.autoUpdates
            // Not live once "Allow and continue" is out or waits for the app's own check.
            enabled: !((root.store.pressing || root.store.owed) && root.store.pressKind === "approve")
            onAsked: function(wanted) { root.store.autoUpdates = wanted }
        }
    }
}
