import QtQuick

// A stand-in for apiClient in the tests that drive the sheets "Get episodes" and "Fix match…"
// inside the real Details page. It IS FindClient, so it is as unkind as the real client in
// every way the two sheets' stores guard against: a ticket ends a turn after its last answer,
// what it hands out is made as the real client's (lists that Array.isArray refuses, a fresh
// object on each read, writes lost, a property's value a window onto the next answer), and the
// properties tell of a change only when it differs. To it are added only the Details calls and
// signals the page needs to open a title, taken from the real client (src/backend/ApiClient.cpp)
// call by call, with the line numbers each copies.
//
// The answers are the test's to give, as with FindClient's helpers: each plays the server's
// answer to the newest request of its kind still out (or the one `which` names: a request's own
// id, or its key: the title's id, the season's id, the series' id), sends the client's signal
// with a value made as the real one's, settles the request, and returns the ticket whose end it
// posted (0 when none). The end arrives when a turn passes (turn(), wait(0), tryVerify).
//     detailsArrive(details, which)        GET /api/v1/library/items/<id>
//     watchStateArrives(body, which)       GET /api/v1/items/movie/<id>/watch-state, the server's
//                                          body: { ok, action, playback_state }
//     seasonsArrive(list, which)           GET /api/v1/library/series/<id>/seasons
//     episodesArrive(list, which)          GET /api/v1/library/seasons/<id>/episodes
//     libraryArrives(list, which)          GET /api/v1/library/items
//     detailsFails, seasonsFail, episodesFail (words, which, detail)
// The review list, the review entry, the record of what can download and an add are
// FindClient's own (queueArrives, detailArrives, preferencesArrive, addAnswers, ...). Its
// answer() never ends a ticket of these calls: they end only through these helpers.
//
// Like FindClient, a test starts from nothing with startOver().
FindClient {
    id: root

    // ---- what the Details page listens to (ApiClient.h) ----
    signal libraryReceived(var items)
    signal mediaDetailsReceived(var details)
    signal mediaWatchStateReceived(string mediaItemId, string itemType, var playbackState)
    signal mediaWatchStateUpdated(string mediaItemId, string itemType, string action, var playbackState)
    signal seasonsReceived(string seriesId, var seasons)
    signal episodesReceived(string seasonId, var episodes)
    signal episodeNamesReceived(string seasonId, var episodes)
    signal mediaItemDeleted(string mediaItemId, var result)
    signal episodeDeleted(string episodeId, var result)
    signal episodeRestored(string episodeId, var result)
    signal blockedEpisodesRestored(string mediaItemId, var result)
    signal playbackFailed(var error)

    // ---- the calls: ApiClient.cpp ----
    // fetchLibrary, 1287-1296. Its answer feeds the library model in main.cpp, which a test
    // sets itself; libraryArrives ends the request a page asked for under its ticket.
    function fetchLibrary() {
        record("fetchLibrary", [])
        send("library", "GET", "/api/v1/library/items", ({}), { key: "library" })
    }
    // fetchMediaDetails, 1298-1330. The id goes into the path as given.
    function fetchMediaDetails(mediaItemId) {
        record("fetchMediaDetails", [mediaItemId])
        send("details", "GET", "/api/v1/library/items/" + text(mediaItemId), ({}), { key: text(mediaItemId) })
    }
    // fetchMediaItemWatchState, 5880-5920: refused inside the call with no id, or for anything
    // but a movie or an episode.
    function fetchMediaItemWatchState(itemType, mediaItemId) {
        record("fetchMediaItemWatchState", [itemType, mediaItemId])
        var id = text(mediaItemId).trim()
        var kind = text(itemType).trim().toLowerCase()
        if (kind === "tv" || kind === "show") {
            kind = "series"
        }
        if (id === "") {
            requestFailed("/api/v1/items/:item_type/:item_id/watch-state", "Media item id is required.")
            return
        }
        if (kind !== "movie" && kind !== "episode") {
            requestFailed("/api/v1/items/:item_type/:item_id/watch-state", "Watch state is kept only for a movie or an episode.")
            return
        }
        send("watchState", "GET", "/api/v1/items/" + encodeURIComponent(kind) + "/" + encodeURIComponent(id) + "/watch-state",
             ({}), { key: id, mediaId: id, itemType: kind })
    }
    // fetchSeasons, 1545-1557, and fetchEpisodes, 1573-1585: an empty id sends nothing and says
    // nothing.
    function fetchSeasons(seriesId) {
        record("fetchSeasons", [seriesId])
        if (text(seriesId).trim() === "") {
            return
        }
        send("seasons", "GET", "/api/v1/library/series/" + text(seriesId) + "/seasons", ({}),
             { key: text(seriesId), seriesId: text(seriesId) })
    }
    function fetchEpisodes(seasonId) {
        record("fetchEpisodes", [seasonId])
        if (text(seasonId).trim() === "") {
            return
        }
        send("episodes", "GET", "/api/v1/library/seasons/" + text(seasonId) + "/episodes", ({}),
             { key: text(seasonId), seasonId: text(seasonId) })
    }

    // ---- the answers ----
    function arrive(kinds, which, handler) {
        var request = pick(kinds, which)
        if (request === null) {
            return 0
        }
        runAnswer(request, function() { handler(request) })
        return settle(request, false)
    }
    function libraryArrives(list, which) {
        return arrive(["library"], which, function(request) {
            if (!(list instanceof Array)) {
                root.requestFailed("/api/v1/library/items", "Library response was not a list.")
                return
            }
            root.libraryReceived(root.foreign(list))
        })
    }
    // The genres are taken from the metadata when the details carry no list of them
    // (1306-1327): the metadata's list as it is, a string as a list of one (canConvert to a
    // QStringList), and when that gives none, the one genre.
    function detailsArrive(details, which) {
        return arrive(["details"], which, function(request) {
            if (!isObject(details)) {
                root.requestFailed("/api/v1/library/items/:id", "Details response was not an object.")
                return
            }
            var given = copy(details)
            if (!(given.genres instanceof Array) || given.genres.length === 0) {
                var meta = isObject(given.metadata) ? given.metadata : ({})
                var parsed = (meta.genres instanceof Array) ? meta.genres
                           : typeof meta.genres === "string" ? [meta.genres] : []
                if (parsed.length === 0 && text(meta.genre).trim() !== "") {
                    parsed = [text(meta.genre)]
                }
                if (parsed.length > 0) {
                    given.genres = parsed
                }
            }
            root.mediaDetailsReceived(root.foreign(given))
        })
    }
    // Only the state inside the answer is told (5914-5918).
    function watchStateArrives(body, which) {
        return arrive(["watchState"], which, function(request) {
            if (!isObject(body)) {
                root.requestFailed(request.path, "Watch state response was not an object.")
                return
            }
            var state = isObject(body.playback_state) ? body.playback_state : ({})
            root.mediaWatchStateReceived(request.mediaId, request.itemType, root.foreign(state))
        })
    }
    function seasonsArrive(list, which) {
        return arrive(["seasons"], which, function(request) {
            if (!(list instanceof Array)) {
                root.requestFailed("/api/v1/library/series/:id/seasons", "Seasons response was not a list.")
                return
            }
            root.seasonsReceived(request.seriesId, root.foreign(list))
        })
    }
    function episodesArrive(list, which) {
        return arrive(["episodes"], which, function(request) {
            if (!(list instanceof Array)) {
                root.requestFailed("/api/v1/library/seasons/:id/episodes", "Episodes response was not a list.")
                return
            }
            root.episodesReceived(request.seasonId, root.foreign(list))
        })
    }
    function detailsFails(words, which, detail) { return fail(pick(["details"], which), words, detail) }
    function seasonsFail(words, which, detail) { return fail(pick(["seasons"], which), words, detail) }
    function episodesFail(words, which, detail) { return fail(pick(["episodes"], which), words, detail) }

    // ---- between tests ----
    // The sign-in this client was made with, put back by startOver().
    property var signedIn: ({})
    Component.onCompleted: signedIn = {
        authToken: authToken, baseUrl: baseUrl, activeProfileName: activeProfileName, homeRole: homeRole,
        capabilities: copy(capabilities), extensionsInstalled: copy(extensionsInstalled),
        extensionsAvailable: copy(extensionsAvailable), extensionsCore: copy(extensionsCore)
    }
    // What is posted runs first; then nothing of an earlier test is out, held or noted, the
    // sign-in is the one this client was made with, the loading flags are down, and the values
    // the sheets read are the client's empty ones again.
    function startOver() {
        turn()
        calls = []
        requests = []
        out = []
        waiting = []
        tickets = ({})
        scopes = []
        posted = []
        openTicket = 0
        outsideTickets = 0
        var held = ["mediaManagerPreferences", "mediaAddResult", "mediaScopePreview", "mediaFindResult"]
        for (var i = 0; i < held.length; ++i) {
            keep(held[i], ({}))
        }
        setDownloads(({}))
        authToken = signedIn.authToken
        hasRefreshToken = false
        refreshInFlight = false
        baseUrl = signedIn.baseUrl
        activeProfileName = signedIn.activeProfileName
        homeRole = signedIn.homeRole
        var lists = ["capabilities", "extensionsInstalled", "extensionsAvailable", "extensionsCore"]
        for (var l = 0; l < lists.length; ++l) {
            if (!same(signedIn[lists[l]], raw[lists[l]])) {
                keep(lists[l], signedIn[lists[l]])
            }
        }
        lowerAdd()
        lowerFind()
        lowerPreview()
    }
}
