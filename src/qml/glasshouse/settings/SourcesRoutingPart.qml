import QtQuick
import ".."

// Where new titles come from: which add-on finds and adds new movies, TV shows and anime, one
// choice for the whole server.
//
// The three choices are kept in one record on the server with the language of downloads
// (FindStore), and each change sends the whole record. So only one change goes at a time, every
// choice waits while one is out, and when a save fails the other rows say so too.
SettingsPart {
    id: root
    readonly property Item store: page !== null ? page.find : null
    readonly property bool ready: store !== null && store.loaded
    // Someone who may see none of the rows asks for nothing and is shown no notice.
    readonly property bool wanted: movieRow.allowed || seriesRow.allowed || animeRow.allowed
    // Asked for each time the part comes into sight. The first time, `shown()` can come before
    // the part and its rows have learnt of the page (and so of the store and of who may see the
    // rows), so each of those arriving is a time to ask too.
    function ask() { if (store !== null && wanted && showing) store.load() }
    onShown: ask()
    onStoreChanged: ask()
    onWantedChanged: ask()

    // One kind of title, and the add-on that finds it.
    component RouteRow: Setting {
        id: routeRow
        property string kind: ""
        // The store's own save for this row: the whole record, sent by the store.
        readonly property Item saving: root.store === null ? null
                                     : kind === "movie" ? root.store.movieSaving
                                     : kind === "series" ? root.store.seriesSaving : root.store.animeSaving
        // A failed save of the shared record that this row did not make.
        readonly property string shared: root.store !== null ? String(root.store.recordProblems[kind] || "") : ""
        when: root.ready
        ask: saving
        detail: shared !== "" ? shared : (root.store !== null ? String(root.store.routeNotes[kind] || "") : "")
        detailTone: shared !== "" ? "bad" : ""
        Select {
            objectName: "routeChoice:" + routeRow.kind
            width: 280
            label: routeRow.title
            options: root.store !== null ? root.store.routeOptions[routeRow.kind] : []
            value: root.store !== null ? root.store.route[routeRow.kind] : undefined
            busy: root.store !== null && root.store.recordBusy
            onPicked: function(wanted) { root.store.setRoute(routeRow.kind, wanted) }
        }
    }

    LoadNotice {
        loading: root.wanted && root.store !== null && root.store.loading
        failed: root.wanted && root.store !== null && root.store.failed && !root.store.loaded
        loadingWords: "Loading where new titles come from…"
        failedWords: "Could not load where new titles come from."
        detail: root.store !== null ? root.store.failure : ""
        onAgain: root.store.load()
    }
    // Asking for the record again after a save did not get an answer: the rows wait meanwhile.
    LoadNotice {
        objectName: "checkNotice"
        loading: root.store !== null && root.store.checkFailed && root.store.loadTicket !== 0
        failed: root.wanted && root.store !== null && root.store.loaded && root.store.checkFailed
        failedWords: root.store !== null ? root.store.checkFailedWords : ""
        detail: root.store !== null ? root.store.checkFailure : ""
        onAgain: root.store.refresh()
    }

    SettingsSection {
        name: "where-new-titles-come-from"
        RouteRow { id: movieRow; name: "sources.movies"; kind: "movie" }
        RouteRow { id: seriesRow; name: "sources.series"; kind: "series" }
        RouteRow { id: animeRow; name: "sources.anime"; kind: "anime" }
    }
}
