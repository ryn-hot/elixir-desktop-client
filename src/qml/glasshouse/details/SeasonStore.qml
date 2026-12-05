import QtQuick
import Elixir 1.0
import "../settings" as Settings
import "../Plain.js" as Plain

// The episodes of the season the Details page shows, as rows ready to show, with the count and
// the strip above them, and the plain senders for what a row can do.
//
// The page sets `seriesId`, `seasonId` and `active` (true while the page is in sight). A change
// of season asks for that season; the rows of the last one stay until the new ones arrive, so
// the list never empties and jumps. Nothing is asked while the page is hidden: coming back into
// sight asks again for the season shown, since the player may have changed its marks.
//
// A sender is plain: the part runs it inside its own Ask.
//     marking.run(function() { store.mark(id, "watched") })
// A mark changes its row from the server's answer to it, never from the press. Marking a whole
// season is several requests, so the store runs that itself: see markSeason().
Item {
    id: root
    visible: false

    property string seriesId: ""
    property string seasonId: ""
    property bool active: false

    // How long a request for the list is waited for, how long one mark of a season is, and how
    // often the downloads moving may ask again. A test shortens them.
    property int loadLimit: 60000
    property int markLimit: 60000
    property int downloadsGap: 2000

    property bool loaded: false                 // some season's rows are in
    property bool failed: false                 // the season asked for could not be loaded
    property string failure: ""                 // the server's own words about that
    property double loadTicket: 0
    property string askedSeason: ""             // the season the request out is for
    property string shownSeason: ""             // the season whose rows are shown
    // Asking for a season that is not shown yet; a quiet refresh of the shown one is not this.
    readonly property bool loading: loadTicket !== 0 && askedSeason !== shownSeason
    readonly property string loadingWords: "Loading episodes…"
    readonly property string failedWords: "Could not load the episodes of this season."

    KeyedListModel {
        id: list
        keyFields: ["id"]
        fields: ["id", "number", "title", "subWords", "stillUrl", "state", "progress", "percentWords",
            "leftWords", "trailingWords", "tone", "action", "actionWords", "canPlay", "canDelete",
            "canHide", "hidden", "hasPlace", "canRestart", "label", "description", "message"]
    }
    readonly property alias episodes: list

    // The season the rows now in the model belong to, which lags behind `seasonId` while another
    // season is on its way or failed to load. What acts on the rows uses these, not `seasonId`.
    readonly property string rowsSeasonId: shownSeason
    property int rowsSeasonNumber: 0
    readonly property bool showsChosen: rowsSeasonId === seasonId && loaded

    property int watchedCount: 0
    property int episodeCount: 0
    property string countWords: ""              // "3 of 8 watched"
    property var strip: []                      // one { state, progress } per episode, in order
    property int gettableCount: 0               // rows that can be asked for: Get, Search again, Try again
    property bool allWatched: false             // every episode in the library is watched

    signal marked(string id, string action, bool hadPlace, string label)
    signal episodeDeleted(string id, string message)
    // An episode was deleted, hidden or allowed again and the server has answered: the title's
    // files and hidden count are out of date.
    signal changedFiles()

    // The server's own episodes, as it last sent them, with later marks put in.
    property var raw: []

    // Marks answered while a request for the list was out, by episode: that list may have been
    // read before them, so they are put back on top of it.
    property var marksSince: ({})
    // Episodes a search was just started for, by id, until the next list comes.
    property var searchingIds: ({})

    // ---- asking ----

    function load() { ask(false) }
    function refresh() { ask(true) }

    // One request at a time. A request for a season the page has left is let go: its answer
    // is not taken. `again` says that what is on its way may be older than a change just made,
    // so the season is asked for once more when it is in.
    property bool askAgain: false
    function ask(again) {
        if (!active || seasonId === "" || apiClient.authToken === "") {
            return                              // asked for when the page is in sight again
        }
        if (loadTicket !== 0 && askedSeason === seasonId) {
            if (again) {
                askAgain = true
            }
            return
        }
        askAgain = false
        askedSeason = seasonId
        if (seasonId !== shownSeason) {
            failed = false                      // asking again after a failure: loading, not failed
            failure = ""
        }
        marksSince = ({})
        downloadsSeen = downloadsPrint()        // the list asked for now is at least this new
        var opened = apiClient.beginRequestTicket()
        loadTicket = opened
        apiClient.fetchEpisodes(seasonId)
        apiClient.endRequestTicket(opened)
    }

    Component.onCompleted: ask(false)
    onActiveChanged: {
        if (active) {
            ask(false)
            if (libraryOwed) {
                libraryAgain()
            }
        } else {
            stopSeason(true)
        }
    }
    onSeasonIdChanged: {
        failed = false
        failure = ""
        stopSeason(true)
        ask(false)
    }
    onSeriesIdChanged: forgetAll()

    Settings.LoadWatch {
        id: loadWatch
        ticket: root.loadTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.loadTicket) {
                return
            }
            root.loadTicket = 0
            root.askAgain = false
            root.marksSince = ({})
            // Rows already shown for this season stay as they are; a season not shown yet says so.
            if (root.askedSeason !== root.shownSeason) {
                root.failed = true
                root.failure = loadWatch.said
            }
        }
    }

    // The downloads moved: a missing episode may have arrived. The client says so on every poll,
    // since its answer carries the time, so the season is asked for again only when something
    // of this title moved. Asked again at most once in `downloadsGap`, never on top of a request
    // already out, and never for a season that failed to load ("Try again" is for that).
    property bool downloadsPending: false
    property string downloadsSeen: ""
    // What of the downloads belongs to this series, without the parts that change on every poll.
    // A manager's item names no library item, so it cannot be told apart and is kept in.
    function downloadsPrint() {
        var items = apiClient.mediaAcquisitionItems || []
        var parts = []
        for (var i = 0; i < items.length; ++i) {
            var item = items[i] || ({})
            var owner = String(item.mediaItemId || "")
            if (owner !== "" && owner !== seriesId) {
                continue
            }
            var children = []
            var kids = item.children || []
            for (var j = 0; j < kids.length; ++j) {
                var child = kids[j] || ({})
                children.push([child.id, child.phase, child.releaseId || ""].join("/"))
            }
            parts.push([item.intentId, item.phase, item.stage, item.targetCount, item.displayedChildCount,
                        item.blocker ? item.blocker.code : ""].join("/") + "[" + children.join(",") + "]")
        }
        parts.sort()
        return parts.join("|")
    }
    function downloadsMoved() {
        if (!active || loadTicket !== 0 || failed) {
            return
        }
        if (downloadsPrint() === downloadsSeen) {
            return
        }
        if (downloadsTimer.running) {
            downloadsPending = true
            return
        }
        downloadsPending = false
        ask(true)
        downloadsTimer.restart()
    }
    Timer {
        id: downloadsTimer
        interval: Math.max(1, root.downloadsGap)
        onTriggered: {
            if (root.downloadsPending) {
                root.downloadsPending = false
                root.downloadsMoved()
            }
        }
    }

    function take(episodes) {
        var copy = []
        for (var i = 0; i < episodes.length; ++i) {
            copy.push(JSON.parse(JSON.stringify(episodes[i])))
        }
        // A mark answered after this list was asked for is newer than the list: it stays, and
        // the season is asked for once more.
        var laterMarks = 0
        for (var id in marksSince) {
            for (var k = 0; k < copy.length; ++k) {
                if (String(copy[k].id || "") === id) {
                    copy[k].playback_state = marksSince[id]
                    laterMarks += 1
                }
            }
        }
        marksSince = ({})
        searchingIds = ({})
        raw = copy
        shownSeason = seasonId
        rowsSeasonNumber = copy.length > 0 ? number(copy[0].season_number) : 0
        loaded = true
        failed = false
        failure = ""
        rebuild()
        if (laterMarks > 0) {
            ask(true)
        }
    }

    function forgetAll() {
        stopSeason(false)
        // A request already out for the season wanted now is still the one wanted.
        if (!(loadTicket !== 0 && askedSeason === seasonId && apiClient.authToken !== "")) {
            loadTicket = 0
            askedSeason = ""
        }
        askAgain = false
        shownSeason = ""
        loaded = false
        failed = false
        failure = ""
        ownMarks = ({})
        marksSince = ({})
        searchingIds = ({})
        downloadsSeen = ""
        libraryOwed = false
        raw = []
        rowsSeasonNumber = 0
        rebuild()
        seasonTotal = 0
        seasonDone = false
        ask(false)
    }

    // ---- the rows ----

    function rebuild() {
        var rows = []
        var stripped = []
        var watched = 0
        var gettable = 0
        var present = 0
        var presentWatched = 0
        for (var i = 0; i < raw.length; ++i) {
            var row = rowFor(raw[i])
            rows.push(row)
            stripped.push({ state: row.state, progress: row.progress })
            if (row.state === "watched") {
                watched += 1
            }
            if (row.action === "get" || row.action === "search-again" || row.action === "try-again") {
                gettable += 1
            }
            if (row.state !== "missing") {
                present += 1
                if (row.state === "watched") {
                    presentWatched += 1
                }
            }
        }
        list.setItems(rows)
        recount(stripped, watched, gettable, present, presentWatched)
    }
    function recount(stripped, watched, gettable, present, presentWatched) {
        strip = stripped
        watchedCount = watched
        episodeCount = stripped.length
        countWords = stripped.length > 0 ? watched + " of " + stripped.length + " watched" : ""
        gettableCount = gettable
        allWatched = present > 0 && presentWatched === present
    }
    function rebuildOne(index) {
        list.upsert(rowFor(raw[index]))
        var stripped = []
        var watched = 0
        var gettable = 0
        var present = 0
        var presentWatched = 0
        for (var i = 0; i < list.count; ++i) {
            var row = list.get(i)
            stripped.push({ state: row.state, progress: row.progress })
            if (row.state === "watched") watched += 1
            if (row.action === "get" || row.action === "search-again" || row.action === "try-again") gettable += 1
            if (row.state !== "missing") {
                present += 1
                if (row.state === "watched") presentWatched += 1
            }
        }
        recount(stripped, watched, gettable, present, presentWatched)
    }

    function number(value) {
        var n = Number(value)
        return isFinite(n) ? n : 0
    }
    function playbackOf(episode) {
        return episode.playback_state || episode.playbackState || ({})
    }
    function resumeOf(episode) {
        var state = playbackOf(episode)
        return Math.max(0, number(state.resume_seconds !== undefined ? state.resume_seconds : state.resumeSeconds))
    }
    function runtimeOf(episode) {
        return Math.max(0, Math.round(number(episode.runtime_seconds !== undefined ? episode.runtime_seconds : episode.runtimeSeconds)))
    }
    // How long the episode is: the server's figure from playback, else the catalogue's.
    function durationOf(episode) {
        var state = playbackOf(episode)
        var played = number(state.duration_seconds !== undefined ? state.duration_seconds : state.durationSeconds)
        return played > 0 ? played : runtimeOf(episode)
    }
    function flag(object, snake, camel) {
        return object !== undefined && object !== null && (object[snake] === true || object[camel] === true)
    }

    // The same words as Home's cards.
    function lengthWords(seconds) {
        var minutes = Math.round(seconds / 60)
        if (minutes < 1) return ""
        if (minutes < 60) return minutes + " min"
        var rest = minutes % 60
        return Math.floor(minutes / 60) + "h " + (rest < 10 ? "0" : "") + rest + "m"
    }
    function leftWords(seconds) {
        if (seconds <= 0) return ""
        if (seconds < 45) return "Less than a minute left"
        return lengthWords(Math.max(60, seconds)) + " left"
    }

    // The episode as Home and the frame write it: "S2 · E4  The Night Market", "Special · E2"
    // for a season numbered 0, and the running number alone when it has none in its season.
    function labelOf(episode) {
        var seasonNumber = number(episode.season_number)
        var inSeason = number(episode.episode_number) > 0
        var count = inSeason ? number(episode.episode_number) : number(episode.absolute_episode_number)
        var season = !inSeason && count > 0 ? "" : seasonNumber > 0 ? "S" + seasonNumber : "Special"
        var head = season + (season !== "" && count > 0 ? " · " : "") + (count > 0 ? "E" + count : "")
        var title = String(episode.title || "").trim()
        return title !== "" ? head + "  " + title : head
    }

    function stillOf(episode) {
        var url = String(episode.thumbnail_url || episode.thumbnailUrl || "")
        if (url === "") {
            return ""
        }
        if (url.charAt(0) === "/" && String(apiClient.baseUrl || "") !== "") {
            url = String(apiClient.baseUrl) + url
        }
        return url + (url.indexOf("?") >= 0 ? "&" : "?") + "w=320&h=180"
    }

    // What an episode that is not in the library is doing, in plain words.
    function missingWords(acquisitionState, hidden) {
        if (hidden) return "Hidden"
        switch (acquisitionState) {
        case "blocked": return "Hidden"
        case "queued": return "Queued"
        case "searching": return "Searching…"
        case "downloading": return "Downloading…"
        case "post_processing": return "Almost ready…"
        case "review_needed": return "Needs your review"
        case "no_results": return "No results"
        case "failed": return "Failed"
        default: return "Not in your library yet"
        }
    }

    // The one thing a row not in the library offers, as the classic page chose it: the server's
    // action first, else what its state calls for. Getting is never offered for a hidden one.
    function actionOf(acquisitionAction, acquisitionState, hidden, canRestore) {
        if (hidden) {
            return canRestore ? "allow" : ""
        }
        var said = acquisitionAction
        if (said === "") {
            if (acquisitionState === "review_needed") said = "review"
            else if (acquisitionState === "queued" || acquisitionState === "searching"
                     || acquisitionState === "downloading" || acquisitionState === "post_processing") said = "view_progress"
            else if (acquisitionState === "no_results") said = "search_again"
            else if (acquisitionState === "failed") said = "try_again"
            else said = "get_episode"
        }
        switch (said) {
        case "get_episode": return "get"
        case "search_again": return "search-again"
        case "try_again": return "try-again"
        case "review": return "review"
        case "view_progress": return "progress"
        case "allow_again": return canRestore ? "allow" : ""
        default: return ""
        }
    }
    // "Try again" on a row means only "do my last press again", so a failed search, which opens
    // the dialog like a search with no results, says "Search again" too.
    readonly property var actionNames: ({
        "get": "Get", "search-again": "Search again", "try-again": "Search again",
        "review": "Review", "progress": "See progress", "allow": "Allow again"
    })

    function notThereOf(episode) {
        var lifecycle = episode.lifecycle || ({})
        var acquisitionState = String((episode.acquisition || ({})).state || "").toLowerCase()
        var hasFile = episode.has_file === true || episode.hasFile === true
        return !hasFile || flag(lifecycle, "blocked_in_elixir", "blockedInElixir")
            || (acquisitionState !== "" && acquisitionState !== "available")
    }
    // A place counts from 30 seconds, as the row shows it: shorter is the start of the episode.
    function stateOf(episode) {
        return notThereOf(episode) ? "missing"
             : playbackOf(episode).watched === true ? "watched"
             : resumeOf(episode) >= 30 ? "progress"
             : "unwatched"
    }
    function hasPlaceOf(episode) {
        return stateOf(episode) === "progress"
    }

    function rowFor(episode) {
        var lifecycle = episode.lifecycle || ({})
        var acquisition = episode.acquisition || ({})
        var acquisitionState = String(acquisition.state || "").toLowerCase()
        var hidden = flag(lifecycle, "blocked_in_elixir", "blockedInElixir")
        var hasFile = episode.has_file === true || episode.hasFile === true
        var notThere = notThereOf(episode)
        var resume = resumeOf(episode)
        var duration = durationOf(episode)
        var runtime = runtimeOf(episode)
        var running = lengthWords(runtime > 0 ? runtime : duration)
        var id = String(episode.id || "")
        var searched = notThere && !hidden && searchingIds[id] === true

        var state = stateOf(episode)
        var progress = state === "progress" && duration > 0 ? Math.min(1, resume / duration) : 0
        var trailing = ""
        var tone = "quiet"
        if (state === "watched") {
            trailing = "Watched"
        } else if (state === "unwatched") {
            trailing = running
        } else if (searched) {
            trailing = "Searching…"             // a search was just started; the next list says more
        } else if (state === "missing") {
            trailing = missingWords(acquisitionState, hidden)
            if (acquisitionState === "review_needed" || acquisitionState === "failed") {
                tone = "attention"
            }
        }
        var action = notThere && !searched
            ? actionOf(String(acquisition.action || "").toLowerCase(), acquisitionState, hidden,
                       flag(lifecycle, "can_restore", "canRestore"))
            : ""
        var count = number(episode.episode_number) > 0 ? number(episode.episode_number) : number(episode.absolute_episode_number)
        var title = String(episode.title || "").trim()
        return {
            id: id,
            number: count,
            title: title !== "" ? title : count > 0 ? "Episode " + count : "Episode",
            subWords: running,
            stillUrl: stillOf(episode),
            state: state,
            progress: progress,
            percentWords: state === "progress" ? Math.round(progress * 100) + "%" : "",
            leftWords: state === "progress" && duration > resume ? leftWords(duration - resume) : "",
            trailingWords: trailing,
            tone: tone,
            action: action,
            actionWords: action !== "" ? actionNames[action] : "",
            canPlay: hasFile && !hidden,
            canDelete: flag(lifecycle, "can_delete_locally", "canDeleteLocally"),
            canHide: flag(lifecycle, "can_block_in_elixir", "canBlockInElixir"),
            hidden: hidden,
            hasPlace: state === "progress", canRestart: state !== "missing" && resume >= 30,   // a watched episode can keep a place
            label: labelOf(episode),
            description: Plain.text(episode.description),
            // The server's own words about an episode that is not in the library.
            message: notThere ? Plain.text(acquisition.message) : ""
        }
    }

    function indexOf(id) {
        var which = String(id || "")
        for (var i = 0; i < raw.length; ++i) {
            if (String(raw[i].id || "") === which) {
                return i
            }
        }
        return -1
    }

    // The server's own objects, for the kept dialog.
    function rawEpisode(id) {
        var i = indexOf(id)
        return i >= 0 ? JSON.parse(JSON.stringify(raw[i])) : null
    }
    function rawEpisodes() {
        return JSON.parse(JSON.stringify(raw))
    }

    // ---- the senders ----

    // Set by the page: function({ mediaId, episodeId, fileId }) called at each press of
    // playEpisode, just before the request is sent. Null: nothing.
    property var beforePlay: null
    function playEpisode(id) {
        if (typeof beforePlay === "function") {
            beforePlay({ mediaId: seriesId, episodeId: String(id), fileId: "" })
        }
        apiClient.startEpisodePlayback(seriesId, String(id))
    }

    // The marks this store sent, by episode, until the server answers: whether the episode had
    // a place before, and its name, for the toast that follows.
    property var ownMarks: ({})
    function mark(id, action) {
        var which = String(id || "")
        if (which === "") {
            return
        }
        var i = indexOf(which)
        var episode = i >= 0 ? raw[i] : ({})
        var marks = ownMarks
        marks[which] = {
            hadPlace: i >= 0 && hasPlaceOf(episode),
            label: i >= 0 ? labelOf(episode) : "",
            sentAt: Date.now()
        }
        ownMarks = marks
        apiClient.updateMediaItemWatchState(which, "episode", String(action), i >= 0 ? runtimeOf(episode) : 0)
    }

    function deleteEpisode(id, hide) {
        apiClient.deleteEpisode(String(id), hide === true)
    }
    function allowAgain(id) {
        apiClient.restoreEpisode(String(id))
    }

    // Puts the server's new state for one episode into the list and redraws that row alone.
    function takeMark(id, playbackState) {
        var i = indexOf(id)
        if (i < 0) {
            return false
        }
        var episode = raw[i]
        var before = playbackOf(episode)
        var merged = {}
        for (var key in before) {
            merged[key] = before[key]
        }
        var after = playbackState || ({})
        for (var name in after) {
            merged[name] = after[name]
        }
        episode.playback_state = merged
        if (loadTicket !== 0) {
            var later = marksSince
            later[String(id)] = merged
            marksSince = later
        }
        rebuildOne(i)
        return true
    }

    // The Find Episodes dialog started a search for these episodes: their rows say so, with no
    // button, until the next list of episodes comes with the server's word on them.
    function searching(ids) {
        var marks = searchingIds
        var given = ids || []
        for (var i = 0; i < given.length; ++i) {
            marks[String(given[i])] = true
        }
        searchingIds = marks
        for (var j = 0; j < given.length; ++j) {
            var at = indexOf(given[j])
            if (at >= 0) {
                rebuildOne(at)
            }
        }
    }

    // ---- marking a whole season ----

    // The server has no route for a season, so each episode that needs it is marked on its
    // own, one after the other, each waiting for the last one's answer. If one fails or gets no
    // answer it stops there, `seasonProblem` says how far it got, and continueSeason() goes on
    // with what is left. A change of season or the page going out of sight stops it too, and
    // says so when that season is shown again; a sign-out stops it quietly.
    property int seasonTotal: 0
    property int seasonStep: 0                  // the episode it is on, from 1; 0 when idle
    property int seasonMarked: 0
    property bool seasonDone: false
    property string seasonRunSeason: ""         // the season the run is for
    property string seasonProblemWords: ""
    // Said only while the run's season is the one shown.
    readonly property string seasonProblem: seasonProblemWords !== ""
        && seasonRunSeason === seasonId && showsChosen ? seasonProblemWords : ""
    readonly property bool seasonBusy: seasonStep > 0
    property string seasonAction: ""
    property var seasonQueue: []
    property string seasonCurrent: ""
    property double seasonTicket: 0

    function needsIt(episode, action) {
        var watched = playbackOf(episode).watched === true
        if (action === "watched") {
            return (episode.has_file === true || episode.hasFile === true) && !watched
        }
        return watched
    }

    // The episodes markSeason(watched) would mark now: none while the rows are not the chosen
    // season's, since it would mark the wrong ones.
    function toMark(watched) {
        var action = watched ? "watched" : "unwatched"
        var out = []
        if (!showsChosen) {
            return out
        }
        for (var i = 0; i < raw.length; ++i) {
            if (needsIt(raw[i], action)) {
                out.push(raw[i])
            }
        }
        return out
    }
    // How many, for the question before it.
    function wouldMark(watched) {
        return toMark(watched).length
    }
    // How many of those have a place, which marking loses.
    function placesAmong(watched) {
        var marking = toMark(watched)
        var places = 0
        for (var i = 0; i < marking.length; ++i) {
            if (hasPlaceOf(marking[i])) {
                places += 1
            }
        }
        return places
    }

    function markSeason(watched) {
        if (seasonBusy || !active || apiClient.authToken === "" || !showsChosen) {
            return false
        }
        var action = watched ? "watched" : "unwatched"
        var ids = toMark(watched).map(function(one) { return String(one.id || "") })
        seasonDone = false
        seasonProblemWords = ""
        seasonRunSeason = rowsSeasonId
        if (ids.length === 0) {
            seasonTotal = 0
            seasonMarked = 0
            seasonQueue = []
            return false
        }
        seasonAction = action
        seasonQueue = ids
        seasonTotal = ids.length
        seasonMarked = 0
        seasonNext()
        return true
    }

    // Goes on only with the season the run is for, shown again.
    function continueSeason() {
        if (seasonBusy || seasonQueue.length === 0 || !active || apiClient.authToken === ""
                || seasonRunSeason !== seasonId || !showsChosen) {
            return false
        }
        seasonProblemWords = ""
        seasonNext()
        return true
    }

    function seasonNext() {
        var queue = seasonQueue.slice()
        while (queue.length > 0) {
            var i = indexOf(queue[0])
            if (i >= 0 && needsIt(raw[i], seasonAction)) {
                break
            }
            queue.shift()                       // already as wanted, or gone from the list
            seasonMarked += 1
        }
        if (queue.length === 0) {
            seasonQueue = []
            seasonStep = 0
            seasonCurrent = ""
            seasonDone = true
            seasonDoneTimer.restart()
            libraryAgain()                      // so that Home and the big button follow
            return
        }
        seasonCurrent = queue.shift()
        seasonQueue = queue
        seasonStep = seasonMarked + 1
        var episode = raw[indexOf(seasonCurrent)]
        var opened = apiClient.beginRequestTicket()
        seasonTicket = opened
        apiClient.updateMediaItemWatchState(seasonCurrent, "episode", seasonAction, runtimeOf(episode))
        apiClient.endRequestTicket(opened)
        seasonWatch.restart()
    }

    // It stopped part way: the episode it was on goes back at the head of what is left.
    function seasonStopped(reason) {
        seasonWatch.stop()
        seasonTicket = 0
        seasonStep = 0
        var queue = seasonQueue.slice()
        if (seasonCurrent !== "") {
            queue.unshift(seasonCurrent)
        }
        seasonQueue = queue
        seasonCurrent = ""
        seasonProblemWords = "Marked " + seasonMarked + " of " + seasonTotal + "." + (reason !== "" ? " " + reason : "")
        if (seasonMarked > 0) {
            libraryAgain()
        }
    }

    // `leaving` is a change of season or the page going out of sight: a run under way stops
    // where it is and says so, and what is left waits for that season to be shown again.
    // Otherwise (a sign-out, a dropped request) everything of the run is let go quietly.
    function stopSeason(leaving) {
        var underWay = seasonStep > 0
        seasonWatch.stop()
        seasonStepTimer.stop()
        seasonTicket = 0
        seasonStep = 0
        if (leaving === true) {
            if (underWay) {
                var queue = seasonQueue.slice()
                if (seasonCurrent !== "") {
                    queue.unshift(seasonCurrent)
                }
                seasonQueue = queue
                seasonCurrent = ""
                seasonProblemWords = "Marked " + seasonMarked + " of " + seasonTotal
                    + ". It stopped when you left this season."
                if (seasonMarked > 0) {
                    libraryAgain()              // asked now, or when the page is shown again
                }
            }
            return
        }
        seasonQueue = []
        seasonCurrent = ""
        seasonProblemWords = ""
        seasonRunSeason = ""
    }

    Timer {
        id: seasonWatch
        interval: Math.max(1, root.markLimit)
        onTriggered: {
            if (root.seasonTicket !== 0) {
                root.seasonStopped(Plain.reason(loadWatch.said))
            }
        }
    }
    // The next mark is sent once the last answer has been dealt with, not from inside it.
    Timer {
        id: seasonStepTimer
        interval: 0
        onTriggered: if (root.seasonStep > 0) root.seasonNext()
    }
    Timer { id: seasonDoneTimer; interval: 2200; onTriggered: root.seasonDone = false }

    // ---- what the client says ----

    Connections {
        target: apiClient
        function onAuthTokenChanged() {
            if (apiClient.authToken === "") {
                root.forgetAll()
            } else {
                root.ask(false)
            }
        }
        function onEpisodesReceived(seasonId, episodes) {
            // Only the season wanted now: a late answer for a season left is dropped.
            if (String(seasonId) !== root.seasonId || root.seasonId === "") {
                return
            }
            root.take(episodes || [])
        }
        function onMediaWatchStateUpdated(mediaItemId, itemType, action, playbackState) {
            if (String(itemType) !== "episode") {
                return
            }
            var id = String(mediaItemId)
            root.takeMark(id, playbackState)
            var own = root.ownMarks[id]
            if (own !== undefined) {
                var marks = root.ownMarks
                delete marks[id]
                root.ownMarks = marks
                if (Date.now() - own.sentAt <= root.markLimit) {
                    root.marked(id, String(action), own.hadPlace, own.label)
                    Qt.callLater(root.libraryAgain)
                }
            }
        }
        function onRequestFailed(endpoint, error) {
            // A mark of ours that failed: its answer is no longer waited for.
            var path = String(endpoint)
            if (path.indexOf("/watch-state") < 0) {
                return
            }
            var marks = root.ownMarks
            for (var id in marks) {
                if (path.indexOf("/" + id + "/") >= 0) {
                    delete marks[id]
                }
            }
            root.ownMarks = marks
        }
        function onEpisodeDeleted(episodeId, result) {
            var id = String(episodeId)
            var i = root.indexOf(id)
            if (i < 0) {
                return
            }
            var label = root.labelOf(root.raw[i])
            var hidden = result && result.blockedInElixir === true
            root.episodeDeleted(id, hidden
                ? label + " was deleted and hidden. Elixir will not get it again until you allow it again."
                : label + " was deleted.")
            root.refresh()
            root.changedFiles()
        }
        function onEpisodeRestored(episodeId, result) {
            if (root.indexOf(String(episodeId)) < 0) {
                return
            }
            root.refresh()
            root.changedFiles()
        }
        function onBlockedEpisodesRestored(mediaItemId, result) {
            if (String(mediaItemId) === root.seriesId && root.seriesId !== "") {
                root.refresh()
            }
        }
        function onMediaAcquisitionChanged() {
            root.downloadsMoved()
        }
        function onRequestFinished(ticket, ok, result) {
            if (ticket !== 0 && ticket === root.loadTicket) {
                root.loadTicket = 0
                root.marksSince = ({})          // no list came after them, or it has been taken
                if (!ok && result.cancelled !== true && root.askedSeason !== root.shownSeason) {
                    root.failed = true
                    root.failure = Plain.firstMessage(result)
                }
                if (root.askAgain) {
                    root.askAgain = false
                    root.ask(false)
                }
            } else if (ticket !== 0 && ticket === root.seasonTicket) {
                seasonWatch.stop()
                root.seasonTicket = 0
                if (ok) {
                    root.seasonMarked += 1
                    root.seasonCurrent = ""
                    seasonStepTimer.restart()
                } else if (result.cancelled === true) {
                    root.stopSeason()
                } else {
                    root.seasonStopped(Plain.reason(Plain.firstMessage(result)))
                }
            }
        }
    }

    // Home and the big button follow the marks through the library. Not asked while the page is
    // hidden: it is owed, and asked when the page is shown again.
    property bool libraryOwed: false
    function libraryAgain() {
        if (!active || apiClient.authToken === "") {
            libraryOwed = apiClient.authToken !== ""
            return
        }
        libraryOwed = false
        apiClient.fetchLibrary()
    }
}
