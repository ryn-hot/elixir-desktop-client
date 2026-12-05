import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import Elixir.Testing 1.0
import "../../src/qml/glasshouse" as Glasshouse

// The rebuilt Home and library page of the Glasshouse look, on the real library model. What it
// shows for a library, how much is left to watch, that a button shows busy and sends once, that
// a refetch leaves the cards and their place alone, that a hidden page does nothing, and how it
// sits in the frame.
TestCase {
    id: testCase
    name: "GlasshouseHome"
    when: windowShown
    // The tests' own picture: a file of the tests, so that no test leans on the app's resources.
    readonly property string standInPicture: Qt.resolvedUrl("support/stand-in-picture.svg")

    LibraryModel { id: libraryModel }

    QtObject {
        id: apiClient
        // what the frame needs
        property string authToken: "token"
        property bool hasRefreshToken: false
        property bool refreshInFlight: false
        property string baseUrl: "http://192.168.1.20:44301"
        property string activeProfileName: ""
        property var networkProtectionStatus: ({})
        property var mediaAcquisitionItems: []
        property var acquisitionReviewReleases: []
        signal mediaAcquisitionChanged()
        signal acquisitionReviewChanged()
        signal playbackStarted(var info)
        signal playbackFailed(var error)
        signal authExpired(string message)
        signal sessionRestored()
        signal loginSucceeded()
        signal serverToldOfSignOut(bool told, string problem)
        // what the frame's one install store listens to; nothing is installed here
        signal marketplaceInstallationChanged()
        signal marketplaceInstallationViewChanged()
        signal sessionStateChanged()
        signal profileSelected(string profileId)
        function fetchMediaAcquisition() {}
        function fetchAcquisitionReleases(state, subscription, limit) {}
        function accessTokenNearExpiry(seconds) { return false }
        function refreshAuth() {}
        // what the page uses: three calls, each inside a request ticket
        signal scanCompleted()
        signal requestFinished(double ticket, bool ok, var result)
        property double lastTicket: 0
        property double openTicket: 0           // the ticket begun and not yet ended
        property int libraryFetches: 0
        property double fetchTicket: 0
        property int scans: 0
        property double scanTicket: 0
        property int plays: 0
        property string playedId: ""
        property double playTicket: 0
        property int outsideTickets: 0          // calls made with no ticket open
        function beginRequestTicket() { lastTicket += 1; openTicket = lastTicket; return lastTicket }
        function endRequestTicket(ticket) { if (ticket === openTicket) openTicket = 0 }
        function fetchLibrary() { libraryFetches += 1; fetchTicket = openTicket; if (openTicket === 0) outsideTickets += 1 }
        function runScan(forceMetadata) { scans += 1; scanTicket = openTicket; if (openTicket === 0) outsideTickets += 1 }
        // which episode a series stopped in: one quiet request per season, answered on a signal of its own
        signal episodeNamesReceived(string seasonId, var episodes)
        property int nameFetches: 0
        property var nameTickets: ({})          // season id -> the ticket its last request went out in
        function fetchEpisodeNames(seasonId) { nameFetches += 1; nameTickets[seasonId] = openTicket; if (openTicket === 0) outsideTickets += 1 }
        // As the real client does it: the names first, the ticket's own answer after.
        function answerNames(seasonId, episodes) { episodeNamesReceived(seasonId, episodes); answer(nameTickets[seasonId]) }
        property string playedEpisode: ""       // the episode asked for by name; "" when the server was left to choose
        function startPlayback(mediaId, fileId) { plays += 1; playedId = mediaId; playedEpisode = ""; playTicket = openTicket; if (openTicket === 0) outsideTickets += 1 }
        function startEpisodePlayback(mediaId, episodeId) { plays += 1; playedId = mediaId; playedEpisode = episodeId; playTicket = openTicket; if (openTicket === 0) outsideTickets += 1 }
        // the answer to a ticket, as the client reports it
        function answer(ticket, message) {
            var ok = message === undefined
            requestFinished(ticket, ok, {
                ticket: ticket, ok: ok, requests: 1, failed: ok ? 0 : 1, cancelled: false, notSent: false,
                failures: ok ? [] : [{ endpoint: "/api/v1/library/items", message: message, followUp: false }]
            })
        }
        // The real client sends requestFinished a turn of the event loop after the request's own
        // signals (scanCompleted comes first), and reports a request dropped by a sign-out as cancelled.
        function answerLater(ticket) { Qt.callLater(function() { apiClient.answer(ticket) }) }
        function cancel(ticket) {
            requestFinished(ticket, false, { ticket: ticket, ok: false, requests: 1, failed: 0, cancelled: true, notSent: false, failures: [] })
        }
    }
    QtObject { id: sessionManager; function clearAuth() {} function clearControlPlaneAuth() {} }
    QtObject { id: controlPlaneClient; signal authExpired(string message) }
    QtObject { id: playerController; function beginPlayback(info) {} function endSession() {} }
    QtObject { id: liveCatalogModel }
    QtObject { id: livePlayerController }

    Window {
        id: testWindow
        width: 1280; height: 720
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // A stand-in for the frame's part that a page talks to.
    QtObject {
        id: standInFrame
        property string section: ""
        property string toastText: ""
        property string toastDetail: ""
        function showLibrarySection(name) { section = name }
        function openLibraryList(name) { section = name }
        function toast(text, detail, options) { toastText = text; toastDetail = detail }
        // What the player's title is made from: the note each start leaves.
        property var notes: []
        function notePlaying(note) { notes = notes.concat([JSON.parse(JSON.stringify(note))]) }
        function lastNote() { return notes.length > 0 ? notes[notes.length - 1] : null }
    }
    component Stack: StackView {
        property var frame: standInFrame
        property var libraryPage: undefined
        anchors.fill: parent
    }
    Component { id: stackComponent; Stack {} }
    Component { id: plainStackComponent; StackView { anchors.fill: parent } }
    Component { id: homeComponent; Glasshouse.HomePage {} }
    Component {
        id: detailsStandIn
        Item { objectName: "detailsView"; property string mediaId: ""; property StackView stackView: null }
    }
    Component { id: frameComponent; Glasshouse.Frame { anchors.fill: parent } }

    function init() {
        apiClient.authToken = "token"
        apiClient.libraryFetches = 0; apiClient.scans = 0; apiClient.plays = 0
        apiClient.playedId = ""; apiClient.outsideTickets = 0; apiClient.openTicket = 0
        apiClient.nameFetches = 0; apiClient.nameTickets = ({}); apiClient.playedEpisode = ""
        standInFrame.section = ""; standInFrame.toastText = ""; standInFrame.toastDetail = ""
        standInFrame.notes = []
        libraryModel.searchQuery = ""
        libraryModel.setItems([])
    }

    function pad(number) { return (number < 10 ? "0" : "") + number }

    // A library as the server sends it, newest first. Every fifth title is a series and every
    // seventh an anime; the first three after the newest are part-watched.
    function serverItems(count) {
        var items = []
        for (var i = 0; i < count; ++i) {
            var kind = i % 7 === 6 ? "anime" : i % 5 === 4 ? "series" : "movie"
            var item = {
                id: "item-" + i, type: kind, title: "Title " + i, year: 2000 + (i % 20),
                updated_at: "2026-11-20 " + pad(23 - Math.floor(i / 60)) + ":" + pad(59 - (i % 60)) + ":00",
                runtime_seconds: kind === "movie" ? 7680 : 0, description: "What title " + i + " is about.",
                genres: ["Drama", "Mystery"], progress: 0,
                poster_url: standInPicture, backdrop_url: standInPicture
            }
            items.push(item)
        }
        return items
    }
    function watched(item, resume, duration, when) {
        item.progress = resume / duration
        item.playback_state = { resume_seconds: resume, duration_seconds: duration, watched: false, last_played_at: when }
        return item
    }
    // The server names the episode a series stopped in, and its season, by id.
    function stoppedIn(item, episodeId, seasonId) {
        item.playback_state.item_type = "episode"
        item.playback_state.item_id = episodeId
        item.playback_state.season_id = seasonId
        return item
    }
    function libraryWithEpisodes() {
        var items = library()
        stoppedIn(items[4], "ep-24", "season-2")                    // the series
        stoppedIn(items[6], "ep-31", "season-3")                    // the anime
        return items
    }
    function season2() {
        return [{ id: "ep-23", season: 2, episode: 3, absolute: 0, title: "Low Tide" },
                { id: "ep-24", season: 2, episode: 4, absolute: 0, title: "The Night Market" },
                { id: "ep-25", season: 2, episode: 5, absolute: 0, title: "Paper Boats" }]
    }
    function library() {
        var items = serverItems(24)
        watched(items[1], 4920, 7680, "2026-11-20 20:00:00")       // a film, 46 min left
        watched(items[4], 1380, 2760, "2026-11-20 21:00:00")       // a series: the episode it stopped in, 23 min left
        watched(items[6], 1372, 1560, "2026-11-20 19:00:00")       // an anime, 3 min left
        return items
    }

    function makePage(properties, items) {
        libraryModel.setItems(items === undefined ? library() : items)
        var stack = createTemporaryObject(stackComponent, host)
        verify(stack !== null)
        var given = Object.assign({ stackView: stack, detailsPage: detailsStandIn }, properties || {})
        var asked = apiClient.libraryFetches
        var page = stack.push(homeComponent, given, StackView.Immediate)
        verify(page !== null)
        if (given.everything === true) {
            compare(apiClient.libraryFetches, asked)        // "See all" opens over a Home just filled
            waitForRendering(page)
            return page
        }
        // the page asks for the library when it is made, inside a ticket; the answer arrives
        compare(apiClient.libraryFetches, asked + 1)
        verify(apiClient.fetchTicket !== 0)
        apiClient.answer(apiClient.fetchTicket)
        waitForRendering(page)
        return page
    }
    function child(item, name) {
        var found = findChild(item, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function shelf(page, name) {
        var row = child(page, name)
        row.list.forceLayout()
        return row
    }
    function cardFor(row, mediaId) {
        row.list.forceLayout()
        for (var i = 0; i < row.list.count; ++i) {
            var card = row.list.itemAtIndex(i)
            if (card && card.mediaId === mediaId) return card
        }
        return null
    }
    // Scrolls Home so that a row, or a card in it, is inside the window and can be clicked.
    function reveal(page, item) {
        var scroller = child(page, "libraryScroller")
        var top = item.mapToItem(scroller.contentItem, 0, 0).y
        scroller.contentY = Math.max(0, Math.min(top - 80, scroller.contentHeight - scroller.height))
        waitForRendering(page)
    }
    function cardsMade(view) {
        var made = 0
        var items = view.contentItem.children
        for (var i = 0; i < items.length; ++i) {
            if (items[i].mediaId !== undefined) made += 1
        }
        return made
    }

    // ---- which episode a series stopped in ----

    function test_a_series_card_names_the_episode_it_stopped_in() {
        var page = makePage({}, libraryWithEpisodes())
        var row = shelf(page, "shelf_continue")
        var show = cardFor(row, "item-4")
        // until the names have come the card says what it could say before
        compare(show.sub, "2004 · TV show")
        compare(show.timeLeft, "23 min left in this episode")
        compare(show.spoken, "Title 4, 2004, TV show, 23 min left in this episode")
        // one request per season, each in a ticket of its own; the film asks for nothing
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, 2)
        compare(apiClient.outsideTickets, 0)
        verify(apiClient.nameTickets["season-2"] > 0)
        verify(apiClient.nameTickets["season-3"] > 0)
        verify(apiClient.nameTickets["season-2"] !== apiClient.nameTickets["season-3"])

        apiClient.answerNames("season-2", season2())
        compare(show.sub, "S2 · E4  The Night Market")      // as the approved design writes it
        compare(findChild(show, "cardSub").text, "S2 · E4  The Night Market")
        compare(show.timeLeft, "23 min left")               // the line below now says which episode
        compare(findChild(show, "cardTimeLeft").text, "23 min left")
        compare(show.spoken, "Title 4, Season 2, Episode 4, The Night Market, 23 min left")
        compare(show.title, "Title 4")                      // the series' own name stays on its line

        // the film is as it was
        var film = cardFor(row, "item-1")
        compare(film.sub, "2001 · Movie")
        compare(film.timeLeft, "46 min left")
        compare(film.spoken, "Title 1, 2001, Movie, 46 min left")

        // an episode with no name: its number alone
        var anime = cardFor(row, "item-6")
        compare(anime.sub, "2006 · Anime")
        apiClient.answerNames("season-3", [{ id: "ep-31", season: 3, episode: 1, absolute: 13, title: "" }])
        compare(anime.sub, "S3 · E1")
        compare(anime.timeLeft, "3 min left")
        compare(anime.spoken, "Title 6, Season 3, Episode 1, 3 min left")
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, 2)
        compare(standInFrame.toastText, "")
    }

    function test_an_episode_is_written_as_the_design_writes_it() {
        var page = makePage({}, libraryWithEpisodes())
        page.askForEpisodeNames()
        apiClient.answerNames("season-2", [
            { id: "plain", season: 2, episode: 4, absolute: 0, title: "The Night Market" },
            { id: "untitled", season: 12, episode: 104, absolute: 0, title: "" },
            { id: "special", season: 0, episode: 2, absolute: 0, title: "Behind the Scenes" },
            { id: "special-untitled", season: 0, episode: 3, absolute: 0, title: "" },
            { id: "running", season: 1, episode: 0, absolute: 25, title: "Finale" },
            { id: "numberless", season: 3, episode: 0, absolute: 0, title: "Recap" }])
        compare(page.episodeWords("plain", false), "S2 · E4  The Night Market")
        compare(page.episodeWords("plain", true), "Season 2, Episode 4, The Night Market")
        compare(page.episodeWords("untitled", false), "S12 · E104")
        compare(page.episodeWords("untitled", true), "Season 12, Episode 104")
        compare(page.episodeWords("special", false), "Special · E2  Behind the Scenes")
        compare(page.episodeWords("special", true), "Special, Episode 2, Behind the Scenes")
        compare(page.episodeWords("special-untitled", false), "Special · E3")
        // no number in its season, only a running number: that number alone, since it is not the season's
        compare(page.episodeWords("running", false), "E25  Finale")
        compare(page.episodeWords("running", true), "Episode 25, Finale")
        compare(page.episodeWords("numberless", false), "S3  Recap")
        compare(page.episodeWords("numberless", true), "Season 3, Recap")
        compare(page.episodeWords("unknown", false), "")
        compare(page.episodeWords("", false), "")
        // names for a season this keeper never asked about are another keeper's: not taken
        apiClient.episodeNamesReceived("season-9", [{ id: "stranger", season: 9, episode: 9, absolute: 0, title: "Elsewhere" }])
        compare(page.episodeWords("stranger", false), "")
    }

    function test_an_episode_is_asked_for_once_and_kept() {
        var items = libraryWithEpisodes()
        var page = makePage({}, items)
        var row = shelf(page, "shelf_continue")
        page.askForEpisodeNames()
        apiClient.answerNames("season-2", season2())
        apiClient.answerNames("season-3", [{ id: "ep-31", season: 3, episode: 1, absolute: 0, title: "Arrivals" }])
        compare(apiClient.nameFetches, 2)
        var second = apiClient.nameTickets["season-2"]

        page.refresh()                                      // the library arrives again, twice
        apiClient.answer(apiClient.fetchTicket)
        page.refresh()
        apiClient.answer(apiClient.fetchTicket)
        page.askForEpisodeNames()                           // what the keeper does when the turn of the event loop ends
        compare(apiClient.nameFetches, 2)                   // nothing is asked for again
        compare(cardFor(row, "item-4").sub, "S2 · E4  The Night Market")

        // playback moved on to the next episode of the same season: its name is here already
        stoppedIn(items[4], "ep-25", "season-2")
        libraryModel.setItems(items)
        page.askForEpisodeNames()
        compare(cardFor(row, "item-4").sub, "S2 · E5  Paper Boats")
        compare(apiClient.nameFetches, 2)

        // And on to a season nobody has asked about: one request, and the plain words until it
        // answers. The row tells its card the new episode and the new season one after the other;
        // the pair in between (the new episode in the old season) must not be asked for, which
        // would be a second request for season 2.
        stoppedIn(items[4], "ep-41", "season-4")
        libraryModel.setItems(items)
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, 3)
        compare(apiClient.nameTickets["season-2"], second)
        verify(apiClient.nameTickets["season-4"] > 0)
        compare(cardFor(row, "item-4").sub, "2004 · TV show")
        compare(cardFor(row, "item-4").timeLeft, "23 min left in this episode")
        apiClient.answerNames("season-4", [{ id: "ep-41", season: 4, episode: 1, absolute: 0, title: "Thaw" }])
        compare(cardFor(row, "item-4").sub, "S4 · E1  Thaw")
        compare(apiClient.outsideTickets, 0)
    }

    function test_a_season_that_gives_no_name_is_said_nowhere_and_asked_again_once_per_list() {
        var page = makePage({}, libraryWithEpisodes())
        var row = shelf(page, "shelf_continue")
        var show = cardFor(row, "item-4")
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, 2)
        apiClient.answer(apiClient.nameTickets["season-2"], "The server could not be reached.")     // one fails
        apiClient.answerNames("season-3", [{ id: "another", season: 3, episode: 9, absolute: 0, title: "Elsewhere" }])  // one does not hold the episode
        compare(show.sub, "2004 · TV show")                 // the cards keep the words they had
        compare(show.timeLeft, "23 min left in this episode")
        compare(cardFor(row, "item-6").sub, "2006 · Anime")
        compare(standInFrame.toastText, "")                 // and nobody is told
        verify(!child(page, "libraryNote").visible)
        compare(page.fetchError, "")

        page.wantEpisodeName("season-2", "ep-24")           // not again by themselves
        page.wantEpisodeName("season-3", "ep-31")
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, 2)
        page.refresh()                                      // with the next library list: each once more
        apiClient.answer(apiClient.fetchTicket)
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, 4)
        page.wantEpisodeName("season-2", "ep-24")           // and not twice while those are out
        page.wantEpisodeName("season-3", "ep-31")
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, 4)
        apiClient.answerNames("season-2", season2())
        compare(show.sub, "S2 · E4  The Night Market")
        apiClient.answerNames("season-3", [{ id: "another", season: 3, episode: 9, absolute: 0, title: "Elsewhere" }])
        page.wantEpisodeName("season-3", "ep-31")           // still not there: not asked in a loop
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, 4)

        page.refresh()                                      // another list: the one that is still missing, once
        apiClient.answer(apiClient.fetchTicket)
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, 5)
        apiClient.cancel(apiClient.nameTickets["season-3"]) // dropped by a sign-out: no harm
        compare(cardFor(row, "item-6").sub, "2006 · Anime")
        compare(apiClient.outsideTickets, 0)
    }

    function test_an_episode_with_no_name_yet_is_asked_about_again_with_the_next_list() {
        var page = makePage({}, libraryWithEpisodes())
        var anime = cardFor(shelf(page, "shelf_continue"), "item-6")
        page.askForEpisodeNames()
        apiClient.answerNames("season-2", season2())
        apiClient.answerNames("season-3", [{ id: "ep-31", season: 3, episode: 1, absolute: 0, title: "" }])
        compare(anime.sub, "S3 · E1")                       // the server has no name for it yet
        var asked = apiClient.nameFetches
        page.wantEpisodeName("season-3", "ep-31")
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, asked)               // not again for the same list
        page.refresh()
        apiClient.answer(apiClient.fetchTicket)
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, asked + 1)           // once with the next one: only the season with the nameless episode
        compare(anime.sub, "S3 · E1")                       // the number stays on the card meanwhile
        apiClient.answerNames("season-3", [{ id: "ep-31", season: 3, episode: 1, absolute: 0, title: "Arrivals" }])
        compare(anime.sub, "S3 · E1  Arrivals")
        page.refresh()
        apiClient.answer(apiClient.fetchTicket)
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, asked + 1)           // named now: never again
    }

    function test_an_episode_with_no_season_named_keeps_the_plain_words() {
        var items = libraryWithEpisodes()
        stoppedIn(items[4], "ep-24", "")                    // the server's season id can be empty
        var page = makePage({}, items)
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, 1)                   // the anime's season only
        verify(apiClient.nameTickets["season-3"] > 0)
        var show = cardFor(shelf(page, "shelf_continue"), "item-4")
        compare(show.sub, "2004 · TV show")
        compare(show.timeLeft, "23 min left in this episode")
    }

    function test_a_hidden_page_asks_for_no_episode() {
        var items = libraryWithEpisodes()
        var page = makePage({}, items)
        var stack = page.stackView
        page.askForEpisodeNames()
        apiClient.answerNames("season-2", season2())
        apiClient.answerNames("season-3", [{ id: "ep-31", season: 3, episode: 1, absolute: 0, title: "Arrivals" }])
        stack.push(detailsStandIn, { mediaId: "item-4", stackView: stack }, StackView.Immediate)
        verify(!page.visible)
        var asked = apiClient.nameFetches
        stoppedIn(items[4], "ep-51", "season-5")            // watched on, under the title's page
        libraryModel.setItems(items)
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, asked)               // hidden: nothing is asked
        page.wantEpisodeName("season-5", "ep-51")
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, asked)               // not even when told to
        stack.pop(StackView.Immediate)
        verify(page.visible)
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, asked + 1)           // shown again: the card asks
        verify(apiClient.nameTickets["season-5"] > 0)
        apiClient.answer(apiClient.fetchTicket)             // the list it asked for on being shown
        page.askForEpisodeNames()
        compare(apiClient.nameFetches, asked + 1)           // the season is on its way: not asked twice
        apiClient.answerNames("season-5", [{ id: "ep-51", season: 5, episode: 1, absolute: 0, title: "Spring" }])
        compare(cardFor(shelf(page, "shelf_continue"), "item-4").sub, "S5 · E1  Spring")
    }

    function test_long_words_on_a_card_are_cut_inside_it() {
        var items = libraryWithEpisodes()
        watched(items[4], 2750, 2760, "2026-11-20 21:00:00")       // ten seconds left in the episode
        stoppedIn(items[4], "ep-24", "season-2")
        var page = makePage({}, items)
        var show = cardFor(shelf(page, "shelf_continue"), "item-4")
        compare(show.timeLeft, "Less than a minute left in this episode")
        var band = findChild(show, "cardTimeLeft")
        verify(band.width <= show.cardW - 40, "the band's words run past the card")
        page.askForEpisodeNames()
        apiClient.answerNames("season-2", [{ id: "ep-24", season: 2, episode: 4, absolute: 0,
            title: "The One Where Everyone Finds Out What Happened at the Night Market and Nobody Is Surprised" }])
        var line = findChild(show, "cardSub")
        verify(line.truncated, "a long episode name is not cut")
        verify(line.width <= show.cardW)
        compare(line.lineCount, 1)
        verify(line.text.indexOf("S2 · E4  The One Where") === 0)   // the number comes first, so it survives the cut
        compare(show.timeLeft, "Less than a minute left")
    }

    // The card's words are about one episode, so its Play asks the server for that episode. Left
    // to choose, the server can pick another: it resumes only past half a minute and not in an
    // episode's last minutes.
    function test_play_on_a_card_plays_the_episode_the_card_is_about() {
        var page = makePage({}, libraryWithEpisodes())
        var row = shelf(page, "shelf_continue")
        var show = cardFor(row, "item-4")
        reveal(page, show)
        mouseMove(show, show.cardW / 2, show.cardH / 2)
        tryCompare(show, "hovered", true)
        var button = findChild(show, "cardPlay")
        tryCompare(button, "opacity", 1)
        mouseClick(button)
        compare(apiClient.plays, 1)
        compare(apiClient.playedId, "item-4")               // the series
        compare(apiClient.playedEpisode, "ep-24")           // and the episode the card names
        compare(apiClient.outsideTickets, 0)
        verify(show.busy)
        apiClient.answer(apiClient.playTicket)

        // Space on the card the keyboard is on: the same
        row.played(cardFor(row, "item-6"))
        compare(apiClient.playedId, "item-6")
        compare(apiClient.playedEpisode, "ep-31")
        apiClient.answer(apiClient.playTicket)

        // a film names no episode: the server is asked for the film, as before
        row.played(cardFor(row, "item-1"))
        compare(apiClient.playedId, "item-1")
        compare(apiClient.playedEpisode, "")
        apiClient.answer(apiClient.playTicket)
        compare(apiClient.plays, 3)
    }

    function test_resume_on_the_featured_series_plays_the_episode_it_counts_down() {
        var items = serverItems(8)
        items[0].type = "series"
        watched(items[0], 1380, 2760, "2026-11-20 21:00:00")
        stoppedIn(items[0], "ep-24", "season-2")
        var page = makePage({}, items)
        var play = child(page, "heroPlay")
        compare(play.text, "Resume")
        compare(play.detail, "23 min left")
        waitForRendering(page)
        mouseClick(play)
        compare(apiClient.playedId, "item-0")
        compare(apiClient.playedEpisode, "ep-24")
        apiClient.answer(apiClient.playTicket)
        // under half a minute in the button says Play and promises no episode: the server chooses
        watched(items[0], 20, 2760, "2026-11-20 21:00:00")
        stoppedIn(items[0], "ep-24", "season-2")
        libraryModel.setItems(items)
        compare(play.text, "Play")
        waitForRendering(page)
        mouseClick(play)
        compare(apiClient.playedId, "item-0")
        compare(apiClient.playedEpisode, "")
        apiClient.answer(apiClient.playTicket)
    }

    // ---- what a start tells the frame, for the player's title ----

    function test_play_on_a_film_leaves_its_note_with_the_frame() {
        var page = makePage()
        mouseClick(child(page, "heroPlay"))
        compare(apiClient.plays, 1)
        compare(standInFrame.notes.length, 1)
        var note = standInFrame.lastNote()
        var row = libraryModel.get(libraryModel.indexOfId("item-0"))
        compare(note.mediaId, "item-0")
        compare(note.title, "Title 0")
        compare(note.year, 2000)
        compare(note.kind, "movie")
        compare(note.art, row.backdrop)
        compare(note.episodeId, "")
        compare(note.line, "")
        compare(Object.keys(note.lines).length, 0)
        // a press while the start is out sends nothing and says nothing
        mouseClick(child(page, "heroPlay"))
        compare(standInFrame.notes.length, 1)
        apiClient.answer(apiClient.playTicket)
    }

    function test_play_on_a_card_that_names_an_episode_leaves_its_words() {
        var page = makePage({}, libraryWithEpisodes())
        page.askForEpisodeNames()
        apiClient.answerNames("season-2", season2())
        var row = shelf(page, "shelf_continue")
        row.played(cardFor(row, "item-4"))
        compare(apiClient.playedEpisode, "ep-24")
        var note = standInFrame.lastNote()
        compare(note.mediaId, "item-4")
        compare(note.title, "Title 4")
        compare(note.year, 2004)
        compare(note.kind, "series")
        compare(note.episodeId, "ep-24")
        compare(note.line, "S2 · E4 · The Night Market")   // as the player's top writes it
        compare(note.lines["ep-24"], "S2 · E4 · The Night Market")
        apiClient.answer(apiClient.playTicket)

        // an episode whose name is not known yet: its words are not made up
        row.played(cardFor(row, "item-6"))
        note = standInFrame.lastNote()
        compare(note.mediaId, "item-6")
        compare(note.kind, "anime")
        compare(note.episodeId, "ep-31")
        compare(note.line, "")
        compare(Object.keys(note.lines).length, 0)
        apiClient.answer(apiClient.playTicket)
    }

    function test_play_that_lets_the_server_choose_leaves_the_episode_it_stopped_in() {
        var items = serverItems(8)
        items[0].type = "series"
        watched(items[0], 20, 2760, "2026-11-20 21:00:00")
        stoppedIn(items[0], "ep-24", "season-2")
        var page = makePage({}, items)
        page.wantEpisodeName("season-2", "ep-24")
        page.askForEpisodeNames()
        apiClient.answerNames("season-2", season2())
        var play = child(page, "heroPlay")
        compare(play.text, "Play")
        mouseClick(play)
        compare(apiClient.playedEpisode, "")
        var note = standInFrame.lastNote()
        compare(note.episodeId, "")
        compare(note.line, "")
        compare(note.lines["ep-24"], "S2 · E4 · The Night Market")
        apiClient.answer(apiClient.playTicket)
    }

    function test_play_with_no_frame_leaves_no_note_and_warns_nothing() {
        libraryModel.setItems(library())
        var stack = createTemporaryObject(plainStackComponent, host)
        var page = stack.push(homeComponent, { stackView: stack, detailsPage: detailsStandIn }, StackView.Immediate)
        verify(page !== null)
        verify(page.frame === null)
        apiClient.answer(apiClient.fetchTicket)
        waitForRendering(page)
        mouseClick(child(page, "heroPlay"))
        compare(apiClient.plays, 1)
        compare(standInFrame.notes.length, 0)
        apiClient.answer(apiClient.playTicket)
    }

    // ---- what Home shows ----

    function test_home_shows_the_newest_title_and_a_row_per_kind() {
        var page = makePage()
        compare(page.objectName, "homeView")
        verify(page.seeThrough)
        compare(child(page, "heroTitle").text, "Title 0")
        compare(child(page, "heroMeta").text, "Movie  ·  2000  ·  2h 08m  ·  Drama, Mystery")
        compare(child(page, "heroOverview").text, "What title 0 is about.")
        compare(child(page, "heroPlay").text, "Play")
        compare(child(page, "heroMore").text, "More info")
        compare(page.backdropSource, standInPicture)

        compare(shelf(page, "shelf_continue").title, "Continue watching")
        compare(shelf(page, "shelf_continue").count, 3)
        compare(shelf(page, "shelf_recent").title, "Recently added")
        compare(shelf(page, "shelf_recent").count, 24)
        compare(shelf(page, "shelf_movies").title, "Movies")
        compare(shelf(page, "shelf_movies").detail, "17 titles")
        compare(shelf(page, "shelf_series").title, "TV Shows")   // as the sidebar entry it leads to
        compare(shelf(page, "shelf_series").detail, "4 titles")
        compare(shelf(page, "shelf_anime").title, "Anime")
        compare(shelf(page, "shelf_anime").detail, "3 titles")
        verify(!child(page, "libraryNote").visible)

        // a poster says what it is and when it came out
        var first = cardFor(shelf(page, "shelf_recent"), "item-0")
        verify(first !== null)
        compare(first.title, "Title 0")
        compare(first.caption, "2000 · Movie")
        compare(cardFor(shelf(page, "shelf_recent"), "item-4").caption, "2004 · TV show")
        // in a row of one kind the row's title has said it already: the year is enough
        compare(cardFor(shelf(page, "shelf_movies"), "item-0").caption, "2000")
        compare(cardFor(shelf(page, "shelf_series"), "item-4").caption, "2004")

        // a part-watched title carries a bar on its poster, wherever the poster is shown
        var started = cardFor(shelf(page, "shelf_recent"), "item-1")
        fuzzyCompare(started.progress, 4920 / 7680, 0.001)
        verify(findChild(started, "cardProgress").visible)
        verify(!findChild(first, "cardProgress").visible)
    }

    function test_a_title_with_no_year_or_an_unknown_kind_shows_no_made_up_words() {
        var items = serverItems(3)
        items[0].year = 0; items[0].type = "special"; items[0].runtime_seconds = 0; items[0].genres = []; items[0].description = ""
        var page = makePage({}, items)
        verify(!child(page, "heroMeta").visible)
        verify(!child(page, "heroOverview").visible)
        compare(cardFor(shelf(page, "shelf_recent"), "item-0").caption, "")
    }

    function test_continue_watching_says_how_much_is_left() {
        var page = makePage()
        var row = shelf(page, "shelf_continue")
        // most recently played first
        compare(row.list.itemAtIndex(0).mediaId, "item-4")
        var film = cardFor(row, "item-1")
        compare(film.timeLeft, "46 min left")
        compare(film.sub, "2001 · Movie")
        fuzzyCompare(film.progress, 4920 / 7680, 0.001)
        var show = cardFor(row, "item-4")
        compare(show.timeLeft, "23 min left in this episode")   // the server reports the episode it stopped in
        compare(show.sub, "2004 · TV show")
        compare(cardFor(row, "item-6").timeLeft, "3 min left in this episode")
        compare(page.cardLeftWords("series", 0, 0, 0.5, 0), "")  // nothing known: nothing said
        compare(findChild(film, "cardTimeLeft").text, "46 min left")

        compare(page.leftWords(0), "")
        compare(page.leftWords(20), "Less than a minute left")
        compare(page.leftWords(5460), "1h 31m left")
        compare(page.leftWords(3600), "1h 00m left")
        // with no resume point from the server, the running time and the fraction watched
        compare(page.secondsLeft(0, 0, 0.5, 7200), 3600)
        compare(page.secondsLeft(0, 0, 0.5, 0), 0)          // a series with neither: nothing is claimed
        compare(page.leftWords(page.secondsLeft(0, 0, 0.5, 0)), "")
    }

    function test_the_featured_title_offers_resume_when_it_is_part_watched() {
        var items = serverItems(5)
        watched(items[0], 4920, 7680, "2026-11-20 20:00:00")
        var page = makePage({}, items)
        var play = child(page, "heroPlay")
        compare(play.text, "Resume")
        compare(play.detail, "46 min left")
        // under half a minute in, the server starts from the beginning, and the button says Play
        watched(items[0], 20, 7680, "2026-11-20 20:00:00")
        libraryModel.setItems(items)
        compare(play.text, "Play")
        compare(play.detail, "")
    }

    // ---- buttons answer ----

    function test_play_shows_busy_and_sends_one_request() {
        var page = makePage()
        var play = child(page, "heroPlay")
        verify(!play.busy)
        mouseClick(play)
        compare(apiClient.plays, 1)
        compare(apiClient.playedId, "item-0")
        verify(apiClient.playTicket !== 0)
        verify(play.busy)
        mouseClick(play)                                    // a second press sends nothing
        page.play("item-3")                                 // nor does another title meanwhile
        compare(apiClient.plays, 1)
        apiClient.answer(apiClient.playTicket)
        verify(!play.busy)
        compare(page.playingId, "")
        mouseClick(play)                                    // and it works again
        compare(apiClient.plays, 2)
        apiClient.answer(apiClient.playTicket, "No stream.")   // a failed start frees the button too
        verify(!play.busy)
        compare(apiClient.outsideTickets, 0)
    }

    function test_a_card_opens_its_title_and_its_play_button_plays() {
        var page = makePage()
        var stack = page.stackView
        var card = cardFor(shelf(page, "shelf_recent"), "item-2")
        verify(card !== null)
        reveal(page, card)
        mouseClick(card, card.posterW / 2, card.posterH + 20)       // on the name under the poster
        tryCompare(stack, "depth", 2)
        compare(stack.currentItem.objectName, "detailsView")
        compare(stack.currentItem.mediaId, "item-2")
        verify(stack.currentItem.stackView === stack)
        compare(apiClient.plays, 0)
        stack.pop(StackView.Immediate)

        // the round button is made when the pointer comes onto the card; a click on it plays and opens nothing
        verify(findChild(card, "cardPlay") === null)        // a card at rest carries no button
        mouseMove(card, card.posterW / 2, card.posterH / 2)
        tryCompare(card, "hovered", true)
        var button = findChild(card, "cardPlay")
        tryCompare(button, "opacity", 1)
        mouseClick(button)
        compare(apiClient.plays, 1)
        compare(apiClient.playedId, "item-2")
        compare(stack.depth, 1)
        verify(card.busy)
        mouseClick(button)                                  // on the spinner while it starts: nothing more
        compare(apiClient.plays, 1)
        compare(stack.depth, 1)
        apiClient.answer(apiClient.playTicket)
        verify(!card.busy)

        mouseMove(testWindow.contentItem, 4, 4)             // the pointer leaves: the button fades and is gone
        tryCompare(card, "hovered", false)
        tryVerify(function() { return findChild(card, "cardPlay") === null })

        // Continue watching: the same two targets
        var still = cardFor(shelf(page, "shelf_continue"), "item-1")
        reveal(page, still)
        mouseMove(still, still.cardW / 2, still.cardH / 2)
        tryCompare(still, "hovered", true)
        var resume = findChild(still, "cardPlay")
        tryCompare(resume, "opacity", 1)
        mouseClick(resume)
        compare(apiClient.playedId, "item-1")
        compare(stack.depth, 1)
        apiClient.answer(apiClient.playTicket)
        mouseClick(still, still.cardW / 2, still.cardH + 20)
        tryCompare(stack, "depth", 2)
        compare(stack.currentItem.mediaId, "item-1")
        // More info opens the featured title
        stack.pop(StackView.Immediate)
        child(page, "libraryScroller").contentY = 0
        waitForRendering(page)
        mouseClick(child(page, "heroMore"))
        tryCompare(stack, "depth", 2)
        compare(stack.currentItem.mediaId, "item-0")
    }

    function test_the_keyboard_walks_a_row_and_opens_a_card() {
        var page = makePage()
        var row = shelf(page, "shelf_recent")
        var scroller = child(page, "libraryScroller")
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        compare(row.list.currentIndex, -1)
        compare(scroller.contentY, 0)
        // Tab from the featured title: More info, Continue watching, then this row's link and the row
        child(page, "heroPlay").forceActiveFocus()
        tryCompare(child(page, "heroPlay"), "activeFocus", true)
        keyClick(Qt.Key_Tab)
        verify(child(page, "heroMore").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(shelf(page, "shelf_continue").list.activeFocus)
        keyClick(Qt.Key_Tab)
        verify(findChild(row, "sectionLink").activeFocus)   // "See all" can be reached and pressed
        keyClick(Qt.Key_Tab)
        tryCompare(row.list, "activeFocus", true)
        // the row was below the window: the page has brought it in
        var top = row.mapToItem(scroller.contentItem, 0, 0).y
        verify(scroller.contentY > 0)
        verify(top + row.height <= scroller.contentY + scroller.height + 1, "the row the keyboard is on is out of sight")
        compare(row.list.currentIndex, 0)
        verify(row.list.itemAtIndex(0).focused)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Right)
        compare(row.list.currentIndex, 2)
        verify(row.list.itemAtIndex(2).focused)
        verify(!row.list.itemAtIndex(0).focused)
        keyClick(Qt.Key_Tab)                                // on to the next row's "See all": it is brought in too
        var moviesRow = shelf(page, "shelf_movies")
        var link = findChild(moviesRow, "sectionLink")
        verify(link.activeFocus)
        var linkTop = link.mapToItem(scroller.contentItem, 0, 0).y
        verify(linkTop >= scroller.contentY && linkTop + link.height <= scroller.contentY + scroller.height, "the link the keyboard is on is out of sight")
        keyClick(Qt.Key_Backtab)
        tryCompare(row.list, "activeFocus", true)
        keyClick(Qt.Key_Space)                              // Space plays the card the keyboard is on
        compare(apiClient.playedId, "item-2")
        compare(page.stackView.depth, 1)
        apiClient.answer(apiClient.playTicket)
        keyClick(Qt.Key_Backtab); keyClick(Qt.Key_Backtab); keyClick(Qt.Key_Backtab)   // back up to More info
        verify(child(page, "heroMore").activeFocus)
        compare(scroller.contentY, 0)                       // the top of the page is back with it
        row.list.forceActiveFocus()
        keyClick(Qt.Key_Return)                             // Return opens the card
        tryCompare(page.stackView, "depth", 2)
        compare(page.stackView.currentItem.mediaId, "item-2")
    }

    // A press on a card is the card's own, but a drag that starts on one still moves the row,
    // and opens nothing.
    function test_a_row_can_be_dragged_by_a_card_and_the_drag_opens_nothing() {
        var page = makePage()
        var stack = page.stackView
        var row = shelf(page, "shelf_recent")
        reveal(page, row)
        verify(row.overflows)
        var card = cardFor(row, "item-2")
        verify(card !== null)
        var start = row.list.contentX
        var x = card.posterW / 2, y = card.posterH / 2
        // sent to the row, which stays put, at the place the card is: the card moves with the drag
        var at = card.mapToItem(row.list, x, y)
        mousePress(row.list, at.x, at.y)
        for (var moved = 10; moved <= 160; moved += 10) {
            mouseMove(row.list, at.x - moved, at.y, 8)
        }
        mouseRelease(row.list, at.x - 160, at.y)
        tryVerify(function() { return row.list.contentX > start + 40 })
        wait(50)
        compare(stack.depth, 1)                             // the drag opened no title
        compare(apiClient.plays, 0)
    }

    function test_a_rows_arrows_show_what_does_not_fit() {
        var page = makePage()
        var row = shelf(page, "shelf_recent")
        reveal(page, row)
        verify(row.overflows)
        var back = findChild(row, "shelfBack"), on = findChild(row, "shelfOn")
        verify(findChild(row, "shelfArrows").visible)
        verify(!back.enabled)                               // at its start
        verify(on.enabled)
        var start = row.list.contentX
        mouseClick(on)
        tryVerify(function() { return row.list.contentX > start + row.cardWidth })
        tryVerify(function() { return back.enabled })
        tryVerify(function() { return Math.round(row.list.contentX - start) % Math.round(row.cardWidth + 16) === 0 })   // by whole cards
        mouseClick(back)
        tryCompare(row.list, "contentX", start)
        row.list.contentX = row.list.originX + row.list.contentWidth + row.list.rightMargin - row.list.width
        verify(!on.enabled)                                 // at its end
        verify(!shelf(page, "shelf_continue").overflows)    // three cards fit: no arrows
        verify(!findChild(shelf(page, "shelf_continue"), "shelfArrows").visible)
    }

    function test_see_all_opens_every_title_and_a_row_leads_to_its_section() {
        var page = makePage()
        var stack = page.stackView
        reveal(page, shelf(page, "shelf_recent"))
        mouseClick(findChild(shelf(page, "shelf_recent"), "sectionLink"))
        tryCompare(stack, "depth", 2)
        var all = stack.currentItem
        compare(all.objectName, "homeView")
        verify(all.everything)
        compare(all.pageTitle, "Recently added")
        compare(all.gridCount, 24)
        compare(apiClient.libraryFetches, 1)                // it opens over a Home just filled and does not ask again
        compare(child(all, "gridHeader").title, "24 titles")
        stack.pop(StackView.Immediate)
        apiClient.answer(apiClient.fetchTicket)             // Home, shown again, asked

        reveal(page, shelf(page, "shelf_movies"))
        mouseClick(findChild(shelf(page, "shelf_movies"), "sectionLink"))
        compare(standInFrame.section, "movies")
        reveal(page, shelf(page, "shelf_series"))
        mouseClick(findChild(shelf(page, "shelf_series"), "sectionLink"))
        compare(standInFrame.section, "series")
        reveal(page, shelf(page, "shelf_anime"))
        mouseClick(findChild(shelf(page, "shelf_anime"), "sectionLink"))
        compare(standInFrame.section, "anime")
    }

    // ---- Movies, TV Shows, Anime and search ----

    function test_a_section_is_a_grid_of_its_kind_data() {
        return [
            { tag: "movies", section: "movies", count: 17, header: "17 titles" },
            { tag: "series", section: "series", count: 4, header: "4 titles" },
            { tag: "anime", section: "anime", count: 3, header: "3 titles" }
        ]
    }
    function test_a_section_is_a_grid_of_its_kind(data) {
        var page = makePage({ sectionFilter: data.section })
        verify(page.gridMode)
        compare(page.backdropSource, "")                    // no featured picture on a section
        compare(page.toolbarTint, 0.50)
        var grid = child(page, "libraryGrid")
        compare(grid.count, data.count)
        compare(child(page, "gridHeader").title, data.header)
        compare(child(page, "gridHeader").detail, "Recently added first")
        verify(findChild(page, "libraryScroller") === null) // Home's rows are not built on a section page
        grid.forceLayout()
        var card = grid.itemAtIndex(0)
        verify(card !== null)
        compare(card.kindLabel, "")                         // every card here is the same kind; the year is enough
        // a part-watched title carries its bar in the grid too (the first of each kind here is part-watched)
        var bars = 0
        for (var i = 0; i < grid.count; ++i) {
            var one = grid.itemAtIndex(i)
            if (one && one.progress > 0) { bars += 1; verify(findChild(one, "cardProgress").visible) }
        }
        compare(bars, 1)
        mouseClick(card, card.posterW / 2, card.posterH + 20)
        tryCompare(page.stackView, "depth", 2)
        compare(page.stackView.currentItem.mediaId, card.mediaId)
    }

    function test_a_section_with_nothing_in_it_says_so() {
        var items = serverItems(4)                          // four films, nothing else
        var page = makePage({ sectionFilter: "series" }, items)
        var note = child(page, "libraryNote")
        verify(note.visible)
        compare(child(page, "libraryNoteTitle").text, "No TV shows yet")
        compare(child(page, "libraryNoteText").text, "They show up here once your library has some.")
        verify(!child(page, "libraryNoteButton").visible)
    }

    function test_a_search_shows_its_matches_and_says_when_there_are_none() {
        var page = makePage()
        verify(!page.searchActive)
        page.setSearchQuery("title 1")                      // Title 1 and Title 10 to 19
        verify(page.searchActive)
        verify(page.gridMode)
        compare(page.backdropSource, "")
        var grid = child(page, "libraryGrid")
        compare(grid.count, 11)
        compare(child(page, "gridHeader").title, "Results for “title 1”")
        compare(child(page, "gridHeader").detail, "11 matches")
        grid.forceLayout()
        verify(grid.itemAtIndex(0).kindLabel !== "")        // a search runs across kinds, so a card says what it is
        verify(!child(page, "libraryScroller").visible)

        page.setSearchQuery("title 11")
        compare(child(page, "gridHeader").detail, "1 match")
        page.setSearchQuery("no such thing")
        verify(child(page, "libraryNote").visible)
        compare(child(page, "libraryNoteTitle").text, "No matches")
        compare(child(page, "libraryNoteText").text, "Nothing in your library has that in its title or description.")

        var rows = child(page, "libraryScroller")
        page.setSearchQuery("")                             // and Home is as it was, the same rows
        verify(child(page, "libraryScroller") === rows)
        verify(rows.visible)
        verify(!child(page, "libraryNote").visible)
        tryVerify(function() { return findChild(page, "libraryGrid") === null })   // the grid of matches is gone, not kept hidden

        // A long search is cut in its header and leaves room for the count beside it. The header
        // shows over the grid, so the search must still match something: a long run of spaces
        // inside the phrase keeps "title" matching while the words shown are long.
        page.setSearchQuery("title 1")
        var header = child(page, "gridHeader")
        var name = findChild(header, "sectionTitle")
        verify(!name.truncated)
        libraryModel.setItems(serverItems(3).map(function(item, index) {
            item.title = "A title with a very long name, long enough to run past the edge of any window that could show it, number " + index
            return item
        }))
        page.setSearchQuery("A title with a very long name, long enough to run past the edge of any window that could show it, number")
        compare(child(page, "libraryGrid").count, 3)
        header = child(page, "gridHeader")
        name = findChild(header, "sectionTitle")
        verify(name.truncated, "the long search is not cut")
        verify(name.x + name.width <= header.width * 0.62 + 1)
        page.setSearchQuery("")
    }

    // ---- nothing to show ----

    function test_the_first_load_shows_that_it_is_loading_then_the_library() {
        libraryModel.setItems([])
        var stack = createTemporaryObject(stackComponent, host)
        var page = stack.push(homeComponent, { stackView: stack, detailsPage: detailsStandIn }, StackView.Immediate)
        verify(page.loading)
        compare(child(page, "libraryNoteTitle").text, "Loading your library")
        verify(!child(page, "libraryNoteButton").visible)
        page.refresh()                                      // already asked: nothing more is sent
        compare(apiClient.libraryFetches, 1)
        libraryModel.setItems(library())
        apiClient.answer(apiClient.fetchTicket)
        verify(!page.loading)
        verify(!child(page, "libraryNote").visible)
        compare(child(page, "heroTitle").text, "Title 0")
    }

    function test_an_empty_library_offers_a_scan_with_a_busy_button() {
        var page = makePage({}, [])
        compare(child(page, "libraryNoteTitle").text, "Welcome to Elixir")
        compare(child(page, "libraryNoteText").text, "Scan your library folders, or use Find & Add to get something to watch.")
        var button = child(page, "libraryNoteButton")
        compare(button.text, "Scan library")
        mouseClick(button)
        compare(apiClient.scans, 1)
        verify(button.busy)
        compare(button.text, "Scanning")
        mouseClick(button)
        compare(apiClient.scans, 1)                         // one scan at a time: the busy button takes no press
        page.scan()
        compare(apiClient.scans, 1)                         // and the page itself refuses a second one
        apiClient.answer(apiClient.scanTicket, "The library folder is not reachable.")
        verify(!button.busy)
        verify(child(page, "libraryScanError").visible)     // and the button is back, to try again
        compare(button.text, "Scan library")

        // A scan that runs to its end. As the real client does it: scanCompleted first, the
        // ticket's own answer a turn of the event loop later.
        waitForRendering(page)                              // the error line has just come: let the note settle
        mouseClick(button)
        verify(!child(page, "libraryScanError").visible)
        var fetches = apiClient.libraryFetches
        apiClient.scanCompleted()                           // the scan is done: the page asks for the library
        apiClient.answerLater(apiClient.scanTicket)
        compare(apiClient.libraryFetches, fetches + 1)
        verify(button.busy)
        // the page keeps its note and its button while the list is on its way: no "Loading" in between
        verify(!page.loading)
        verify(button.visible)
        compare(child(page, "libraryNoteTitle").text, "Welcome to Elixir")
        tryCompare(button, "busy", false)
        verify(!child(page, "libraryScanEmpty").visible)    // not said before the list has come
        apiClient.answer(apiClient.fetchTicket)             // and the library is still empty
        verify(child(page, "libraryScanEmpty").visible)
        compare(child(page, "libraryScanEmpty").text, "The scan finished and found nothing. Check the folders the server is set to look in.")
        page.refresh()                                      // a later refresh: the note and the line stay as they are
        verify(button.visible)
        verify(child(page, "libraryScanEmpty").visible)
        compare(child(page, "libraryNoteTitle").text, "Welcome to Elixir")
        apiClient.answer(apiClient.fetchTicket)
        verify(child(page, "libraryScanEmpty").visible)

        // The note has just changed what it shows. Its parts are put in their places with the next
        // frame, as for anyone at the screen; a click sent before that frame can miss the button.
        waitForRendering(page)
        mouseClick(button)                                  // a scan that finds something
        verify(!child(page, "libraryScanEmpty").visible)
        apiClient.scanCompleted()
        apiClient.answer(apiClient.scanTicket)
        libraryModel.setItems(library())
        apiClient.answer(apiClient.fetchTicket)
        verify(!child(page, "libraryNote").visible)
    }

    function test_a_failed_first_load_says_why_and_offers_to_try_again() {
        libraryModel.setItems([])
        var stack = createTemporaryObject(stackComponent, host)
        var page = stack.push(homeComponent, { stackView: stack, detailsPage: detailsStandIn }, StackView.Immediate)
        apiClient.answer(apiClient.fetchTicket, "The server could not be reached.")
        compare(child(page, "libraryNoteTitle").text, "Could not load your library")
        compare(child(page, "libraryNoteText").text, "The server could not be reached.")
        var button = child(page, "libraryNoteButton")
        compare(button.text, "Try again")
        waitForRendering(page)
        mouseClick(button)
        compare(apiClient.libraryFetches, 2)
        // It is asking again, and the button that was pressed says so. The note stays where it
        // is: "Loading your library" is only for a page that has had no answer yet.
        verify(!page.loading)
        verify(button.visible)
        verify(button.busy)
        compare(child(page, "libraryNoteTitle").text, "Could not load your library")
        waitForRendering(page)
        mouseClick(button)                                  // busy: a second press sends nothing
        compare(apiClient.libraryFetches, 2)
        apiClient.answer(apiClient.fetchTicket, "The server said no.")      // it fails again: the reason is the new one
        verify(!button.busy)
        compare(child(page, "libraryNoteText").text, "The server said no.")
        waitForRendering(page)
        mouseClick(button)
        compare(apiClient.libraryFetches, 3)
        verify(button.busy)
        libraryModel.setItems(library())
        apiClient.answer(apiClient.fetchTicket)
        verify(!child(page, "libraryNote").visible)
        compare(standInFrame.toastText, "")
    }

    function test_a_failed_refresh_leaves_the_rows_and_says_so_quietly() {
        var page = makePage()
        page.refresh()
        apiClient.answer(apiClient.fetchTicket, "The server could not be reached.")
        verify(!child(page, "libraryNote").visible)         // the rows on screen are still good
        compare(shelf(page, "shelf_recent").count, 24)
        compare(standInFrame.toastText, "Could not refresh your library")
        compare(standInFrame.toastDetail, "The server could not be reached.")
    }

    function test_another_pages_failure_is_not_this_pages() {
        var page = makePage()
        page.refresh()                                      // this page has a request out
        var mine = apiClient.fetchTicket
        apiClient.answer(mine + 50, "Some other request failed.")
        compare(page.fetchError, "")
        compare(standInFrame.toastText, "")
        compare(page.fetchTicket, mine)                     // and is still waiting for its own answer
        apiClient.answer(mine, "This page's own request failed.")
        compare(standInFrame.toastDetail, "This page's own request failed.")
    }

    // ---- still, and quiet ----

    function test_a_refetch_keeps_the_cards_and_their_place() {
        var page = makePage()
        var row = shelf(page, "shelf_recent")
        row.list.contentX = row.list.contentX + 400
        row.list.forceLayout()
        var placed = row.list.contentX
        var scroller = child(page, "libraryScroller")
        scroller.contentY = 180
        var kept = cardFor(row, "item-5")
        verify(kept !== null)
        kept.objectName = "marked"

        var again = library()
        again[5].title = "Renamed"
        libraryModel.setItems(again)                        // the same library, one title renamed
        row.list.forceLayout()
        verify(cardFor(row, "item-5") === kept, "the card was made again")
        compare(kept.title, "Renamed")
        compare(row.list.contentX, placed)
        compare(scroller.contentY, 180)

        again.shift()                                       // the newest title is gone: the row does not jump back
        libraryModel.setItems(again)
        row.list.forceLayout()
        verify(cardFor(row, "item-5") === kept)
        verify(Math.abs(row.list.contentX - placed) <= kept.posterW + 16 + 1, "the row was sent back to its start")
        verify(row.list.contentX > 0)
        compare(child(page, "heroTitle").text, "Title 1")   // the featured title follows the library
    }

    function test_a_hidden_page_does_nothing() {
        var page = makePage()
        var stack = page.stackView
        stack.push(detailsStandIn, { mediaId: "item-0", stackView: stack }, StackView.Immediate)
        verify(!page.visible)
        var fetches = apiClient.libraryFetches
        apiClient.scanCompleted()                           // someone else's scan finished
        libraryModel.searchQuery = "title 2"                // and a search was typed somewhere else
        compare(apiClient.libraryFetches, fetches)
        verify(!page.searchActive)                          // it follows neither while it is hidden
        verify(findChild(page, "libraryGrid") === null)
        libraryModel.searchQuery = ""
        stack.pop(StackView.Immediate)
        verify(page.visible)
        compare(apiClient.libraryFetches, fetches + 1)      // shown again: it asks, so what it says is not old
        apiClient.scanCompleted()                           // while that is on its way: once more when it is in
        compare(apiClient.libraryFetches, fetches + 1)
        apiClient.answer(apiClient.fetchTicket)
        compare(apiClient.libraryFetches, fetches + 2)
        apiClient.answer(apiClient.fetchTicket)
        compare(apiClient.libraryFetches, fetches + 2)
        compare(apiClient.outsideTickets, 0)
    }

    // With nobody signed in the page asks for nothing: made, refreshed, or shown again. It takes
    // no ticket for it either, so nothing is waited for. Signed in, it asks the next time it is
    // shown.
    function test_with_nobody_signed_in_the_page_asks_for_nothing() {
        libraryModel.setItems(library())
        apiClient.authToken = ""
        var stack = createTemporaryObject(stackComponent, host)
        var tickets = apiClient.lastTicket
        var page = stack.push(homeComponent, { stackView: stack, detailsPage: detailsStandIn }, StackView.Immediate)
        verify(page !== null)
        compare(apiClient.libraryFetches, 0, "the library was asked for with nobody signed in")
        compare(page.fetchTicket, 0)
        compare(apiClient.lastTicket, tickets)              // no ticket was taken
        page.refresh()
        compare(apiClient.libraryFetches, 0)
        compare(page.fetchTicket, 0)
        compare(apiClient.lastTicket, tickets)
        verify(!page.loading)

        stack.push(detailsStandIn, { mediaId: "item-0", stackView: stack }, StackView.Immediate)
        verify(!page.visible)
        stack.pop(StackView.Immediate)
        verify(page.visible)
        compare(apiClient.libraryFetches, 0)                // shown again, still nobody signed in

        apiClient.authToken = "token"
        compare(apiClient.libraryFetches, 0)                // a sign-in alone asks nothing of a page in sight
        stack.push(detailsStandIn, { mediaId: "item-0", stackView: stack }, StackView.Immediate)
        stack.pop(StackView.Immediate)
        compare(apiClient.libraryFetches, 1)                // shown signed in: it asks, inside its ticket
        verify(page.fetchTicket !== 0)
        compare(apiClient.fetchTicket, page.fetchTicket)
        compare(apiClient.outsideTickets, 0)
        apiClient.answer(page.fetchTicket)
    }

    // Signed out while it is out of sight: shown again, it asks nothing, and asks once it is
    // shown signed in.
    function test_signed_out_behind_a_title_the_page_asks_when_next_shown_signed_in() {
        var page = makePage()
        var stack = page.stackView
        stack.push(detailsStandIn, { mediaId: "item-0", stackView: stack }, StackView.Immediate)
        var fetches = apiClient.libraryFetches
        apiClient.authToken = ""
        stack.pop(StackView.Immediate)
        verify(page.visible)
        compare(apiClient.libraryFetches, fetches, "the library was asked for with nobody signed in")
        compare(page.fetchTicket, 0)
        apiClient.authToken = "token"
        stack.push(detailsStandIn, { mediaId: "item-0", stackView: stack }, StackView.Immediate)
        stack.pop(StackView.Immediate)
        compare(apiClient.libraryFetches, fetches + 1)
        verify(page.fetchTicket !== 0)
        apiClient.answer(page.fetchTicket)
    }

    function test_a_request_that_never_answers_does_not_hold_the_page() {
        libraryModel.setItems([])
        var stack = createTemporaryObject(stackComponent, host)
        var page = stack.push(homeComponent, { stackView: stack, detailsPage: detailsStandIn, fetchPatience: 60, playPatience: 60 }, StackView.Immediate)
        verify(page.loading)
        var stale = apiClient.fetchTicket
        tryCompare(page, "loading", false)                  // no answer came: it stops waiting
        compare(child(page, "libraryNoteTitle").text, "Could not load your library")
        compare(child(page, "libraryNoteText").text, "The server is taking too long to answer.")
        page.fetchPatience = 20000                          // the next one is answered in good time
        waitForRendering(page)
        mouseClick(child(page, "libraryNoteButton"))        // and can be asked again
        compare(apiClient.libraryFetches, 2)
        libraryModel.setItems(library())
        apiClient.answer(stale)                             // the old answer, late: not this page's any more
        verify(page.fetchTicket !== 0)
        apiClient.answer(apiClient.fetchTicket)
        verify(!child(page, "libraryNote").visible)

        var play = child(page, "heroPlay")
        waitForRendering(page)                              // the rows have just come: let the page lay itself out
        mouseClick(play)
        verify(play.busy)
        tryCompare(play, "busy", false)                     // a start that got no answer frees the button
        mouseClick(play)
        compare(apiClient.plays, 2)
        apiClient.cancel(apiClient.playTicket)              // dropped by a sign-out: freed as well
        verify(!play.busy)
    }

    function test_a_refresh_that_never_answers_says_so_and_what_was_asked_meanwhile_is_still_asked() {
        var page = makePage()
        page.fetchPatience = 60
        var fetches = apiClient.libraryFetches
        page.refresh()
        page.refresh()                                      // asked again while the first is out (a scan finished, say)
        compare(apiClient.libraryFetches, fetches + 1)
        tryCompare(standInFrame, "toastText", "Could not refresh your library")
        compare(standInFrame.toastDetail, "The server is taking too long to answer.")
        compare(apiClient.libraryFetches, fetches + 2)      // the one that was queued went out
        page.fetchPatience = 20000
        verify(!child(page, "libraryNote").visible)         // the rows are still there
        apiClient.answer(apiClient.fetchTicket)
    }

    function test_a_failed_load_is_not_hidden_behind_a_search_and_goes_when_a_list_arrives() {
        libraryModel.setItems([])
        libraryModel.searchQuery = "tide"                   // typed before anything arrived
        var stack = createTemporaryObject(stackComponent, host)
        var page = stack.push(homeComponent, { stackView: stack, detailsPage: detailsStandIn }, StackView.Immediate)
        apiClient.answer(apiClient.fetchTicket, "The server could not be reached.")
        compare(child(page, "libraryNoteTitle").text, "Could not load your library")
        libraryModel.searchQuery = ""
        compare(child(page, "libraryNoteTitle").text, "Could not load your library")
        libraryModel.setItems(library())                    // another page's fetch got through
        compare(page.fetchError, "")
        verify(!child(page, "libraryNote").visible)
        libraryModel.setItems([])                           // and later the library really is empty: no old error
        compare(child(page, "libraryNoteTitle").text, "Welcome to Elixir")
    }

    function test_a_cancelled_fetch_is_not_a_failure() {
        var page = makePage()
        page.refresh()
        apiClient.cancel(apiClient.fetchTicket)             // signed out or the server changed meanwhile
        compare(page.fetchError, "")
        compare(page.fetchTicket, 0)
        compare(standInFrame.toastText, "")
    }

    function test_only_the_cards_near_the_window_are_made() {
        var items = []
        for (var i = 0; i < 200; ++i) {
            items.push({ id: "film-" + i, type: "movie", title: "Film " + i, year: 2000, updated_at: "2026-11-20 10:00:00",
                         runtime_seconds: 6000, poster_url: standInPicture, backdrop_url: standInPicture })
        }
        var page = makePage({ sectionFilter: "movies" }, items)
        var grid = child(page, "libraryGrid")
        compare(grid.count, 200)
        // the server lists 200 at most, so a count here would be of the list, not of the library
        compare(child(page, "gridHeader").title, "200 titles")
        compare(child(page, "gridHeader").detail, "Among the 200 most recent of your library")
        grid.forceLayout()
        var made = cardsMade(grid)
        verify(made > 0 && made < 80, made + " cards were made for a window that shows about thirty")

        var home = makePage({}, items)
        var row = shelf(home, "shelf_movies")
        compare(row.count, 200)
        compare(row.detail, "")

        // 200 of mixed kinds: a section counts its own cards and says the list is cut short;
        // "See all" says it is the 200 most recent
        for (var k = 0; k < 80; ++k) items[k].type = "series"
        var shows = makePage({ sectionFilter: "series" }, items)
        compare(child(shows, "gridHeader").title, "80 titles")
        compare(child(shows, "gridHeader").detail, "Among the 200 most recent of your library")
        var all = makePage({ everything: true }, items)
        compare(child(all, "gridHeader").title, "The 200 most recent")
        compare(child(all, "gridHeader").detail, "The server lists no more than 200 at a time")
        items.pop()                                         // 199: the list is whole, and is counted
        libraryModel.setItems(items)
        compare(child(all, "gridHeader").title, "199 titles")
        compare(child(all, "gridHeader").detail, "Recently added first")
        var inRow = cardsMade(row.list)
        verify(inRow > 0 && inRow < 30, inRow + " cards were made in a row that shows seven")
    }

    // ---- in the frame ----

    function frameWithHome(items) {
        libraryModel.setItems(items === undefined ? library() : items)
        var pages = {
            "connect": detailsStandIn, "setup": detailsStandIn, "library": homeComponent, "live": detailsStandIn,
            "find_media": detailsStandIn, "acquisition": detailsStandIn, "extensions": detailsStandIn,
            "settings": settingsStandIn, "player": detailsStandIn
        }
        var frame = createTemporaryObject(frameComponent, host, { pageSources: pages })
        verify(frame !== null)
        // past the first-run check, as the check itself hands over: to the page the stack names
        var stack = frame.navigationStack
        verify(stack.libraryPage === homeComponent)
        stack.replace(stack.libraryPage, { stackView: stack, sectionFilter: "all", detailsPage: detailsStandIn }, StackView.Immediate)
        compare(frame.topName, "homeView")
        apiClient.answer(apiClient.fetchTicket)
        waitForRendering(frame)
        return frame
    }
    Component { id: settingsStandIn; Item { objectName: "settingsPage"; property StackView stackView: null } }

    function test_the_frame_keeps_episode_names_for_a_home_that_is_built_again() {
        var frame = frameWithHome(libraryWithEpisodes())
        var home = frame.topItem
        verify(home.names === frame.episodeNames)           // the frame's keeper, not one of the page's own
        frame.episodeNames.ask()
        compare(apiClient.nameFetches, 2)
        apiClient.answerNames("season-2", season2())
        apiClient.answerNames("season-3", [{ id: "ep-31", season: 3, episode: 1, absolute: 0, title: "Arrivals" }])
        compare(cardFor(shelf(home, "shelf_continue"), "item-4").sub, "S2 · E4  The Night Market")

        // a click on Home while on Home builds the page again: the names are there at once, and nothing is asked
        frame.open("home")
        tryVerify(function() { return frame.topItem && frame.topItem.objectName === "homeView" && frame.topItem !== home })
        var again = frame.topItem
        compare(cardFor(shelf(again, "shelf_continue"), "item-4").sub, "S2 · E4  The Night Market")   // before its list has even come
        apiClient.answer(apiClient.fetchTicket)
        waitForRendering(frame)
        compare(cardFor(shelf(again, "shelf_continue"), "item-4").sub, "S2 · E4  The Night Market")
        compare(cardFor(shelf(again, "shelf_continue"), "item-6").sub, "S3 · E1  Arrivals")
        frame.episodeNames.ask()
        compare(apiClient.nameFetches, 2)
        compare(apiClient.outsideTickets, 0)

        // The frame throws its pages away when you sign out or change server: the names go with them.
        compare(frame.episodeNames.words("ep-24", false), "S2 · E4  The Night Market")
        frame.resetAll(false)
        compare(frame.episodeNames.words("ep-24", false), "")
        verify(!frame.episodeNames.known("ep-24"))
    }

    function test_a_home_hidden_in_the_frame_asks_the_shared_keeper_for_nothing() {
        var items = libraryWithEpisodes()
        var frame = frameWithHome(items)
        var home = frame.topItem
        frame.episodeNames.ask()
        apiClient.answerNames("season-2", season2())
        apiClient.answerNames("season-3", [{ id: "ep-31", season: 3, episode: 1, absolute: 0, title: "Arrivals" }])
        frame.open("settings")
        tryCompare(frame, "topName", "settingsPage")
        verify(!home.visible)
        var asked = apiClient.nameFetches
        stoppedIn(items[4], "ep-51", "season-5")            // watched on from somewhere else
        libraryModel.setItems(items)
        frame.episodeNames.ask()
        compare(apiClient.nameFetches, asked)               // Home is out of sight: nothing is asked
        frame.open("home")                                  // back: Home asks for its list, then for the season
        tryVerify(function() { return frame.topItem === home && home.visible })
        apiClient.answer(apiClient.fetchTicket)
        frame.episodeNames.ask()
        compare(apiClient.nameFetches, asked + 1)
        verify(apiClient.nameTickets["season-5"] > 0)
        compare(apiClient.outsideTickets, 0)
    }

    function test_names_that_arrive_after_a_sign_out_are_dropped() {
        var frame = frameWithHome(libraryWithEpisodes())
        frame.episodeNames.ask()
        compare(apiClient.nameFetches, 2)                   // both seasons are on their way
        frame.episodeNames.forget()                         // signed out, or another server
        apiClient.answerNames("season-2", season2())        // the old server's answer, late
        compare(frame.episodeNames.words("ep-24", false), "")
        verify(!frame.episodeNames.known("ep-24"))
        apiClient.answer(apiClient.nameTickets["season-3"], "Signed out.")
        compare(standInFrame.toastText, "")
    }

    function test_the_frame_draws_the_featured_picture_behind_its_glass() {
        var frame = frameWithHome()
        var page = frame.topItem
        verify(page.frame === frame)
        verify(frame.navigationStack.seeThrough)
        var backdrop = child(frame, "glasshouseBackdrop")
        verify(backdrop.wanted)
        compare(backdrop.shown, standInPicture)
        compare(backdrop.width, frame.width)                // under the sidebar and the toolbar too
        compare(backdrop.y, 0)
        var toolbar = child(frame, "glasshouseToolbar")
        fuzzyCompare(toolbar.tintOpacity, 0.22, 0.001)      // clearer over the picture
        compare(child(frame, "glasshouseTitle").text, "Home")

        var scroller = child(page, "libraryScroller")
        scroller.contentY = 80                              // the picture moves with the page
        compare(backdrop.y, -80)
        fuzzyCompare(toolbar.tintOpacity, 0.22 + 0.28 * 0.5, 0.001)
        scroller.contentY = 300
        fuzzyCompare(toolbar.tintOpacity, 0.50, 0.001)

        page.openDetails("item-0")                          // another page on top: no picture, the usual bar
        tryCompare(frame, "topName", "detailsView")
        verify(!backdrop.wanted)
        verify(!frame.navigationStack.seeThrough)
        fuzzyCompare(toolbar.tintOpacity, 0.50, 0.001)
        compare(backdrop.shown, standInPicture)      // it fades out where it was, not to nothing at once
    }

    function test_the_frame_asks_the_page_to_refresh_and_titles_see_all() {
        var frame = frameWithHome()
        var home = frame.topItem
        var fetches = apiClient.libraryFetches
        frame.open("settings")
        tryCompare(frame, "topName", "settingsPage")
        child(home, "libraryScroller").contentY = 220
        frame.open("home")                                  // back: the page asks, inside its own ticket, once
        tryCompare(frame, "topName", "homeView")
        verify(frame.topItem === home)
        compare(child(home, "libraryScroller").contentY, 220)   // and is where it was left
        compare(apiClient.libraryFetches, fetches + 1)
        compare(apiClient.outsideTickets, 0)
        apiClient.answer(apiClient.fetchTicket)
        compare(apiClient.libraryFetches, fetches + 1)

        frame.open("movies")                                // a row's "See all" for a kind is this
        tryCompare(frame, "current", "movies")
        compare(frame.topItem.sectionFilter, "movies")
        compare(child(frame, "glasshouseTitle").text, "Movies")
        apiClient.answer(apiClient.fetchTicket)

        // a title was left open over the Movies list; "See all" on Home's Movies row still shows the list
        var films = frame.topItem
        films.detailsPage = detailsStandIn
        films.openDetails("item-2")
        tryCompare(frame, "topName", "detailsView")
        frame.open("home")
        tryCompare(frame, "current", "home")
        apiClient.answer(apiClient.fetchTicket)
        var before = apiClient.libraryFetches
        home.openSection("movies")
        tryCompare(frame, "current", "movies")
        verify(frame.topItem === films, "See all for a kind landed on a title's page")
        compare(apiClient.libraryFetches, before + 1)       // one request, the list's own
        compare(apiClient.outsideTickets, 0)
        apiClient.answer(apiClient.fetchTicket)

        frame.open("home")
        tryCompare(frame, "current", "home")
        apiClient.answer(apiClient.fetchTicket)
        home.openEverything()
        tryVerify(function() { return frame.topItem !== home && frame.topItem.everything === true })
        compare(frame.lit, "home")
        compare(child(frame, "glasshouseTitle").text, "Recently added")
        tryCompare(child(frame, "glasshouseBack"), "enabled", true)

        // away and back with "See all" on top: it asks as any library page does when it is shown again
        var all = frame.topItem
        var asked = apiClient.libraryFetches
        frame.open("settings")
        tryCompare(frame, "topName", "settingsPage")
        compare(apiClient.libraryFetches, asked)
        frame.open("home")
        tryVerify(function() { return frame.topItem === all })
        compare(apiClient.libraryFetches, asked + 1)
        compare(apiClient.outsideTickets, 0)
        apiClient.answer(apiClient.fetchTicket)
    }

    function test_the_toolbar_search_reaches_the_page() {
        var frame = frameWithHome()
        var search = child(frame, "glasshouseSearch")
        verify(search.visible)
        libraryModel.searchQuery = "title 2"
        compare(search.text, "title 2")
        verify(frame.topItem.searchActive)
        compare(child(frame.topItem, "libraryGrid").count, 5)   // Title 2 and Title 20 to 23
        mouseClick(child(frame, "fieldClear"))
        compare(libraryModel.searchQuery, "")
        verify(!frame.topItem.searchActive)
    }
}
