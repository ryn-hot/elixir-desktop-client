import QtQuick
import ".."
import "../settings" as Settings

// "Waiting for you": the downloads that wait, one row each, bound to the store's rows. Under it,
// quiet, "Decided just now": the downloads this page decided that have left the list, to be seen
// again read-only. The chosen one is lit. A press, Return or Space chooses and opens it (`chosen`);
// Up and Down only move the lit row (`moved`), so that in a narrow window the list stays in
// sight. The list is one Tab stop: the chosen row, or the first.
//
// It is as tall as its rows; the page scrolls it when it does not fit.
Item {
    id: root
    property Item store: null               // the ReviewStore
    property bool locked: false             // a decision is out: another download cannot be chosen
    signal chosen(string id)                // the person chose a row: a press, Return or Space
    signal moved(string id)                 // Up or Down lit another row

    readonly property int rowCount: store ? store.count : 0
    readonly property int decidedCount: store ? store.decidedNow.count : 0
    implicitWidth: 328
    implicitHeight: column.implicitHeight

    // Rows are counted down the waiting list, then down "Decided just now".
    function keyAt(i) {
        if (store === null) return ""
        return i < rowCount ? store.waiting.keyAt(i) : store.decidedNow.keyAt(i - rowCount)
    }
    function holderAt(i) {
        if (i < rowCount) return rows.itemAt(i)
        return decidedSlot.item !== null ? decidedSlot.item.repeater.itemAt(i - rowCount) : null
    }
    function indexOf(id) {
        if (store === null || id === "") return -1
        var at = store.waiting.indexOfKey(id)
        if (at >= 0) return at
        at = store.decidedNow.indexOfKey(id)
        return at >= 0 ? rowCount + at : -1
    }
    function rowAt(i) {
        var holder = holderAt(i)
        return holder !== null ? holder.row : null
    }
    function step(from, by) {
        var to = from + by
        if (store === null || to < 0 || to >= rowCount + decidedCount) {
            return
        }
        root.moved(keyAt(to))
        // The row is there, or is built this frame: the keyboard goes to it either way.
        Qt.callLater(function() {
            var row = root.rowAt(to)
            if (row !== null) row.forceActiveFocus()
        })
    }
    // The keyboard back on the chosen row, as when the list is shown again. When the chosen one
    // is not listed (it left, or nothing is chosen), the first row has it, else the list itself:
    // the keyboard is never left on something hidden.
    function focusChosen() {
        var row = rowAt(indexOf(store !== null ? store.chosenId : ""))
        if (row === null) row = rowAt(0)
        if (row !== null) row.forceActiveFocus()
        else root.forceActiveFocus()
    }
    // Where a row stands in the list, for the page to scroll it into view; null when not listed.
    // Its row is built now if its turn had not come yet.
    function placeOf(id) {
        var at = indexOf(id)
        if (at < 0) return null
        if (at < rowCount) {
            built = Math.max(built, Math.ceil((at + 1) / buildStep) * buildStep)
        }
        list.forceLayout()
        if (decidedSlot.item !== null) decidedSlot.item.layOut()
        column.forceLayout()
        var holder = holderAt(at)
        if (holder === null) return null
        return { y: holder.mapToItem(root, 0, 0).y, h: holder.height }
    }

    // A long list is not built in one go: the first ten rows at once, then ten on each frame.
    readonly property int buildStep: 10
    property int built: buildStep
    FrameAnimation {
        running: root.built < root.rowCount
        onTriggered: root.built += root.buildStep
    }

    Column {
        id: column
        width: parent.width
        SectionHeader {
            objectName: "reviewListHeader"
            width: parent.width
            small: true
            title: "Waiting for you"
            detail: root.store !== null && root.store.listLoaded ? String(root.rowCount) : ""
        }
        Item { width: 1; height: 6 }
        Settings.LoadNotice {
            objectName: "reviewListNotice"
            width: parent.width
            loading: root.store !== null && root.store.listLoading && !root.store.listLoaded
            failed: root.store !== null && root.store.listFailed && !root.store.listLoaded
            loadingWords: root.store !== null ? root.store.listLoadingWords : ""
            failedWords: root.store !== null ? root.store.listFailedWords : ""
            detail: root.store !== null ? root.store.listFailure : ""
            onAgain: if (root.store !== null) root.store.loadList()
        }
        Group {
            objectName: "reviewListGroup"
            visible: root.rowCount > 0
            width: parent.width
            Item {
                width: parent.width; height: list.implicitHeight + 12
                Column {
                    id: list
                    x: 6; y: 6; width: parent.width - 12; spacing: 2
                    Repeater {
                        id: rows
                        model: root.store ? root.store.waiting : null
                        // Each holder keeps its row's room and builds the row when its turn comes.
                        Item {
                            id: holder
                            required property int index
                            required property var model
                            readonly property Item row: slot.item
                            width: list.width
                            height: 58
                            readonly property bool due: index >= 0 && index < root.built
                            onDueChanged: if (due) slot.active = true
                            Component.onCompleted: if (due) slot.active = true
                            Loader {
                                id: slot
                                active: false
                                sourceComponent: ReviewWaitRow {
                                    width: holder.width
                                    rowId: String(holder.model.id)
                                    kind: holder.model.kind
                                    title: holder.model.title
                                    whatWords: holder.model.whatWords
                                    whyWords: holder.model.whyLabel
                                    selected: root.store !== null && rowId === root.store.chosenId
                                    tabStop: selected || (root.store !== null && root.store.chosenId === "" && holder.index === 0)
                                    enabled: !root.locked
                                    onChosen: root.chosen(rowId)
                                    onStepped: function(by) { root.step(holder.index, by) }
                                }
                            }
                        }
                    }
                }
            }
        }
        // Nothing waits, but some were decided just now: the empty words, above that group.
        Loader {
            active: root.store !== null && root.store.listLoaded && root.rowCount === 0 && root.decidedCount > 0
            visible: active
            width: parent.width             // as tall as what it holds
            sourceComponent: Column {
                spacing: 4
                Item { width: 1; height: 4 }
                Txt {
                    objectName: "reviewListEmpty"
                    width: parent.width
                    text: root.store !== null ? root.store.emptyWords : ""
                    font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
                }
                Txt {
                    width: parent.width
                    text: root.store !== null ? root.store.emptyDetailWords : ""
                    font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
            }
        }
        // Decided just now: quiet rows (no orange), chosen as the waiting ones are. At most
        // twenty, so they are built at once.
        Loader {
            id: decidedSlot
            active: root.decidedCount > 0
            visible: active
            width: parent.width             // as tall as what it holds
            sourceComponent: Column {
                readonly property Item repeater: decidedRows
                function layOut() { decidedList.forceLayout(); forceLayout() }
                Item { width: 1; height: 22 }
                SectionHeader {
                    objectName: "reviewDecidedHeader"
                    width: parent.width
                    small: true
                    title: "Decided just now"
                    detail: String(root.decidedCount)
                }
                Item { width: 1; height: 6 }
                Group {
                    width: parent.width
                    Item {
                        width: parent.width; height: decidedList.implicitHeight + 12
                        Column {
                            id: decidedList
                            x: 6; y: 6; width: parent.width - 12; spacing: 2
                            Repeater {
                                id: decidedRows
                                model: root.store ? root.store.decidedNow : null
                                Item {
                                    id: decidedHolder
                                    required property int index
                                    required property var model
                                    readonly property Item row: decidedRow
                                    width: decidedList.width
                                    height: 58
                                    ReviewWaitRow {
                                        id: decidedRow
                                        objectName: "reviewDecidedRow"
                                        width: decidedHolder.width
                                        rowId: String(decidedHolder.model.id)
                                        kind: decidedHolder.model.kind
                                        title: decidedHolder.model.title
                                        whatWords: decidedHolder.model.whatWords
                                        whyWords: ""
                                        selected: root.store !== null && rowId === root.store.chosenId
                                        tabStop: selected || (root.store !== null && root.store.chosenId === ""
                                                              && root.rowCount === 0 && decidedHolder.index === 0)
                                        enabled: !root.locked
                                        onChosen: root.chosen(rowId)
                                        onStepped: function(by) { root.step(root.rowCount + decidedHolder.index, by) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
