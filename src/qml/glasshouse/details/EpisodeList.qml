import QtQuick
import QtQuick.Controls
import ".."
import "../settings" as Settings

// The episodes of the season shown, as one rounded panel of rows, each bound to its row in the
// season store. It is as tall as its rows: the page scrolls, not the list.
//
// Every row owns its requests: one for its mark, one for playing, one for its other button. A
// press shows busy on that row's control alone, and what went wrong is said under that row with
// "Try again". Nothing changes on a press: the mark turns when the server's answer comes, and a
// toast with Undo follows. What a row cannot do itself (finding an episode, a review, the
// downloads) is handed to the page.
//
// The list is one Tab stop per row at most: Up and Down go from row to row. Each row's "…" menu
// has "About this episode", which shows what the row has no room for.
Item {
    id: root
    property Item title: null              // the TitleStore
    property Item season: null             // the SeasonStore
    property Item page: null               // toast() and sheetParent
    // How long a press is waited for. A test shortens it.
    property int askLimit: 60000
    signal findWanted(string episodeId)
    signal reviewWanted(string episodeId)
    signal progressWanted(string episodeId)
    // The sheet that asks before an episode is deleted, and the one about an episode, for a test
    // to look into. Almost no visit opens either, so each is built the first time it is asked
    // for. Until then the name holds a stand-in whose `ask` / `showEpisode` builds the sheet and
    // asks it, and whose `close` does nothing (there is nothing open); from then on it is the
    // sheet itself. Read the name again after the first asking: a value taken before it stays
    // the stand-in.
    readonly property var deleteSheet: deleteSlot.item !== null ? deleteSlot.item : deleteAsker
    readonly property var infoSheet: infoSlot.item !== null ? infoSlot.item : infoAsker

    readonly property int rowCount: season ? season.episodes.count : 0
    // Bumped once rows have come or gone, so that each row looks up its neighbours again.
    property int links: 0
    function relink() { links += 1 }
    // Before the first answer, after a failure (the rows shown would be another season's), or
    // while a season with nothing shown yet is on its way.
    readonly property bool showNotice: season !== null && (season.failed || !season.loaded || (season.loading && rowCount === 0))
    readonly property bool showRows: season !== null && !showNotice && rowCount > 0
    readonly property bool showEmpty: season !== null && season.loaded && !season.failed && !season.loading && rowCount === 0
    // Another season's episodes are on their way: these rows are of the season being left.
    readonly property bool dimRows: season !== null && season.loading && rowCount > 0

    implicitWidth: 800
    implicitHeight: column.implicitHeight

    function toast(text, detail, options) {
        if (page !== null && typeof page.toast === "function") {
            page.toast(text, detail, options)
        }
    }
    // The row of an episode, or null when it is not there or not built yet.
    function rowItem(id) {
        for (var i = 0; i < rows.count; ++i) {
            var item = rows.itemAt(i)
            if (item !== null && item.episodeId === id) {
                return item.row
            }
        }
        return null
    }
    function rowAt(i) {
        var holder = rows.itemAt(i)
        return holder !== null ? holder.row : null
    }

    // A long season is not built in one go: that would hold the window for several frames. The
    // first ten rows are built at once when a season's rows arrive, then ten more on each frame
    // until all are; the rows not built yet hold their room meanwhile.
    readonly property int buildStep: 10
    property int built: buildStep
    onSeasonChanged: built = buildStep
    onRowCountChanged: if (rowCount === 0) built = buildStep
    FrameAnimation {
        running: root.built < root.rowCount
        onTriggered: root.built += root.buildStep
    }

    // An Undo runs in the list's own request, not a row's, since the row may have gone (another
    // season is shown) by the time Undo is pressed. One Undo at a time; the row, if it is still
    // there, shows busy. Until it has been answered well, or the person presses that row's mark
    // again, the list remembers it: its answer gets a toast with no Undo of its own, and a "Try
    // again" after a failure still says when the place could not be put back.
    property string undoId: ""
    property string undoAction: ""
    property bool undoPlaceLost: false
    property string undoLabel: ""
    readonly property string undoBusyId: undoAsk.busy ? undoId : ""
    function forgetUndo(id) {
        if (undoId !== "" && undoId === id && !undoAsk.busy) {
            undoId = ""
            undoAction = ""
            undoPlaceLost = false
            undoLabel = ""
        }
    }
    function undo(id, action, placeLost, label) {
        var store = season
        if (store === null || undoAsk.busy) {
            return false
        }
        var item = rowItem(id)
        if (item !== null && item.markBusy) {
            return false                        // a mark of that row is out already
        }
        undoId = id
        undoAction = action
        undoPlaceLost = placeLost === true
        undoLabel = String(label || "")
        return undoAsk.run(function() { store.mark(id, action) })
    }
    function markedWords(action) {
        return action === "watched" ? "Marked as watched" : "Marked as not watched"
    }

    // Undo and Try again on a toast may be pressed after the list has gone (the person left the
    // page); they then do nothing. `life` is a plain object, so the toast can still read it.
    property var life: ({ alive: true })
    Component.onDestruction: life.alive = false
    function undoLater(id, action, placeLost, label) {
        var life = root.life
        var list = root
        return function() {
            if (life.alive) {
                list.undo(id, action, placeLost, label)
            }
        }
    }

    Ask {
        id: undoAsk
        failWords: "Could not undo that."
        limit: root.askLimit
        onFinished: function(ok) {
            if (ok) {
                return                          // the store's `marked` brings the toast
            }
            if (undoAsk.error === "") {
                root.forgetUndo(root.undoId)    // signed out or changed server: nothing to say
                return
            }
            var said = undoAsk.error
            var reason = said.indexOf(undoAsk.failWords) === 0 ? said.slice(undoAsk.failWords.length).trim() : said
            root.toast(undoAsk.failWords, reason, {
                tone: "bad",
                action: "Try again",
                onAction: root.undoLater(root.undoId, root.undoAction, root.undoPlaceLost, root.undoLabel)
            })
        }
    }

    Connections {
        target: root.season
        // Another season's rows: its first ten are built at once, the rest on the frames after.
        function onRowsSeasonIdChanged() { root.built = root.buildStep }
        function onMarked(id, action, hadPlace, label) {
            if (root.undoId !== "" && root.undoId === id && root.undoAction === action) {
                var placeLost = root.undoPlaceLost
                var named = root.undoLabel !== "" ? root.undoLabel : label
                root.undoId = ""                // answered well: nothing more to remember
                root.toast(root.markedWords(action),
                           placeLost ? "The place you had reached could not be put back." : named)
                return
            }
            if (action === "reset") {
                root.toast("Starts from the beginning", label)
                return
            }
            if (action !== "watched" && action !== "unwatched") {
                return
            }
            var opposite = action === "watched" ? "unwatched" : "watched"
            root.toast(root.markedWords(action), label, {
                action: "Undo",
                onAction: root.undoLater(id, opposite, hadPlace && action === "watched", label)
            })
        }
        function onEpisodeDeleted(id, message) {
            root.toast(message, "")
        }
    }

    Column {
        id: column
        width: parent.width

        Item {
            objectName: "episodesNotice"
            visible: root.showNotice
            width: parent.width
            height: visible ? notice.height : 0
            Settings.LoadNotice {
                id: notice
                width: parent.width
                loading: root.season !== null && root.season.loading
                failed: root.season !== null && root.season.failed
                loadingWords: root.season !== null ? root.season.loadingWords : ""
                failedWords: root.season !== null ? root.season.failedWords : ""
                detail: root.season !== null ? root.season.failure : ""
                onAgain: if (root.season !== null) root.season.load()
            }
        }
        Item {
            visible: root.showEmpty
            width: parent.width; height: visible ? 44 : 0
            Txt {
                objectName: "episodesEmpty"
                x: 2; anchors.verticalCenter: parent.verticalCenter
                text: "No episodes in this season yet."
                font.pixelSize: Tokens.fsControl; color: Tokens.text3
            }
        }
        Group {
            id: group
            objectName: "episodesGroup"
            visible: root.showRows
            width: parent.width
            color: Qt.rgba(0.09, 0.095, 0.12, 0.80)
            // The store's model itself, so that a row updated in place keeps its item.
            Repeater {
                id: rows
                model: root.season ? root.season.episodes : null
                // Each row's neighbours, for Up and Down, are looked up again once rows come or go.
                onItemAdded: Qt.callLater(root.relink)
                onItemRemoved: Qt.callLater(root.relink)
                // Each holder keeps the room of its row and builds the row once the list says
                // its turn has come (`built`); a row once built stays built while it exists.
                Item {
                    id: holder
                    required property int index
                    required property var model
                    readonly property string episodeId: String(model.id)
                    readonly property Item row: slot.item
                    width: group.width
                    // A row not built yet is as tall as a plain row, so the list does not jump.
                    height: slot.item !== null ? slot.item.height : 58
                    // Set, never bound: once its turn has come the row stays built, even when
                    // `built` starts again from ten for another season. A holder whose row has
                    // just been taken out of the model has the index -1 until it goes: it builds
                    // nothing, as it has no row to show.
                    readonly property bool due: index >= 0 && index < root.built
                    onDueChanged: if (due) slot.active = true
                    Component.onCompleted: if (due) slot.active = true
                    Loader {
                        id: slot
                        active: false
                        sourceComponent: EpisodeRow {
                            id: row
                            readonly property string episodeId: holder.episodeId
                            // Whose words are shown under the row: the press that failed last.
                            property string lastFailed: ""
                            readonly property Item failedAsk: lastFailed === "mark" ? marking : lastFailed === "play" ? playing
                                                            : lastFailed === "allow" ? allowing : null
                            objectName: "episodeRow"
                            width: holder.width
                            number: holder.model.number
                            title: holder.model.title
                            subWords: holder.model.subWords
                            description: holder.model.description
                            stillUrl: holder.model.stillUrl
                            state: holder.model.state
                            progress: holder.model.progress
                            percentWords: holder.model.percentWords
                            leftWords: holder.model.leftWords
                            trailingWords: holder.model.trailingWords
                            tone: holder.model.tone
                            action: holder.model.action
                            actionWords: holder.model.actionWords
                            canPlay: holder.model.canPlay
                            hidden: holder.model.hidden
                            label: holder.model.label
                            last: holder.index === root.rowCount - 1
                            above: { root.links; return holder.index > 0 ? root.rowAt(holder.index - 1) : null }
                            below: { root.links; return holder.index < rows.count - 1 ? root.rowAt(holder.index + 1) : null }
                            dimmed: root.dimRows
                            // A row of the season being left takes no press: what it would act on is about to change.
                            enabled: !dimmed
                            markBusy: marking.busy || root.undoBusyId === episodeId
                            playBusy: playing.busy
                            actionBusy: allowing.busy
                            problem: failedAsk !== null ? failedAsk.error : ""
                            canRetry: failedAsk !== null && failedAsk.offersRetry
                            menu: {
                                var entries = [{ id: "about", text: "About this episode" }]
                                if (holder.model.state !== "missing") {
                                    entries.push({ id: "mark", text: holder.model.state === "watched" ? "Mark as not watched" : "Mark as watched" })
                                }
                                if (holder.model.canRestart) {
                                    entries.push({ id: "reset", text: "Start from the beginning" })
                                }
                                if (holder.model.canDelete) {
                                    entries.push({ id: "delete", text: "Delete episode…", destructive: true })
                                }
                                return entries
                            }

                            // Sends one mark of the person's own through this row's request. An Undo
                            // of this row still waiting is let go: this press says what is wanted now.
                            function markWith(wanted) {
                                if (root.undoBusyId === episodeId) {
                                    return false
                                }
                                root.forgetUndo(episodeId)
                                var id = episodeId
                                var store = root.season
                                return marking.run(function() { store.mark(id, wanted) })
                            }

                            Ask {
                                id: marking
                                failWords: "Could not mark this episode."
                                limit: root.askLimit
                                onFinished: function(ok) { if (!ok && marking.error !== "") row.lastFailed = "mark" }
                            }
                            Ask {
                                id: playing
                                failWords: "Could not start playing."
                                limit: root.askLimit
                                onFinished: function(ok) { if (!ok && playing.error !== "") row.lastFailed = "play" }
                            }
                            Ask {
                                id: allowing
                                failWords: "Could not allow it again."
                                limit: root.askLimit
                                onFinished: function(ok) { if (!ok && allowing.error !== "") row.lastFailed = "allow" }
                            }

                            onMarkPressed: markWith(holder.model.state === "watched" ? "unwatched" : "watched")
                            onPlayPressed: {
                                var id = episodeId
                                var store = root.season
                                playing.run(function() { store.playEpisode(id) })
                            }
                            onActionPressed: {
                                var id = episodeId
                                switch (holder.model.action) {
                                case "allow":
                                    var store = root.season
                                    allowing.run(function() { store.allowAgain(id) })
                                    break
                                case "get":
                                case "search-again":
                                case "try-again":
                                    root.findWanted(id)
                                    break
                                case "review":
                                    root.reviewWanted(id)
                                    break
                                case "progress":
                                    root.progressWanted(id)
                                    break
                                }
                            }
                            onRetryPressed: if (failedAsk !== null) failedAsk.retry()
                            onMenuPicked: function(which) {
                                if (which === "mark") {
                                    markWith(holder.model.state === "watched" ? "unwatched" : "watched")
                                } else if (which === "reset") {
                                    markWith("reset")
                                } else if (which === "delete") {
                                    root.deleteSheet.ask({ id: episodeId, label: holder.model.label, canHide: holder.model.canHide })
                                } else if (which === "about") {
                                    root.infoSheet.showEpisode({ label: holder.model.label, title: holder.model.title, stillUrl: holder.model.stillUrl,
                                                                  subWords: holder.model.subWords, description: holder.model.description,
                                                                  state: holder.model.state, trailingWords: holder.model.trailingWords,
                                                                  message: holder.model.message })
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Once built, a sheet is kept: it may be open, or have a request out.
    QtObject {
        id: deleteAsker
        readonly property bool opened: false
        readonly property bool visible: false
        function ask(row) {
            deleteSlot.active = true
            deleteSlot.item.ask(row)
        }
        function close() {}
    }
    QtObject {
        id: infoAsker
        readonly property bool opened: false
        readonly property bool visible: false
        function showEpisode(row) {
            infoSlot.active = true
            infoSlot.item.showEpisode(row)
        }
        function close() {}
    }
    Loader {
        id: deleteSlot
        active: false
        sourceComponent: DeleteEpisodeSheet {
            season: root.season
            askLimit: root.askLimit
            parent: root.page !== null && root.page.sheetParent ? root.page.sheetParent : Overlay.overlay
        }
    }
    Loader {
        id: infoSlot
        active: false
        sourceComponent: EpisodeInfoSheet {
            parent: root.page !== null && root.page.sheetParent ? root.page.sheetParent : Overlay.overlay
        }
    }
}
