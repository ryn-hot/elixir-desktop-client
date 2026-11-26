import QtQuick

// A stand-in for apiClient in the tests of the rebuilt Details page: everything the page, its
// stores and its kept dialogs read, listen to or call. Every call only notes itself (see
// TicketClient); the test gives the server's answer.
//
// The real client answers most of these calls with a signal that carries the answer, and then
// ends the request's ticket. The helpers below do both, in that order:
//     apiClient.detailsArrive({ id: "m1", title: "Quiet Orbit", type: "movie" })
//     apiClient.episodesArrive("season-2", [ ... ])
//     apiClient.markAnswered("ep-4", "episode", "watched", { watched: true, resume_seconds: 0 })
// Each answers the ticket of the newest matching call (or the oldest waiting ticket when no such
// call was made under a ticket) and returns the ticket it answered. To fail a request, use
// TicketClient's answer("the server's words", ticket).
//
// A test adds what only it needs when it declares the client:
//     Support.DetailsClient { id: apiClient; property int extra: 0 }
TicketClient {
    id: root

    // ---- the title ----
    signal mediaDetailsReceived(var details)
    signal requestFailedDetailed(string endpoint, var error)
    function fetchLibrary() { note("fetchLibrary", []) }
    function fetchMediaDetails(mediaItemId) { note("fetchMediaDetails", [mediaItemId]) }
    function detailsArrive(details) {
        var ticket = ticketOf("fetchMediaDetails")
        mediaDetailsReceived(details)
        return answer(undefined, ticket !== 0 ? ticket : undefined)
    }

    // ---- watched and not watched ----
    signal mediaWatchStateUpdated(string mediaItemId, string itemType, string action, var playbackState)
    signal mediaWatchStateReceived(string mediaItemId, string itemType, var playbackState)
    function updateMediaItemWatchState(mediaItemId, itemType, action, durationSeconds) {
        note("updateMediaItemWatchState", [mediaItemId, itemType, action, durationSeconds === undefined ? 0 : durationSeconds])
    }
    function fetchMediaItemWatchState(itemType, mediaItemId) { note("fetchMediaItemWatchState", [itemType, mediaItemId]) }
    // The server's answer to a mark: its new state for that one item, then the ticket.
    function markAnswered(mediaItemId, itemType, action, playbackState) {
        var ticket = 0
        for (var i = calls.length - 1; i >= 0 && ticket === 0; --i) {
            if (calls[i].name === "updateMediaItemWatchState" && calls[i].args[0] === mediaItemId && waiting.indexOf(calls[i].ticket) >= 0) {
                ticket = calls[i].ticket
            }
        }
        mediaWatchStateUpdated(mediaItemId, itemType, action, playbackState || ({}))
        return answer(undefined, ticket !== 0 ? ticket : undefined)
    }
    function watchStateArrives(mediaItemId, itemType, playbackState) {
        var ticket = ticketOf("fetchMediaItemWatchState")
        mediaWatchStateReceived(mediaItemId, itemType, playbackState || ({}))
        return answer(undefined, ticket !== 0 ? ticket : undefined)
    }

    // ---- seasons and episodes ----
    signal seasonsReceived(string seriesId, var seasons)
    signal seasonDetailReceived(string seasonId, var detail)
    signal episodesReceived(string seasonId, var episodes)
    signal episodeNamesReceived(string seasonId, var episodes)
    function fetchSeasons(seriesId) { note("fetchSeasons", [seriesId]) }
    function fetchSeasonDetail(seasonId) { note("fetchSeasonDetail", [seasonId]) }
    function fetchEpisodes(seasonId) { note("fetchEpisodes", [seasonId]) }
    function fetchEpisodeNames(seasonId) { note("fetchEpisodeNames", [seasonId]) }
    function seasonsArrive(seriesId, seasons) {
        var ticket = ticketOf("fetchSeasons")
        seasonsReceived(seriesId, seasons)
        return answer(undefined, ticket !== 0 ? ticket : undefined)
    }
    function episodesArrive(seasonId, episodes) {
        var ticket = 0
        for (var i = calls.length - 1; i >= 0 && ticket === 0; --i) {
            if (calls[i].name === "fetchEpisodes" && calls[i].args[0] === seasonId && waiting.indexOf(calls[i].ticket) >= 0) {
                ticket = calls[i].ticket
            }
        }
        episodesReceived(seasonId, episodes)
        return answer(undefined, ticket !== 0 ? ticket : undefined)
    }

    // ---- playing ----
    signal playbackStarted(var info)
    signal playbackFailed(var error)
    function startPlayback(mediaItemId, preferredFileId) { note("startPlayback", [mediaItemId, preferredFileId]) }
    function startEpisodePlayback(mediaItemId, episodeId) { note("startEpisodePlayback", [mediaItemId, episodeId]) }
    // The player is about to open: the real client says so, then ends the ticket.
    function playStarts(info) {
        var ticket = ticketOf("startEpisodePlayback") || ticketOf("startPlayback")
        playbackStarted(info || ({ session_id: "session-1" }))
        return answer(undefined, ticket !== 0 && waiting.indexOf(ticket) >= 0 ? ticket : undefined)
    }

    // ---- deleting, hiding and allowing again ----
    signal mediaItemDeleted(string mediaItemId, var result)
    signal episodeDeleted(string episodeId, var result)
    signal episodeRestored(string episodeId, var result)
    signal blockedEpisodesRestored(string mediaItemId, var result)
    function deleteLibraryItemWithAction(mediaItemId, ownerReleaseAction, bestEffort) {
        note("deleteLibraryItemWithAction", [mediaItemId, ownerReleaseAction, bestEffort === true])
    }
    function deleteEpisode(episodeId, blockInElixir) { note("deleteEpisode", [episodeId, blockInElixir === true]) }
    function restoreEpisode(episodeId) { note("restoreEpisode", [episodeId]) }
    function restoreBlockedEpisodes(mediaItemId) { note("restoreBlockedEpisodes", [mediaItemId]) }

    // ---- files that wait for a review ----
    signal reviewQueueReceived(var items)
    signal reviewDetailReceived(var detail)
    signal reviewApplied(string reviewId)
    function fetchReviewQueue(status, limit, offset) { note("fetchReviewQueue", [status, limit, offset]) }
    function fetchReviewQueueDetail(reviewId) { note("fetchReviewQueueDetail", [reviewId]) }
    function applyReviewMatch(reviewId, libraryType, externalIds, normalizedKey) {
        note("applyReviewMatch", [reviewId, libraryType, externalIds, normalizedKey === undefined ? "" : normalizedKey])
    }
    function reviewsArrive(items) {
        var ticket = ticketOf("fetchReviewQueue")
        reviewQueueReceived(items)
        return answer(undefined, ticket !== 0 && waiting.indexOf(ticket) >= 0 ? ticket : undefined)
    }

    // ---- getting episodes that are not in the library ----
    property var mediaManagerPreferences: ({})
    property var mediaAddResult: ({})
    property bool mediaAddLoading: false
    property var mediaAcquisitionItems: []
    property var acquisitionReviewReleases: []
    // The first three tell of a change through their own "...Changed" signals, as QML properties
    // do; the two lists use the client's own signal names.
    signal mediaAcquisitionChanged()
    signal acquisitionReviewChanged()
    function fetchManagerPreferences() { note("fetchManagerPreferences", []) }
    function fetchMediaAcquisition(limit) { note("fetchMediaAcquisition", [limit === undefined ? 0 : limit]) }
    function fetchAcquisitionReleases(state, subscription, limit) { note("fetchAcquisitionReleases", [state, subscription, limit]) }
    function addMediaToAcquisition(mediaType, item, options) { note("addMediaToAcquisition", [mediaType, item, options || ({})]) }
    // Sets values the way the real client does: the value first, then the signal that tells of it.
    function says(values) {
        for (var key in values) {
            root[key] = values[key]
            if (key === "mediaAcquisitionItems") {
                mediaAcquisitionChanged()
            } else if (key === "acquisitionReviewReleases") {
                acquisitionReviewChanged()
            }
        }
    }
}
