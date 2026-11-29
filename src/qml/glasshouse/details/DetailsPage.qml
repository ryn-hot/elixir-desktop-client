import QtQuick
import QtQuick.Controls
import ".."
import "../settings" as Settings

// The page of one movie, show or anime in the Glasshouse look: the header at the top, then for
// a series the season bar and its episodes, then the files. The page owns the two stores and
// puts the parts together; each part owns its own presses.
//
// The season shown is the store's first choice when the seasons arrive, and after that only
// what the person picks. Nothing is asked while the page is hidden (the stores see to that);
// when it is shown again it asks again for the title and the season.
Item {
    id: root
    objectName: "detailsView"               // the frame, the tests and the tours know this page by it

    // ---- what every caller hands in ----
    property string mediaId: ""
    property StackView stackView: null

    // ---- what the frame reads ----
    readonly property bool seeThrough: true // drawn on the window's own wash; the stack's background stays away
    readonly property string backdropSource: titleStore.backdropUrl
    readonly property real backdropShift: flick.contentY
    readonly property real toolbarTint: 0.22
    readonly property var frame: stackView && stackView.frame !== undefined ? stackView.frame : null

    // The pages a row's "Review" and "See progress" open. Each asks for what it shows when it
    // comes into sight. A test may put stand-ins here.
    property var reviewPage: Qt.resolvedUrl("../downloads/ReviewPage.qml")
    property var progressPage: Qt.resolvedUrl("../downloads/DownloadsPage.qml")

    // ---- what the parts use ----
    function toast(text, detail, options) {
        if (frame !== null && typeof frame.toast === "function") {
            var o = options || ({})
            // The frame's toasts outlive the page: the words of one with a button are kept, so
            // that toast can be taken down when the page goes.
            actionWords = o.action ? String(text || "") : ""
            frame.toast(text, detail || "", o)
        }
    }
    property string actionWords: ""         // the last toast this page showed with a button, "" if none
    // The person has left: a button on this page's toast would call into a page that is gone,
    // so the toast is taken down. The host does not say whose toast it shows; its words do.
    function dropOwnToast() {
        var host = frame !== null && frame.toastHost ? frame.toastHost : null
        if (host !== null && actionWords !== "" && host.showing && host.text === actionWords) {
            host.dismiss()
        }
        actionWords = ""
    }
    Component.onDestruction: dropOwnToast()
    readonly property alias sheetParent: sheets
    // The sheets "Get episodes" and "Fix match…" once made, null before; for a test to look into.
    readonly property alias findDialog: findLoader.item
    readonly property alias fixDialog: fixLoader.item

    // ---- the stores ----
    readonly property bool active: visible && String(apiClient.authToken || "") !== ""
    property string seasonId: ""            // the season shown
    readonly property alias title: titleStore
    readonly property alias season: seasonStore

    TitleStore {
        id: titleStore
        mediaId: root.mediaId
        active: root.active
    }
    SeasonStore {
        id: seasonStore
        seriesId: titleStore.isSeries ? root.mediaId : ""
        seasonId: root.seasonId
        active: root.active
    }

    // ---- what the frame is told before a playback starts ----

    // An episode as the player's top writes it: "S2 · E4 · The Night Market". From the season
    // shown when it holds the episode, else from the keeper of episode names; "" when not known.
    function playerWords(episodeId) {
        var own = episodeId !== "" ? seasonStore.rawEpisode(episodeId) : null
        var words = own !== null ? seasonStore.labelOf(own) : names !== null ? names.words(episodeId, false) : ""
        return String(words || "").replace("  ", " · ")
    }
    // The server's answer to a start names no title, so the frame is told what is being started:
    // the title, and the words of every episode this page knows, for when the server chooses
    // the episode. A page with no frame tells nobody.
    function notePlaying(episodeId) {
        if (frame === null || typeof frame.notePlaying !== "function") {
            return
        }
        // One pass over the season: a search per episode would grow with the square of its length.
        var lines = ({})
        var known = titleStore.isSeries ? seasonStore.rawEpisodes() : []
        for (var i = 0; i < known.length; ++i) {
            var id = String(known[i].id || "")
            if (id !== "") {
                lines[id] = String(seasonStore.labelOf(known[i]) || "").replace("  ", " · ")
            }
        }
        var resumeId = titleStore.resumeEpisodeId
        if (resumeId !== "" && lines[resumeId] === undefined) {
            var resumeWords = playerWords(resumeId)
            if (resumeWords !== "") {
                lines[resumeId] = resumeWords
            }
        }
        frame.notePlaying({
            mediaId: mediaId,
            title: titleStore.title,
            year: Number(titleStore.field(titleStore.details, "year", 0) || (titleStore.row ? titleStore.row.year : 0)) || 0,
            kind: titleStore.kind,
            art: titleStore.backdropUrl !== "" ? titleStore.backdropUrl : titleStore.posterUrl,
            episodeId: episodeId,
            line: episodeId === "" ? "" : lines[episodeId] !== undefined ? lines[episodeId] : playerWords(episodeId),
            lines: lines
        })
    }

    // The first season is chosen once, when the seasons arrive; a refresh never moves it.
    function takeFirstSeason() {
        if (seasonId === "" && titleStore.firstSeasonId !== "") {
            seasonId = titleStore.firstSeasonId
        }
    }
    Connections {
        target: titleStore
        function onFirstSeasonIdChanged() { root.takeFirstSeason() }
    }

    // The season shown, as the season list names it.
    property string seasonTitle: ""
    property int seasonNumber: 0
    function readSeason() {
        var list = titleStore.seasons
        for (var i = 0; i < list.count; ++i) {
            var one = list.get(i)
            if (String(one.id) === seasonId) {
                seasonTitle = String(one.title || "")
                seasonNumber = Number(one.number) || 0
                return
            }
        }
        seasonTitle = ""
        seasonNumber = 0
        // A turn later, once the list has finished changing.
        Qt.callLater(root.keepSeasonInList)
    }
    // The season shown has gone from a list that came: the page falls back to the store's first
    // choice, or to no season when the list is empty.
    function keepSeasonInList() {
        if (!titleStore.seasonsLoaded || (seasonId === "" && titleStore.firstSeasonId === "")) {
            return
        }
        var list = titleStore.seasons
        var rows = []
        for (var i = 0; i < list.count; ++i) {
            var one = list.get(i)
            if (String(one.id) === seasonId) {
                return
            }
            rows.push({ id: String(one.id), hasFiles: one.hasFiles === true })
        }
        seasonId = rows.length > 0 ? titleStore.chooseFirst(rows) : ""
    }
    onSeasonIdChanged: {
        readSeason()
        Qt.callLater(root.wantName)
        titleStore.namesChanged()
    }
    Connections {
        target: titleStore.seasons
        function onCountChanged() { root.readSeason() }
        function onDataChanged() { root.readSeason() }
        function onModelReset() { root.readSeason() }
    }
    // The server's season objects, for the sheet "Get episodes".
    function rawSeasons() {
        var out = []
        var list = titleStore.seasons
        for (var i = 0; i < list.count; ++i) {
            var one = list.get(i)
            out.push({ id: String(one.id), season_number: Number(one.number) || 0, title: String(one.title || ""),
                       episode_count: Number(one.episodeCount) || 0, has_files: one.hasFiles === true })
        }
        return out
    }

    // ---- the numbers on the big button ----

    // Which episode a series stopped in: from the season shown when it holds it, else from the
    // frame's keeper of episode names, as Home asks it. A page with no frame keeps its own.
    readonly property Item names: frame && frame.episodeNames ? frame.episodeNames : ownNames.item
    Loader { id: ownNames; active: !(root.frame && root.frame.episodeNames); sourceComponent: EpisodeNames {} }
    property int listSeen: 0                // the keeper's number for the library list this page last took

    // The numbers of an episode once a season shown has named it, kept when another season is
    // picked: { id, season, episode }, or null.
    property var keptNumbers: null
    function numbersOf(episode) {
        return { season: Number(episode.season_number) || 0,
                 episode: Number(episode.episode_number) || Number(episode.absolute_episode_number) || 0 }
    }
    function keepResumeNumbers() {
        var episodeId = titleStore.resumeEpisodeId
        var own = episodeId !== "" ? seasonStore.rawEpisode(episodeId) : null
        if (own) {
            var numbers = numbersOf(own)
            numbers.id = episodeId
            keptNumbers = numbers
        }
    }
    function episodeNumbers(seasonId, episodeId) {
        var own = seasonStore.rawEpisode(episodeId)
        if (own) {
            return numbersOf(own)
        }
        if (keptNumbers !== null && keptNumbers.id === episodeId) {
            return { season: keptNumbers.season, episode: keptNumbers.episode }
        }
        var known = names && names.names ? names.names[episodeId] : undefined
        if (known) {
            return { season: Number(known.season) || 0, episode: Number(known.episode) || Number(known.absolute) || 0 }
        }
        return null
    }
    // Asks the keeper only for an episode the page cannot name: before the seasons are in, the
    // season the page is about to show may well be the one. The resume season's own list names
    // it, unless that list failed to load.
    function wantName() {
        var episodeId = titleStore.resumeEpisodeId
        var seasonOf = titleStore.resumeSeasonId
        if (!active || names === null || episodeId === "" || seasonOf === "") {
            return
        }
        if (!titleStore.seasonsLoaded && !titleStore.seasonsFailed) {
            return
        }
        if (seasonStore.rawEpisode(episodeId) !== null || (keptNumbers !== null && keptNumbers.id === episodeId)) {
            return
        }
        if (seasonOf === seasonId && !seasonStore.failed) {
            return
        }
        if (listSeen === 0) {
            listSeen = names.listArrived()
        }
        names.want(seasonOf, episodeId, listSeen)
    }
    Connections {
        target: titleStore
        // A turn later: the store chooses the first season just after it says the seasons are in.
        function onResumeEpisodeIdChanged() { Qt.callLater(root.wantName) }
        function onSeasonsLoadedChanged() { Qt.callLater(root.wantName) }
        function onSeasonsFailedChanged() { Qt.callLater(root.wantName) }
    }
    Connections {
        target: root.names
        function onRevChanged() { titleStore.namesChanged() }
    }
    Connections {
        target: seasonStore
        function onRawChanged() {
            root.keepResumeNumbers()
            titleStore.namesChanged()
            Qt.callLater(root.wantName)         // the season shown may no longer hold the episode
            if (findLoader.item !== null) {
                root.handRows(findLoader.item)
            }
        }
        function onFailedChanged() { Qt.callLater(root.wantName) }
        // An episode was deleted, hidden or allowed again: the title's files and hidden count too.
        function onChangedFiles() { titleStore.refreshDetails() }
    }

    // Grows by one each time the season store took a list of episodes from the server (it takes
    // the season it wants, and drops a late one for a season left). The sheet "Get episodes"
    // counts only these towards offering again what was just asked for: the list handed in again
    // at an opening is the same list and says nothing new.
    property int listsTaken: 0
    // The episodes of a press that worked in this page's life, by id, and the press out now.
    // Downloads may not hold such an episode's download yet; nothing of it outlives a sign-out.
    property var askedIds: ({})
    property var pressIds: []
    function forgetAsked() {
        askedIds = ({})
        pressIds = []
    }
    Connections {
        target: apiClient
        function onEpisodesReceived(seasonId, episodes) {
            if (seasonStore.seasonId !== "" && String(seasonId) === seasonStore.seasonId) {
                root.listsTaken += 1
            }
        }
        function onAuthTokenChanged() {
            if (String(apiClient.authToken || "") === "") root.forgetAsked()
        }
        function onBaseUrlChanged() { root.forgetAsked() }
    }
    // The press's episodes are taken as asked for when it worked; a failure asked for nothing.
    function pressAnswered(ok) {
        if (ok) {
            var asked = askedIds
            for (var i = 0; i < pressIds.length; ++i) {
                asked[pressIds[i]] = true
            }
            askedIds = asked
        }
        pressIds = []
    }

    // ---- coming and going ----

    property bool wasHidden: false
    onActiveChanged: {
        if (!active) {
            wasHidden = true
        } else if (wasHidden) {
            wasHidden = false
            // A turn later, once both stores have seen that they are in sight.
            Qt.callLater(root.shownAgain)
        }
    }
    function shownAgain() {
        if (!active) {
            return
        }
        listSeen = names !== null ? names.listArrived() : 0
        titleStore.refresh()
        // Coming into sight already asked for the season unless its last request is still out.
        if (seasonStore.loadTicket === 0) {
            seasonStore.refresh()
        }
        wantName()
    }

    // A different title: nothing of the last one is kept.
    property string shownId: ""
    onMediaIdChanged: {
        if (shownId !== "" && shownId !== mediaId) {
            seasonId = ""
            listSeen = 0
            keptNumbers = null
            flick.contentY = 0
            files.chosen = false
            if (findLoader.item !== null) findLoader.item.close()
            if (fixLoader.item !== null) fixLoader.item.close()
            Qt.callLater(titleStore.load)   // once the store has let the last title go
        }
        shownId = mediaId
    }
    Component.onCompleted: {
        shownId = mediaId
        titleStore.episodeNumbers = function(seasonId, episodeId) { return root.episodeNumbers(seasonId, episodeId) }
        // The frame hears what was pressed just before each start; the stores send as ever.
        titleStore.beforePlay = function(what) { root.notePlaying(what.episodeId) }
        seasonStore.beforePlay = function(what) { root.notePlaying(what.episodeId) }
        titleStore.load()
        takeFirstSeason()
        readSeason()
    }

    // ---- what the parts hand to the page ----

    // The rows shown may still be another season's while the chosen one is on its way or failed
    // to load: nothing is asked for from them until they are the chosen season's.
    function findEpisode(episodeId) {
        if (!seasonStore.showsChosen) {
            return
        }
        var episode = seasonStore.rawEpisode(episodeId)
        if (episode === null) {
            return
        }
        var dialog = openFind()
        dialog.openForEpisode(episode)
    }
    function findMissing() {
        if (!seasonStore.showsChosen) {
            return
        }
        openFind().openForSeason()
    }
    function openFind() {
        findLoader.active = true
        var dialog = findLoader.item
        dialog.mediaId = mediaId
        dialog.details = titleStore.details
        dialog.kind = titleStore.kind
        dialog.seasons = rawSeasons()
        findTitle = titleStore.title
        handRows(dialog)
        return dialog
    }
    // The title the sheet was last opened for: a press that fails after the page moved on names it.
    property string findTitle: ""
    // The sheet is given the season the rows belong to, with those rows.
    function handRows(dialog) {
        dialog.seasonId = seasonStore.rowsSeasonId
        dialog.seasonNumber = seasonStore.rowsSeasonNumber
        dialog.episodes = seasonStore.rawEpisodes()
    }
    function fixMatch(fileId) {
        fixLoader.active = true
        var dialog = fixLoader.item
        dialog.mediaId = mediaId
        dialog.kind = titleStore.kind
        dialog.mediaTitle = titleStore.title
        dialog.year = Number(titleStore.field(titleStore.details, "year", 0) || (titleStore.row ? titleStore.row.year : 0)) || 0
        // Bound, so the count follows the page when its details come again while the sheet is open.
        dialog.fileCount = Qt.binding(function() { return titleStore.fileCount })
        dialog.openForEntry(titleStore.reviewEntry(fileId))
    }

    // "See progress" opens Downloads at that download, "Review" the review page with it
    // chosen. Neither asks for anything here: the pages ask when they are shown.
    function field(object, snake, camel) {
        if (!object) {
            return ""
        }
        var value = object[camel]
        if (value === undefined || value === null || value === "") {
            value = object[snake]
        }
        return value === undefined || value === null ? "" : String(value)
    }
    function openProgress(subscriptionId, justAsked) {
        var focusId = String(subscriptionId || "")
        if (stackView) {
            stackView.push(progressPage, { stackView: stackView, focusIntentId: focusId, justAsked: justAsked === true })
        }
    }
    // An episode the server is looking for, or has found, is in the downloads list by now.
    readonly property var lookedForStates: ["searching", "downloading", "post_processing", "review_needed"]
    function progressOf(episodeId) {
        var episode = seasonStore.rawEpisode(episodeId)
        var acquisition = episode && episode.acquisition ? episode.acquisition : ({})
        var focusId = field(acquisition, "subscription_id", "subscriptionId")
        var state = String(acquisition.state || "").toLowerCase()
        // Asked for here and not looked for yet: Downloads may not list it for a look or two.
        openProgress(focusId, askedIds[String(episodeId)] === true && lookedForStates.indexOf(state) < 0)
    }
    function reviewOf(episodeId) {
        var episode = seasonStore.rawEpisode(episodeId)
        var acquisition = episode && episode.acquisition ? episode.acquisition : ({})
        var releaseId = field(acquisition, "release_id", "releaseId")
        if (releaseId === "") {
            openProgress(field(acquisition, "subscription_id", "subscriptionId"))
            return
        }
        if (stackView) {
            stackView.push(reviewPage, {
                stackView: stackView,
                releaseId: releaseId,
                subscriptionId: field(acquisition, "subscription_id", "subscriptionId")
            })
        }
    }

    // The title is gone: back to where the person came from, and say so there.
    function titleDeleted(message) {
        if (stackView && stackView.currentItem === root && stackView.depth > 1) {
            stackView.pop()
        }
        toast(message, "", ({}))
    }

    // ---- what is drawn ----

    Flickable {
        id: flick
        objectName: "detailsScroller"
        anchors.fill: parent
        contentWidth: width
        contentHeight: body.y + body.height + 48
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
            id: body
            x: Tokens.margin
            // As in the approved picture: the poster's top 24 px under the toolbar.
            y: 24
            width: Math.max(0, Math.min(Tokens.contentW, flick.width - 2 * Tokens.margin))
            spacing: 0

            DetailsHeader {
                id: header
                objectName: "detailsHeader"
                width: parent.width
                height: implicitHeight
                title: titleStore
                season: seasonStore
                page: root
                seasonTitle: root.seasonTitle
                onGetMissing: root.findMissing()
                onDeleted: function(message) { root.titleDeleted(message) }
            }

            Item {
                visible: seasonsNotice.shown
                width: parent.width; height: visible ? 28 + seasonsNotice.height : 0
                Settings.LoadNotice {
                    id: seasonsNotice
                    objectName: "seasonsNotice"
                    y: 28
                    width: parent.width
                    loading: titleStore.isSeries && titleStore.seasonsTicket !== 0 && !titleStore.seasonsLoaded
                    failed: titleStore.isSeries && titleStore.seasonsFailed && !titleStore.seasonsLoaded
                    loadingWords: "Loading the seasons…"
                    failedWords: "Could not load the seasons."
                    detail: titleStore.seasonsFailure
                    onAgain: titleStore.loadSeasons()
                }
            }

            Item {
                visible: titleStore.noSeasons
                width: parent.width; height: visible ? 28 + noSeasons.implicitHeight : 0
                Txt {
                    id: noSeasons
                    objectName: "noSeasons"
                    y: 28
                    width: parent.width
                    text: "No seasons yet."
                    font.pixelSize: Tokens.fsBody; color: Tokens.text2
                }
            }

            // The season bar and the episodes are built the first time a series shows them, and
            // kept after: a film never needs them, and what they hold (a row's request, an open
            // sheet) must outlive a moment with no season.
            Item {
                id: barSlot
                readonly property bool wanted: titleStore.isSeries && titleStore.seasonsLoaded && titleStore.seasonCount > 0
                visible: wanted
                // Once built it stays: set here rather than bound, so nothing takes it down.
                onWantedChanged: if (wanted) bar.active = true
                Component.onCompleted: if (wanted) bar.active = true
                width: parent.width; height: visible && bar.item !== null ? 28 + bar.item.height : 0
                Loader {
                    id: bar
                    active: false
                    y: 28
                    width: parent.width
                    sourceComponent: SeasonBar {
                        objectName: "seasonBar"
                        height: implicitHeight
                        title: titleStore
                        season: seasonStore
                        page: root
                        seasonId: root.seasonId
                        onPicked: function(id) { root.seasonId = id }
                    }
                }
            }

            Item {
                id: episodesSlot
                readonly property bool wanted: titleStore.isSeries && root.seasonId !== ""
                visible: wanted
                // Once built it stays: set here rather than bound, so nothing takes it down.
                onWantedChanged: if (wanted) episodes.active = true
                Component.onCompleted: if (wanted) episodes.active = true
                width: parent.width; height: visible && episodes.item !== null ? 14 + episodes.item.height : 0
                Loader {
                    id: episodes
                    active: false
                    y: 14
                    width: parent.width
                    sourceComponent: EpisodeList {
                        objectName: "episodeList"
                        height: implicitHeight
                        title: titleStore
                        season: seasonStore
                        page: root
                        onFindWanted: function(id) { root.findEpisode(id) }
                        onReviewWanted: function(id) { root.reviewOf(id) }
                        onProgressWanted: function(id) { root.progressOf(id) }
                    }
                }
            }

            Item {
                visible: files.shown
                width: parent.width; height: visible ? 28 + files.height : 0
                FilesGroup {
                    id: files
                    objectName: "filesGroup"
                    y: 28
                    width: parent.width
                    height: implicitHeight
                    title: titleStore
                    season: seasonStore
                    page: root
                    onFixMatchWanted: function(fileId) { root.fixMatch(fileId) }
                }
            }
        }
    }

    // Sheets and questions are centred on this, above the page.
    Item {
        id: sheets
        objectName: "detailsSheets"
        anchors.fill: parent
        z: 10

        // The two sheets, made when first needed and kept after, so a press still out outlives
        // the sheet being closed.
        Loader {
            id: findLoader
            active: false
            sourceComponent: GetEpisodesSheet {
                parent: sheets
                active: root.active
                Component.onCompleted: store.listSerial = Qt.binding(function() { return root.listsTaken })
                // The rows asked for say "Searching…" until the next list of episodes comes.
                onRequested: function(episodeIds) {
                    var ids = []
                    for (var i = 0; episodeIds && i < episodeIds.length; ++i) ids.push(String(episodeIds[i]))
                    root.pressIds = ids
                    seasonStore.searching(ids)
                }
                // Said when it worked. A failure is said by the sheet while it is open; one that
                // came after the page closed it (another title shown) is said by the page.
                // Asked for again either way: after a failure the next list clears "Searching…".
                onFinished: function(ok, words) {
                    root.pressAnswered(ok)
                    if (ok) {
                        root.toast(words, "", ({}))
                    } else if (!visible) {
                        root.toast(words, root.findTitle, ({ tone: "bad" }))
                    }
                    seasonStore.refresh()
                }
                onAddOnsWanted: if (root.frame !== null && typeof root.frame.open === "function") root.frame.open("extensions")
            }
        }
        Loader {
            id: fixLoader
            active: false
            sourceComponent: FixMatchSheet {
                parent: sheets
                active: root.active
                onApplied: function(words) {
                    root.toast(words, "", ({}))
                    titleStore.reloadReviews()
                    titleStore.refresh()
                }
            }
        }
        // The server no longer waits for a choice on the file shown in "Fix match…": the files
        // are looked at again, so the button leaves that file.
        Connections {
            target: fixLoader.item !== null ? fixLoader.item.store : null
            function onGone(entryId) { titleStore.reloadReviews() }
        }
    }
}
