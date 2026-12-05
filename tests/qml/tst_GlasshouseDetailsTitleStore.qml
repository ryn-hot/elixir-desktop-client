import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import Elixir.Testing 1.0
import "../../src/qml/glasshouse/details" as Details
import "support" as Support

// The store behind a title's Details page, alone, on a stand-in client and the real library
// model. What it asks for and in which order, and nothing while hidden; what the big button
// says in every case and what it sends; that a film's mark shows the server's answer; that the
// library row is read live; that a failed or unanswered first load is said and a failed refresh
// is not; that a film's state or the seasons that fail are said, with a "Try again" of one
// request; that another page's review list is not taken; which season is shown first, and that
// a refresh asks again for the seasons and the reviews but never changes the first season; and
// the title's lifecycle, who tracks it, delete, hidden episodes and files.
TestCase {
    id: testCase
    name: "GlasshouseDetailsTitleStore"
    when: windowShown
    // The tests' own picture: a file of the tests, so that no test leans on the app's resources.
    readonly property string standInPicture: Qt.resolvedUrl("support/stand-in-picture.svg")

    LibraryModel { id: libraryModel }
    Support.DetailsClient { id: apiClient }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component {
        id: storeComponent
        Details.TitleStore { loadLimit: 50 }
    }
    SignalSpy { id: markedSpy; signalName: "marked" }
    SignalSpy { id: deletedSpy; signalName: "deleted" }

    readonly property string filmId: "040a5795-39c6-5bc3-8455-aa598cb0421a"
    readonly property string seriesId: "fb864c18-73c3-5388-b8ad-a7b93696924f"

    // Shapes as the sample server sends them.
    function filmDetails(change) {
        return Object.assign({
            id: filmId, title: "Quiet Orbit", type: "movie", year: 2022, runtime_seconds: 7080,
            description: "A lone engineer keeps a station turning.", genres: ["Drama", "Science fiction"],
            poster_url: "/api/v1/artwork/poster-1", banner_url: null, backdrop_url: "/api/v1/artwork/back-1",
            lifecycle: {
                trackedByManager: false, managerLabel: null, managerImplementation: null, canStopTracking: false,
                ownerReleaseLabel: "Local import", blockedEpisodeCount: 0, canRestoreBlockedEpisodes: false,
                primaryOwner: { ownerType: "external" }
            },
            files: [{
                id: "file-1", path: "/srv/elixir/media/Movies/Quiet Orbit (2022)/Quiet Orbit (2022).mkv",
                container: "mkv", video_codec: "h264", audio_codec: "eac3", scan_state: "ok",
                tracks: [
                    { track_type: "audio", codec: "eac3", channels: 6, is_default: true },
                    { track_type: "video", codec: "h264", is_default: true, width: 1920, height: 1080 }
                ]
            }]
        }, change || ({}))
    }
    function seriesDetails(change) {
        return Object.assign({
            id: seriesId, title: "Paper Lanterns", type: "series", year: 2021, runtime_seconds: null,
            description: "Three siblings inherit a failing lantern workshop.", genres: ["Drama", "Family"],
            poster_url: "/api/v1/artwork/poster-2", banner_url: null, backdrop_url: null,
            lifecycle: {
                trackedByManager: true, managerLabel: "Sonarr", managerImplementation: "sonarr", canStopTracking: true,
                ownerReleaseLabel: "Stop tracking in Sonarr", blockedEpisodeCount: 1, canRestoreBlockedEpisodes: true
            },
            files: [
                { id: "file-11", path: "/srv/elixir/media/TV/Paper Lanterns/Season 01/Paper Lanterns - S01E01 - A Year and a Day.mkv",
                  container: "mkv", video_codec: "hevc", audio_codec: "aac",
                  tracks: [{ track_type: "audio", codec: "aac", channels: 2, is_default: true }] },
                { id: "file-12", path: "C:\\Media\\Paper Lanterns S01E02.mp4", container: "", video_codec: null, audio_codec: null, tracks: [] }
            ]
        }, change || ({}))
    }
    function seasons(change) {
        return [
            { id: "season-0", season_number: 0, title: "", episode_count: 2, has_files: false },
            { id: "season-1", season_number: 1, title: "Season 1", episode_count: 8, has_files: true },
            { id: "season-2", season_number: 2, title: "Season 2", episode_count: 8, has_files: true },
            { id: "season-3", season_number: 3, title: "Season 3", episode_count: 6, has_files: false }
        ]
    }
    // A library row as the server sends it.
    function libraryRow(id, type, title, playback) {
        var item = { id: id, type: type, title: title, year: 2020, updated_at: "2026-11-20 20:00:00",
                     runtime_seconds: type === "movie" ? 7080 : 0, description: "From the library.",
                     genres: ["Drama"], progress: 0, poster_url: standInPicture, backdrop_url: standInPicture }
        if (playback) {
            item.playback_state = playback
        }
        return item
    }
    function seriesRow(episodeId, seasonId) {
        return libraryRow(seriesId, "series", "Paper Lanterns",
                          { item_type: "episode", item_id: episodeId, season_id: seasonId,
                            resume_seconds: 1380, duration_seconds: 2760, watched: false, last_played_at: "2026-11-20 21:00:00" })
    }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        libraryModel.setItems([])
        markedSpy.clear()
        deletedSpy.clear()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function makeStore(id, active) {
        var store = createTemporaryObject(storeComponent, host, { mediaId: id, active: active !== false })
        verify(store !== null)
        markedSpy.target = store
        deletedSpy.target = store
        return store
    }
    function names(list) { return list.map(function(call) { return call.name }) }
    // A store whose details are in, with what follows them answered as given.
    function openFilm(state, details) {
        var given = details || filmDetails()
        var store = makeStore(given.id)
        store.load()
        apiClient.detailsArrive(given)
        if (state !== undefined && state !== null) {
            apiClient.watchStateArrives(given.id, "movie", state)
        }
        apiClient.reviewsArrive([])
        verify(store.loaded)
        return store
    }
    function openSeries(rowItem, details) {
        if (rowItem) {
            libraryModel.setItems([rowItem])
        }
        var store = makeStore(seriesId)
        store.load()
        apiClient.detailsArrive(details || seriesDetails())
        apiClient.seasonsArrive(seriesId, seasons())
        apiClient.reviewsArrive([])
        verify(store.loaded)
        return store
    }

    // ---- opening ----

    function test_a_film_asks_for_its_details_then_its_state_and_the_reviews() {
        var store = makeStore(filmId)
        store.load()
        compare(names(apiClient.calls), ["fetchMediaDetails"])
        compare(apiClient.last("fetchMediaDetails").args, [filmId])
        verify(apiClient.ticketOf("fetchMediaDetails") !== 0)
        verify(store.loading)
        compare(store.loadingWords, "Loading this title…")
        store.load()
        compare(apiClient.sent("fetchMediaDetails"), 1)        // one at a time
        apiClient.detailsArrive(filmDetails())
        verify(store.loaded)
        verify(!store.loading)
        compare(names(apiClient.calls), ["fetchMediaDetails", "fetchMediaItemWatchState", "fetchReviewQueue"])
        compare(apiClient.last("fetchMediaItemWatchState").args, ["movie", filmId])
        compare(apiClient.last("fetchReviewQueue").args, ["pending", 200, 0])
        var watchTicket = apiClient.ticketOf("fetchMediaItemWatchState")
        var reviewTicket = apiClient.ticketOf("fetchReviewQueue")
        verify(watchTicket !== 0 && reviewTicket !== 0 && watchTicket !== reviewTicket)
        verify(watchTicket !== apiClient.ticketOf("fetchMediaDetails"))
        compare(apiClient.outsideTickets, 0)
        compare(apiClient.sent("fetchSeasons"), 0)
    }

    function test_a_series_asks_for_its_seasons_and_the_reviews() {
        var store = makeStore(seriesId)
        store.load()
        apiClient.detailsArrive(seriesDetails())
        compare(names(apiClient.calls), ["fetchMediaDetails", "fetchSeasons", "fetchReviewQueue"])
        compare(apiClient.last("fetchSeasons").args, [seriesId])
        verify(store.isSeries)
        compare(apiClient.sent("fetchMediaItemWatchState"), 0)
        compare(apiClient.outsideTickets, 0)
    }

    function test_nothing_is_asked_while_hidden() {
        var store = makeStore(filmId, false)
        store.load()
        store.refresh()
        store.reloadReviews()
        wait(20)
        compare(apiClient.calls.length, 0)
        verify(!store.loading)
        // Details another page asked for come in meanwhile: kept, and nothing follows yet.
        apiClient.mediaDetailsReceived(filmDetails())
        verify(store.loaded)
        compare(store.title, "Quiet Orbit")
        compare(apiClient.calls.length, 0)
        store.active = true
        compare(names(apiClient.calls), ["fetchMediaItemWatchState", "fetchReviewQueue"])
        compare(apiClient.sent("fetchMediaDetails"), 0)        // it has them already

        var other = makeStore(seriesId, false)
        apiClient.forget()
        other.load()
        compare(apiClient.calls.length, 0)
        other.active = true                                    // asked for when shown
        compare(names(apiClient.calls), ["fetchMediaDetails"])
    }

    function test_details_of_another_title_are_not_taken() {
        var store = makeStore(filmId)
        store.load()
        apiClient.mediaDetailsReceived(seriesDetails())
        verify(!store.loaded)
        compare(store.title, "")
    }

    // ---- what is shown ----

    function test_the_words_about_the_title() {
        var film = openFilm({ resume_seconds: 0, duration_seconds: 7080, watched: false })
        compare(film.title, "Quiet Orbit")
        compare(film.kind, "movie")
        verify(!film.isSeries)
        compare(film.kindWords, "Movie")
        compare(film.metaWords, "2022 · 1h 58m · Drama, Science fiction")
        compare(film.description, "A lone engineer keeps a station turning.")
        compare(film.posterUrl, apiClient.baseUrl + "/api/v1/artwork/poster-1")
        compare(film.backdropUrl, apiClient.baseUrl + "/api/v1/artwork/back-1")

        var show = openSeries()
        compare(show.kindWords, "TV show · 4 seasons")
        compare(show.metaWords, "2021 · Drama, Family")         // no running time for a series

        var anime = makeStore("anime-1")
        anime.load()
        apiClient.detailsArrive({ id: "anime-1", title: "Halcyon Run", type: "anime", year: 0, genres: [] })
        compare(anime.kindWords, "Anime")
        apiClient.seasonsArrive("anime-1", [{ id: "a-1", season_number: 1, episode_count: 12, has_files: true }])
        compare(anime.kindWords, "Anime · 1 season")
        compare(anime.metaWords, "")
        compare(anime.seasons.get(0).title, "Season 1")
    }

    function test_the_big_button_for_a_film() {
        var store = openFilm({ resume_seconds: 0, duration_seconds: 7080, watched: false })   // never played
        compare(store.playWords, "Play")
        compare(store.playDetail, "")
        verify(!store.hasPlace)
        compare(store.markWords, "Mark as watched")

        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 4258, duration_seconds: 7080, watched: false })
        compare(store.playWords, "Resume")
        compare(store.playDetail, "47 min left")
        verify(store.hasPlace)

        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 1200, duration_seconds: 7080, watched: false })
        compare(store.playDetail, "1h 38m left")
        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 7060, duration_seconds: 7080, watched: false })
        compare(store.playDetail, "Less than a minute left")
        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 3360, duration_seconds: 7080, watched: false })
        compare(store.playDetail, "1h 02m left")
        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 3480, duration_seconds: 7080, watched: false })
        compare(store.playDetail, "1h 00m left")

        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 20, duration_seconds: 7080, watched: false })
        compare(store.playWords, "Play")                       // the server resumes only from 30 s
        compare(store.playDetail, "")

        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 0, duration_seconds: 7080, watched: true })
        compare(store.playWords, "Play")
        verify(store.watched)
        compare(store.markWords, "Mark as not watched")

        // No length from the server: the details' running time is used.
        var other = openFilm({ resume_seconds: 3000, duration_seconds: null, watched: false },
                             filmDetails({ id: "film-2", runtime_seconds: 6000 }))
        compare(other.playDetail, "50 min left")
    }

    function test_a_film_whose_state_did_not_come_reads_as_not_watched() {
        var store = makeStore(filmId)
        store.load()
        apiClient.detailsArrive(filmDetails())
        verify(!store.watchFailed)
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchMediaItemWatchState"))
        verify(!store.watchKnown)
        verify(!store.watched)
        verify(!store.failed)
        verify(store.watchFailed)                              // said beside the mark
        compare(store.watchFailure, "Connection refused")
        compare(store.playWords, "Play")
        compare(store.playDetail, "")
        compare(store.markWords, "Mark as watched")

        // "Try again" sends that one request, and the state that comes ends the failure.
        apiClient.forget()
        store.loadWatch()
        compare(names(apiClient.calls), ["fetchMediaItemWatchState"])
        compare(apiClient.last("fetchMediaItemWatchState").args, ["movie", filmId])
        store.loadWatch()
        compare(apiClient.sent("fetchMediaItemWatchState"), 1)   // one at a time
        verify(store.watchFailed)                              // until the answer comes
        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 4258, duration_seconds: 7080, watched: false })
        verify(store.watchKnown)
        verify(!store.watchFailed)
        compare(store.watchFailure, "")
        compare(store.playWords, "Resume")
    }

    function test_a_film_state_with_no_answer_says_so() {
        var store = makeStore(filmId)
        store.load()
        apiClient.detailsArrive(filmDetails())
        tryVerify(function() { return store.watchFailed }, 1000)
        compare(store.watchFailure, "The request timed out.")
        verify(!store.failed)
        store.loadWatch()
        compare(apiClient.sent("fetchMediaItemWatchState"), 2)  // the next look can be sent
    }

    function test_a_film_state_dropped_by_a_sign_out_is_not_a_failure() {
        var store = makeStore(filmId)
        store.load()
        apiClient.detailsArrive(filmDetails())
        var ticket = apiClient.ticketOf("fetchMediaItemWatchState")
        apiClient.requestFinished(ticket, false, { ticket: ticket, ok: false, requests: 1, failed: 1, cancelled: true,
                                                   notSent: false, failures: [{ message: "Cancelled" }] })
        verify(!store.watchFailed)
        compare(store.watchFailure, "")
        store.loadWatch()
        compare(apiClient.sent("fetchMediaItemWatchState"), 2)
    }

    function test_a_series_has_no_film_state_to_ask_for() {
        var store = openSeries()
        apiClient.forget()
        store.loadWatch()
        compare(apiClient.calls.length, 0)
        verify(!store.watchFailed)
    }

    function test_the_big_button_for_a_series() {
        var store = openSeries(seriesRow("ep-24", "season-2"))
        compare(store.resumeEpisodeId, "ep-24")
        compare(store.resumeSeasonId, "season-2")
        compare(store.playWords, "Resume")                     // the numbers are not known yet
        compare(store.playDetail, "23 min left")

        var known = false
        store.episodeNumbers = function(seasonId, episodeId) {
            return known && seasonId === "season-2" && episodeId === "ep-24" ? { season: 2, episode: 4 } : null
        }
        compare(store.playWords, "Resume")
        known = true
        compare(store.playWords, "Resume")                     // until the page says the names changed
        store.namesChanged()
        compare(store.playWords, "Resume S2 · E4")
        compare(store.playDetail, "23 min left")

        libraryModel.setItems([libraryRow(seriesId, "series", "Paper Lanterns")])   // nothing in progress
        compare(store.resumeEpisodeId, "")
        compare(store.playWords, "Play")
        compare(store.playDetail, "")
    }

    function test_play_sends_the_right_call() {
        var film = openFilm({ resume_seconds: 4258, duration_seconds: 7080, watched: false })
        film.play()
        compare(apiClient.last("startPlayback").args, [filmId, ""])
        film.playFile("file-1")
        compare(apiClient.last("startPlayback").args, [filmId, "file-1"])
        compare(apiClient.sent("startEpisodePlayback"), 0)

        var show = openSeries(seriesRow("ep-24", "season-2"))
        show.play()
        compare(apiClient.last("startEpisodePlayback").args, [seriesId, "ep-24"])
        libraryModel.setItems([libraryRow(seriesId, "series", "Paper Lanterns")])
        show.play()
        compare(apiClient.last("startPlayback").args, [seriesId, ""])   // the server chooses
    }

    // The page's hook hears each press once, before its request goes, with what is played.
    function test_before_play_is_called_once_per_press_before_the_request() {
        var heard = []
        function hook(what) {
            heard.push({ what: JSON.parse(JSON.stringify(what)),
                         sentBefore: apiClient.sent("startPlayback") + apiClient.sent("startEpisodePlayback") })
        }
        var film = openFilm({ resume_seconds: 4258, duration_seconds: 7080, watched: false })
        film.beforePlay = hook
        film.play()
        compare(heard.length, 1)
        compare(heard[0].what, { mediaId: filmId, episodeId: "", fileId: "" })
        compare(heard[0].sentBefore, 0)
        compare(apiClient.sent("startPlayback"), 1)
        film.playFile("file-1")
        compare(heard.length, 2)
        compare(heard[1].what, { mediaId: filmId, episodeId: "", fileId: "file-1" })
        compare(heard[1].sentBefore, 1)
        compare(apiClient.sent("startPlayback"), 2)
        film.playFile("")                                       // nothing is played, nothing is heard
        compare(heard.length, 2)

        var show = openSeries(seriesRow("ep-24", "season-2"))
        show.beforePlay = hook
        show.play()
        compare(heard.length, 3)
        compare(heard[2].what, { mediaId: seriesId, episodeId: "ep-24", fileId: "" })
        compare(heard[2].sentBefore, 2)
        compare(apiClient.last("startEpisodePlayback").args, [seriesId, "ep-24"])
    }

    function test_with_no_hook_play_sends_exactly_what_it_sent() {
        var film = openFilm({ resume_seconds: 4258, duration_seconds: 7080, watched: false })
        compare(film.beforePlay, null)
        apiClient.forget()
        film.play()
        film.playFile("file-1")
        compare(names(apiClient.calls), ["startPlayback", "startPlayback"])
        compare(apiClient.calls[0].args, [filmId, ""])
        compare(apiClient.calls[1].args, [filmId, "file-1"])
        var show = openSeries(seriesRow("ep-24", "season-2"))
        apiClient.forget()
        show.play()
        compare(names(apiClient.calls), ["startEpisodePlayback"])
        compare(apiClient.last("startEpisodePlayback").args, [seriesId, "ep-24"])
    }

    // ---- a film's marks ----

    function test_a_mark_shows_what_the_server_answers() {
        var store = openFilm({ resume_seconds: 4258, duration_seconds: 7080, watched: false })
        apiClient.forget()
        store.mark("watched")
        compare(apiClient.last("updateMediaItemWatchState").args, [filmId, "movie", "watched", 7080])
        verify(!store.watched)                                 // not before the server says so
        compare(store.markWords, "Mark as watched")

        apiClient.markAnswered(filmId, "movie", "watched", { resume_seconds: 0, duration_seconds: null, watched: true })
        verify(store.watched)
        verify(!store.hasPlace)
        compare(store.markWords, "Mark as not watched")
        compare(store.playWords, "Play")
        compare(markedSpy.count, 1)
        compare(markedSpy.signalArguments[0][0], "watched")
        compare(markedSpy.signalArguments[0][1], true)         // it had a place before
        tryCompare(apiClient, "outsideTickets", apiClient.outsideTickets + 1)   // a turn later, outside the press's ticket
        compare(apiClient.sent("fetchLibrary"), 1)              // so that Home is right too
        compare(apiClient.last("fetchLibrary").ticket, 0)       // the mark is done when the server has answered it

        store.mark("unwatched")
        apiClient.markAnswered(filmId, "movie", "unwatched", { resume_seconds: 0, watched: false })
        verify(!store.watched)
        compare(markedSpy.count, 2)
        compare(markedSpy.signalArguments[1][0], "unwatched")
        compare(markedSpy.signalArguments[1][1], false)
        tryVerify(function() { return apiClient.sent("fetchLibrary") === 2 })

        // A mark of something else is not this film's.
        apiClient.mediaWatchStateUpdated("ep-4", "episode", "watched", { watched: true })
        apiClient.mediaWatchStateUpdated("other-film", "movie", "watched", { watched: true })
        verify(!store.watched)
        compare(markedSpy.count, 2)
    }

    function test_a_mark_sends_no_length_when_none_is_known() {
        var store = openFilm({ resume_seconds: 0, watched: false }, filmDetails({ runtime_seconds: null }))
        store.mark("reset")
        compare(apiClient.last("updateMediaItemWatchState").args, [filmId, "movie", "reset", 0])
    }

    // ---- the library row ----

    function test_the_library_row_is_read_live() {
        var store = makeStore(seriesId)
        compare(store.title, "")
        libraryModel.setItems([libraryRow("other", "movie", "Other"), seriesRow("ep-24", "season-2")])
        compare(store.title, "Paper Lanterns")                 // while the details are on their way
        compare(store.kind, "series")
        verify(store.isSeries)
        compare(store.posterUrl, standInPicture)
        compare(store.resumeEpisodeId, "ep-24")
        compare(store.playDetail, "23 min left")

        var moved = seriesRow("ep-31", "season-3")
        moved.playback_state.resume_seconds = 2000
        libraryModel.setItems([libraryRow("other", "movie", "Other"), moved])   // the row changes in place
        compare(store.resumeEpisodeId, "ep-31")
        compare(store.resumeSeasonId, "season-3")
        compare(store.playDetail, "13 min left")

        libraryModel.setItems([libraryRow("other", "movie", "Other")])   // no longer in the list
        compare(store.row, null)
        compare(store.resumeEpisodeId, "")
        compare(store.playWords, "Play")
    }

    // ---- failures ----

    function test_a_first_load_that_fails_says_so() {
        var store = makeStore(filmId)
        store.load()
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchMediaDetails"))
        verify(store.failed)
        verify(!store.loaded)
        verify(!store.loading)
        compare(store.failure, "Connection refused")
        compare(store.failedWords, "Could not load this title.")
        store.refresh()                                        // shown again: asked again
        compare(apiClient.sent("fetchMediaDetails"), 2)
        apiClient.detailsArrive(filmDetails())
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
    }

    function test_a_first_load_with_no_answer_is_let_go() {
        var store = makeStore(filmId)
        store.load()
        verify(store.loading)
        tryVerify(function() { return store.failed }, 1000)
        verify(!store.loading)
        compare(store.failure, "The request timed out.")
        store.load()
        compare(apiClient.sent("fetchMediaDetails"), 2)        // the next look can be sent
    }

    function test_a_refresh_that_fails_changes_nothing_shown() {
        var store = openFilm({ resume_seconds: 4258, duration_seconds: 7080, watched: false })
        apiClient.forget()
        store.refresh()
        compare(names(apiClient.calls), ["fetchLibrary", "fetchMediaItemWatchState", "fetchMediaDetails", "fetchReviewQueue"])
        compare(apiClient.outsideTickets, 0)
        var tickets = apiClient.waiting.slice()
        for (var i = 0; i < tickets.length; ++i) {
            apiClient.answer("Connection refused", tickets[i])
        }
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
        compare(store.title, "Quiet Orbit")
        verify(store.watchKnown)
        verify(!store.watchFailed)                             // the state is known: quiet
        compare(store.watchFailure, "")
        compare(store.playWords, "Resume")
        compare(store.playDetail, "47 min left")
        compare(store.fileCount, 1)

        // ...and one that never answers is let go, so the next refresh can ask.
        store.refresh()
        compare(apiClient.sent("fetchMediaDetails"), 2)
        wait(120)
        verify(!store.failed)
        store.refresh()
        compare(apiClient.sent("fetchMediaDetails"), 3)
    }

    function test_a_refresh_takes_fresh_details_and_state() {
        var store = openFilm({ resume_seconds: 0, duration_seconds: 7080, watched: false })
        apiClient.forget()
        store.refresh()
        apiClient.watchStateArrives(filmId, "movie", { resume_seconds: 4258, duration_seconds: 7080, watched: false })
        apiClient.detailsArrive(filmDetails({ title: "Quiet Orbit (Director's cut)" }))
        compare(store.playWords, "Resume")
        compare(store.title, "Quiet Orbit (Director's cut)")
        // The reviews are asked for again: one may have been resolved meanwhile.
        compare(apiClient.sent("fetchReviewQueue"), 1)
        compare(apiClient.sent("fetchSeasons"), 0)              // a film has none
        apiClient.reviewsArrive([{ id: "review-3", media_file_id: "file-1" }])
        compare(store.files.get(0).reviewId, "review-3")
    }

    function test_a_resolved_review_goes_when_the_page_is_shown_again() {
        var store = makeStore(filmId)
        store.load()
        apiClient.detailsArrive(filmDetails())
        apiClient.watchStateArrives(filmId, "movie", { watched: false })
        apiClient.reviewsArrive([{ id: "review-1", media_file_id: "file-1" }])
        compare(store.files.get(0).reviewId, "review-1")
        store.refresh()
        apiClient.reviewsArrive([])                            // applied elsewhere meanwhile
        compare(store.files.get(0).reviewId, "")
    }

    // ---- reviews ----

    function test_the_review_list_of_another_asker_is_not_taken() {
        var store = makeStore(filmId)
        store.load()
        apiClient.detailsArrive(filmDetails())
        var ours = [{ id: "review-1", media_file_id: "file-1", status: "pending" }]
        var theirs = [{ id: "review-9", media_file_id: "file-1", status: "applied" }]
        apiClient.reviewQueueReceived(theirs)                  // another page's, while ours is out
        apiClient.reviewsArrive(ours)
        compare(store.files.get(0).reviewId, "review-1")
        apiClient.reviewQueueReceived([])                      // and after ours is in
        compare(store.files.get(0).reviewId, "review-1")
        compare(store.reviewEntry("file-1").id, "review-1")

        // Ours fails after another page's list came: nothing is taken.
        store.reloadReviews()
        apiClient.reviewQueueReceived(theirs)
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchReviewQueue"))
        compare(store.files.get(0).reviewId, "review-1")
    }

    function test_reviews_are_asked_for_again_after_a_match() {
        var store = openFilm({ resume_seconds: 0, watched: false })
        compare(store.files.get(0).reviewId, "")
        compare(store.reviewEntry("file-1"), null)
        store.reloadReviews()
        compare(apiClient.sent("fetchReviewQueue"), 2)
        compare(apiClient.last("fetchReviewQueue").args, ["pending", 200, 0])
        apiClient.reviewsArrive([{ id: "review-1", mediaFileId: "file-1" }])
        compare(store.files.get(0).reviewId, "review-1")
        apiClient.reviewsArrive([])
        store.reloadReviews()
        apiClient.reviewsArrive([])                            // the match was applied
        compare(store.files.get(0).reviewId, "")
    }

    // ---- seasons ----

    function test_the_first_season_shown() {
        // The season of the episode in progress.
        var store = openSeries(seriesRow("ep-31", "season-3"))
        compare(store.firstSeasonId, "season-3")
        verify(store.seasonsLoaded)
        compare(store.seasons.count, 4)
        compare(store.seasons.get(0).title, "Specials")
        compare(store.seasons.get(1).number, 1)
        compare(store.seasons.get(1).episodeCount, 8)
        verify(store.seasons.get(1).hasFiles)

        // Else the first with files.
        libraryModel.setItems([])
        var second = openSeries(libraryRow(seriesId, "series", "Paper Lanterns"))
        compare(second.firstSeasonId, "season-1")
        var third = openSeries(seriesRow("ep-x", "not-a-season"))
        compare(third.firstSeasonId, "season-1")

        // Else the first.
        var none = makeStore(seriesId)
        none.load()
        apiClient.detailsArrive(seriesDetails())
        apiClient.seasonsArrive(seriesId, [{ id: "s-5", season_number: 5, title: "Season 5", episode_count: 3, has_files: false },
                                           { id: "s-6", season_number: 6, title: "Season 6", episode_count: 3, has_files: false }])
        compare(none.firstSeasonId, "s-5")
    }

    function test_a_refresh_keeps_the_seasons_and_the_first_season() {
        var store = openSeries(seriesRow("ep-24", "season-2"))
        compare(store.firstSeasonId, "season-2")
        apiClient.forget()
        store.refresh()
        // The seasons and the reviews are asked for again, quietly; no film state.
        compare(names(apiClient.calls), ["fetchLibrary", "fetchMediaDetails", "fetchSeasons", "fetchReviewQueue"])
        compare(apiClient.last("fetchSeasons").args, [seriesId])
        apiClient.detailsArrive(seriesDetails())
        // The person moved on to season 3 elsewhere, and a season was added meanwhile.
        libraryModel.setItems([seriesRow("ep-31", "season-3")])
        var more = seasons()
        more.push({ id: "season-4", season_number: 4, title: "Season 4", episode_count: 6, has_files: true })
        apiClient.seasonsArrive(seriesId, more)
        compare(store.firstSeasonId, "season-2")               // still chosen once
        compare(store.seasons.count, 5)
        compare(store.kindWords, "TV show · 5 seasons")
        // A refresh of the seasons that fails changes nothing shown.
        store.refresh()
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchSeasons"))
        verify(!store.seasonsFailed)
        compare(store.seasonsFailure, "")
        compare(store.seasons.count, 5)
    }

    function test_seasons_that_failed_are_asked_for_again_on_refresh() {
        var store = makeStore(seriesId)
        store.load()
        apiClient.detailsArrive(seriesDetails())
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchSeasons"))
        verify(store.seasonsFailed)
        compare(store.seasonsFailure, "Connection refused")
        verify(!store.seasonsLoaded)
        verify(!store.noSeasons)
        compare(store.firstSeasonId, "")
        store.refresh()
        compare(apiClient.sent("fetchSeasons"), 2)
        apiClient.seasonsArrive(seriesId, seasons())
        verify(!store.seasonsFailed)
        compare(store.seasonsFailure, "")
        compare(store.firstSeasonId, "season-1")
    }

    function test_try_again_for_the_seasons_sends_only_the_seasons() {
        var store = makeStore(seriesId)
        store.load()
        apiClient.detailsArrive(seriesDetails())
        apiClient.reviewsArrive([])
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchSeasons"))
        verify(store.seasonsFailed)
        apiClient.forget()
        store.loadSeasons()
        compare(names(apiClient.calls), ["fetchSeasons"])
        compare(apiClient.last("fetchSeasons").args, [seriesId])
        store.loadSeasons()
        compare(apiClient.sent("fetchSeasons"), 1)              // one at a time
        apiClient.seasonsArrive(seriesId, seasons())
        verify(!store.seasonsFailed)
        compare(store.firstSeasonId, "season-1")

        var film = openFilm({ watched: false })
        apiClient.forget()
        film.loadSeasons()                                     // a film has no seasons to ask for
        compare(apiClient.calls.length, 0)
    }

    function test_seasons_with_no_answer_are_let_go() {
        var store = makeStore(seriesId)
        store.load()
        apiClient.detailsArrive(seriesDetails())
        tryVerify(function() { return store.seasonsFailed }, 1000)
        compare(store.seasonsFailure, "The request timed out.")
        verify(!store.failed)
    }

    function test_a_series_with_no_seasons_yet() {
        var store = makeStore(seriesId)
        store.load()
        verify(!store.noSeasons)                               // not before the list came
        apiClient.detailsArrive(seriesDetails())
        verify(!store.noSeasons)
        apiClient.seasonsArrive(seriesId, [])
        verify(store.seasonsLoaded)
        compare(store.seasonCount, 0)
        verify(store.noSeasons)
        compare(store.firstSeasonId, "")
        compare(store.kindWords, "TV show")
        apiClient.seasonsArrive(seriesId, seasons())           // they came later
        verify(!store.noSeasons)

        var film = openFilm({ watched: false })
        verify(!film.noSeasons)                                // a film never has seasons
    }

    // ---- lifecycle, deleting, hidden episodes ----

    function test_the_lifecycle_fields() {
        var film = openFilm({ watched: false })
        verify(film.canDelete)
        verify(!film.canStopTracking)
        compare(film.trackedBy, "")
        compare(film.hiddenCount, 0)
        verify(!film.canAllowHidden)

        var show = openSeries()
        verify(show.canDelete)
        verify(show.canStopTracking)
        compare(show.trackedBy, "Sonarr")
        compare(show.hiddenCount, 1)
        verify(show.canAllowHidden)

        // Snake-case names, and a manager known only by its kind.
        var other = openSeries(null, seriesDetails({ id: seriesId, lifecycle: {
            tracked_by_manager: true, manager_implementation: "sonarr", can_stop_tracking: true,
            blocked_episode_count: 3, can_restore_blocked_episodes: true } }))
        compare(other.trackedBy, "Sonarr")
        compare(other.hiddenCount, 3)
        verify(other.canAllowHidden)

        var loading = makeStore(filmId)
        verify(!loading.canDelete)                             // not before the details are in
    }

    function test_who_tracks_the_title() {
        var film = openFilm({ watched: false })
        compare(film.trackerName, "")                          // a local import: nothing tracks it

        var show = openSeries()
        compare(show.trackerName, "Sonarr")

        // Elixir's own monitoring.
        var watched = openSeries(null, seriesDetails({ lifecycle: {
            trackedByManager: false, managerLabel: null, canStopTracking: true,
            ownerReleaseLabel: "Stop Elixir acquisition monitoring",
            primaryOwner: { ownerType: "acquisition", active: true } } }))
        compare(watched.trackerName, "Elixir")

        // A manager is named by its kind, not by the label it was stored under.
        var stored = openSeries(null, seriesDetails({ lifecycle: {
            trackedByManager: true, managerLabel: "sonarr-main", managerImplementation: "sonarr", canStopTracking: true } }))
        compare(stored.trackerName, "Sonarr")

        // A manager known only through the owner.
        var owned = openSeries(null, seriesDetails({ lifecycle: {
            trackedByManager: false, canStopTracking: true,
            primary_owner: { owner_type: "extension", owner_implementation: "radarr", owner_label: "radarr-4k" } } }))
        compare(owned.trackerName, "Radarr")

        var loading = makeStore(filmId)
        compare(loading.trackerName, "")
    }

    function test_delete_and_allow_hidden() {
        var store = openSeries()
        apiClient.forget()
        store.deleteTitle(true)
        compare(apiClient.last("deleteLibraryItemWithAction").args, [seriesId, "delete_and_release_owner", false])
        store.deleteTitle(false)
        compare(apiClient.last("deleteLibraryItemWithAction").args, [seriesId, "delete_local_only", false])

        apiClient.mediaItemDeleted("other", { message: "Deleted from Elixir." })
        compare(deletedSpy.count, 0)
        // The server's own words are not shown: the store says it plainly.
        apiClient.mediaItemDeleted(seriesId, { message: "Deleted from Elixir.", stopTracking: false })
        compare(deletedSpy.count, 1)
        compare(deletedSpy.signalArguments[0][0], "Paper Lanterns was deleted.")
        store.deleteTitle(true)
        apiClient.mediaItemDeleted(seriesId, { message: "Deleted from Elixir and processed owner release." })
        compare(deletedSpy.signalArguments[1][0], "Paper Lanterns was deleted, and Sonarr no longer tracks it.")
        apiClient.mediaItemDeleted(seriesId, {})
        compare(deletedSpy.signalArguments[2][0], "Paper Lanterns was deleted.")
        apiClient.mediaItemDeleted(seriesId, { stopTracking: true })   // asked from elsewhere
        compare(deletedSpy.signalArguments[3][0], "Paper Lanterns was deleted, and Sonarr no longer tracks it.")

        // Nothing tracks it, or the title is not known.
        var film = openFilm({ watched: false })
        film.deleteTitle(true)
        apiClient.mediaItemDeleted(filmId, { message: "Deleted from Elixir. This item did not have a releasable upstream owner." })
        compare(deletedSpy.signalArguments[0][0], "Quiet Orbit was deleted.")
        var unknown = makeStore("gone-1")
        apiClient.mediaItemDeleted("gone-1", { message: "Deleted from Elixir." })
        compare(deletedSpy.signalArguments[0][0], "This title was deleted.")

        apiClient.forget()
        store.allowHidden()
        compare(apiClient.last("restoreBlockedEpisodes").args, [seriesId])
        apiClient.blockedEpisodesRestored("other", {})
        compare(apiClient.sent("fetchMediaDetails"), 0)
        apiClient.blockedEpisodesRestored(seriesId, { message: "Restored 1 blocked episode." })
        compare(apiClient.sent("fetchMediaDetails"), 1)
        apiClient.detailsArrive(seriesDetails({ lifecycle: { blockedEpisodeCount: 0, canRestoreBlockedEpisodes: false } }))
        compare(store.hiddenCount, 0)
        verify(!store.canAllowHidden)
        compare(apiClient.sent("fetchSeasons"), 0)              // the season store asks for its rows

        // While hidden nothing is asked; the next refresh() asks for the details.
        store.active = false
        apiClient.blockedEpisodesRestored(seriesId, {})
        compare(apiClient.sent("fetchMediaDetails"), 1)
    }

    function test_the_details_are_asked_for_again_when_the_files_change() {
        var store = openSeries()
        apiClient.forget()
        store.refreshDetails()
        compare(names(apiClient.calls), ["fetchMediaDetails"])  // one request, nothing else
        compare(apiClient.last("fetchMediaDetails").args, [seriesId])
        store.refreshDetails()
        compare(apiClient.sent("fetchMediaDetails"), 1)        // one at a time
        apiClient.detailsArrive(seriesDetails({ files: [seriesDetails().files[1]],
                                                lifecycle: { blockedEpisodeCount: 2, canRestoreBlockedEpisodes: true } }))
        compare(store.fileCount, 1)
        compare(store.hiddenCount, 2)

        // A failure changes nothing shown.
        store.refreshDetails()
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchMediaDetails"))
        verify(!store.failed)
        compare(store.failure, "")
        compare(store.fileCount, 1)

        // Hidden: nothing is asked.
        store.active = false
        store.refreshDetails()
        compare(apiClient.sent("fetchMediaDetails"), 2)
    }

    // ---- files ----

    function test_the_files_in_plain_words() {
        var film = openFilm({ watched: false })
        compare(film.fileCount, 1)
        var one = film.files.get(0)
        compare(one.id, "file-1")
        compare(one.name, "Quiet Orbit (2022).mkv")
        compare(one.path, "/srv/elixir/media/Movies/Quiet Orbit (2022)/Quiet Orbit (2022).mkv")
        compare(one.words, "MKV · H.264 · 1080p · E-AC3 5.1")
        compare(one.reviewId, "")
        compare(one.gone, false)
        // a file the server's last look did not find on its disk cannot be played
        var lost = openFilm({ watched: false })
        var changed = filmDetails()
        changed.files[0].scan_state = "missing"
        lost.refreshDetails()
        apiClient.detailsArrive(changed)
        compare(lost.files.get(0).gone, true)

        var show = makeStore(seriesId)
        show.load()
        apiClient.detailsArrive(seriesDetails())
        apiClient.seasonsArrive(seriesId, seasons())
        apiClient.reviewsArrive([{ id: "review-7", media_file_id: "file-12" }])
        compare(show.fileCount, 2)
        compare(show.files.get(0).words, "MKV · HEVC · AAC Stereo")
        compare(show.files.get(1).name, "Paper Lanterns S01E02.mp4")
        compare(show.files.get(1).words, "MP4")                // no container given: the file name's extension
        compare(show.files.get(1).reviewId, "review-7")
        compare(show.reviewEntry("file-12").id, "review-7")

        // A fresh answer keeps the rows and updates them in place.
        apiClient.detailsArrive(seriesDetails({ files: [seriesDetails().files[1]] }))
        compare(show.fileCount, 1)
        compare(show.files.get(0).id, "file-12")
        compare(show.files.get(0).reviewId, "review-7")
    }

    // The server gives ffprobe's list of container names.
    function test_the_container_from_the_servers_list() {
        var film = openFilm({ watched: false }, filmDetails({ files: [
            { id: "f-1", path: "/media/One.mkv", container: "matroska,webm", tracks: [] },
            { id: "f-2", path: "/media/Two.mp4", container: "mov,mp4,m4a,3gp,3g2,mj2", tracks: [] },
            { id: "f-3", path: "/media/Three.flv", container: "flv", tracks: [] },
            { id: "f-4", path: "/media/Four", container: "flv", tracks: [] },
            { id: "f-5", path: "/media/Five.avi", container: "AVI", video_codec: "h264", tracks: [] }
        ] }))
        compare(film.fileCount, 5)
        compare(film.files.get(0).words, "MKV")
        compare(film.files.get(1).words, "MP4")
        compare(film.files.get(2).words, "FLV")                // not known: the extension
        compare(film.files.get(3).words, "")                   // and nothing when there is none
        compare(film.files.get(4).words, "AVI · H.264")
    }
}
