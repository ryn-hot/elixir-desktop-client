import QtQuick
import QtTest
import Elixir 1.0
import Elixir.Testing 1.0
import "../../src/qml/glasshouse/player" as Player
import "support" as Support

// What the player's top says is playing, and the next episode's picture: from the note the page
// that pressed Play left with the frame, the library, the copy kept of the last next episode, and
// the frame's keeper of episode names. On the stand-ins of the controller and the client, which
// hand out what the C++ hands out (maps that change under the hand, answers one turn late).
TestCase {
    id: testCase
    name: "GlasshousePlayerNowPlaying"
    when: windowShown
    // The tests' own picture: a file of the tests, so that no test leans on the app's resources.
    readonly property string standInPicture: Qt.resolvedUrl("support/stand-in-picture.svg")
    readonly property string standInPoster: Qt.resolvedUrl("support/stand-in-poster.svg")

    LibraryModel { id: libraryModel }
    Support.PlaybackSession { id: sessionManager }
    Support.PlaybackClient { id: apiClient; controller: playerController; session: sessionManager }
    Support.PlayerDouble { id: playerController; client: apiClient }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // What NowPlaying reads of the frame: the note and the keeper of episode names.
    // The keeper's face: words(), rev, the newest list's number and want(), here only noted.
    QtObject {
        id: standInNames
        property var known: ({})
        property int rev: 0
        property int lists: 4
        property var wants: []
        function words(episodeId, spoken) { return known[episodeId] !== undefined ? known[episodeId] : "" }
        function want(seasonId, episodeId, list) { wants = wants.concat([[seasonId, episodeId, list]]) }
    }
    QtObject {
        id: standInFrame
        property var playing: ({})
        property int playingUsed: 0
        property var episodeNames: standInNames
    }
    QtObject { id: standInStack; property var frame: standInFrame }
    QtObject { id: stackWithNoFrame }

    Component { id: nowComponent; Player.NowPlaying {} }

    readonly property string filmId: "040a5795-39c6-5bc3-8455-aa598cb0421a"
    readonly property string otherFilmId: "6b0e1f3c-0d1a-5e4b-9f7e-2a3b4c5d6e7f"
    readonly property string seriesId: "fb864c18-73c3-5388-b8ad-a7b93696924f"
    readonly property string e4: "8552f2dc-cdb3-570f-98f4-f0848d682dd4"
    readonly property string e5: "934ff20f-9e69-58ac-9ae4-0dcd08158bc0"
    readonly property string e6: "a3c1f0d2-6b7e-5c44-9a10-2f3e4d5c6b7a"

    function library() {
        return [
            { id: filmId, type: "movie", title: "Quiet Orbit (library)", year: 2022, updated_at: "2026-11-20 20:00:00",
              poster_url: standInPicture, backdrop_url: "" },
            { id: otherFilmId, type: "movie", title: "The Long Tide", year: 0, updated_at: "2026-11-20 19:00:00",
              poster_url: "", backdrop_url: "" },
            { id: seriesId, type: "series", title: "Paper Lanterns", year: 2021, updated_at: "2026-11-20 18:00:00",
              poster_url: standInPoster, backdrop_url: standInPicture }
        ]
    }
    function film(extra) {
        return Object.assign({ session_id: "s1", mode: "direct_play", delivery: "direct_file",
                               stream_url: "/stream/direct/f1?sid=s1&session=tok1", duration_seconds: 30,
                               logical_start_seconds: 0, server_seek_required: false,
                               playback_state: { item_type: "movie", item_id: filmId, resume_seconds: 12 } }, extra || {})
    }
    function rainWeek() {
        return { available: true, episode_id: e5, media_item_id: seriesId, series_id: seriesId,
                 title: "Rain Week", season_number: 2, episode_number: 5, absolute_episode_number: null,
                 start_after_seconds: 24, countdown_seconds: 5, autoplay_allowed: true }
    }
    function episode(id, extra) {
        return Object.assign({ session_id: "s1", mode: "direct_play", delivery: "direct_file",
                               stream_url: "/stream/direct/f9?sid=s1&session=tok1", duration_seconds: 30,
                               logical_start_seconds: 0, server_seek_required: false,
                               playback_state: { item_type: "episode", item_id: id, resume_seconds: 0 },
                               up_next: rainWeek(), playback_preferences: {} }, extra || {})
    }
    function seriesNote(change) {
        return Object.assign({ mediaId: seriesId, title: "Paper Lanterns", year: 2021, kind: "series",
                               art: standInPicture, episodeId: "", line: "", lines: {} }, change || {})
    }

    function init() {
        playerController.reset()
        apiClient.clearCalls()
        libraryModel.setItems(library())
        standInFrame.playing = ({})
        standInFrame.playingUsed = 0
        standInNames.known = ({})
        standInNames.wants = []
    }

    function make(stack) {
        var now = createTemporaryObject(nowComponent, host, { stackView: stack === undefined ? standInStack : stack })
        verify(now !== null)
        return now
    }
    // The server's answer to a play, acted on one turn later, as the frame does.
    function answer(info) {
        apiClient.answerPlay(info)
        tryCompare(playerController, "sessionId", String(info.session_id))
    }

    // The two orders of the real app. On a first start the frame makes the page after the
    // answer was acted on; on a retry and a next episode the page already exists.
    function orders() {
        return [{ tag: "the page first", pageFirst: true }, { tag: "the page after the answer", pageFirst: false }]
    }
    function begin(info, data, stack) {
        var now = null
        if (data.pageFirst) {
            now = make(stack)
            answer(info)
        } else {
            answer(info)
            now = make(stack)
        }
        return now
    }

    // ---- a film ----

    function test_a_film_is_named_by_the_note_of_the_press_data() { return orders() }
    function test_a_film_is_named_by_the_note_of_the_press(data) {
        standInFrame.playing = { mediaId: filmId, title: "Quiet Orbit", year: 2022, kind: "movie",
                                 art: "", episodeId: "", line: "", lines: {} }
        var now = begin(film(), data)
        compare(now.title, "Quiet Orbit")
        compare(now.line, "2022")
        compare(now.itemId, filmId)
    }

    function test_a_film_with_no_note_is_named_by_the_library_data() { return orders() }
    function test_a_film_with_no_note_is_named_by_the_library(data) {
        var now = begin(film(), data)
        compare(now.title, "Quiet Orbit (library)")
        compare(now.line, "2022")
    }

    function test_a_note_for_another_title_is_not_used_for_a_film_data() { return orders() }
    function test_a_note_for_another_title_is_not_used_for_a_film(data) {
        standInFrame.playing = seriesNote()
        var now = begin(film(), data)
        compare(now.title, "Quiet Orbit (library)")
    }

    function test_a_film_with_no_year_and_one_not_in_the_library_say_what_is_known_data() { return orders() }
    function test_a_film_with_no_year_and_one_not_in_the_library_say_what_is_known(data) {
        var now = begin(film({ playback_state: { item_type: "movie", item_id: otherFilmId } }), data)
        compare(now.title, "The Long Tide")
        compare(now.line, "")
        playerController.endSession()
        answer(film({ session_id: "s2", playback_state: { item_type: "movie", item_id: "not-in-the-library" } }))
        compare(now.title, "")
        compare(now.line, "")
    }

    // The player's page is made after the first start's answer.
    function test_a_page_made_after_the_answer_names_it_at_once() {
        standInFrame.playing = seriesNote({ episodeId: e4, line: "S2 · E4 · The Night Market" })
        playerController.beginPlayback(episode(e4))
        var now = make()
        compare(now.title, "Paper Lanterns")
        compare(now.line, "S2 · E4 · The Night Market")
    }

    // ---- an episode ----

    function test_an_episode_named_by_the_press_data() { return orders() }
    function test_an_episode_named_by_the_press(data) {
        var lines = {}
        lines[e4] = "not this one"
        standInFrame.playing = seriesNote({ episodeId: e4, line: "S2 · E4 · The Night Market", lines: lines })
        var now = begin(episode(e4), data)
        compare(now.title, "Paper Lanterns")
        compare(now.line, "S2 · E4 · The Night Market")
    }

    function test_an_episode_the_server_chose_is_found_in_the_note_lines_data() { return orders() }
    function test_an_episode_the_server_chose_is_found_in_the_note_lines(data) {
        var lines = {}
        lines[e4] = "S2 · E4 · The Night Market"
        lines[e5] = "S2 · E5 · Rain Week"
        standInFrame.playing = seriesNote({ lines: lines })
        var now = begin(episode(e4), data)
        compare(now.title, "Paper Lanterns")
        compare(now.line, "S2 · E4 · The Night Market")
    }

    function test_the_next_episode_after_play_now_is_named_by_the_kept_copy() {
        var lines = {}
        lines[e4] = "S2 · E4 · The Night Market"
        standInFrame.playing = seriesNote({ episodeId: e4, line: "S2 · E4 · The Night Market", lines: lines })
        var now = make()
        answer(episode(e4))
        compare(now.line, "S2 · E4 · The Night Market")
        playerController.playUpNextNow()
        compare(apiClient.last("startEpisodePlayback").args, [seriesId, e5])
        // The logic has emptied everything; what is shown stays until the next episode is answered.
        compare(playerController.sessionId, "")
        compare(Object.keys(playerController.upNext).length, 0)
        compare(now.line, "S2 · E4 · The Night Market")
        answer(episode(e5, { session_id: "s2", stream_url: "/stream/direct/f10?sid=s2&session=tok2", up_next: {} }))
        compare(now.itemId, e5)
        compare(now.title, "Paper Lanterns")
        compare(now.line, "S2 · E5 · Rain Week")
    }

    function test_the_next_episode_the_countdown_starts_is_named_too() {
        var now = make()
        answer(episode(e4))
        compare(now.title, "Paper Lanterns")             // no note: the show of the next episode
        compare(now.line, "")
        playerController.updateLocalPosition(25)
        tryVerify(function() { return playerController.upNextPromptVisible })
        for (var i = 0; i < 12 && apiClient.named("startEpisodePlayback").length === 0; ++i) {
            playerController.tickUpNextCountdown()
        }
        compare(apiClient.named("startEpisodePlayback").length, 1)
        answer(episode(e5, { session_id: "s2", up_next: {} }))
        compare(now.line, "S2 · E5 · Rain Week")
    }

    function test_an_episode_found_through_the_frames_episode_names_data() { return orders() }
    function test_an_episode_found_through_the_frames_episode_names(data) {
        var known = {}
        known[e6] = "S2 · E6  Lantern Light"
        standInNames.known = known
        standInFrame.playing = seriesNote()
        var now = begin(episode(e6), data)
        compare(now.title, "Paper Lanterns")
        compare(now.line, "S2 · E6 · Lantern Light")
    }

    function test_an_episode_not_found_has_no_line_data() { return orders() }
    function test_an_episode_not_found_has_no_line(data) {
        standInFrame.playing = seriesNote()
        var now = begin(episode(e6), data)
        compare(now.title, "Paper Lanterns")
        compare(now.line, "")
    }

    function test_an_episode_with_no_note_takes_the_shows_title_from_the_library_data() { return orders() }
    function test_an_episode_with_no_note_takes_the_shows_title_from_the_library(data) {
        var now = begin(episode(e4), data)
        compare(now.title, "Paper Lanterns")
        compare(now.line, "")
    }

    // ---- what stays and what is replaced ----

    function test_a_retry_keeps_the_words() {
        standInFrame.playing = { mediaId: filmId, title: "Quiet Orbit", year: 2022, kind: "movie",
                                 art: "", episodeId: "", line: "", lines: {} }
        var now = make()
        answer(film())
        compare(now.title, "Quiet Orbit")
        playerController.retrySamePlan()
        compare(playerController.sessionId, "")
        compare(now.title, "Quiet Orbit")
        // A note left meanwhile does not change what is shown for the same film.
        standInFrame.playing = { mediaId: filmId, title: "Something else", year: 1999, kind: "movie" }
        answer(film({ session_id: "s2", stream_url: "/stream/direct/f1?sid=s2&session=tok2" }))
        compare(now.title, "Quiet Orbit")
        compare(now.line, "2022")
    }

    function test_a_new_playback_of_another_item_replaces_the_words() {
        standInFrame.playing = { mediaId: filmId, title: "Quiet Orbit", year: 2022, kind: "movie" }
        var now = make()
        answer(film())
        compare(now.title, "Quiet Orbit")
        playerController.endSession()
        compare(now.title, "Quiet Orbit")
        answer(film({ session_id: "s2", playback_state: { item_type: "movie", item_id: otherFilmId } }))
        compare(now.title, "The Long Tide")
        compare(now.line, "")
    }

    // The note is read when the playback begins: a later change of the frame's note reaches
    // nothing, and nothing the controller hands out is kept as it is.
    function test_what_is_kept_is_a_copy() {
        var note = seriesNote({ episodeId: e4, line: "S2 · E4 · The Night Market" })
        standInFrame.playing = note
        var now = make()
        answer(episode(e4))
        note.title = "Changed"
        standInFrame.playing = seriesNote({ title: "Changed again" })
        compare(now.title, "Paper Lanterns")
        playerController.endSession()                    // the logic's maps are emptied
        compare(now.line, "S2 · E4 · The Night Market")
    }

    // ---- the next episode's picture ----

    function test_next_art_is_the_shows_picture_from_the_library() {
        var now = make()
        compare(now.nextArt, "")
        answer(episode(e4))
        var row = libraryModel.get(libraryModel.indexOfId(seriesId))
        verify(row.backdrop !== "")
        compare(now.nextArt, row.backdrop)
        // Kept while the logic empties its next episode (the end of the film, Play now).
        playerController.endSession()
        compare(now.nextArt, row.backdrop)
    }

    function test_next_art_falls_back_to_the_poster_and_is_empty_for_a_show_not_in_the_library() {
        var items = library()
        items[2].backdrop_url = ""
        libraryModel.setItems(items)
        var now = make()
        answer(episode(e4))
        compare(now.nextArt, libraryModel.get(libraryModel.indexOfId(seriesId)).poster)
        libraryModel.setItems(library().slice(0, 2))
        compare(now.nextArt, "")
    }

    function test_next_art_follows_a_series_id_alone() {
        var now = make()
        var next = rainWeek()
        delete next.media_item_id
        answer(episode(e4, { up_next: next }))
        compare(now.nextArt, libraryModel.get(libraryModel.indexOfId(seriesId)).backdrop)
    }

    // ---- a start that failed ----

    function failStart() {
        apiClient.startEpisodePlayback(seriesId, e4)
        apiClient.failPlay({ code: "transcode_unavailable", message: "This file cannot be converted." })
        compare(playerController.sessionState, "error")
        compare(playerController.sessionId, "")
    }

    // No playback names the item, so the note of the press does.
    function test_a_start_that_failed_shows_the_notes_title_and_line_data() { return orders() }
    function test_a_start_that_failed_shows_the_notes_title_and_line(data) {
        standInFrame.playing = seriesNote({ episodeId: e4, line: "S2 · E4 · The Night Market", stamp: 3 })
        standInFrame.playingUsed = 2
        var now = null
        if (data.pageFirst) {
            now = make()
            failStart()
        } else {
            failStart()
            now = make()
        }
        compare(now.title, "Paper Lanterns")
        compare(now.line, "S2 · E4 · The Night Market")
        compare(standInFrame.playingUsed, 2)            // no playback used it
    }

    // The frame opens the page a turn after the failure.
    function test_a_page_made_after_a_failed_start_of_a_film_shows_the_note() {
        standInFrame.playing = { mediaId: filmId, title: "Quiet Orbit", year: 2022, kind: "movie",
                                 art: "", episodeId: "", line: "", lines: {}, stamp: 1 }
        failStart()
        var now = make()
        compare(now.title, "Quiet Orbit")
        compare(now.line, "2022")
    }

    // A note an earlier start played with is not shown for a later failure of something else.
    function test_a_note_a_playback_used_is_not_shown_for_a_later_failure() {
        standInFrame.playing = { mediaId: filmId, title: "Quiet Orbit", year: 2022, kind: "movie",
                                 art: "", episodeId: "", line: "", lines: {}, stamp: 5 }
        var first = make()
        answer(film())
        compare(first.title, "Quiet Orbit")
        compare(standInFrame.playingUsed, 5)
        playerController.endSession()
        first.destroy()
        var later = make()
        failStart()
        compare(later.title, "")
        compare(later.line, "")
    }

    // ---- a note about another show ----

    function test_a_note_for_another_show_does_not_name_an_episode_data() { return orders() }
    function test_a_note_for_another_show_does_not_name_an_episode(data) {
        standInFrame.playing = { mediaId: "another-show", title: "Another Show", year: 2019, kind: "series",
                                 art: "", episodeId: "", line: "", lines: {}, stamp: 1 }
        var now = begin(episode(e4), data)
        compare(now.title, "Paper Lanterns")            // the show of the next episode, from the library
        libraryModel.setItems(library().slice(0, 2))
        playerController.endSession()
        answer(episode(e6, { session_id: "s2" }))
        compare(now.title, "")                          // not known: nothing rather than another show's name
    }

    // The next episode names the note's show: the note's title then stands. On a first start the
    // page comes after the answer, when the kept next episode is already this playback's own.
    function test_a_note_shown_to_be_about_the_show_by_the_next_episode_names_it_data() { return orders() }
    function test_a_note_shown_to_be_about_the_show_by_the_next_episode_names_it(data) {
        libraryModel.setItems(library().slice(0, 2))
        standInFrame.playing = seriesNote({ stamp: 1 })
        var now = begin(episode(e6), data)
        compare(now.title, "Paper Lanterns")
        compare(now.itemId, e6)
    }
    // The same through the series id alone, and through the logic's own call with no client.
    function test_a_note_shown_by_a_next_episode_with_a_series_id_alone_data() { return orders() }
    function test_a_note_shown_by_a_next_episode_with_a_series_id_alone(data) {
        libraryModel.setItems(library().slice(0, 2))
        standInFrame.playing = seriesNote({ stamp: 1 })
        var next = rainWeek()
        delete next.media_item_id
        var now = null
        if (data.pageFirst) {
            now = make()
            playerController.beginPlayback(episode(e6, { up_next: next }))
        } else {
            playerController.beginPlayback(episode(e6, { up_next: next }))
            now = make()
        }
        compare(now.title, "Paper Lanterns")
    }
    // A next episode of another show does not make the note about this one.
    function test_a_next_episode_of_another_show_does_not_show_the_note_data() { return orders() }
    function test_a_next_episode_of_another_show_does_not_show_the_note(data) {
        libraryModel.setItems(library().slice(0, 2))
        standInFrame.playing = seriesNote({ stamp: 1 })
        var next = rainWeek()
        next.media_item_id = "another-show"
        next.series_id = "another-show"
        var now = begin(episode(e6, { up_next: next }), data)
        compare(now.title, "")
    }

    // ---- an episode's line from the keeper of names ----

    function withSeason(next, seasonId) {
        return Object.assign(next, { season_id: seasonId })
    }

    function test_an_empty_line_asks_the_keeper_for_the_next_episodes_season_and_takes_its_words_data() { return orders() }
    function test_an_empty_line_asks_the_keeper_for_the_next_episodes_season_and_takes_its_words(data) {
        standInFrame.playing = seriesNote({ stamp: 1 })
        var now = begin(episode(e4, { up_next: withSeason(rainWeek(), "season-2") }), data)
        compare(now.title, "Paper Lanterns")
        compare(now.line, "")
        tryCompare(standInNames, "wants", [["season-2", e4, 4]])
        wait(20)
        compare(standInNames.wants.length, 1)            // once for this playback
        var known = {}
        known[e4] = "S2 · E4  The Night Market"
        standInNames.known = known
        standInNames.rev += 1
        compare(now.line, "S2 · E4 · The Night Market")
    }

    // The next episode can come after the item, for the same playback.
    function test_the_keeper_is_asked_when_the_next_episode_comes_later_for_the_same_playback() {
        var now = make()
        answer(episode(e6, { up_next: {} }))
        wait(20)
        compare(standInNames.wants.length, 0)            // no season named: nothing asked
        playerController.setUpNext(withSeason(rainWeek(), "season-2"))
        tryCompare(standInNames, "wants", [["season-2", e6, 4]])
        compare(now.line, "")
    }

    function test_nothing_is_asked_with_no_season_or_after_the_playback() {
        var now = make()
        answer(episode(e6))                             // its next episode names no season
        wait(20)
        compare(standInNames.wants.length, 0)
        playerController.endSession()
        playerController.setUpNext(withSeason(rainWeek(), "season-2"))
        wait(20)
        compare(standInNames.wants.length, 0)            // that was not this playback's
        // A line found otherwise asks nothing.
        var lines = {}
        lines[e4] = "S2 · E4 · The Night Market"
        standInFrame.playing = seriesNote({ lines: lines, stamp: 2 })
        answer(episode(e4, { session_id: "s2", up_next: withSeason(rainWeek(), "season-2") }))
        wait(20)
        compare(standInNames.wants.length, 0)
        compare(now.line, "S2 · E4 · The Night Market")
    }

    // ---- with less around it ----

    function test_with_no_frame_or_no_stack_it_names_from_the_library_and_says_nothing() {
        var bare = make(stackWithNoFrame)
        var none = make(null)
        answer(film())
        compare(bare.title, "Quiet Orbit (library)")
        compare(none.title, "Quiet Orbit (library)")
        compare(none.line, "2022")
        playerController.endSession()
        answer(episode(e6, { session_id: "s2" }))
        compare(none.title, "Paper Lanterns")
        compare(none.line, "")
    }

    // ---- a season's last episode ----

    // Its next episode is in the next season, whose list cannot hold the episode playing: the
    // keeper is asked for that season and the line stays empty. The rule's known limit.
    function test_a_seasons_last_episode_may_have_no_line_data() { return orders() }
    function test_a_seasons_last_episode_may_have_no_line(data) {
        standInFrame.playing = seriesNote({ stamp: 1 })
        var next = withSeason(rainWeek(), "season-3")
        next.season_number = 3
        next.episode_number = 1
        var now = begin(episode(e4, { up_next: next }), data)
        tryCompare(standInNames, "wants", [["season-3", e4, 4]])
        var known = {}
        known[e5] = "S3 · E1  Rain Week"
        standInNames.known = known
        standInNames.rev += 1
        compare(now.title, "Paper Lanterns")
        compare(now.line, "")
    }

    // ---- a next episode whose start failed ----

    // E4 plays, named; the logic starts E5 and that start fails.
    function playE4() {
        var lines = {}
        lines[e4] = "S2 · E4 · The Night Market"
        standInFrame.playing = seriesNote({ episodeId: e4, line: "S2 · E4 · The Night Market", lines: lines, stamp: 1 })
        var now = make()
        answer(episode(e4))
        compare(now.itemId, e4)
        compare(now.line, "S2 · E4 · The Night Market")
        return now
    }
    function failNext() {
        apiClient.failPlay({ code: "transcode_unavailable", message: "This file cannot be converted." })
        compare(playerController.sessionState, "error")
        compare(playerController.sessionId, "")
    }

    // The failure panel and its "Try again" are about the next episode: the top names it.
    function test_a_next_episode_that_failed_after_play_now_is_named() {
        var now = playE4()
        playerController.playUpNextNow()
        compare(apiClient.last("startEpisodePlayback").args, [seriesId, e5])
        compare(now.line, "S2 · E4 · The Night Market")   // the start is still out
        failNext()
        compare(now.title, "Paper Lanterns")
        compare(now.line, "S2 · E5 · Rain Week")
        compare(now.itemId, e5)
        compare(standInFrame.playingUsed, 1)               // no playback used a note
    }

    function test_a_next_episode_that_failed_after_the_countdown_is_named() {
        var now = playE4()
        playerController.updateLocalPosition(25)
        tryVerify(function() { return playerController.upNextPromptVisible })
        for (var i = 0; i < 12 && apiClient.named("startEpisodePlayback").length === 0; ++i) {
            playerController.tickUpNextCountdown()
        }
        compare(apiClient.named("startEpisodePlayback").length, 1)
        failNext()
        compare(now.title, "Paper Lanterns")
        compare(now.line, "S2 · E5 · Rain Week")
        compare(now.itemId, e5)
    }

    // "Play now" on the card at the end: the playback ended, then the page asks for the next one.
    function test_a_next_episode_that_failed_after_the_end_is_named() {
        var now = playE4()
        playerController.endSession()
        apiClient.startEpisodePlayback(seriesId, e5)
        failNext()
        compare(now.title, "Paper Lanterns")
        compare(now.line, "S2 · E5 · Rain Week")
        compare(now.itemId, e5)
    }

    // "Try again" then plays the next episode: the words stay; a second failure keeps them too.
    function test_trying_a_failed_next_episode_again_keeps_its_words() {
        var now = playE4()
        playerController.playUpNextNow()
        failNext()
        playerController.retrySamePlan()
        compare(playerController.sessionState, "retrying")
        compare(now.line, "S2 · E5 · Rain Week")
        failNext()
        compare(now.line, "S2 · E5 · Rain Week")
        playerController.retrySamePlan()
        answer(episode(e5, { session_id: "s2", stream_url: "/stream/direct/f10?sid=s2&session=tok2", up_next: {} }))
        compare(now.itemId, e5)
        compare(now.title, "Paper Lanterns")
        compare(now.line, "S2 · E5 · Rain Week")
    }

    // A retry of the episode itself that fails still names it: its next episode was not started.
    function test_a_retry_of_the_same_episode_that_fails_keeps_its_words() {
        var now = playE4()
        playerController.retrySamePlan()
        failNext()
        compare(now.itemId, e4)
        compare(now.line, "S2 · E4 · The Night Market")
    }

    // A press left a newer note: what failed is not the kept next episode.
    function test_a_failure_after_a_newer_press_does_not_name_the_kept_next_episode() {
        var now = playE4()
        playerController.endSession()
        standInFrame.playing = { mediaId: filmId, title: "Quiet Orbit", year: 2022, kind: "movie",
                                 art: "", episodeId: "", line: "", lines: {}, stamp: 2 }
        apiClient.startPlayback(filmId, "")
        failNext()
        verify(now.itemId !== e5)
        verify(now.line !== "S2 · E5 · Rain Week")
    }

    // A next episode kept for an earlier episode is not taken for this one's.
    function test_a_next_episode_kept_for_an_earlier_episode_is_not_named() {
        var now = playE4()
        playerController.endSession()
        var known = {}
        known[e6] = "S2 · E6  Lantern Light"
        standInNames.known = known
        answer(episode(e6, { session_id: "s2", up_next: {} }))
        compare(now.itemId, e6)
        playerController.endSession()
        apiClient.startEpisodePlayback(seriesId, e6)
        failNext()
        compare(now.itemId, e6)
        compare(now.line, "S2 · E6 · Lantern Light")
    }
}
