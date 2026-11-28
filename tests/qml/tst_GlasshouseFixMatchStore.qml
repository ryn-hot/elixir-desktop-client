import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/details" as Details
import "support" as Support

// The store behind "Fix match…", alone, on the stand-in client and the sample server's own
// shapes: the request for the entry's detail and its states, what the file could be read from
// every shape the server has used, the person's choice, the sentence about what applying does,
// what applying sends, and what its answer means. The stand-in is used the hard way on purpose:
// answers come twice, older requests fail after newer ones, ends come a turn later, and people
// sign out while a request is out.
TestCase {
    id: testCase
    name: "GlasshouseFixMatchStore"
    when: windowShown

    Support.FindClient { id: apiClient }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component {
        id: storeComponent
        Details.FixStore { loadLimit: 80 }
    }
    // The sheet's press, as the sheet will hold it.
    Component {
        id: askComponent
        Glasshouse.Ask {
            property var store: null
            failWords: store ? store.applyFailWords : ""
            explain: function(result) { return store ? store.explainApply(result) : "" }
            limit: store ? store.applyLimit : 60000
            onFinished: function(ok, result) { if (store) store.applyEnded(ok, result) }
        }
    }

    SignalSpy { id: appliedSpy; signalName: "applied" }

    readonly property string entryId: "97ce1e80-137a-5170-b8c1-02cbe2f35f01"
    readonly property string otherId: "5d2a0c11-7b3e-4f7a-9e65-1f0e8c2b4a90"

    // ---- the sample server's shapes (S11/review) ----

    // One row of S11/review/queue.json.
    function queueEntry(id) {
        return {
            id: id || entryId, media_file_id: "af6681d3-221a-5b57-8e75-0834abce6bb5", status: "pending",
            confidence: 0.58, path: "/srv/elixir/media/Movies/lt.2024.2160p.mkv", scan_state: "ok",
            created_at: "2026-11-19 09:12:00", updated_at: "2026-11-19 09:12:00"
        }
    }
    // The entry as the page hands it in: an item of the review list the client told of, which
    // the page keeps uncopied.
    function handed(id) {
        return apiClient.foreign(queueEntry(id))
    }
    function noIds() {
        return { imdb: null, tvdbSeries: null, tvdbMovie: null, anilist: null, anidb: null, mal: null, kitsu: null, tmdb: null }
    }
    function hint() {
        return { libraryType: "movie", title: "lt", altTitles: [], year: 2024, season: null, episode: null,
                 absoluteEpisode: null, durationSeconds: 7680, embeddedIds: noIds(), parser: "general",
                 parserConfidence: 0.35, sourcePath: "/srv/elixir/media/Movies/lt.2024.2160p.mkv" }
    }
    function hypothesis(index, title, year, ids, score, kind) {
        return {
            hintIndex: 0, candidateIndex: index, hint: hint(),
            candidate: { provider: "cinemeta", kind: kind || "movie", ids: Object.assign(noIds(), ids), inputEcho: false,
                         title: title, altTitles: [], year: year, season: null, episode: null, absoluteEpisode: null,
                         durationSeconds: 7680, providerConfidence: 0.9, score: score, features: {} },
            score: score, semanticKey: (kind || "movie") + "|imdb:" + (ids.imdb || "") + "|s-|e-|a-"
        }
    }
    // The same, found by another of the classifier's lookups. Each fills the ids of its own
    // system only: cinemeta imdb, tvdb tvdbSeries or tvdbMovie, anilist anilist.
    function foundBy(provider, index, title, year, ids, score, kind) {
        var one = hypothesis(index, title, year, ids, score, kind)
        one.candidate.provider = provider
        return one
    }
    // A title of the given kind whose current match is `title` in `year`.
    function detailOf(kind, title, year, hypotheses) {
        return detail({ current_match: { id: "s1", kind: kind, title: title, year: year },
                        candidates: { hypotheses: hypotheses } })
    }
    // S11/review/97ce1e80-….json, as the server sends it.
    function detail(change) {
        return Object.assign({
            id: entryId, media_file_id: "af6681d3-221a-5b57-8e75-0834abce6bb5", status: "pending", confidence: 0.58,
            hint: hint(),
            candidates: {
                hypotheses: [
                    hypothesis(0, "The Long Tide", 2024, { imdb: "tt9900100", tmdb: "900100" }, 0.58),
                    hypothesis(1, "Lighthouse Road", 2025, { imdb: "tt9800500", tmdb: "910500" }, 0.52)
                ],
                runnerUpConfidence: 0.52, winnerMargin: 0.06
            },
            file: { id: "af6681d3-221a-5b57-8e75-0834abce6bb5", path: "/srv/elixir/media/Movies/lt.2024.2160p.mkv",
                    scan_state: "ok", size_bytes: 21474836480 },
            current_match: { id: "303c78f5-f9c9-5d71-b6a2-1271877218cf", kind: "movie", title: "The Long Tide", year: 2024 },
            created_at: "2026-11-19 09:12:00", updated_at: "2026-11-19 09:12:00"
        }, change || ({}))
    }

    function init() {
        // What the last test left out is dropped, as a sign-out drops it, and its ends pass.
        apiClient.signOut()
        apiClient.turn()
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.hasRefreshToken = false
        apiClient.refreshInFlight = false
        apiClient.capabilities = ["settings_view", "settings_manage"]
        apiClient.homeRole = "owner"
        apiClient.activeProfileName = "Sam"
        apiClient.baseUrl = "http://192.168.1.20:44301"
        appliedSpy.clear()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function makeStore(properties) {
        var store = createTemporaryObject(storeComponent, host, Object.assign({
            active: true, mediaId: "303c78f5-f9c9-5d71-b6a2-1271877218cf", kind: "movie",
            title: "The Long Tide", year: 2024, fileCount: 2 }, properties || ({})))
        verify(store !== null)
        appliedSpy.target = store
        return store
    }
    function makeAsk(store) {
        var ask = createTemporaryObject(askComponent, host, { store: store })
        verify(ask !== null)
        return ask
    }
    // A store opened on the sample entry with its detail in.
    function openStore(given, properties) {
        var store = makeStore(properties)
        store.openForEntry(handed())
        compare(apiClient.sentTo("/api/v1/library/review/queue/" + entryId), 1)
        apiClient.detailArrives(given === undefined ? detail() : given)
        apiClient.turn()
        verify(store.detailLoaded)
        verify(!store.detailLoading)
        return store
    }
    function rows(store) {
        return store.rows.toList()
    }
    function titles(store) {
        return rows(store).map(function(row) { return row.title })
    }
    function rowTitled(store, title) {
        var all = rows(store)
        for (var i = 0; i < all.length; ++i) {
            if (all[i].title === title) return all[i]
        }
        fail("no row " + title)
        return null
    }

    // ---- opening and the detail ----

    function test_opening_asks_once_under_a_ticket_and_reads_the_sample_entry() {
        var store = makeStore()
        compare(store.stage, "closed")
        verify(!store.isOpen)
        store.openForEntry(handed())
        verify(store.isOpen)
        compare(store.entryId, entryId)
        compare(apiClient.sent("fetchReviewQueueDetail"), 1)
        compare(apiClient.lastRequest("reviewDetail").path, "/api/v1/library/review/queue/" + entryId)
        verify(apiClient.lastRequest("reviewDetail").ticket !== 0, "asked under a ticket of its own")
        compare(apiClient.outsideTickets, 0)
        verify(store.detailLoading)
        compare(store.stage, "loading")
        compare(store.loadingWords, "Loading what it could be…")
        // The file's name is known from the entry before the detail comes; its size is not.
        compare(store.fileName, "lt.2024.2160p.mkv")
        compare(store.fileWords, "lt.2024.2160p.mkv")
        verify(!store.canApply)
        // Opening again while the request is out sends nothing more.
        store.openForEntry(handed())
        compare(apiClient.sent("fetchReviewQueueDetail"), 1)
        compare(apiClient.sentTo("/api/v1/library/review/queue/"), 1)

        apiClient.detailArrives(detail())
        compare(store.stage, "ready")
        apiClient.turn()
        verify(!store.detailLoading)
        verify(!store.detailFailed)
        compare(store.headWords, "Which title is this file?")
        compare(store.fileWords, "lt.2024.2160p.mkv · 20 GB")
        compare(store.sizeWords, "20 GB")
        compare(store.matchedLabel, "Matched to now")
        compare(store.matchedWords, "The Long Tide · 2024")
        compare(store.listLabel, "What it could be")
        compare(store.rows.count, 2)
        var first = store.rows.get(0)
        compare(first.title, "The Long Tide")
        compare(first.kindWords, "Movie · 2024")
        // The first is the title the file is matched to now: so marked, and not a guess.
        verify(first.matchedNow)
        verify(!first.bestGuess)
        compare(first.markWords, "Matched to now")
        verify(first.usable)
        compare(first.reasonWords, "")
        verify(!first.chosen)
        var second = store.rows.get(1)
        compare(second.title, "Lighthouse Road")
        compare(second.kindWords, "Movie · 2025")
        verify(!second.bestGuess)
        verify(!second.matchedNow)
        compare(second.markWords, "")
        compare(store.bestGuessWords, "Best guess")
        // Nothing is chosen for the person.
        compare(store.chosenKey, "")
        verify(!store.canApply)
        compare(store.buttonWords, "Use this title")
        compare(store.effectWords, "Elixir will take everything filed under The Long Tide to be the title you choose: "
                + "both of its files now, and this file on every later scan. This cannot be undone from here.")
    }

    function test_nothing_is_asked_while_hidden_and_what_was_asked_is_owed() {
        var store = makeStore({ active: false })
        var tickets = apiClient.lastTicket
        store.openForEntry(handed())
        verify(store.isOpen)
        compare(apiClient.sentTo("/api/v1/library/review/queue/"), 0)
        compare(apiClient.lastTicket, tickets)
        compare(store.stage, "loading")
        store.active = true
        compare(apiClient.sentTo("/api/v1/library/review/queue/"), 1)
        // Hidden again while it is out: the answer is still taken.
        store.active = false
        apiClient.detailArrives(detail())
        apiClient.turn()
        verify(store.detailLoaded)
        compare(store.rows.count, 2)
        // A "Try again" or a press while hidden asks for nothing.
        verify(!store.loadDetail())
        store.choose(store.rows.keyAt(1))
        verify(!store.apply())
        compare(apiClient.sentTo("/api/v1/library/review/queue/"), 1)
    }

    function test_a_detail_of_another_entry_or_an_older_request_is_not_taken() {
        var store = makeStore()
        // News of an entry the store never asked about, before it is open: nothing is shown.
        apiClient.reviewDetailReceived(detail())
        compare(store.rows.count, 0)
        verify(!store.detailLoaded)

        store.openForEntry(handed(otherId))
        var older = apiClient.lastRequest("reviewDetail")
        store.openForEntry(handed())            // another file chosen before the first answered
        compare(apiClient.sentTo("/api/v1/library/review/queue/"), 2)
        // The older request's answer arrives late: it is of another entry.
        apiClient.detailArrives(detail({ id: otherId, current_match: { id: "x", kind: "movie", title: "Wrong", year: 1999 } }), older.id)
        apiClient.turn()
        verify(!store.detailLoaded)
        verify(store.detailLoading)
        compare(store.rows.count, 0)
        apiClient.detailArrives(detail())
        apiClient.turn()
        compare(store.matchedWords, "The Long Tide · 2024")
        compare(store.rows.count, 2)
    }

    function test_an_older_request_s_failure_after_a_newer_one_says_nothing() {
        var store = makeStore()
        store.openForEntry(handed(otherId))
        var older = apiClient.lastRequest("reviewDetail")
        store.openForEntry(handed())
        apiClient.detailFails("Database is locked.", older.id)
        apiClient.turn()
        verify(!store.detailFailed)
        verify(store.detailLoading)
        compare(store.stage, "loading")
        apiClient.detailArrives(detail())
        apiClient.turn()
        compare(store.stage, "ready")
    }

    function test_the_same_answer_twice_is_taken_each_time_and_the_choice_is_kept() {
        var store = openStore()
        var road = store.rows.keyAt(1)
        verify(store.choose(road))
        store.close()
        verify(!store.isOpen)
        compare(store.stage, "closed")
        // Open again: asked again, the same answer comes, and nothing is tied to a change.
        store.openForEntry(handed())
        compare(apiClient.sentTo("/api/v1/library/review/queue/"), 2)
        verify(store.detailLoading)
        apiClient.detailArrives(detail())
        apiClient.detailArrives(detail())           // and once more, from nobody
        apiClient.turn()
        verify(store.detailLoaded)
        verify(!store.detailLoading)
        compare(store.rows.count, 2)
        compare(store.chosenKey, road)
        verify(store.rows.get(1).chosen)
        verify(store.canApply)
    }

    function test_a_detail_that_fails_says_why_and_try_again_asks_again() {
        var store = makeStore()
        store.openForEntry(handed())
        apiClient.detailFails("Database is locked.")
        compare(store.stage, "loading", "said only when its own ticket ends")
        apiClient.turn()
        verify(store.detailFailed)
        compare(store.stage, "failed")
        compare(store.detailFailedWords, "Could not load what it could be.")
        compare(store.detailReason, "The server said: “Database is locked”.")
        verify(store.canRetryDetail)
        verify(!store.canApply)
        // "Try again": one more request, and the failure goes while it is out.
        verify(store.loadDetail())
        verify(!store.loadDetail(), "a second press while it is out sends nothing")
        compare(apiClient.sentTo("/api/v1/library/review/queue/"), 2)
        compare(store.stage, "loading")
        verify(!store.detailFailed)
        // Nothing came back at all.
        apiClient.detailFails("Connection refused", undefined, { status: 0 })
        apiClient.turn()
        compare(store.detailReason, "The server did not answer.")
        // Not JSON.
        verify(store.loadDetail())
        apiClient.garbledAnswer()
        apiClient.turn()
        compare(store.detailReason, "The server's answer could not be read.")
        // JSON of the wrong shape: the client's own words, said plainly.
        verify(store.loadDetail())
        apiClient.oddAnswer()
        apiClient.turn()
        compare(store.detailReason, "The server's answer could not be read.")
        // No answer within the limit.
        verify(store.loadDetail())
        tryCompare(store, "stage", "failed", 1000)
        compare(store.detailReason, "The server did not answer.")
        verify(!store.detailLoading)
        // A late answer after the give-up is still the entry's own detail.
        apiClient.detailArrives(detail())
        apiClient.turn()
        compare(store.stage, "ready")
        verify(!store.detailFailed)
    }

    function test_an_entry_that_is_gone() {
        var store = makeStore()
        store.openForEntry(handed())
        apiClient.detailFails("review entry not found", undefined, { status: 404, code: "not_found" })
        apiClient.turn()
        compare(store.stage, "gone")
        verify(store.entryGone)
        compare(store.goneWords, "This file no longer waits for a choice.")
        verify(!store.canRetryDetail)
        verify(!store.canApply)
        // An entry with no id: nothing is asked, and it is gone.
        store.openForEntry(null)
        compare(store.stage, "gone")
        store.openForEntry(apiClient.foreign({ path: "/a/b.mkv" }))
        compare(store.stage, "gone")
        compare(apiClient.sentTo("/api/v1/library/review/queue/"), 1)
    }

    // ---- what it could be ----

    function test_nothing_else_found() {
        var store = openStore(detail({ candidates: { hypotheses: [], runnerUpConfidence: null, winnerMargin: null } }))
        compare(store.stage, "empty")
        compare(store.emptyWords, "Elixir found no other title for this file.")
        compare(store.rows.count, 0)
        verify(!store.canApply)
        store.close()
        store.openForEntry(handed())
        apiClient.detailArrives(detail({ candidates: null }))
        apiClient.turn()
        compare(store.stage, "empty")
    }

    function test_the_older_shapes_are_read_too() {
        // A plain list, with the older spellings of the ids.
        var store = openStore(detail({ candidates: [
            { title: "Harbour Lights", year: 2019, kind: "series", external_ids: { tvdb_series: "71001", imdb: "tt0000071" } },
            { name: "Harbour Lights Again", year: "2021", type: "series", tvdb_series: 72002, anilist: "" }
        ], current_match: { id: "s1", kind: "series", title: "Harbour", year: 2019 } }), { kind: "series", title: "Harbour" })
        compare(titles(store), ["Harbour Lights", "Harbour Lights Again"])
        compare(store.rows.get(0).kindWords, "TV show · 2019")
        compare(store.rows.get(1).kindWords, "TV show · 2021")
        verify(store.rows.get(1).usable)
        store.close()
        // { candidates: [...] }, with the plain list beside the server's own hypotheses.
        store.openForEntry(handed())
        apiClient.detailArrives(detail({ candidates: {
            hypotheses: [hypothesis(0, "The Long Tide", 2024, { imdb: "tt9900100" }, 0.58)],
            candidates: [{ title: "Tidewater", year: 2019, kind: "movie", ids: { imdb: "tt0100019" } }]
        } }))
        apiClient.turn()
        compare(titles(store), ["The Long Tide", "Tidewater"])
        verify(store.rows.get(0).matchedNow, "the first is the match now")
        verify(!store.rows.get(0).bestGuess)
        verify(!store.rows.get(1).bestGuess)
    }

    function test_the_same_title_is_shown_once_and_the_first_is_the_best_guess() {
        var twice = detail()
        // The same title found from a second reading of the name, and an exact repeat.
        twice.candidates.hypotheses.push(hypothesis(2, "The Long Tide", 2024, { imdb: "tt9900100" }, 0.41))
        twice.candidates.hypotheses.push(hypothesis(3, "Lighthouse Road", 2025, { tmdb: "910500" }, 0.40))
        twice.candidates.hypotheses.push(hypothesis(4, "Tidewater", 2019, {}, 0.2))
        twice.candidates.hypotheses.push(hypothesis(5, "Tidewater", 2019, {}, 0.1))
        var store = openStore(twice)
        compare(titles(store), ["The Long Tide", "Lighthouse Road", "Tidewater"])
        // The first is the match now, so nothing is a guess.
        compare(rows(store).filter(function(row) { return row.bestGuess }).length, 0)
        compare(rows(store).filter(function(row) { return row.matchedNow }).length, 1)
        verify(rowTitled(store, "The Long Tide").matchedNow)
        // A title the server knows by no id cannot be sent: shown, not usable, with why.
        var water = rowTitled(store, "Tidewater")
        verify(!water.usable)
        compare(water.reasonWords, "Elixir knows no id for this title that it can use here.")
        verify(!store.choose(water.key))
        compare(store.chosenKey, "")
        // When another title comes first, that one is the best guess.
        store.loadDetail()
        apiClient.detailArrives(detail({ candidates: { hypotheses: [
            hypothesis(0, "Lighthouse Road", 2025, { imdb: "tt9800500" }, 0.6),
            hypothesis(1, "The Long Tide", 2024, { imdb: "tt9900100" }, 0.5)
        ] } }))
        apiClient.turn()
        verify(store.rows.get(0).bestGuess)
        compare(store.rows.get(0).markWords, "Best guess")
        verify(!store.rows.get(1).bestGuess)
        compare(store.rows.get(1).markWords, "Matched to now")
    }

    // fix-match-2: each of the classifier's lookups fills one id system only, so one title found
    // by two of them shares no id. The same kind, title (case and spaces aside) and year is one row.
    function test_one_title_found_by_two_lookups_is_one_row_with_the_ids_of_both() {
        var store = openStore(detailOf("series", "Harbour", 2019, [
            foundBy("cinemeta", 0, "The Long Tide", 2024, { imdb: "tt1" }, 0.6, "series"),
            foundBy("tvdb", 1, "the long tide ", 2024, { tvdbSeries: "305" }, 0.5, "series"),
            foundBy("tvdb", 2, "The Long Tide", 2023, { tvdbSeries: "306" }, 0.4, "series"),
            foundBy("tvdb", 3, "The Long Tide", 2024, { tvdbMovie: "77" }, 0.3, "movie"),
            foundBy("anilist", 4, "THE LONG TIDE", 2024, { anilist: "150001" }, 0.2, "series"),
            // The same id again joins by the id, whatever its title.
            foundBy("anilist", 5, "Long Tide", 2024, { anilist: "150001" }, 0.1, "series")
        ]), { kind: "series", title: "Harbour" })
        compare(titles(store), ["The Long Tide", "The Long Tide", "The Long Tide"])
        compare(store.rows.get(0).kindWords, "TV show · 2024")
        compare(store.rows.get(1).kindWords, "TV show · 2023")
        compare(store.rows.get(2).kindWords, "Movie · 2024")
        verify(store.rows.get(0).bestGuess, "the first's place and mark")
        var ask = makeAsk(store)
        verify(store.choose(store.rows.keyAt(0)))
        verify(ask.run(function() { store.apply() }))
        compare(apiClient.lastRequest("applyMatch").body.external_ids,
                { imdb: "tt1", tvdbSeries: "305", anilist: "150001" })
    }

    // fix-n1: rows of one name and year that give one id system two values are two titles, and
    // stay two rows. A row found by another lookup cannot be told to be either, so it stays a
    // row of its own: joined to one, it would send a mix of two titles' ids.
    // One id found under two spellings of a title, and another lookup's row of the first
    // spelling: one title, one row, whatever order the three come in.
    function test_one_id_under_two_spellings_joins_the_same_in_every_order() {
        var three = [
            ["cinemeta", "Ghosts", { imdb: "tt1" }],
            ["cinemeta", "Ghosts (US)", { imdb: "tt1" }],
            ["tvdb", "Ghosts", { tvdbSeries: "5" }]
        ]
        var orders = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
        for (var o = 0; o < orders.length; ++o) {
            var list = orders[o].map(function(at, place) {
                return foundBy(three[at][0], place, three[at][1], 2021, three[at][2], 0.6 - place / 10, "series")
            })
            var store = openStore(detailOf("series", "Other", 2019, list), { title: "Other", year: 2019, kind: "series" })
            compare(store.rows.count, 1, "order " + orders[o].join(""))
            var ask = makeAsk(store)
            verify(store.choose(store.rows.keyAt(0)))
            verify(ask.run(function() { store.apply() }))
            compare(apiClient.lastRequest("applyMatch").body.external_ids, { imdb: "tt1", tvdbSeries: "5" }, "order " + orders[o].join(""))
            apiClient.matchFails("Database is locked.")
            apiClient.turn()
            store.destroy()
            apiClient.forget()
        }
    }

    // The same with a second row of the other spelling that gives the id system another value:
    // joined, one row would hold two titles' ids, so nothing is joined by name, in any order.
    function test_spellings_that_would_mix_two_titles_stay_apart_in_every_order() {
        var four = [
            ["cinemeta", "Ghosts", { imdb: "tt1" }],
            ["cinemeta", "Ghosts (US)", { imdb: "tt1" }],
            ["tvdb", "Ghosts", { tvdbSeries: "5" }],
            ["tvdb", "Ghosts (US)", { tvdbSeries: "9" }]
        ]
        var orders = [[0, 1, 2, 3], [3, 2, 1, 0], [2, 0, 3, 1], [1, 3, 0, 2]]
        for (var o = 0; o < orders.length; ++o) {
            var list = orders[o].map(function(at, place) {
                return foundBy(four[at][0], place, four[at][1], 2021, four[at][2], 0.6 - place / 10, "series")
            })
            var store = openStore(detailOf("series", "Other", 2019, list), { title: "Other", year: 2019, kind: "series" })
            compare(store.rows.count, 3, "order " + orders[o].join(""))
            store.destroy()
            apiClient.forget()
        }
    }

    function test_two_titles_of_one_name_and_year_stay_two_rows() {
        var store = openStore(detailOf("movie", "Ghosts", 2021, [
            foundBy("cinemeta", 0, "Ghosts", 2021, { imdb: "ttA" }, 0.6),
            foundBy("cinemeta", 1, "Ghosts", 2021, { imdb: "ttB" }, 0.5)
        ]), { title: "Ghosts", year: 2021 })
        compare(titles(store), ["Ghosts", "Ghosts"])
        var ask = makeAsk(store)
        verify(store.choose(store.rows.keyAt(1)), "the second title can be chosen")
        verify(ask.run(function() { store.apply() }))
        compare(apiClient.lastRequest("applyMatch").body.external_ids, { imdb: "ttB" })
        // Two of the same name and year: which one the file is matched to now is not known.
        compare(rows(store).filter(function(row) { return row.matchedNow }).length, 0)
        apiClient.matchFails("Database is locked.")
        apiClient.turn()

        store.kind = "series"
        store.loadDetail()
        apiClient.detailArrives(detailOf("series", "Ghosts", 2021, [
            // Known by no id, with two titles of the name: it could be either, so it joins none.
            foundBy("cinemeta", 0, "Ghosts", 2021, {}, 0.7, "series"),
            foundBy("cinemeta", 0, "Ghosts", 2021, { imdb: "ttUS" }, 0.6, "series"),
            foundBy("cinemeta", 1, "Ghosts", 2021, { imdb: "ttUK" }, 0.5, "series"),
            foundBy("tvdb", 2, "Ghosts", 2021, { tvdbSeries: "999" }, 0.4, "series"),
            // Nor can any other row of that name and year.
            foundBy("anilist", 3, "Ghosts", 2021, { anilist: "5" }, 0.3, "series"),
            // Known by no id again: the same row as the first, however often.
            foundBy("cinemeta", 4, "Ghosts", 2021, {}, 0.2, "series"),
            foundBy("cinemeta", 5, "Ghosts", 2021, {}, 0.1, "series")
        ]))
        apiClient.turn()
        compare(titles(store), ["Ghosts", "Ghosts", "Ghosts", "Ghosts", "Ghosts"])
        var keys = rows(store).map(function(row) { return row.key })
        compare(keys.filter(function(key, at) { return keys.indexOf(key) === at }).length, 5, "each row its own key")
        verify(!store.rows.get(0).usable, "the row known by no id cannot be sent")
        verify(store.choose(store.rows.keyAt(1)))
        verify(ask.retry())
        compare(apiClient.lastRequest("applyMatch").body.external_ids, { imdb: "ttUS" })
    }

    // Every order of a list, for the joining that must not depend on it.
    function orders(list) {
        if (list.length <= 1) {
            return [list]
        }
        var out = []
        for (var i = 0; i < list.length; ++i) {
            var rest = list.slice(0, i).concat(list.slice(i + 1))
            var tails = orders(rest)
            for (var t = 0; t < tails.length; ++t) {
                out.push([list[i]].concat(tails[t]))
            }
        }
        return out
    }
    // The ids each row would send, sorted, so that rows in any order compare alike.
    function idsShown(store) {
        return rows(store).map(function(row) { return JSON.stringify(store.idsByKey[row.key]) }).sort()
    }
    // The store shown the given candidates, each made fresh, in the given order.
    function arriveInOrder(store, made) {
        store.loadDetail()
        apiClient.detailArrives(detailOf("series", "Ghosts", 2021, made.map(function(make, at) { return make(at) })))
        apiClient.turn()
        verify(store.detailLoaded)
    }

    // title-n2: which rows are one title is decided with all of them seen, so it does not depend
    // on the order they come in (the classifier sorts them by score, so any order can come).
    function test_rows_are_joined_the_same_whatever_their_order() {
        function us(at) { return foundBy("cinemeta", at, "Ghosts", 2021, { imdb: "ttUS" }, 0.6, "series") }
        function uk(at) { return foundBy("cinemeta", at, "Ghosts", 2021, { imdb: "ttUK" }, 0.5, "series") }
        function tvdb(at) { return foundBy("tvdb", at, "Ghosts", 2021, { tvdbSeries: "999" }, 0.4, "series") }
        function none(at) { return foundBy("cinemeta", at, "Ghosts", 2021, {}, 0.3, "series") }
        function anilist(at) { return foundBy("anilist", at, "Ghosts", 2021, { anilist: "5" }, 0.2, "series") }
        var store = openStore(detailOf("series", "Harbour", 2019, []), { kind: "series", title: "Harbour" })

        // Two titles that give imdb two values, and a row of tvdb that could be either: three
        // rows, each with its own ids only, in every order.
        var three = orders([us, uk, tvdb])
        compare(three.length, 6)
        for (var a = 0; a < three.length; ++a) {
            arriveInOrder(store, three[a])
            compare(store.rows.count, 3, "order " + a)
            compare(idsShown(store), ['{"imdb":"ttUK"}', '{"imdb":"ttUS"}', '{"tvdbSeries":"999"}'], "order " + a)
        }
        // The order the second check found: choosing the first sends that title's id alone.
        arriveInOrder(store, [us, tvdb, uk])
        var ask = makeAsk(store)
        verify(store.choose(store.rows.keyAt(0)))
        verify(ask.run(function() { store.apply() }))
        compare(apiClient.lastRequest("applyMatch").body.external_ids, { imdb: "ttUS" })
        apiClient.matchFails("Database is locked.")
        apiClient.turn()

        // A row known by no id beside two titles of the name: it joins neither, in every order.
        var unknown = orders([us, uk, none])
        for (var b = 0; b < unknown.length; ++b) {
            arriveInOrder(store, unknown[b])
            compare(store.rows.count, 3, "order " + b)
            compare(idsShown(store), ['{"imdb":"ttUK"}', '{"imdb":"ttUS"}', "{}"], "order " + b)
            var bare = rows(store).filter(function(row) { return JSON.stringify(store.idsByKey[row.key]) === "{}" })[0]
            verify(!bare.usable, "order " + b)
        }
        // Beside one title only, it is that title, whichever comes first.
        var one = orders([us, none])
        for (var c = 0; c < one.length; ++c) {
            arriveInOrder(store, one[c])
            compare(store.rows.count, 1, "order " + c)
            compare(idsShown(store), ['{"imdb":"ttUS"}'], "order " + c)
        }
        // One title found by three lookups, one id system each: one row with all three ids.
        var found = orders([us, tvdb, anilist])
        for (var d = 0; d < found.length; ++d) {
            arriveInOrder(store, found[d])
            compare(store.rows.count, 1, "order " + d)
            compare(store.idsByKey[store.rows.keyAt(0)], { imdb: "ttUS", tvdbSeries: "999", anilist: "5" }, "order " + d)
        }
    }

    // title-n3: rows of one kind, title and year are told apart by the id they are known by, in
    // plain words after the kind and year: imdb first, then tvdb, tmdb and anilist. A row that
    // stands alone, or that its kind already tells apart, shows none, and the line stays one line.
    function test_rows_of_one_title_and_year_say_the_id_they_are_known_by() {
        var store = openStore(detailOf("series", "Ghosts", 2021, [
            foundBy("cinemeta", 0, "Ghosts", 2021, { imdb: "tt1234567", tvdbSeries: "998" }, 0.6, "series"),
            foundBy("tvdb", 1, "ghosts", 2021, { tvdbSeries: "999" }, 0.5, "series"),
            foundBy("cinemeta", 2, "Ghosts", 2021, {}, 0.4, "series"),
            foundBy("anilist", 3, "Ghosts", 2021, { anilist: "7001" }, 0.35, "series"),
            foundBy("tvdb", 4, "Ghosts", 2019, { tvdbSeries: "41" }, 0.3, "series"),
            foundBy("cinemeta", 5, "Harbour Lights", 2021, { imdb: "tt0000071" }, 0.2, "series"),
            foundBy("tvdb", 6, "Ghosts", 2021, { tvdbMovie: "77" }, 0.1, "movie")
        ]), { kind: "series", title: "Ghosts", year: 2021 })
        compare(rows(store).map(function(row) { return row.kindWords }), [
            "TV show · 2021 · IMDb tt1234567",
            "TV show · 2021 · TVDB 999",
            "TV show · 2021",
            "TV show · 2021 · AniList 7001",
            "TV show · 2019",
            "TV show · 2021",
            "Movie · 2021"
        ])
        // Films known by tmdb, one with an id the server spelled across two lines.
        store.kind = "movie"
        store.loadDetail()
        apiClient.detailArrives(detailOf("movie", "The Matrix", 1999, [
            foundBy("tmdb", 0, "The Matrix", 1999, { tmdb: "603" }, 0.6),
            foundBy("tmdb", 1, "The Matrix", 1999, { tmdb: "60\n4" }, 0.5)
        ]))
        apiClient.turn()
        compare(rows(store).map(function(row) { return row.kindWords }), ["Movie · 1999 · TMDB 603", "Movie · 1999 · TMDB 60 4"])
    }

    // fix-match-4: only an id the server writes onto a title of the kind makes a row usable. A
    // film takes imdb and tmdb; a show imdb, tvdb and anilist; an anime's season anilist only.
    function test_a_row_is_usable_only_with_an_id_the_server_writes_for_the_kind() {
        var store = openStore(detail({ candidates: { hypotheses: [
            foundBy("tvdb", 0, "Lighthouse Road", 2025, { tvdbMovie: "8001" }, 0.6),
            foundBy("cinemeta", 1, "Tidewater", 2019, { tmdb: "9001" }, 0.5),
            foundBy("anilist", 2, "Harbour Lights", 2020, { anilist: "7001" }, 0.4)
        ] } }))
        var road = rowTitled(store, "Lighthouse Road")
        verify(!road.usable, "a film's tvdb id is not written onto the film")
        compare(road.reasonWords, store.noIdsWords)
        compare(store.noIdsWords, "Elixir knows no id for this title that it can use here.")
        verify(!store.choose(road.key))
        verify(rowTitled(store, "Tidewater").usable)
        verify(!rowTitled(store, "Harbour Lights").usable)
        store.close()

        store.kind = "series"
        store.openForEntry(handed())
        apiClient.detailArrives(detailOf("series", "Harbour", 2019, [
            foundBy("cinemeta", 0, "Lighthouse Road", 2025, { tmdb: "910500" }, 0.6, "series"),
            foundBy("tvdb", 1, "Tidewater", 2019, { tvdb: "71" }, 0.5, "series"),
            foundBy("anilist", 2, "Harbour Lights", 2020, { anilist: "7001" }, 0.4, "series"),
            foundBy("cinemeta", 3, "Copper Sky", 2021, { imdb: "tt5" }, 0.3, "series")
        ]))
        apiClient.turn()
        verify(!rowTitled(store, "Lighthouse Road").usable, "a show's tmdb id is not written onto the show")
        verify(rowTitled(store, "Tidewater").usable)
        verify(rowTitled(store, "Harbour Lights").usable)
        verify(rowTitled(store, "Copper Sky").usable)
        store.close()

        store.kind = "anime"
        store.openForEntry(handed())
        apiClient.detailArrives(detailOf("anime", "Harbour", 2019, [
            foundBy("cinemeta", 0, "Lighthouse Road", 2025, { imdb: "tt6" }, 0.6, "anime"),
            foundBy("tvdb", 1, "Tidewater", 2019, { tvdbSeries: "72" }, 0.5, "anime"),
            foundBy("anilist", 2, "Harbour Lights", 2020, { anilist: "7001" }, 0.4, "anime")
        ]))
        apiClient.turn()
        verify(!rowTitled(store, "Lighthouse Road").usable, "only anilist is written onto an anime's season")
        verify(!rowTitled(store, "Tidewater").usable)
        verify(rowTitled(store, "Harbour Lights").usable)
    }

    // fix-match-7 and live-1: the title the file is matched to now, chosen, is kept.
    function test_choosing_the_title_it_is_matched_to_now_keeps_it() {
        var store = openStore()
        var ask = makeAsk(store)
        var now = store.rows.get(0)
        verify(now.matchedNow)
        verify(store.choose(now.key))
        verify(store.chosenMatchedNow)
        compare(store.buttonWords, "Keep this title")
        compare(store.keepWords, "Keep this title")
        compare(store.effectWords, "Elixir will keep The Long Tide as the title of this file and stop asking about it. This cannot be undone from here.")
        verify(store.canApply)
        verify(ask.run(function() { store.apply() }))
        apiClient.matchApplied()
        apiClient.turn()
        tryCompare(appliedSpy, "count", 1)
        compare(appliedSpy.signalArguments[0][0], "The Long Tide is kept as it is.")
        compare(store.appliedWords, "The Long Tide is kept as it is.")
        // Another row chosen: the words are the plain ones again.
        store.openForEntry(handed(otherId))
        apiClient.detailArrives(detail({ id: otherId }))
        apiClient.turn()
        verify(store.choose(store.rows.keyAt(1)))
        verify(!store.chosenMatchedNow)
        compare(store.buttonWords, "Use this title")
        compare(store.effectWords, "Elixir will take everything filed under The Long Tide to be the title you choose: "
                + "both of its files now, and this file on every later scan. This cannot be undone from here.")
    }

    // fix-match-11: the page's year stands in when the match now has none.
    function test_the_page_s_year_stands_in_for_a_match_with_none() {
        var store = openStore(detail({ current_match: { id: "m", kind: "movie", title: "The Long Tide", year: null } }))
        compare(store.matchedWords, "The Long Tide · 2024")
        verify(store.rows.get(0).matchedNow)
        store.year = 2023
        verify(!store.rows.get(0).matchedNow, "another year is another title")
        compare(store.rows.get(0).markWords, "Best guess")
    }

    // K4 and fix-n3: the server no longer waits for a choice: the page is told once per opening,
    // a turn later. Opened again from a list the page could not renew, it is told again.
    function test_an_entry_found_gone_is_told_once_per_opening() {
        var store = makeStore()
        var told = []
        store.gone.connect(function(id) { told.push({ id: id, scopes: apiClient.scopes.length }) })
        store.openForEntry(handed())
        apiClient.detailFails("review entry not found", undefined, { status: 404, code: "not_found" })
        apiClient.turn()
        verify(store.entryGone)
        tryCompare(told, "length", 1)
        compare(told[0].id, entryId)
        compare(told[0].scopes, 0, "not inside the client's answer")
        // Opened again, because the page's list still offers it: told again.
        store.openForEntry(handed())
        apiClient.detailFails("review entry not found", undefined, { status: 404, code: "not_found" })
        apiClient.turn()
        tryCompare(told, "length", 2)
        compare(told[1].id, entryId)
        told.splice(0, 1)
        // Another entry whose detail says it was applied elsewhere, said twice in one opening.
        store.openForEntry(handed(otherId))
        apiClient.detailArrives(detail({ id: otherId, status: "applied" }))
        apiClient.reviewDetailReceived(apiClient.foreign(detail({ id: otherId, status: "applied" })))
        apiClient.turn()
        tryCompare(told, "length", 2)
        wait(0)
        compare(told.length, 2)
        compare(told[1].id, otherId)
        // An apply refused because the entry is gone.
        var third = "11111111-2222-4333-8444-555555555555"
        store.openForEntry(handed(third))
        apiClient.detailArrives(detail({ id: third }))
        apiClient.turn()
        var ask = makeAsk(store)
        verify(store.choose(store.rows.keyAt(1)))
        ask.run(function() { store.apply() })
        apiClient.matchFails("review entry not found", undefined, { status: 404, code: "not_found" })
        apiClient.turn()
        verify(store.entryGone)
        tryCompare(told, "length", 3)
        compare(told[2].id, third)
        // Gone found and then a sign-out before the turn: nobody is told.
        var fourth = "22222222-3333-4444-8555-666666666666"
        store.openForEntry(handed(fourth))
        apiClient.detailArrives(detail({ id: fourth, status: "applied" }))
        apiClient.signOut()
        apiClient.turn()
        wait(0)
        compare(told.length, 3)
    }

    function test_a_choice_of_another_kind_is_shown_but_not_usable() {
        var mixed = detail()
        mixed.candidates.hypotheses.unshift(hypothesis(9, "The Long Tide", 2023, { tvdbSeries: "380001" }, 0.7, "series"))
        mixed.candidates.hypotheses.push(hypothesis(8, "Long Tide", 2022, { anilist: "150001" }, 0.3, "anime"))
        var store = openStore(mixed)
        compare(store.rows.count, 4)
        var show = store.rows.get(0)
        compare(show.kindWords, "TV show · 2023")
        verify(show.bestGuess, "the first is the best guess even when it cannot be used")
        verify(!show.usable)
        compare(show.reasonWords, "A different kind of title: cannot be used here.")
        compare(store.otherKindWords, "A different kind of title: cannot be used here.")
        compare(store.rows.get(3).kindWords, "Anime · 2022")
        verify(!store.rows.get(3).usable)
        verify(!store.choose(show.key))
        verify(store.choose(store.rows.keyAt(1)))
        verify(store.canApply)
        // The kind is the one the server files the title under, even when the page has none yet.
        store.kind = ""
        verify(!store.rows.get(0).usable)
        verify(store.rows.get(1).usable)
        verify(store.canApply)
        compare(store.libraryType, "movie")
    }

    function test_the_choice_is_the_person_s_and_survives_a_new_list() {
        var store = openStore()
        var road = store.rows.keyAt(1)
        verify(store.choose(road))
        compare(store.chosenKey, road)
        compare(store.chosenTitle, "Lighthouse Road")
        verify(store.rows.get(1).chosen)
        verify(!store.rows.get(0).chosen)
        verify(store.canApply)
        // Another file's sheet, then back: each keeps its own choice.
        store.openForEntry(handed(otherId))
        compare(store.chosenKey, "")
        verify(!store.canApply)
        apiClient.detailArrives(detail({ id: otherId }))
        apiClient.turn()
        compare(store.chosenKey, "")
        store.openForEntry(handed())
        compare(store.chosenKey, road)
        // A new list that no longer holds it: the choice goes with the row.
        apiClient.detailArrives(detail({ candidates: { hypotheses: [hypothesis(0, "The Long Tide", 2024, { imdb: "tt9900100" }, 0.6)] } }))
        apiClient.turn()
        compare(store.rows.count, 1)
        compare(store.chosenKey, "")
        verify(!store.canApply)
        // A key that is not a row chooses nothing.
        verify(!store.choose("nothing"))
    }

    function test_the_rows_are_updated_in_place() {
        var store = openStore()
        var firstKey = store.rows.keyAt(0)
        var secondKey = store.rows.keyAt(1)
        verify(store.choose(secondKey))
        store.loadDetail()
        apiClient.detailArrives(detail())
        apiClient.turn()
        compare(store.rows.keyAt(0), firstKey)
        compare(store.rows.keyAt(1), secondKey)
        verify(store.rows.get(1).chosen)
    }

    // ---- the sentence ----

    function test_the_sentence_counts_the_title_s_files() {
        var store = openStore(undefined, { fileCount: 1 })
        compare(store.effectWords, "Elixir will take everything filed under The Long Tide to be the title you choose: "
                + "its one file now, and this file on every later scan. This cannot be undone from here.")
        store.fileCount = 3
        compare(store.effectWords, "Elixir will take everything filed under The Long Tide to be the title you choose: "
                + "all 3 of its files now, and this file on every later scan. This cannot be undone from here.")
        store.fileCount = 0
        compare(store.effectWords, "Elixir will take everything filed under The Long Tide to be the title you choose: "
                + "all of its files now, and this file on every later scan. This cannot be undone from here.")
        // With no name from the page, the name the server files it under.
        store.title = ""
        compare(store.effectWords, "Elixir will take everything filed under The Long Tide to be the title you choose: "
                + "all of its files now, and this file on every later scan. This cannot be undone from here.")
    }

    // fix-n4: for a film the server's rule for later scans is keyed on this file's own name, and
    // keeps imdb, anilist and tvdb only. A choice known by tmdb alone saves a rule with no id,
    // so nothing is said of later scans.
    function test_for_a_film_known_by_tmdb_alone_nothing_is_said_of_later_scans() {
        var store = openStore(detail({ candidates: { hypotheses: [
            hypothesis(0, "The Long Tide", 2024, { imdb: "tt9900100", tmdb: "900100" }, 0.58),
            foundBy("tmdb", 1, "Tidewater", 2019, { tmdb: "9001" }, 0.5),
            foundBy("tvdb", 2, "Copper Sky", 2021, { tvdb: "41", tmdb: "9002" }, 0.4)
        ] } }))
        verify(store.choose(rowTitled(store, "Tidewater").key))
        compare(store.effectWords, "Elixir will take everything filed under The Long Tide to be the title you choose: "
                + "both of its files now. This cannot be undone from here.")
        // A tvdb id is kept by the rule.
        verify(store.choose(rowTitled(store, "Copper Sky").key))
        compare(store.effectWords, "Elixir will take everything filed under The Long Tide to be the title you choose: "
                + "both of its files now, and this file on every later scan. This cannot be undone from here.")
    }

    // fix-n4: for a show the server writes the ids onto the show, and keys its rule on the
    // show's folder.
    function test_for_a_show_the_sentence_is_about_all_its_files_now_and_later() {
        var store = openStore(detailOf("series", "Harbour", 2019, [
            foundBy("tvdb", 0, "Harbour Lights", 2020, { tvdbSeries: "71001" }, 0.6, "series")
        ]), { kind: "series", title: "Harbour", fileCount: 24 })
        compare(store.effectWords, "Elixir will take everything filed under Harbour to be the title you choose: "
                + "all 24 of its files, now and on every later scan. This cannot be undone from here.")
        verify(store.choose(store.rows.keyAt(0)))
        compare(store.effectWords, "Elixir will take everything filed under Harbour to be the title you choose: "
                + "all 24 of its files, now and on every later scan. This cannot be undone from here.")
    }

    // fix-match-3 and known N4: for anime the server writes the choice onto the season of this
    // file only, and its rule for later scans is keyed on the show's folder. No count of files.
    function test_for_anime_the_sentence_is_about_this_season() {
        var store = openStore(detailOf("anime", "Harbour", 2019, [
            foundBy("anilist", 0, "Harbour Lights", 2020, { anilist: "7001" }, 0.6, "anime")
        ]), { kind: "anime", title: "Harbour", fileCount: 24 })
        var words = "Elixir will take this season of Harbour to be the title you choose. "
                + "On later scans that goes for every file in the show's folder. This cannot be undone from here."
        compare(store.effectWords, words)
        verify(store.choose(store.rows.keyAt(0)))
        compare(store.effectWords, words)
        verify(store.effectWords.indexOf("24") < 0)
    }

    // fix-n2: anilist's rows are one per season, so the show's own title and year name its first
    // season, not this file's. For anime only a shared id marks the title it is matched to now,
    // and choosing a row always says what is done to the season.
    function test_for_anime_the_title_alone_does_not_mark_the_match_now() {
        var store = openStore(detailOf("anime", "Harbour", 2019, [
            foundBy("anilist", 0, "Harbour", 2019, { anilist: "7001" }, 0.6, "anime"),
            foundBy("anilist", 1, "Harbour Season 2", 2021, { anilist: "7002" }, 0.5, "anime")
        ]), { kind: "anime", title: "Harbour", year: 2019 })
        compare(rows(store).filter(function(row) { return row.matchedNow }).length, 0)
        verify(store.rows.get(0).bestGuess)
        compare(store.rows.get(0).markWords, "Best guess")
        verify(store.choose(store.rows.keyAt(0)))
        verify(!store.chosenMatchedNow)
        compare(store.buttonWords, "Use this title")
        compare(store.effectWords, "Elixir will take this season of Harbour to be the title you choose. "
                + "On later scans that goes for every file in the show's folder. This cannot be undone from here.")
        // An id the match shares does mark it.
        store.loadDetail()
        apiClient.detailArrives(detail({ current_match: { id: "s1", kind: "anime", title: "Harbour", year: 2019, anilist: "7002" },
            candidates: { hypotheses: [
                foundBy("anilist", 0, "Harbour", 2019, { anilist: "7001" }, 0.6, "anime"),
                foundBy("anilist", 1, "Harbour Season 2", 2021, { anilist: "7002" }, 0.5, "anime")
            ] } }))
        apiClient.turn()
        verify(!store.rows.get(0).matchedNow)
        verify(store.rows.get(1).matchedNow)
    }

    function test_a_file_filed_under_nothing() {
        var store = openStore(detail({ current_match: null, file: null }), { title: "" })
        compare(store.matchedWords, "Not matched to any title yet")
        compare(store.fileWords, "lt.2024.2160p.mkv")
        verify(store.choose(store.rows.keyAt(1)))
        verify(!store.canApply, "the server cannot change a file that is filed under nothing")
        compare(store.unlinkedWords, "This file is not filed under any title, so there is nothing here to change.")
    }

    // ---- applying ----

    function test_applying_sends_the_ids_in_the_server_spelling_and_closes_with_a_notice() {
        var show = detail({ current_match: { id: "s1", kind: "series", title: "The Long Tide", year: 2024 } })
        show.candidates = { hypotheses: [
            hypothesis(0, "The Long Tide", 2024, { tvdbSeries: "380001", imdb: "tt9900100" }, 0.58, "series"),
            hypothesis(1, "Lighthouse Road", 2025, { tvdbSeries: 380002, tvdbMovie: "", imdb: "tt9800500", anidb: "77", mal: "88" }, 0.52, "series")
        ] }
        var store = openStore(show, { kind: "series" })
        var ask = makeAsk(store)
        verify(!store.apply(), "nothing chosen: nothing is sent")
        verify(store.choose(store.rows.keyAt(1)))
        verify(ask.run(function() { store.apply() }))
        verify(!ask.run(function() { store.apply() }), "a second press while it is out sends nothing")
        compare(apiClient.sentTo("/api/v1/library/review/queue/" + entryId + "/apply"), 1)
        var sent = apiClient.lastRequest("applyMatch")
        compare(sent.ticket, ask.ticket)
        compare(apiClient.last("applyReviewMatch").args[0], entryId)
        compare(apiClient.last("applyReviewMatch").args[1], "series")
        compare(apiClient.last("applyReviewMatch").args[3], "")
        compare(sent.body, { library_type: "series", external_ids: { tvdbSeries: "380002", imdb: "tt9800500" } })
        verify(store.applyOut)
        // The server's plain "ok".
        apiClient.matchApplied()
        apiClient.turn()
        tryCompare(appliedSpy, "count", 1)
        compare(appliedSpy.signalArguments[0][0], "The Long Tide is now taken to be Lighthouse Road.")
        compare(store.appliedWords, "The Long Tide is now taken to be Lighthouse Road.")
        verify(ask.done)
        compare(ask.error, "")
        verify(!store.isOpen, "the sheet closes")
        verify(!store.applyOut)
        compare(store.applyFailure, "")
        // Told once, though the client said so and the ticket ended well.
        wait(0)
        compare(appliedSpy.count, 1)
        // The entry has left the list: opening it again from an older list says so, asks nothing.
        store.openForEntry(handed())
        compare(store.stage, "gone")
        compare(apiClient.sentTo("/api/v1/library/review/queue/" + entryId), 2)
    }

    // stand-in-v1: what the page hands in is the client's: read, never written into. A write into
    // the client's view would be lost and so could not be seen; this one test hands in a plain
    // object instead, on which a write would stick.
    function test_the_entry_handed_in_is_unchanged_after_an_apply() {
        var store = makeStore()
        var plain = queueEntry()
        store.openForEntry(plain)
        apiClient.detailArrives(detail())
        apiClient.turn()
        var ask = makeAsk(store)
        verify(store.choose(store.rows.keyAt(1)))
        verify(ask.run(function() { store.apply() }))
        apiClient.matchApplied()
        apiClient.turn()
        tryCompare(appliedSpy, "count", 1)
        compare(JSON.stringify(plain), JSON.stringify(queueEntry()))
    }

    function test_the_page_is_told_only_after_the_answer_s_turn() {
        var store = openStore()
        var ask = makeAsk(store)
        store.choose(store.rows.keyAt(1))
        ask.run(function() { store.apply() })
        // What the page does when told must not run inside the client's answer.
        var during = -1
        appliedSpy.target = null
        store.applied.connect(function() { during = apiClient.scopes.length })
        apiClient.matchApplied()
        compare(during, -1)
        apiClient.turn()
        tryVerify(function() { return during >= 0 })
        compare(during, 0)
    }

    function test_a_garbled_ok_is_still_an_ok() {
        var store = openStore()
        var ask = makeAsk(store)
        store.choose(store.rows.keyAt(1))
        ask.run(function() { store.apply() })
        apiClient.garbledAnswer()
        apiClient.turn()
        tryCompare(appliedSpy, "count", 1)
        verify(ask.done)
    }

    function test_applying_that_fails_says_why_and_try_again_sends_the_same() {
        var store = openStore()
        var ask = makeAsk(store)
        store.choose(store.rows.keyAt(1))
        ask.run(function() { store.apply() })
        apiClient.matchFails("library_type does not match current media item", undefined, { status: 400, code: "bad_request" })
        compare(store.applyFailure, "", "said when the press's ticket ends")
        apiClient.turn()
        compare(store.applyFailure, "Could not use this title. This file is filed under a different kind of title.")
        compare(ask.error, store.applyFailure)
        verify(ask.offersRetry)
        verify(store.isOpen, "the sheet stays open")
        compare(appliedSpy.count, 0)
        verify(!store.applyOut)
        // The words for the other refusals the server is known to give.
        compare(store.explainApply({ failures: [{ message: "external_ids must include at least one id", followUp: false }] }),
                "Could not use this title. Elixir knows no id for this title.")
        compare(store.explainApply({ failures: [{ message: "review entry not found", followUp: false }] }),
                "Could not use this title. This file no longer waits for a choice.")
        compare(store.explainApply({ failures: [{ message: "media file is not linked to a library item", followUp: false }] }),
                "Could not use this title. This file is not filed under any title.")
        compare(store.explainApply({ failures: [{ message: "Connection refused", followUp: false }] }),
                "Could not use this title. The server did not answer.")
        compare(store.explainApply({ cancelled: true, failures: [] }), "")
        // "Try again" sends the same and works.
        verify(ask.retry())
        compare(apiClient.sentTo("/api/v1/library/review/queue/" + entryId + "/apply"), 2)
        compare(store.applyFailure, "")
        compare(apiClient.lastRequest("applyMatch").body.external_ids, { imdb: "tt9800500", tmdb: "910500" })
        apiClient.matchApplied()
        apiClient.turn()
        tryCompare(appliedSpy, "count", 1)
    }

    function test_an_apply_that_never_answers_is_given_up_modestly() {
        var store = openStore(undefined, { applyLimit: 60 })
        var ask = makeAsk(store)
        compare(ask.limit, 60)
        store.choose(store.rows.keyAt(1))
        ask.run(function() { store.apply() })
        tryCompare(ask, "busy", false, 1000)
        compare(store.applyFailure, "No answer came. Check whether it happened before you try again.")
        verify(store.isOpen)
        // The answer comes after all: it is still this press's own, and it worked.
        apiClient.matchApplied()
        apiClient.turn()
        tryCompare(appliedSpy, "count", 1)
        compare(store.applyFailure, "")
    }

    function test_a_chosen_row_that_cannot_be_used_sends_nothing() {
        var mixed = detail()
        mixed.candidates.hypotheses.push(hypothesis(8, "Long Tide", 2022, { anilist: "150001" }, 0.3, "anime"))
        var store = openStore(mixed)
        verify(store.choose(store.rows.keyAt(0)))
        verify(!store.choose(store.rows.keyAt(2)))
        compare(store.chosenKey, store.rows.keyAt(0), "a refused choice leaves the last one")
        // While the detail is being asked for again, the button waits.
        store.loadDetail()
        verify(!store.canApply)
        verify(!store.apply())
        compare(apiClient.sentTo("/api/v1/library/review/queue/" + entryId + "/apply"), 0)
    }

    // ---- signing out and changing server ----

    function test_a_sign_out_mid_request_drops_everything() {
        var store = makeStore()
        store.openForEntry(handed())
        apiClient.signOut()
        verify(!store.isOpen)
        compare(store.stage, "closed")
        compare(store.rows.count, 0)
        apiClient.turn()                            // the cancelled end comes, and says nothing
        verify(!store.detailFailed)
        compare(store.detailReason, "")
        // Signed in again: a new person sees nothing of the last one's.
        apiClient.authToken = "token-2"
        compare(store.stage, "closed")
        compare(apiClient.sentTo("/api/v1/library/review/queue/"), 1)
    }

    function test_a_sign_out_while_applying_tells_nothing() {
        var store = openStore()
        var ask = makeAsk(store)
        verify(store.choose(store.rows.keyAt(1)))
        ask.run(function() { store.apply() })
        apiClient.signOut()
        apiClient.turn()
        wait(0)
        compare(appliedSpy.count, 0)
        compare(store.applyFailure, "")
        compare(ask.error, "")
        verify(!store.isOpen)
        compare(store.chosenKey, "")
        // The person's choices went with the sign-in.
        apiClient.authToken = "token-2"
        store.openForEntry(handed())
        apiClient.detailArrives(detail())
        apiClient.turn()
        compare(store.chosenKey, "")
    }

    function test_a_sign_in_that_runs_out_mid_request() {
        var store = makeStore()
        store.openForEntry(handed())
        apiClient.detailFails("invalid or expired token", undefined, { status: 401 })
        compare(apiClient.authToken, "")
        verify(!store.isOpen)
        apiClient.turn()
        verify(!store.detailFailed)
        compare(store.stage, "closed")
    }

    function test_a_request_that_waits_for_a_renewed_sign_in_is_still_answered() {
        apiClient.hasRefreshToken = true
        var store = makeStore()
        store.openForEntry(handed())
        apiClient.detailFails("invalid or expired token", undefined, { status: 401 })
        apiClient.turn()
        verify(store.detailLoading)
        apiClient.renewed("token-renewed")
        verify(store.isOpen, "a renewed sign-in is the same person")
        apiClient.detailArrives(detail())
        apiClient.turn()
        compare(store.stage, "ready")
        // A renewal that fails: the sign-in is gone and so is the sheet.
        store.loadDetail()
        apiClient.hasRefreshToken = true
        apiClient.detailFails("invalid or expired token", undefined, { status: 401 })
        apiClient.renewalFails("This device was signed out.")
        apiClient.turn()
        verify(!store.isOpen)
        verify(!store.detailFailed)
    }

    function test_another_server_drops_everything() {
        var store = openStore()
        verify(store.choose(store.rows.keyAt(1)))
        apiClient.changeServer("192.168.1.30:44301")
        verify(!store.isOpen)
        compare(store.rows.count, 0)
        compare(store.chosenKey, "")
        apiClient.turn()
        verify(!store.detailFailed)
        // The same address again changes nothing.
        store.openForEntry(handed())
        apiClient.changeServer("http://192.168.1.30:44301")
        verify(store.isOpen)
    }
}
