import QtQuick
import Elixir 1.0
import "../settings"
import "../Plain.js" as Plain

// The title a Details page is about: its details, its row in the library, a film's watched
// state, a series' seasons, its files and the ones that wait for a review, and what the big
// button says. Everything a person sees is here as ready-made words; a part only binds and
// presses.
//
// The page sets `mediaId` and `active` (true while the page is in sight), calls `load()` once
// and `refresh()` whenever the page is shown again, and `refreshDetails()` when the title's
// files may have changed. Nothing is asked while `active` is false.
//
// A sender is plain: it calls the client and returns. A part runs it inside its own Ask:
//     marking.run(function() { store.mark("watched") })
// The store takes the server's word from the client's signal for this title, whoever asked.
Item {
    id: root
    visible: false

    property string mediaId: ""
    property bool active: false

    // ---- loading ----
    property bool loaded: false                 // the details are in
    property bool failed: false                 // the first look for them failed or got no answer
    property string failure: ""                 // the client's words about that failure
    readonly property bool loading: loadTicket !== 0 && !loaded
    readonly property string loadingWords: "Loading this title…"
    readonly property string failedWords: "Could not load this title."
    // How long a request for the details, a state or a list is waited for; a test shortens it.
    property int loadLimit: 60000

    property double loadTicket: 0               // the details
    property double watchTicket: 0              // a film's watched state
    property double seasonsTicket: 0
    property double reviewsTicket: 0
    property double libraryTicket: 0
    property bool loadWanted: false             // load() was called while hidden
    property bool followUpsDue: false           // the details are in; what follows them is still to ask

    property var details: null                  // what the server last said, as it said it
    property var row: null                      // the title's row in the library, or null

    // ---- the title ----
    readonly property string kind: String(field(details, "type", "") || (row ? row.type : "") || "")
    readonly property bool isSeries: kind === "series" || kind === "anime"
    readonly property string title: String(field(details, "title", "") || (row ? row.title : "") || "")
    readonly property string kindWords: {
        var word = kind === "movie" ? "Movie" : kind === "series" ? "TV show" : kind === "anime" ? "Anime" : ""
        if (word !== "" && isSeries && seasonsLoaded && seasonCount > 0) {
            word += " · " + (seasonCount === 1 ? "1 season" : seasonCount + " seasons")
        }
        return word
    }
    readonly property string metaWords: {
        var parts = []
        var year = Number(field(details, "year", 0) || (row ? row.year : 0) || 0)
        if (year > 0) {
            parts.push(String(year))
        }
        if (!isSeries) {
            var length = lengthWords(runtimeSeconds)
            if (length !== "") {
                parts.push(length)
            }
        }
        var genres = field(details, "genres", null) || (row ? row.genres : null) || []
        if (genres.length > 0) {
            parts.push(genres.slice(0, 3).join(", "))
        }
        return parts.join(" · ")
    }
    readonly property string description: String(field(details, "description", "") || (row ? row.overview : "") || "")
    readonly property string posterUrl: {
        var own = artUrl(field(details, "poster_url", "") || field(details, "posterUrl", ""))
        return own !== "" ? own : (row ? String(row.poster || "") : "")
    }
    readonly property string backdropUrl: {
        var own = artUrl(field(details, "backdrop_url", "") || field(details, "banner_url", "")
                         || field(details, "backdropUrl", "") || field(details, "bannerUrl", ""))
        return own !== "" ? own : (row ? String(row.backdrop || "") : "")
    }
    // The running time in seconds, 0 when not known. A series has none.
    readonly property int runtimeSeconds: {
        var seconds = Number(field(details, "runtime_seconds", 0) || field(details, "runtimeSeconds", 0)
                             || (row ? row.runtime : 0) || 0)
        return isNaN(seconds) || seconds <= 0 ? 0 : Math.round(seconds)
    }

    // ---- the big button ----
    // A series names the episode it stopped in through its library row.
    readonly property string resumeEpisodeId: isSeries && row ? String(row.resumeEpisodeId || "") : ""
    readonly property string resumeSeasonId: isSeries && row ? String(row.resumeSeasonId || "") : ""
    // Set by the page: function(seasonId, episodeId) giving { season, episode }, or null while
    // the numbers are not known. Call namesChanged() when it may give something new.
    property var episodeNumbers: null
    property int namesRevision: 0
    function namesChanged() { namesRevision += 1 }
    readonly property var resumeNumbers: {
        namesRevision                                   // read again when the page says so
        if (resumeEpisodeId === "" || typeof episodeNumbers !== "function") {
            return null
        }
        var found = episodeNumbers(resumeSeasonId, resumeEpisodeId)
        return found && Number(found.episode) > 0 ? found : null
    }
    readonly property string playWords: {
        if (isSeries) {
            if (resumeEpisodeId === "") {
                return "Play"
            }
            if (!resumeNumbers) {
                return "Resume"
            }
            var season = Number(resumeNumbers.season) || 0
            return "Resume " + (season > 0 ? "S" + season : "Special") + " · E" + Number(resumeNumbers.episode)
        }
        return hasPlace ? "Resume" : "Play"
    }
    readonly property string playDetail: {
        if (isSeries) {
            if (resumeEpisodeId === "" || !row) {
                return ""
            }
            return leftWords(Number(row.durationSeconds || 0) - Number(row.resumeSeconds || 0))
        }
        if (!hasPlace) {
            return ""
        }
        var length = watchDuration > 0 ? watchDuration : runtimeSeconds
        return leftWords(length - watchResume)
    }
    // Set by the page: function({ mediaId, episodeId, fileId }) called at each press of play or
    // playFile, just before the request is sent. Null: nothing.
    property var beforePlay: null
    function tellBeforePlay(episodeId, fileId) {
        if (typeof beforePlay === "function") {
            beforePlay({ mediaId: mediaId, episodeId: episodeId, fileId: fileId })
        }
    }
    function play() {
        if (mediaId === "") {
            return
        }
        tellBeforePlay(resumeEpisodeId, "")
        if (resumeEpisodeId !== "") {
            apiClient.startEpisodePlayback(mediaId, resumeEpisodeId)
        } else {
            apiClient.startPlayback(mediaId, "")
        }
    }

    // ---- a film's watched state ----
    property bool watchKnown: false
    // A look for the state failed or got no answer while the state was not known; the page says
    // so beside the mark, which stays hidden until the state is known.
    property bool watchFailed: false
    property string watchFailure: ""            // the client's words about that failure
    property bool watched: false
    property int watchResume: 0                 // seconds in, as the server last said
    property int watchDuration: 0               // the length the server knows, 0 when it gave none
    // The server resumes only from 30 seconds in, and never a watched film.
    readonly property bool hasPlace: !isSeries && watchKnown && !watched && watchResume >= 30
    readonly property string markWords: watched ? "Mark as not watched" : "Mark as watched"
    signal marked(string action, bool hadPlace)
    function mark(action) {
        if (mediaId === "") {
            return
        }
        apiClient.updateMediaItemWatchState(mediaId, "movie", String(action), runtimeSeconds)
    }

    // ---- seasons ----
    KeyedListModel {
        id: seasonList
        keyFields: ["id"]
        fields: ["id", "number", "title", "episodeCount", "hasFiles"]
    }
    readonly property alias seasons: seasonList
    property int seasonCount: 0
    property bool seasonsLoaded: false
    property bool seasonsFailed: false
    property string seasonsFailure: ""          // the client's words about that failure
    // A series whose season list came and is empty.
    readonly property bool noSeasons: isSeries && seasonsLoaded && seasonCount === 0
    // The season to show first, chosen once when the seasons first arrive and never changed
    // after, so the page keeps the season the person is looking at.
    property string firstSeasonId: ""

    // ---- deleting and hidden episodes ----
    readonly property var lifecycle: details && details.lifecycle ? details.lifecycle : ({})
    readonly property bool canDelete: loaded && mediaId !== ""
    readonly property bool canStopTracking: loaded && (lifecycle.can_stop_tracking === true || lifecycle.canStopTracking === true)
    readonly property string trackedBy: {
        if (!canStopTracking) {
            return ""
        }
        var label = String(lifecycle.manager_label || lifecycle.managerLabel || "")
        if (label !== "") {
            return label
        }
        var tracked = lifecycle.tracked_by_manager === true || lifecycle.trackedByManager === true
        var implementation = String(lifecycle.manager_implementation || lifecycle.managerImplementation || "")
        return tracked && implementation !== "" ? implementation.charAt(0).toUpperCase() + implementation.slice(1) : ""
    }
    readonly property int hiddenCount: Math.max(0, Number(lifecycle.blocked_episode_count || lifecycle.blockedEpisodeCount || 0) || 0)
    readonly property bool canAllowHidden: loaded && isSeries
                                           && (lifecycle.can_restore_blocked_episodes === true || lifecycle.canRestoreBlockedEpisodes === true)
    // Who would get the title again after a delete: "Elixir" when its own monitoring tracks
    // the title, the manager's name when a manager does, "" when nothing tracks it.
    readonly property string trackerName: {
        var owner = lifecycle.primary_owner || lifecycle.primaryOwner || null
        if (owner && owner.active !== false) {
            var type = String(owner.owner_type || owner.ownerType || "")
            if (type === "acquisition") {
                return "Elixir"
            }
            if (type === "extension") {
                var named = managerName(owner.owner_implementation || owner.ownerImplementation,
                                        owner.owner_label || owner.ownerLabel)
                if (named !== "") {
                    return named
                }
            }
        }
        if (lifecycle.tracked_by_manager === true || lifecycle.trackedByManager === true) {
            return managerName(lifecycle.manager_implementation || lifecycle.managerImplementation,
                               lifecycle.manager_label || lifecycle.managerLabel)
        }
        return ""
    }
    // The stored label can be an internal name, so the kind of manager is named first.
    function managerName(implementation, label) {
        var kind = String(implementation || "").trim()
        if (kind !== "") {
            return kind.charAt(0).toUpperCase() + kind.slice(1)
        }
        return String(label || "").trim()
    }
    signal deleted(string message)
    property bool stopTrackingAsked: false      // the last delete sent also asked to stop tracking
    function deleteTitle(stopTracking) {
        if (mediaId === "") {
            return
        }
        stopTrackingAsked = stopTracking === true
        apiClient.deleteLibraryItemWithAction(mediaId, stopTracking === true ? "delete_and_release_owner" : "delete_local_only", false)
    }
    function allowHidden() {
        if (mediaId === "") {
            return
        }
        apiClient.restoreBlockedEpisodes(mediaId)
    }

    // ---- files ----
    KeyedListModel {
        id: fileList
        keyFields: ["id"]
        fields: ["id", "name", "path", "words", "reviewId", "gone"]
    }
    readonly property alias files: fileList
    property int fileCount: 0
    property var reviews: []                    // the pending reviews as the client's list gave them: not a copy, never written into
    property bool reviewsLoaded: false
    property var reviewsHeard: null             // a list that came while ours was out; ours if our ticket ends well
    function playFile(fileId) {
        if (mediaId === "" || String(fileId || "") === "") {
            return
        }
        tellBeforePlay("", String(fileId))
        apiClient.startPlayback(mediaId, String(fileId))
    }
    function reviewEntry(fileId) {
        var which = String(fileId || "")
        for (var i = 0; i < reviews.length; ++i) {
            var entry = reviews[i] || ({})
            if (which !== "" && String(entry.media_file_id || entry.mediaFileId || "") === which) {
                return entry
            }
        }
        return null
    }
    function reloadReviews() {
        if (active) {
            askReviews()
        }
    }

    // ---- asking ----

    function canAsk() {
        return mediaId !== "" && apiClient.authToken !== ""
    }
    function begin(send) {
        var opened = apiClient.beginRequestTicket()
        send()
        apiClient.endRequestTicket(opened)
        return opened
    }
    function askDetails() {
        if (loadTicket === 0 && canAsk()) {
            var id = mediaId
            loadTicket = begin(function() { apiClient.fetchMediaDetails(id) })
        }
    }
    function askWatch() {
        if (watchTicket === 0 && canAsk()) {
            var id = mediaId
            watchTicket = begin(function() { apiClient.fetchMediaItemWatchState("movie", id) })
        }
    }
    function askSeasons() {
        if (seasonsTicket === 0 && canAsk()) {
            var id = mediaId
            seasonsTicket = begin(function() { apiClient.fetchSeasons(id) })
        }
    }
    function askReviews() {
        if (reviewsTicket === 0 && canAsk()) {
            reviewsHeard = null
            reviewsTicket = begin(function() { apiClient.fetchReviewQueue("pending", 200, 0) })
        }
    }
    function askLibrary() {
        if (libraryTicket === 0 && canAsk()) {
            libraryTicket = begin(function() { apiClient.fetchLibrary() })
        }
    }

    // Sent by a "Try again" beside a notice: one request each.
    function loadWatch() {
        if (!isSeries) {
            askWatch()
        }
    }
    function loadSeasons() {
        if (isSeries) {
            askSeasons()
        }
    }
    // The title's files or hidden count may have changed: the details are asked for again. A
    // failure changes nothing shown. While hidden, the next refresh() asks for them.
    function refreshDetails() {
        if (!active || !canAsk()) {
            return
        }
        if (!loaded) {
            load()
            return
        }
        askDetails()
    }

    // Asks for the details, once. While the page is hidden it waits until it is shown.
    function load() {
        if (!active) {
            loadWanted = true
            return
        }
        loadWanted = false
        if (!loaded) {
            askDetails()                        // details another page asked for may be in already
        }
    }
    // The page is in sight again: what it shows may be old. A refresh that fails changes nothing
    // a person sees. The seasons and the reviews are asked for again too; the first season is
    // still chosen only once.
    function refresh() {
        if (!active || !canAsk()) {
            return
        }
        if (!loaded) {
            load()
            return
        }
        askLibrary()
        if (!isSeries) {
            askWatch()
        }
        askDetails()
        if (isSeries) {
            askSeasons()
        }
        askReviews()
    }
    // What the first details bring on: a film's state or a series' seasons, and the reviews.
    function followUps() {
        if (!active || !followUpsDue) {
            return
        }
        followUpsDue = false
        if (isSeries) {
            askSeasons()
        } else {
            askWatch()
        }
        askReviews()
    }

    onActiveChanged: {
        if (!active) {
            return
        }
        if (loadWanted) {
            load()
        }
        followUps()
    }

    // A different title: nothing of the last one is kept, and no answer for it is waited for.
    property string shownId: ""
    onMediaIdChanged: {
        if (shownId !== "" && shownId !== mediaId) {
            forget()
        }
        shownId = mediaId
        readRow()
    }
    function forget() {
        loadTicket = 0
        watchTicket = 0
        seasonsTicket = 0
        reviewsTicket = 0
        libraryTicket = 0
        followUpsDue = false
        loaded = false
        failed = false
        failure = ""
        details = null
        watchKnown = false
        watchFailed = false
        watchFailure = ""
        watched = false
        watchResume = 0
        watchDuration = 0
        seasonList.clear()
        seasonCount = 0
        seasonsLoaded = false
        seasonsFailed = false
        seasonsFailure = ""
        firstSeasonId = ""
        stopTrackingAsked = false
        reviews = []
        reviewsLoaded = false
        reviewsHeard = null
        rebuildFiles()
    }

    // ---- taking what the server says ----

    function field(object, key, fallback) {
        if (!object) {
            return fallback
        }
        var found = object[key]
        return found === undefined || found === null ? fallback : found
    }
    function artUrl(value) {
        var url = String(value || "")
        if (url === "") {
            return ""
        }
        if (url.charAt(0) === "/" && apiClient.baseUrl) {
            return String(apiClient.baseUrl).replace(/\/+$/, "") + url
        }
        return url
    }
    // The same words as Home's cards and the episode rows: "47 min", "1h 58m"; "" when under a
    // minute or not known.
    function lengthWords(seconds) {
        var minutes = Math.round(Number(seconds) / 60)
        if (!(minutes >= 1)) {
            return ""
        }
        if (minutes < 60) {
            return minutes + " min"
        }
        var rest = minutes % 60
        return Math.floor(minutes / 60) + "h " + (rest < 10 ? "0" : "") + rest + "m"
    }
    function leftWords(seconds) {
        var left = Number(seconds)
        if (!(left > 0)) {
            return ""
        }
        if (left < 45) {
            return "Less than a minute left"
        }
        return lengthWords(Math.max(60, left)) + " left"
    }

    function readRow() {
        if (mediaId === "") {
            row = null
            return
        }
        var index = libraryModel.indexOfId(mediaId)
        row = index >= 0 ? libraryModel.get(index) : null
    }

    function takeDetails(answer) {
        details = answer
        var first = !loaded
        loaded = true
        failed = false
        failure = ""
        rebuildFiles()
        if (first) {
            followUpsDue = true
            followUps()
        }
    }

    function takeWatch(state) {
        var given = state || ({})
        watched = given.watched === true
        var resume = Number(given.resume_seconds || given.resumeSeconds || 0)
        watchResume = isNaN(resume) || resume < 0 ? 0 : Math.round(resume)
        var duration = Number(given.duration_seconds || given.durationSeconds || 0)
        // The server may leave the length out after a mark; the one it gave before still holds.
        if (!isNaN(duration) && duration > 0) {
            watchDuration = Math.round(duration)
        }
        watchKnown = true
        watchFailed = false
        watchFailure = ""
    }

    function takeSeasons(list) {
        var rows = []
        var given = list || []
        for (var i = 0; i < given.length; ++i) {
            var one = given[i] || ({})
            var id = String(one.id || "")
            if (id === "") {
                continue
            }
            var number = Number(one.season_number !== undefined ? one.season_number : one.seasonNumber)
            number = isNaN(number) ? 0 : number
            var named = String(one.title || "").trim()
            rows.push({
                id: id,
                number: number,
                title: named !== "" ? named : number === 0 ? "Specials" : "Season " + number,
                episodeCount: Math.max(0, Number(one.episode_count || one.episodeCount || 0) || 0),
                hasFiles: one.has_files === true || one.hasFiles === true
            })
        }
        seasonList.setItems(rows)
        seasonCount = rows.length
        seasonsLoaded = true
        seasonsFailed = false
        seasonsFailure = ""
        if (firstSeasonId === "" && rows.length > 0) {
            firstSeasonId = chooseFirst(rows)
        }
    }
    // The season of the episode in progress, else the first with files, else the first.
    function chooseFirst(rows) {
        var wanted = row ? String(row.resumeSeasonId || "") : ""
        for (var i = 0; i < rows.length && wanted !== ""; ++i) {
            if (rows[i].id === wanted) {
                return wanted
            }
        }
        for (var j = 0; j < rows.length; ++j) {
            if (rows[j].hasFiles) {
                return rows[j].id
            }
        }
        return rows[0].id
    }

    function rebuildFiles() {
        var given = details && details.files ? details.files : []
        var rows = []
        for (var i = 0; i < given.length; ++i) {
            var one = given[i] || ({})
            var id = String(one.id || "")
            if (id === "") {
                continue
            }
            var path = String(one.path || "")
            var entry = reviewEntry(id)
            rows.push({
                id: id,
                name: path.split(/[\\/]/).pop() || path,
                path: path,
                words: fileWords(one),
                reviewId: entry ? String(entry.id || "") : "",
                // The server's last look did not find the file on disk: it cannot be played.
                gone: String(one.scan_state || one.scanState || "") === "missing"
            })
        }
        fileList.setItems(rows)
        fileCount = rows.length
    }

    // What a file is, in plain words: "MKV · HEVC · 1080p · E-AC3 5.1". Only what the server
    // says is there.
    function fileWords(file) {
        var parts = []
        var tracks = file.tracks || []
        var video = trackOf(tracks, "video")
        var audio = trackOf(tracks, "audio")
        var container = containerName(file.container, file.path)
        if (container !== "") {
            parts.push(container)
        }
        var picture = codecName(file.video_codec || file.videoCodec || (video ? video.codec : ""))
        if (picture !== "") {
            parts.push(picture)
        }
        var size = sizeWords(file, video)
        if (size !== "") {
            parts.push(size)
        }
        var sound = codecName(file.audio_codec || file.audioCodec || (audio ? audio.codec : ""))
        var channels = audio ? channelWords(audio.channels) : ""
        if (sound !== "" || channels !== "") {
            parts.push(sound !== "" && channels !== "" ? sound + " " + channels : sound + channels)
        }
        return parts.join(" · ")
    }
    function trackOf(tracks, type) {
        var first = null
        for (var i = 0; i < tracks.length; ++i) {
            var one = tracks[i] || ({})
            if (String(one.track_type || one.trackType || "") === type) {
                if (one.is_default === true || one.isDefault === true) {
                    return one
                }
                if (!first) {
                    first = one
                }
            }
        }
        return first
    }
    function codecName(value) {
        var code = String(value || "").trim().toLowerCase()
        var names = ({
            h264: "H.264", avc: "H.264", hevc: "HEVC", h265: "HEVC", av1: "AV1", vp9: "VP9", mpeg2video: "MPEG-2",
            eac3: "E-AC3", ac3: "AC3", aac: "AAC", dts: "DTS", truehd: "TrueHD", flac: "FLAC", opus: "Opus", mp3: "MP3",
        })
        if (code === "") {
            return ""
        }
        return names[code] !== undefined ? names[code] : code.toUpperCase()
    }
    // The server gives the container as a list of names ("matroska,webm", "mov,mp4,m4a,...");
    // the first one known is shown, else the file name's extension.
    function containerName(value, path) {
        var names = ({ matroska: "MKV", mkv: "MKV", mov: "MP4", mp4: "MP4", avi: "AVI", webm: "WebM",
                       mpegts: "TS", ts: "TS" })
        var parts = String(value || "").toLowerCase().split(",")
        for (var i = 0; i < parts.length; ++i) {
            var part = parts[i].trim()
            if (names[part] !== undefined) {
                return names[part]
            }
        }
        var name = String(path || "").split(/[\\/]/).pop()
        var dot = name.lastIndexOf(".")
        var extension = dot > 0 ? name.slice(dot + 1) : ""
        return /^[A-Za-z0-9]{1,5}$/.test(extension) ? extension.toUpperCase() : ""
    }
    function sizeWords(file, video) {
        var height = Number(file.height || file.video_height || file.videoHeight || (video ? video.height : 0) || 0)
        var width = Number(file.width || file.video_width || file.videoWidth || (video ? video.width : 0) || 0)
        if (!(height > 0) && !(width > 0)) {
            return ""
        }
        if (width >= 3200 || height >= 2000) return "4K"
        if (width >= 2400 || height >= 1400) return "1440p"
        if (width >= 1800 || height >= 1000) return "1080p"
        if (width >= 1200 || height >= 700) return "720p"
        return Math.round(height > 0 ? height : width * 9 / 16) + "p"
    }
    function channelWords(channels) {
        var count = Number(channels || 0)
        if (count === 1) return "Mono"
        if (count === 2) return "Stereo"
        if (count === 6) return "5.1"
        if (count === 8) return "7.1"
        return ""
    }

    // ---- the client's news ----

    Connections {
        target: libraryModel
        function onCountChanged() { root.readRow() }
        function onDataChanged() { root.readRow() }
        function onRowsInserted() { root.readRow() }
        function onRowsRemoved() { root.readRow() }
        function onRowsMoved() { root.readRow() }
        function onModelReset() { root.readRow() }
        function onLayoutChanged() { root.readRow() }
    }
    Component.onCompleted: readRow()

    Connections {
        target: apiClient
        function onMediaDetailsReceived(answer) {
            if (root.mediaId !== "" && answer && String(answer.id || "") === root.mediaId) {
                root.takeDetails(answer)
            }
        }
        function onMediaWatchStateReceived(itemId, itemType, playbackState) {
            if (itemId === root.mediaId && itemType === "movie") {
                root.takeWatch(playbackState)
            }
        }
        function onMediaWatchStateUpdated(itemId, itemType, action, playbackState) {
            if (root.mediaId === "" || itemId !== root.mediaId || itemType !== "movie") {
                return
            }
            var hadPlace = root.hasPlace
            root.takeWatch(playbackState)
            root.marked(action, hadPlace)
            // Home shows this film too; one fetch of the library puts it right there as well.
            // Asked for a turn later, outside the press's ticket: the mark is done when the
            // server has answered it, not when the whole library has come back.
            if (root.active) {
                Qt.callLater(root.libraryAgain)
            }
        }
        function onSeasonsReceived(seriesId, seasons) {
            if (root.mediaId !== "" && seriesId === root.mediaId) {
                root.takeSeasons(seasons)
            }
        }
        // Other pages ask for this list too, with other limits. Only a list that came while our
        // own request was out is kept, and only if our request then ends well.
        function onReviewQueueReceived(items) {
            if (root.reviewsTicket !== 0) {
                root.reviewsHeard = items || []
            }
        }
        function onMediaItemDeleted(itemId, result) {
            if (root.mediaId === "" || itemId !== root.mediaId) {
                return
            }
            // The server's own message names owners and releases; the store says it plainly.
            var name = root.title !== "" ? root.title : "This title"
            var stopped = root.stopTrackingAsked || (result && (result.stopTracking === true || result.stop_tracking === true))
            root.stopTrackingAsked = false
            var tracker = root.trackerName
            root.deleted(stopped && tracker !== ""
                         ? name + " was deleted, and " + tracker + " no longer tracks it."
                         : name + " was deleted.")
        }
        // The hidden count comes with the details.
        function onBlockedEpisodesRestored(itemId, result) {
            if (root.mediaId !== "" && itemId === root.mediaId) {
                root.refreshDetails()
            }
        }
        function onRequestFinished(ticket, ok, result) {
            if (ticket === 0) {
                return
            }
            if (ticket === root.loadTicket) {
                root.loadTicket = 0
                if (!ok && !root.loaded && result.cancelled !== true) {
                    root.failed = true
                    root.failure = Plain.firstMessage(result)
                }
            } else if (ticket === root.watchTicket) {
                root.watchTicket = 0
                // Only a state that is not known yet is said to have failed; a refresh is quiet.
                if (!ok && !root.watchKnown && result.cancelled !== true) {
                    root.watchFailed = true
                    root.watchFailure = Plain.firstMessage(result)
                }
            } else if (ticket === root.seasonsTicket) {
                root.seasonsTicket = 0
                if (!ok && !root.seasonsLoaded && result.cancelled !== true) {
                    root.seasonsFailed = true
                    root.seasonsFailure = Plain.firstMessage(result)
                }
            } else if (ticket === root.reviewsTicket) {
                root.reviewsTicket = 0
                var heard = root.reviewsHeard
                root.reviewsHeard = null
                if (ok && heard !== null) {
                    root.reviews = heard
                    root.reviewsLoaded = true
                    root.rebuildFiles()
                }
            } else if (ticket === root.libraryTicket) {
                root.libraryTicket = 0
            }
        }
    }

    // No request is waited for without end. A first look for the details that gets no answer
    // says so; anything else let go changes nothing shown.
    LoadWatch {
        id: loadWatch
        ticket: root.loadTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.loadTicket) {
                return
            }
            root.loadTicket = 0
            if (!root.loaded) {
                root.failed = true
                root.failure = loadWatch.said
            }
        }
    }
    LoadWatch {
        ticket: root.watchTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.watchTicket) {
                return
            }
            root.watchTicket = 0
            if (!root.watchKnown) {
                root.watchFailed = true
                root.watchFailure = loadWatch.said
            }
        }
    }
    LoadWatch {
        ticket: root.seasonsTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.seasonsTicket) {
                return
            }
            root.seasonsTicket = 0
            if (!root.seasonsLoaded) {
                root.seasonsFailed = true
                root.seasonsFailure = loadWatch.said
            }
        }
    }
    LoadWatch {
        ticket: root.reviewsTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket === root.reviewsTicket) {
                root.reviewsTicket = 0
                root.reviewsHeard = null
            }
        }
    }
    LoadWatch {
        ticket: root.libraryTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) { if (ticket === root.libraryTicket) root.libraryTicket = 0 }
    }
    function libraryAgain() {
        if (active && String(apiClient.authToken || "") !== "") {
            apiClient.fetchLibrary()
        }
    }
}
