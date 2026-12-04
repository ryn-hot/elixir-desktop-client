import QtQuick
import ".."

// The playbacks that stopped with a fault, under "Watching now": a quiet line, then a card of
// the newest five as the store holds them, each with who it was, the add-on and when, and a
// closed "Details for fixing problems" fold with the code, the playback's number and how it
// reached the person. A playback that already stopped has nothing to stop, so it has no button.
// "Show all (N)" under the card when the store holds fewer than it counted; once pressed, every
// one shows and the button goes (there is no way back to five). Drawn only while there is a fault
// and "Watching now" shows its rows or says nobody is watching.
//
//   store   the set-up's store (faults, faultCount, faultsAll, showAllFaults, words)
Column {
    id: root
    property var store: null
    readonly property var setupWords: store ? store.words : null
    readonly property int shownCount: store ? store.faults.count : 0

    visible: store !== null && store.faultCount > 0
             && (store.watchingState === "shown" || store.watchingState === "empty")
    width: 744
    spacing: 0

    Item { width: 1; height: 12 }
    Txt {
        objectName: "liveSetupFaultsTitle"
        x: 2; height: 20
        verticalAlignment: Text.AlignVCenter
        text: root.setupWords ? root.setupWords.faultsHeading : ""
        font.pixelSize: Tokens.fsCaption; font.weight: Font.DemiBold; color: Tokens.text3
    }
    Item { width: 1; height: 6 }
    Group {
        objectName: "liveSetupFaults"
        width: parent.width
        Column {
            width: parent.width
            Repeater {
                id: faultRows
                model: root.store ? root.store.faults : 0
                LiveSetupRow {
                    id: faultRow
                    function field(name, fallback) {
                        var value = model[name]
                        return value === undefined || value === null ? fallback : value
                    }
                    objectName: "liveSetupFault:" + String(field("sessionId", ""))
                    width: parent.width
                    words: root.setupWords
                    last: index === root.shownCount - 1
                    initial: field("known", false) === true ? String(field("initial", "")) : ""
                    icon: initial === "" ? "user" : ""
                    tone: Tokens.grey
                    title: String(field("title", ""))
                    line: String(field("line", ""))
                    fold.toggleName: "liveSetupFaultFold"
                    fold.rows: root.setupWords ? root.setupWords.playbackFold({
                        faulted: true, foldCode: field("foldCode", ""), foldNumber: field("foldNumber", ""),
                        foldWay: field("foldWay", ""), foldState: field("foldState", ""), foldRevision: field("foldRevision", ""),
                        foldFailovers: field("foldFailovers", ""), foldRenewals: field("foldRenewals", "")
                    }) : []
                }
            }
        }
    }
    Item {
        visible: showAll.visible
        width: 1; height: 8
    }
    Btn {
        id: showAll
        objectName: "liveSetupShowAllFaults"
        visible: root.store !== null && root.store.faultCount > root.shownCount && !root.store.faultsAll
        variant: "quiet"; size: "small"
        text: root.setupWords ? root.setupWords.showAll(root.store.faultCount) : ""
        onClicked: if (root.store) root.store.showAllFaults()
    }
}
