import QtQuick
import QtTest
import "support" as Support
import "../../src/qml/glasshouse/Plain.js" as Plain

// The stand-in for the client in the Find & Add tests, held to the real client's awkward ways.
// Each test asserts one way the real ApiClient has, so that nobody makes the stand-in kinder
// later: a store that falls for one of them must keep failing its own tests.
TestCase {
    id: testCase
    name: "FindClientStandIn"

    Component { id: clientMaker; Support.FindClient {} }

    property var client: null
    property var log: []
    property var finished: []

    function init() {
        client = createTemporaryObject(clientMaker, testCase)
        log = []
        finished = []
        var said = ["mediaFindResult", "mediaFindLoading", "mediaAddResult", "mediaAddLoading", "mediaScopePreview",
                    "mediaScopePreviewLoading", "mediaManagerPreferences", "authToken", "baseUrl"]
        said.forEach(function(name) {
            client[name + "Changed"].connect(function() { testCase.log.push(name) })
        })
        client.requestFailed.connect(function(endpoint, words) { testCase.log.push("failed " + endpoint + " " + words) })
        client.requestFailedDetailed.connect(function(endpoint, error) { testCase.log.push("detailed " + (error.code || "")) })
        client.logoutCompleted.connect(function() { testCase.log.push("logoutCompleted") })
        client.reviewQueueReceived.connect(function(list) { testCase.log.push("queue " + list.length) })
        client.reviewDetailReceived.connect(function(detail) { testCase.log.push("detail " + detail.id) })
        client.reviewApplied.connect(function(id) { testCase.log.push("applied " + id) })
        client.extensionsCatalogChanged.connect(function() { testCase.log.push("catalog") })
        client.authExpired.connect(function(words) { testCase.log.push("expired " + words) })
        client.requestFinished.connect(function(ticket, ok, result) {
            testCase.log.push("finished " + ticket)
            testCase.finished.push(result)
        })
    }
    function count(entry) {
        return log.filter(function(one) { return one === entry }).length
    }
    function ended(ticket) {
        for (var i = 0; i < finished.length; ++i) {
            if (finished[i].ticket === ticket) {
                return finished[i]
            }
        }
        return null
    }
    function search(words, kind) {
        var ticket = client.beginRequestTicket()
        client.findMedia(words, kind || "series", [])
        client.endRequestTicket(ticket)
        return ticket
    }
    readonly property var targets: ({
        searchProviders: [{ providerId: "p-search", label: "Cinemeta" }],
        managerCandidates: [{ providerId: "p-sonarr", label: "Sonarr" }],
        sourceCandidates: [{ providerId: "p-torrentio", label: "Torrentio" }],
        defaultManagerProviderId: null,
        preferredManagerProviderId: "p-sonarr"
    })
    function answerFor(words) {
        return { query: words, mediaType: "tv", results: [{ title: "Lantern Bay", year: 2024 }], providerErrors: [] }
    }

    // ---- searching ----

    // ApiClient.cpp:5133-5168: the choices of where an add goes, then the search from inside
    // that answer, both under the caller's ticket; the lists are merged into the result.
    function test_search_is_two_requests_under_one_ticket() {
        var ticket = client.beginRequestTicket()
        client.findMedia("  lantern ", "series", ["p1", " ", "p2"])
        client.endRequestTicket(ticket)
        compare(client.sentTo("/api/v1/find/targets?media_type=tv"), 1)
        compare(client.sentTo("/api/v1/find/search"), 0)
        compare(client.mediaFindLoading, true)

        compare(client.targetsArrive(targets), 0, "the ticket waits for the search")
        var second = client.lastRequest("search")
        compare(second.ticket, ticket)
        compare(second.followUp, true)
        compare(second.body, { mediaType: "tv", query: "lantern", providers: ["p1", "p2"] })
        compare(finished.length, 0)

        log = []
        compare(client.searchArrives(answerFor("lantern")), ticket)
        compare(log, ["mediaFindResult", "mediaFindLoading"], "the ticket's end is posted, never sent at once")
        client.turn()
        compare(log, ["mediaFindResult", "mediaFindLoading", "finished " + ticket])
        var result = client.mediaFindResult
        compare(result.query, "lantern")
        compare(result.mediaType, "tv")
        compare(result.results.length, 1)
        compare(result.managerProviders, targets.managerCandidates)
        compare(result.sourceProviders, targets.sourceCandidates)
        compare(result.preferredManagerProviderId, "p-sonarr")
        verify(result.defaultManagerProviderId === null)
        verify(!result.hasOwnProperty("defaultSourceProviderId"), "a key the first half lacks is not in the result")
        compare(ended(ticket).ok, true)
        compare(ended(ticket).requests, 2)
    }

    // 5104, 5192: the same answer twice tells nothing the second time, and the ticket still
    // ends ok.
    function test_same_search_answer_twice_gives_one_signal() {
        var first = search("lantern")
        client.searchAnswers(targets, answerFor("lantern"))
        var second = search("lantern")
        client.searchAnswers(targets, answerFor("lantern"))
        client.turn()
        compare(count("mediaFindResult"), 1)
        compare(ended(first).ok, true)
        compare(ended(second).ok, true)
    }

    // 5061-5117: no words sends only the first request, says the flag changed even when it was
    // already up, and replaces the results with none.
    function test_empty_query_sends_one_request_and_empties_the_result() {
        search("lantern")
        client.searchAnswers(targets, answerFor("lantern"))
        search("tide")                                   // out, the flag is up
        compare(client.mediaFindLoading, true)
        log = []
        var ticket = search("", "anime")
        compare(log, ["mediaFindLoading"], "told although it stayed up")
        compare(client.mediaFindLoading, true)
        compare(client.lastRequest("targets").path, "/api/v1/find/targets?media_type=anime")

        compare(client.targetsArrive(targets, ""), ticket)
        compare(client.sentTo("/api/v1/find/search"), 1, "no search for no words")
        compare(client.mediaFindResult.query, "")
        compare(client.mediaFindResult.mediaType, "anime")
        compare(client.mediaFindResult.results, [])
        compare(client.mediaFindResult.searchProviders, targets.searchProviders)
        compare(client.mediaFindLoading, false)
        client.turn()
        compare(ended(ticket).requests, 1)
    }

    // 5060, 5148, 5171: a newer call does not stop an older one. An older one whose first half
    // answers late never sends its search, and its ticket ends ok; an older search's answer is
    // dropped, and its ticket ends ok too.
    function test_older_search_is_dropped_but_its_ticket_ends_ok() {
        var older = search("lant")
        var newer = search("lantern")
        compare(client.sentTo("/api/v1/find/targets"), 2, "the newer call is sent beside the older")
        compare(client.targetsArrive(targets, "lant"), older)
        compare(client.sentTo("/api/v1/find/search"), 0)
        client.turn()
        compare(ended(older).ok, true)
        compare(ended(older).requests, 1)

        client.targetsArrive(targets, "lantern")
        var third = search("lanterns")
        client.targetsArrive(targets, "lanterns")
        log = []
        compare(client.searchArrives(answerFor("lantern"), "lantern"), newer)
        client.turn()
        compare(log, ["finished " + newer], "the answer is dropped")
        compare(ended(newer).ok, true)
        verify(client.mediaFindResult.query === undefined)
        compare(client.mediaFindLoading, true)
        client.searchArrives(answerFor("lanterns"))
        compare(client.mediaFindResult.query, "lanterns")
        client.turn()
        compare(ended(third).ok, true)
    }

    // 5200-5219 and 6801-6820: an older search's failure after a newer one was sent still
    // reaches the shared signals, detailed first, and fails its ticket; the flag stays up. A
    // failure of the search half is a followUp, so Plain.onlyFollowUps says the press worked.
    function test_older_search_failure_arrives_after_a_newer_one() {
        var older = search("lant")
        client.targetsArrive(targets, "lant")
        var newer = search("lantern")
        log = []
        compare(client.findFails("Add-on timed out.", "lant", { status: 502 }), older)
        client.turn()
        compare(log, ["detailed ", "failed /api/v1/find/search Add-on timed out.", "finished " + older])
        compare(client.mediaFindLoading, true, "the newer search is still out")
        var result = ended(older)
        compare(result.ok, false)
        compare(result.failures[0].endpoint, "/api/v1/find/search")
        compare(result.failures[0].followUp, true)
        compare(Plain.onlyFollowUps(result), true)

        log = []
        compare(client.findFails("Bad gateway.", "lantern"), newer)
        client.turn()
        compare(log, ["mediaFindLoading", "detailed ", "failed /api/v1/find/targets?media_type=tv Bad gateway.", "finished " + newer])
        compare(ended(newer).failures[0].followUp, false)
    }

    // 5133-5136: on a search the flag tells only when it goes up; it is one flag for all calls.
    function test_search_flag_is_shared_and_tells_only_when_it_goes_up() {
        search("lant")
        search("lantern")
        compare(count("mediaFindLoading"), 1)
        client.searchAnswers(targets, answerFor("lantern"), "lantern")
        compare(client.mediaFindLoading, false)
        verify(client.isOut(client.lastRequest("targets").id - 1), "the older search is still out")
        compare(count("mediaFindLoading"), 2)
    }

    // ---- where new titles come from ----

    // 5587-5605: every call sends, there is no guard, so a late answer overwrites a newer one;
    // the record tells only when it differs; the client normalises the server's spelling.
    function test_preferences_every_call_sends_and_a_late_answer_wins() {
        var first = client.beginRequestTicket()
        client.fetchManagerPreferences()
        client.endRequestTicket(first)
        var second = client.beginRequestTicket()
        client.fetchManagerPreferences()
        client.endRequestTicket(second)
        compare(client.sentTo("/api/v1/find/preferences"), 2)
        var olderId = client.lastRequest("preferences").id - 1

        var fresh = { preferences: { tvDefaultManagerProviderId: "p-sonarr" }, tvManagerCandidates: [{ providerId: "p-sonarr" }] }
        compare(client.preferencesArrive(fresh), second)
        client.turn()
        verify(ended(second).ok)
        compare(client.mediaManagerPreferences.preferences.seriesProviderId, "p-sonarr")
        compare(client.mediaManagerPreferences.seriesProviders, [{ providerId: "p-sonarr" }])
        compare(client.mediaManagerPreferences.preferences.streamHttpEgressPolicy, "auto_http_only")
        compare(client.mediaManagerPreferences.preferences.languagePreference, {})

        compare(client.preferencesArrive({ preferences: { tvDefaultManagerProviderId: null } }, olderId), first)
        verify(client.mediaManagerPreferences.preferences.seriesProviderId === null, "the older answer overwrote the newer")
        compare(count("mediaManagerPreferences"), 2)

        client.fetchManagerPreferences()
        client.preferencesArrive({ preferences: { tvDefaultManagerProviderId: null } })
        compare(count("mediaManagerPreferences"), 2, "the same record again tells nothing")
    }

    // 5999-6024: the save sends all six ids, an empty one as null, and the language only when
    // it holds something. 6042-6047: a streams rule with no value is refused in the call.
    function test_preferences_save_sends_all_six_ids() {
        client.updateManagerPreferences("m1", "", " ", "", "s2", "", ({}))
        compare(client.lastRequest("savePreferences").method, "PATCH")
        compare(client.lastRequest("savePreferences").body, {
            moviesDefaultManagerProviderId: "m1", tvDefaultManagerProviderId: null, animeDefaultManagerProviderId: null,
            moviesDefaultSourceProviderId: null, tvDefaultSourceProviderId: "s2", animeDefaultSourceProviderId: null
        })
        client.updateManagerPreferences("", "", "", "", "", "", { mode: "off" })
        compare(client.lastRequest("savePreferences").body.languagePreference, { mode: "off" })

        var ticket = client.beginRequestTicket()
        client.updateStreamHttpEgressPolicy("  ")
        client.endRequestTicket(ticket)
        compare(client.sentTo("/api/v1/find/preferences"), 2)
        compare(log, ["failed /api/v1/find/preferences Stream HTTP egress policy is required."])
        tryVerify(function() { return testCase.ended(ticket) !== null })
        compare(ended(ticket).requests, 0)
        compare(ended(ticket).failed, 1)
    }

    // ---- adding ----

    // 5238, 5373, 5525: one flag for the three kinds of add, raised only when down, and lowered
    // by whichever answers first while the other is still out.
    function test_add_flag_is_shared_and_lowered_by_the_first_answer() {
        var manager = client.beginRequestTicket()
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "p-sonarr", ({}))
        client.endRequestTicket(manager)
        var scoped = client.beginRequestTicket()
        client.addScopedMediaFromFind("series", { title: "Tidewater" }, "p-torrentio", { type: "season", seasonNumber: 1 }, "", ({}))
        client.endRequestTicket(scoped)
        compare(count("mediaAddLoading"), 1)

        compare(client.addAnswers({ intentId: "i-1", title: "Lantern Bay" }, "Lantern Bay"), manager)
        client.turn()
        compare(client.mediaAddLoading, false, "lowered while the scoped add is still out")
        verify(client.isOut(client.lastRequest("addScoped").id))
        client.addAnswers({ accepted: true, subscriptionId: "sub-2" })
        compare(count("mediaAddLoading"), 2)
        client.turn()
        compare(ended(scoped).ok, true)
    }

    // 5256, 5416, 5570: the same answer twice tells nothing, and each call is sent.
    function test_same_add_answer_twice_gives_one_signal() {
        var tickets = []
        for (var i = 0; i < 2; ++i) {
            var ticket = client.beginRequestTicket()
            client.addScopedMediaFromFind("series", { title: "Tidewater" }, "p-torrentio", { type: "entire_title" }, "", ({}))
            client.endRequestTicket(ticket)
            client.addAnswers({ accepted: true, subscriptionId: "sub-2", requestMode: "one_shot", status: "queued" })
            tickets.push(ticket)
        }
        compare(client.sentTo("/api/v1/find-media/scoped-add"), 2)
        compare(count("mediaAddResult"), 1)
        client.turn()
        compare(ended(tickets[0]).ok, true)
        compare(ended(tickets[1]).ok, true)
    }

    // 5284-5288, 5503-5509: an add with no title, or a scoped add with no source, is refused
    // inside the call: nothing sent, the flag untouched, requestFailed at once, and the ticket
    // ends a turn later with ok false and requests 0. A title that is there but empty wins over
    // a name.
    function test_add_refusals_send_nothing() {
        var ticket = client.beginRequestTicket()
        client.addMediaToAcquisition("series", { title: "", name: "Tidewater" }, ({}))
        compare(log, ["failed /api/v1/find/acquisition Title is required."])
        client.endRequestTicket(ticket)
        compare(finished.length, 0, "never inside the call")
        tryVerify(function() { return testCase.ended(ticket) !== null })
        compare(ended(ticket), { ticket: ticket, ok: false, requests: 0, failed: 1, cancelled: false, notSent: false,
                                 failures: [{ endpoint: "/api/v1/find/acquisition", message: "Title is required.", followUp: false }] })

        var scoped = client.beginRequestTicket()
        client.addScopedMediaFromFind("series", { title: "Tidewater" }, "  ", { type: "entire_title" }, "", ({}))
        client.endRequestTicket(scoped)
        tryVerify(function() { return testCase.ended(scoped) !== null })
        compare(ended(scoped).failures[0].message, "Install or enable an acquisition source before adding scoped media.")
        compare(client.requests.length, 0)
        compare(client.mediaAddLoading, false)
        compare(count("mediaAddLoading"), 0)
    }

    // 5390-5414, 5545-5568: what the client adds to an add's answer, and what it sends.
    function test_add_answers_carry_what_the_client_adds() {
        client.addMediaToAcquisition("tv", { title: "Lantern Bay", year: "2024", externalIds: { tvdbSeries: "77" } },
                                     { sourceProviderId: " p-t ", routePolicy: "", requestMode: "one_shot", targets: [{ targetKey: "S01E01" }] })
        compare(client.lastRequest("addToAcquisition").body, {
            mediaType: "series", title: "Lantern Bay", year: 2024, externalIds: { tvdbSeries: "77" },
            sourceProviderId: "p-t", requestMode: "one_shot", targets: [{ targetKey: "S01E01" }]
        })
        client.addAnswers({ created: true, existing: false, detail: { subscription: { subscriptionId: "sub-1" } } })
        var added = client.mediaAddResult
        compare(added.intentId, "sub-1")
        compare(added.intent_id, "sub-1")
        compare(added.title, "Lantern Bay")
        compare(added.mediaType, "series")
        compare(added.requestMode, "monitored", "the subscription's, not what was sent")
        compare(added.requestScope, "subscription")
        compare(added.oneShot, false)
        compare(added.nativeAcquisition, true)
        compare(added.managerLabel, "Elixir acquisition")

        client.addScopedMediaFromFind("anime", { name: "Starling Protocol", year: 2025 }, "p-t", { type: "season", seasonNumber: 1 }, "", { mode: "prefer_dub", language: "en" })
        compare(client.lastRequest("addScoped").body.result, { name: "Starling Protocol", year: 2025, kind: "anime", title: "Starling Protocol" })
        compare(client.lastRequest("addScoped").body.animeAudioPreference, { mode: "prefer_dub", language: "en" })
        client.addAnswers({ accepted: true, subscriptionId: "sub-3", requestScope: "season" })
        compare(client.mediaAddResult.intentId, "sub-3")
        compare(client.mediaAddResult.title, "Starling Protocol")
        compare(client.mediaAddResult.requestMode, "one_shot")
        compare(client.mediaAddResult.scopedFindMedia, true)

        client.addMediaToManager("series", { title: "Tidewater" }, "", ({}))
        compare(client.lastRequest("addToManager").body, { mediaType: "tv", item: { title: "Tidewater" } })
        client.addAnswers({ operationId: "op-1", intentId: "i-9", managerLabel: "Sonarr" })
        compare(client.mediaAddResult, { operationId: "op-1", intentId: "i-9", managerLabel: "Sonarr" })
    }

    // ---- failures ----

    // 6801-6820: the request's own handler, then requestFailedDetailed with the server's code,
    // then requestFailed, then the ticket. With no server address a request fails in the call.
    function test_failure_signals_and_their_order() {
        var ticket = client.beginRequestTicket()
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.endRequestTicket(ticket)
        var detail = null
        client.requestFailedDetailed.connect(function(endpoint, error) { detail = error })
        log = []
        client.addFails("Choose a manager.", undefined, { status: 409, code: "manager_selection_required", details: { candidates: ["a", "b"] } })
        client.turn()
        compare(log, ["mediaAddLoading", "detailed manager_selection_required", "failed /api/v1/find/add Choose a manager.", "finished " + ticket])
        compare(detail, { endpoint: "/api/v1/find/add", status: 409, code: "manager_selection_required",
                          message: "Choose a manager.", details: { candidates: ["a", "b"] } })
        compare(ended(ticket).failures, [{ endpoint: "/api/v1/find/add", message: "Choose a manager.", followUp: false }])

        client.baseUrl = ""
        log = []
        var none = search("lantern")
        compare(log, ["mediaFindLoading", "mediaFindLoading", "detailed base_url_missing",
                      "failed /api/v1/find/targets?media_type=tv Base URL is not set."])
        tryVerify(function() { return testCase.ended(none) !== null })
        compare(ended(none).ok, false)
        compare(ended(none).requests, 1)
    }

    // A good status whose body is not what the client expects: the client's own words, with
    // the path as it names it, and no detailed signal (5084-5089).
    function test_odd_answer_says_the_clients_own_words() {
        var ticket = search("lantern")
        log = []
        client.oddAnswer()
        client.turn()
        compare(log, ["mediaFindLoading", "failed /api/v1/find/targets Targets response was not an object.", "finished " + ticket])
    }

    // ---- how much of a show ----

    // 5449-5451: emptied and told before every request, even when already empty; the flag
    // tells only when it goes up; an answer that equals the held one tells nothing.
    function test_preview_is_emptied_before_each_request() {
        client.fetchFindMediaScopePreview("series", { title: "Tidewater" }, "p-t")
        compare(log, ["mediaScopePreview", "mediaScopePreviewLoading"])
        compare(client.lastRequest("preview").body, { mediaType: "series", result: { title: "Tidewater", kind: "series" }, providerId: "p-t" })
        client.previewArrives({ seasons: [{ seasonNumber: 1 }] })
        compare(client.mediaScopePreview.seasons.length, 1)

        log = []
        client.fetchFindMediaScopePreview("series", { title: "Tidewater" }, "p-t")
        compare(client.mediaScopePreview, {})
        compare(log, ["mediaScopePreview", "mediaScopePreviewLoading"])
        log = []
        client.fetchFindMediaScopePreview("series", { title: "Tidewater" }, "p-t")
        compare(log, ["mediaScopePreview"], "told although it was already empty, and the flag was already up")
        client.previewArrives({})
        compare(log, ["mediaScopePreview", "mediaScopePreviewLoading"], "an empty answer tells nothing more")
    }

    // 5461, 5486: an older preview's answer is dropped, its failure is not, and the flag is left
    // to the newer one.
    function test_older_preview_success_dropped_failure_kept() {
        var older = client.beginRequestTicket()
        client.fetchFindMediaScopePreview("series", { title: "Tidewater" }, "p-t")
        client.endRequestTicket(older)
        var olderId = client.lastRequest("preview").id
        var middle = client.beginRequestTicket()
        client.fetchFindMediaScopePreview("series", { title: "Tidewater" }, "p-t")
        client.endRequestTicket(middle)
        var middleId = client.lastRequest("preview").id
        client.fetchFindMediaScopePreview("series", { title: "Tidewater" }, "p-u")

        compare(client.previewArrives({ seasons: [1] }, olderId), older)
        compare(client.mediaScopePreview, {})
        client.turn()
        compare(ended(older).ok, true)
        log = []
        compare(client.previewFails("Listings timed out.", middleId), middle)
        client.turn()
        compare(log, ["detailed ", "failed /api/v1/find-media/scope-preview Listings timed out.", "finished " + middle])
        compare(client.mediaScopePreviewLoading, true)
    }

    // ---- Fix match ----

    // 1882-1954: the list is told every time; a detail carries no id of the request, and an
    // empty id sends nothing; a match is answered with a plain "ok", which ends the ticket ok;
    // an empty id is refused in the call.
    function test_review_calls() {
        client.fetchReviewQueue("pending", 200, 0)
        compare(client.lastRequest("reviewQueue").path, "/api/v1/library/review/queue?status=pending&limit=200")
        client.queueArrives([{ id: "r1" }])
        client.fetchReviewQueue("pending", 200, 0)
        client.queueArrives([{ id: "r1" }])
        compare(count("queue 1"), 2)

        var nothing = client.beginRequestTicket()
        client.fetchReviewQueueDetail("  ")
        client.endRequestTicket(nothing)
        tryVerify(function() { return testCase.ended(nothing) !== null })
        compare(ended(nothing).notSent, true)
        compare(client.sentTo("/api/v1/library/review/queue/"), 0)

        client.fetchReviewQueueDetail("r1")
        client.fetchReviewQueueDetail("r2")
        log = []
        client.detailArrives({ id: "r1", candidates: { hypotheses: [] } }, "r1")
        compare(log, ["detail r1"], "the older entry's answer is told too")

        var ticket = client.beginRequestTicket()
        client.applyReviewMatch("r1", " movie ", { imdb: "tt1", tvdbSeries: "", tmdb: null, tvdbMovie: 55 }, "")
        client.endRequestTicket(ticket)
        compare(client.lastRequest("applyMatch").path, "/api/v1/library/review/queue/r1/apply")
        compare(client.lastRequest("applyMatch").body, { library_type: "movie", external_ids: { imdb: "tt1", tvdbMovie: 55 } })
        log = []
        compare(client.matchApplied(), ticket)
        client.turn()
        compare(log, ["applied r1", "finished " + ticket])
        compare(ended(ticket).ok, true)

        var refused = client.beginRequestTicket()
        client.applyReviewMatch("", "movie", { imdb: "tt1" }, "")
        client.endRequestTicket(refused)
        tryVerify(function() { return testCase.ended(refused) !== null })
        compare(ended(refused).ok, false)
        compare(ended(refused).requests, 0)
        compare(ended(refused).failures[0].endpoint, "/api/v1/library/review/queue/:id/apply")
    }

    // ---- sign-out and a change of server ----

    // 1125-1140, 6627-6672: every request out is dropped and its ticket ends cancelled with no
    // failure, after the sign-in is forgotten; the flags stay up; nothing held is emptied; a
    // late answer finds nothing.
    function test_sign_out_cancels_the_tickets_and_leaves_the_flags_up() {
        search("lantern")
        client.searchAnswers(targets, answerFor("lantern"))
        var searching = search("tide")
        var adding = client.beginRequestTicket()
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.endRequestTicket(adding)
        var previewing = client.beginRequestTicket()
        client.fetchFindMediaScopePreview("series", { title: "Lantern Bay" }, "p-t")
        client.endRequestTicket(previewing)
        client.turn()

        log = []
        finished = []
        client.signOut()
        compare(log, ["authToken", "logoutCompleted"])
        client.turn()
        compare(log, ["authToken", "logoutCompleted", "finished " + searching, "finished " + adding, "finished " + previewing])
        for (var i = 0; i < finished.length; ++i) {
            compare(finished[i].ok, false)
            compare(finished[i].cancelled, true)
            compare(finished[i].failures, [])
        }
        compare(client.mediaFindLoading, true)
        compare(client.mediaAddLoading, true)
        compare(client.mediaScopePreviewLoading, true)
        compare(client.mediaFindResult.query, "lantern", "kept")
        compare(client.authToken, "")

        compare(client.targetsArrive(targets), 0)
        compare(client.addAnswers({ intentId: "late" }), 0)
        compare(client.mediaAddResult, {})
    }

    // 6604-6623: a request waiting for a renewed sign-in runs its own failure handler and fails
    // on the shared signals with "Signed out.", before the sign-in is forgotten; that failure is
    // not counted under its ticket, which ends cancelled.
    function test_sign_out_fails_requests_waiting_for_a_renewal() {
        var adding = client.beginRequestTicket()
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.endRequestTicket(adding)
        log = []
        client.signOut({ renewing: [client.lastRequest("addToManager").id] })
        client.turn()
        compare(log, ["mediaAddLoading", "detailed auth_refresh_failed", "failed /api/v1/find/add Signed out.",
                      "authToken", "logoutCompleted", "finished " + adding])
        compare(ended(adding).cancelled, true)
        compare(ended(adding).failures, [])
    }

    // 501-511: a change of server drops everything as a sign-out does, with no logoutCompleted.
    function test_change_of_server_cancels_the_tickets() {
        client.fetchFindMediaScopePreview("series", { title: "Lantern Bay" }, "p-t")
        var ticket = search("lantern")
        log = []
        client.changeServer("http://10.0.0.5:44301")
        client.turn()
        compare(log, ["authToken", "baseUrl", "finished " + ticket])
        compare(ended(ticket).cancelled, true)
        compare(client.mediaFindLoading, true)
        compare(client.mediaScopePreviewLoading, true)
    }

    // ---- tickets ----

    // Tickets.cpp:93-108: what a slot starts from inside an answer's signals joins the answer's
    // ticket as a followUp, and the ticket waits for it.
    function test_request_started_inside_an_answer_joins_its_ticket() {
        var once = true
        client.mediaAddResultChanged.connect(function() {
            if (once) {
                once = false
                client.fetchManagerPreferences()
            }
        })
        var ticket = client.beginRequestTicket()
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.endRequestTicket(ticket)
        compare(client.addAnswers({ intentId: "i-1" }), 0)
        compare(client.lastRequest("preferences").ticket, ticket)
        compare(client.lastRequest("preferences").followUp, true)
        compare(client.preferencesArrive({ preferences: {} }), ticket)
        client.turn()
        compare(ended(ticket).requests, 2)
    }

    // 1956-1972: only the newest catalogue's answer is taken, and it tells only when it differs.
    function test_older_catalogue_answer_is_dropped() {
        client.fetchExtensionsCatalog()
        var olderId = client.lastRequest("catalog").id
        client.fetchExtensionsCatalog()
        client.catalogArrives({ installed: [{ extension_id: "old" }] }, olderId)
        compare(client.extensionsInstalled, [])
        client.catalogArrives({ installed: [{ extension_id: "new" }] })
        client.fetchExtensionsCatalog()
        client.catalogArrives({ installed: [{ extension_id: "new" }] })
        compare(count("catalog"), 1)
        compare(client.extensionsInstalled, [{ extension_id: "new" }])
    }

    // ---- the event loop ----

    // Tickets.cpp:162-163: a ticket's end is posted, so whatever else happens in that turn has
    // happened when it arrives. Two adds answered in one turn: the first add's ticket ends with
    // the second add's answer in mediaAddResult.
    function test_an_end_arrives_after_the_rest_of_its_turn() {
        var first = client.beginRequestTicket()
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "p-sonarr", ({}))
        client.endRequestTicket(first)
        var second = client.beginRequestTicket()
        client.addMediaToAcquisition("tv", { title: "Tidewater" }, ({}))
        client.endRequestTicket(second)
        var seen = ""
        client.requestFinished.connect(function(ticket) {
            if (ticket === first) {
                seen = client.mediaAddResult.title
            }
        })
        compare(client.addAnswers({ intentId: "i-1", title: "Lantern Bay" }, "Lantern Bay"), first)
        compare(client.addAnswers({ detail: { subscription: { subscriptionId: "sub-2" } } }, "Tidewater"), second)
        compare(finished.length, 0)
        compare(client.turn(), 4, "two ends begun by nobody's hand, and two ends of tickets")
        compare(seen, "Tidewater", "the first add's ticket ends with the second add's answer held")
        compare(log.filter(function(one) { return one.indexOf("finished") === 0 }), ["finished " + first, "finished " + second])

        // The same by itself, with no turn() in the test.
        var third = client.beginRequestTicket()
        client.fetchManagerPreferences()
        client.endRequestTicket(third)
        client.preferencesArrive({ preferences: {} })
        compare(ended(third), null)
        tryVerify(function() { return testCase.ended(third) !== null })
    }

    // Tickets.cpp:56-57: a ticket nobody ends is ended a turn later; what is sent after that is
    // not under it.
    function test_a_ticket_nobody_ends_ends_by_itself() {
        var ticket = client.beginRequestTicket()
        client.fetchManagerPreferences()
        client.turn()
        client.fetchReviewQueue("pending", 50, 0)
        compare(client.lastRequest("reviewQueue").ticket, 0)
        compare(client.preferencesArrive({ preferences: {} }), ticket)
        client.turn()
        compare(ended(ticket).ok, true)
        compare(ended(ticket).requests, 1)

        var empty = client.beginRequestTicket()
        client.turn()
        client.turn()
        compare(ended(empty).notSent, true)
    }

    // TicketClient's answer() is for DownloadsClient's calls only: it never ends a ticket of a
    // find call, and its end is posted too.
    function test_answer_never_ends_a_find_ticket() {
        var find = search("lantern")
        var downloads = client.beginRequestTicket()
        client.fetchMediaAcquisition(12)
        client.endRequestTicket(downloads)
        compare(client.answer(undefined, find), 0)
        compare(client.downloadsArrive({ items: [], updatedAt: "1" }), downloads)
        compare(finished.length, 0)
        client.turn()
        compare(ended(downloads).ok, true)
        compare(ended(find), null, "the search is still out")
        compare(client.answer(), 0, "nothing but the search is waiting")
    }

    // ---- what the client holds ----

    // The client compares an answer with its own copy, not with what a page holds: changing
    // the object read from mediaFindResult does not make the same answer tell again.
    function test_the_client_compares_with_its_own_copy() {
        search("lantern")
        client.searchAnswers(targets, answerFor("lantern"))
        var read = client.mediaFindResult
        read.query = "changed by a page"
        compare(read.query, "lantern", "and such a change is lost anyway")
        try { read.results.push({ title: "Not from the server" }) } catch (refused) {}
        compare(client.mediaFindResult.results.length, 1)
        search("lantern")
        client.searchAnswers(targets, answerFor("lantern"))
        compare(count("mediaFindResult"), 1)

        client.fetchFindMediaScopePreview("series", { title: "Tidewater" }, "p-t")
        client.previewArrives({ seasons: [1] })
        try { client.mediaScopePreview.seasons.push(2) } catch (refusedToo) {}
        client.fetchFindMediaScopePreview("series", { title: "Tidewater" }, "p-t")
        log = []
        client.previewArrives({ seasons: [1] })
        compare(log, ["mediaScopePreview", "mediaScopePreviewLoading"], "emptied before, so told again")
        compare(client.mediaScopePreview.seasons, [1])
    }

    // ---- answers the client cannot read ----

    // 6457-6476: a body that is not JSON fails on both signals with invalid_json and lowers the
    // flag; a match takes any body as its "ok". A body of the wrong shape gets the client's own
    // words.
    function test_garbled_and_odd_answers() {
        var ticket = search("lantern")
        log = []
        compare(client.garbledAnswer(), ticket)
        client.turn()
        compare(log, ["mediaFindLoading", "detailed invalid_json",
                      "failed /api/v1/find/targets?media_type=tv Invalid JSON: illegal value", "finished " + ticket])

        client.applyReviewMatch("r1", "movie", { imdb: "tt1" }, "")
        log = []
        client.garbledAnswer()
        compare(log, ["applied r1"])

        client.fetchReviewQueue("pending", 50, 0)
        log = []
        client.oddAnswer()
        compare(log, ["failed /api/v1/library/review/queue Review queue response was not a list."])
    }

    // ---- a sign-in that runs out ----

    // 6441-6447: a 401 with no way to renew forgets the sign-in and says so before the request's
    // own failure; every other request stays out and still answers, after the sign-in is gone.
    function test_a_sign_in_that_runs_out_mid_request() {
        var searching = search("lantern")
        var adding = client.beginRequestTicket()
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.endRequestTicket(adding)
        log = []
        compare(client.addFails("Not signed in.", undefined, { status: 401 }), adding)
        compare(log, ["authToken", "expired Not signed in.", "mediaAddLoading", "detailed ", "failed /api/v1/find/add Not signed in."])
        compare(client.authToken, "")
        compare(client.searchAnswers(targets, answerFor("lantern")), searching)
        compare(client.mediaFindResult.query, "lantern", "an answer after the sign-in is gone is still taken")
        client.turn()
        compare(ended(searching).ok, true)
        compare(ended(adding).ok, false)
    }

    // 6420-6426, 6574-6623: with a refresh token a 401 waits for a renewed sign-in, saying
    // nothing. A failed renewal fails it under its own ticket; a renewal sends it again.
    function test_a_request_waiting_for_a_renewed_sign_in() {
        client.hasRefreshToken = true
        var adding = client.beginRequestTicket()
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.endRequestTicket(adding)
        log = []
        compare(client.addFails("Expired.", undefined, { status: 401 }), 0)
        compare(log, [])
        compare(client.refreshInFlight, true)
        compare(client.addAnswers({ intentId: "i-1" }), 0, "not answered while it waits")
        compare(client.renewalFails("Session ended."), 1)
        client.turn()
        compare(log, ["authToken", "mediaAddLoading", "detailed auth_refresh_failed", "failed /api/v1/find/add Session ended.",
                      "expired Session ended.", "finished " + adding])
        compare(ended(adding).failures, [{ endpoint: "/api/v1/find/add", message: "Session ended.", followUp: false }])

        client.authToken = "token"
        client.hasRefreshToken = true
        var again = client.beginRequestTicket()
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.endRequestTicket(again)
        client.addFails("Expired.", undefined, { status: 401 })
        client.renewed("token-2")
        compare(client.authToken, "token-2")
        compare(client.addAnswers({ intentId: "i-2" }), again)
        client.turn()
        compare(ended(again).ok, true)

        // A sign-out while one waits: it fails on the shared signals, not under its ticket.
        var third = client.beginRequestTicket()
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.endRequestTicket(third)
        client.addFails("Expired.", undefined, { status: 401 })
        log = []
        client.signOut()
        client.turn()
        compare(log, ["mediaAddLoading", "detailed auth_refresh_failed", "failed /api/v1/find/add Signed out.",
                      "authToken", "logoutCompleted", "finished " + third])
        compare(ended(third).failures, [])
        compare(ended(third).cancelled, true)
    }

    // A 401 to a request that went out with no sign-in says nothing about a sign-in: it fails as
    // an ordinary request, nothing is forgotten and nobody is told the sign-in ended. What counts
    // is the sign-in when the request was sent, not when it is answered.
    function test_a_401_to_a_request_sent_with_no_sign_in_is_an_ordinary_failure() {
        client.authToken = ""
        var adding = client.beginRequestTicket()
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.endRequestTicket(adding)
        log = []
        compare(client.addFails("missing bearer token", undefined, { status: 401 }), adding)
        compare(log, ["mediaAddLoading", "detailed ", "failed /api/v1/find/add missing bearer token"])
        compare([client.homeRole, client.activeProfileName], ["owner", "Sam"], "nothing is forgotten")
        client.turn()
        compare(ended(adding).ok, false)
        compare(ended(adding).failures, [{ endpoint: "/api/v1/find/add", message: "missing bearer token", followUp: false }])

        // Sent unsigned, answered after a sign-in came: still only that request's failure.
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.authToken = "token-2"
        log = []
        client.addFails("missing bearer token", undefined, { status: 401 })
        compare(log, ["mediaAddLoading", "detailed ", "failed /api/v1/find/add missing bearer token"])
        compare(client.authToken, "token-2", "the new sign-in is kept")
    }

    // A request sent with a sign-in and refused 401 with no way to renew: the server ended the
    // sign-in it carried. That holds even when the sign-in was let go by hand before the answer.
    function test_a_401_to_a_request_sent_signed_in_still_signs_out() {
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.authToken = ""
        log = []
        client.addFails("revoked", undefined, { status: 401 })
        compare(log, ["expired revoked", "mediaAddLoading", "detailed ", "failed /api/v1/find/add revoked"])
        compare([client.homeRole, client.activeProfileName], ["", ""], "the sign-in is forgotten")
    }

    // The sign-in a request carried is noted again each time it is sent. Sent unsigned, then
    // after a sign-in its 401 waits for a renewal and it is sent again carrying the renewed
    // sign-in; refused again, that sending signs out.
    function test_a_request_sent_again_after_a_renewal_is_judged_by_that_sending() {
        client.authToken = ""
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.authToken = "token-1"
        client.hasRefreshToken = true
        log = []
        compare(client.addFails("missing bearer token", undefined, { status: 401 }), 0)
        compare(log, [])
        client.renewed("token-2")
        log = []
        client.addFails("revoked", undefined, { status: 401 })
        compare(log, ["authToken", "expired revoked", "mediaAddLoading", "detailed ", "failed /api/v1/find/add revoked"])
        compare(client.authToken, "")
    }

    // ---- more orders ----

    // 5148: two searches out, the newer answered first: the older one's late first half is
    // dropped, its search is never sent, and both tickets end ok.
    function test_two_searches_answered_newest_first() {
        var older = search("lant")
        var newer = search("lantern")
        client.searchAnswers(targets, answerFor("lantern"), "lantern")
        compare(client.targetsArrive(targets, "lant"), older)
        compare(client.sentTo("/api/v1/find/search"), 1)
        compare(client.mediaFindResult.query, "lantern")
        client.turn()
        compare(ended(older).ok, true)
        compare(ended(newer).ok, true)
    }

    // 1974-1990: a look for new add-ons shares the list's counter, so an older list's answer is
    // dropped behind it.
    function test_a_look_for_add_ons_drops_an_older_list() {
        client.fetchExtensionsCatalog()
        var listId = client.lastRequest("catalog").id
        client.refreshExtensionsCatalog()
        compare(client.lastRequest("catalogRefresh").path, "/api/v1/extensions/registries/refresh")
        client.catalogArrives({ installed: [{ extension_id: "old" }] }, listId)
        compare(client.extensionsInstalled, [])
        client.catalogArrives({ installed: [{ extension_id: "fresh" }] })
        compare(client.extensionsInstalled, [{ extension_id: "fresh" }])
    }

    // 6248-6270: the address is taken as the client keeps it; the same one again does nothing.
    function test_change_of_server_takes_the_address_as_the_client_does() {
        var ticket = search("lantern")
        client.changeServer("http://192.168.1.20:44301/")
        compare(client.authToken, "token", "the same server: nothing dropped")
        client.changeServer("10.0.0.5:44301/setup")
        compare(client.baseUrl, "http://10.0.0.5:44301")
        client.turn()
        compare(ended(ticket).cancelled, true)
    }

    // Lists from the real client are not JavaScript arrays to Array.isArray, though they work as
    // arrays in every other way. (Measured in the real app: see FindClient.foreign.)
    function test_lists_handed_out_are_not_javascript_arrays() {
        search("meadow", "movie")
        client.searchAnswers({ searchProviders: [{ providerId: "s1", label: "Radarr" }], managerCandidates: [], sourceCandidates: [] },
                             { query: "meadow", mediaType: "movies", providerErrors: [],
                               results: [{ title: "Iron Meadow", year: 2017, externalIds: { imdb: "tt1" }, sourceProviderIds: ["s1"] }] })
        var held = client.mediaFindResult
        verify(!Array.isArray(held.results), "a list in a property is not a JavaScript array")
        verify(held.results instanceof Array)
        compare(held.results.length, 1)
        compare(held.results[0].title, "Iron Meadow")
        verify(!Array.isArray(held.results[0].sourceProviderIds), "nor is a list inside one of its items")
        verify(!Array.isArray(held.searchProviders))
        // It still works as a list in every other way.
        compare(held.results.map(function(one) { return one.year })[0], 2017)
        verify(Array.isArray(held.results.slice()))
        verify(Array.isArray(held.results.filter(function() { return true })))
        compare(JSON.stringify(held.results[0].sourceProviderIds), "[\"s1\"]")
        var keys = []
        for (var key in held.results) keys.push(key)
        compare(keys.join(","), "0")
        compare(Object.keys(held.results).join(","), "0")
        compare(held.results.concat([{ title: "Second" }]).length, 2)
        verify(Array.isArray(held.results.concat([])))
        // Each read of an item is a fresh object, and a write into what was handed out is lost.
        verify(held.results[0] !== held.results[0], "an item cannot be found again by identity")
        var one = held.results[0]
        one.shown = true
        verify(one.shown === undefined, "a write into an item is lost")
        held.mine = 1
        verify(held.mine === undefined, "and so is a write into the answer itself")
        one.title = "Another"
        compare(one.title, "Iron Meadow")
        var list = held.results
        try { list.push({ title: "Third" }) } catch (refused) {}
        compare(list.length, 1, "a push does not make the list longer")
        compare(held.results.length, 1)
        // A copy is the store's own, and takes writes.
        var mine = held.results.slice()
        mine.push({ title: "Third" })
        compare(mine.length, 2)
        var whole = JSON.parse(JSON.stringify(held))
        verify(Array.isArray(whole.results))
        compare(whole.results[0].externalIds.imdb, "tt1")
        // An object stays a plain object.
        compare(typeof held.results[0].externalIds, "object")
        verify(!(held.results[0].externalIds instanceof Array))
        // The engine's concat spreads the client's lists, in both forms.
        compare([].concat(held.results).length, 1)
        compare([].concat(held.results)[0].title, "Iron Meadow")
        compare([].concat([0], held.results, [2]).length, 3)
    }

    // Fact (d), measured in the real app: what was kept from a property of the client is a
    // window onto the property, not a snapshot. After the next answer the kept answer, its list
    // and even its kept item read the new answer; where the new answer has nothing, they read
    // nothing. Only a copy keeps what it was.
    function test_what_was_kept_from_a_property_reads_the_next_answer() {
        search("lighthouse", "movie")
        client.searchAnswers(targets, { query: "lighthouse", mediaType: "movies", providerErrors: [],
                                        results: [{ title: "Lighthouse Road", year: 2019, externalIds: { imdb: "tt9" } },
                                                  { title: "Harbour Lights", year: 2001 }] })
        var kept = client.mediaFindResult
        var keptList = kept.results
        var keptItem = keptList[0]
        var keptIds = keptItem.externalIds
        var copied = JSON.parse(JSON.stringify(kept))
        compare(keptItem.title, "Lighthouse Road")

        search("copper", "series")
        client.searchAnswers(targets, { query: "copper", mediaType: "tv", providerErrors: [],
                                        results: [{ title: "Copper Sky", year: 2022 }] })
        compare(kept.query, "copper", "the kept answer reads the new one")
        compare(kept.mediaType, "tv")
        compare(keptList.length, 1, "the kept list's length is the new list's")
        compare(keptList[0].title, "Copper Sky")
        verify(keptList[1] === undefined, "nothing where the new answer has nothing")
        compare(keptItem.title, "Copper Sky", "even a kept item reads the new answer")
        compare(keptItem.year, 2022)
        verify(keptItem.externalIds === undefined)
        verify(keptIds.imdb === undefined)
        compare(JSON.stringify(keptList), "[{\"title\":\"Copper Sky\",\"year\":2022}]")
        compare(keptList.map(function(one) { return one.title }), ["Copper Sky"])
        // A copy made at once keeps what it was.
        compare(copied.query, "lighthouse")
        compare(copied.results[0].title, "Lighthouse Road")
        compare(copied.results.length, 2)

        // So does a value kept from the add's answer, the preview and the record of where
        // titles come from; and the preview read before it was emptied reads empty.
        client.fetchFindMediaScopePreview("series", { title: "Tidewater" }, "p-t")
        client.previewArrives({ seasons: [{ seasonNumber: 1 }, { seasonNumber: 2 }] })
        var preview = client.mediaScopePreview
        var seasons = preview.seasons
        compare(seasons.length, 2)
        client.fetchFindMediaScopePreview("series", { title: "Tidewater" }, "p-t")
        verify(preview.seasons === undefined, "emptied before the next request")
        verify(seasons.length === undefined)
        client.previewArrives({ seasons: [{ seasonNumber: 3 }] })
        compare(seasons.length, 1)
        compare(seasons[0].seasonNumber, 3)

        client.fetchManagerPreferences()
        client.preferencesArrive({ preferences: { tvDefaultManagerProviderId: "p-sonarr" } })
        var record = client.mediaManagerPreferences.preferences
        client.fetchManagerPreferences()
        client.preferencesArrive({ preferences: { tvDefaultManagerProviderId: "p-medusa" } })
        compare(record.seriesProviderId, "p-medusa")

        // A signal's argument has no property behind it: it stays as it was.
        var queue = null
        client.reviewQueueReceived.connect(function(list) { if (queue === null) queue = list })
        client.fetchReviewQueue("pending", 50, 0)
        client.queueArrives([{ id: "r1" }])
        client.fetchReviewQueue("pending", 50, 0)
        client.queueArrives([{ id: "r2" }, { id: "r3" }])
        compare(queue.length, 1)
        compare(queue[0].id, "r1")
    }

    // A value a test sets on such a property by hand is taken as the client would hand it out.
    function test_a_value_set_by_hand_is_handed_out_as_the_client_does() {
        client.mediaFindResult = { query: "x", results: [{ title: "By Hand" }] }
        verify(!Array.isArray(client.mediaFindResult.results))
        verify(client.mediaFindResult.results instanceof Array)
        compare(client.mediaFindResult.results[0].title, "By Hand")
        var kept = client.mediaFindResult.results
        client.mediaFindResult = { query: "y", results: [] }
        compare(kept.length, 0, "kept from before reads the new value")
        client.capabilities = ["settings_view"]
        verify(!Array.isArray(client.capabilities))
        compare(client.capabilities.indexOf("settings_view"), 0)
    }

    // The base stand-ins' lists reach this milestone's stores as the real client's: the
    // downloads (ApiClient.h:122), the rights (a QStringList, h:33) and the add-ons (h:38-40).
    function test_downloads_rights_and_add_ons_are_the_clients_lists() {
        verify(!Array.isArray(client.capabilities), "the rights at the start")
        verify(client.capabilities instanceof Array)
        verify(client.capabilities.indexOf("settings_manage") >= 0)
        verify(!Array.isArray(client.mediaAcquisitionItems))

        var ticket = client.beginRequestTicket()
        client.fetchMediaAcquisition(12)
        client.endRequestTicket(ticket)
        client.downloadsArrive({ items: [{ intentId: "i-1", title: "Lantern Bay", files: [{ name: "a.mkv" }] }],
                                 downloadingCount: 1, updatedAt: "1" })
        var items = client.mediaAcquisitionItems
        verify(!Array.isArray(items))
        verify(items instanceof Array)
        compare(items.length, 1)
        compare(items[0].title, "Lantern Bay")
        verify(items[0] !== items[0], "an item is fresh on each read")
        verify(!Array.isArray(items[0].files))
        verify(!Array.isArray(client.mediaAcquisitionStatus.items))
        compare(client.mediaAcquisitionDownloadingCount, 1)
        var item = items[0]
        item.title = "Changed"
        compare(item.title, "Lantern Bay", "a write is lost")
        client.downloadsArrive({ items: [{ intentId: "i-2", title: "Tidewater" }], updatedAt: "2" })
        compare(item.title, "Tidewater", "and a kept item reads the next answer")

        client.fetchExtensionsCatalog()
        client.catalogArrives({ installed: [{ extension_id: "a", tags: ["x"] }], available: [{ extension_id: "b" }],
                                core_extensions: [{ extension_id: "c" }] })
        verify(!Array.isArray(client.extensionsInstalled))
        verify(!Array.isArray(client.extensionsInstalled[0].tags))
        verify(!Array.isArray(client.extensionsAvailable))
        verify(!Array.isArray(client.extensionsCore))
        compare(client.extensionsCore[0].extension_id, "c")

        client.signOut()
        verify(!Array.isArray(client.capabilities), "nor after the sign-in is forgotten")
        compare(client.capabilities.length, 0)
    }

    // ApiClient.h:995, Tickets.cpp:152-160: a ticket's end is a map from the C++, so its list of
    // failures is not an array to Array.isArray and a write into it is lost: at every place a
    // ticket ends.
    function test_a_tickets_end_is_the_clients_map() {
        function isClients(result) {
            if (Array.isArray(result.failures) || !(result.failures instanceof Array)) {
                return false
            }
            result.mine = 1
            return result.mine === undefined
        }
        var answered = search("lantern")
        client.searchAnswers(targets, answerFor("lantern"))
        var refused = client.beginRequestTicket()
        client.addMediaToAcquisition("series", { title: "" }, ({}))
        client.endRequestTicket(refused)
        var nothing = client.beginRequestTicket()
        client.endRequestTicket(nothing)
        var downloads = client.beginRequestTicket()
        client.fetchMediaAcquisition(12)
        client.endRequestTicket(downloads)
        client.downloadsArrive({ items: [], updatedAt: "1" })
        var dropped = search("tide")
        var droppedDownloads = client.beginRequestTicket()
        client.fetchMediaAcquisition(12)
        client.endRequestTicket(droppedDownloads)
        client.turn()
        client.signOut()
        client.turn()
        var all = [answered, refused, nothing, downloads, dropped, droppedDownloads]
        for (var i = 0; i < all.length; ++i) {
            verify(ended(all[i]) !== null, "ticket " + all[i] + " ended")
            verify(isClients(ended(all[i])), "ticket " + all[i] + "'s end is the client's map")
        }
        compare(ended(refused).failures[0].message, "Title is required.")
        verify(ended(nothing).notSent)
        verify(ended(droppedDownloads).cancelled)
    }

    // ApiClient.h:717, 229-288: the detail of a failure is a map from the C++ too.
    function test_a_failures_detail_is_the_clients_map() {
        var details = []
        client.requestFailedDetailed.connect(function(endpoint, error) { details.push(error) })
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.addFails("Choose a manager.", undefined, { status: 409, code: "manager_selection_required",
                                                         details: { candidates: ["a", "b"], retry: { after: [1] } } })
        client.hasRefreshToken = true
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.addFails("Expired.", undefined, { status: 401 })
        client.renewalFails("Session ended.")
        client.hasRefreshToken = true
        client.addMediaToManager("tv", { title: "Lantern Bay" }, "", ({}))
        client.addFails("Expired.", undefined, { status: 401 })
        client.signOut()
        compare(details.length, 3)
        var first = details[0]
        verify(!Array.isArray(first.details.candidates))
        verify(first.details.candidates instanceof Array)
        compare(first.details.candidates[1], "b")
        verify(!Array.isArray(first.retry.after))
        first.code = "mine"
        compare(first.code, "manager_selection_required", "a write is lost")
        for (var i = 1; i < details.length; ++i) {
            compare(details[i].code, "auth_refresh_failed")
            details[i].mine = 1
            verify(details[i].mine === undefined)
        }
    }

    // ---- an add whose keys repeat ----

    // elixir-server acquisition/subscriptions.rs:2722-2795, 1522-1535 and the route's
    // map_acquisition_input_error (handlers/acquisition_subscriptions.rs:1099-1114): the
    // server joins `targets` with what `target` expands to, and refuses the add with 400 on
    // the first key that repeats (keys trimmed and upper-cased). The add is refused however
    // the test answers it.
    function addOf(kind, options) {
        var ticket = client.beginRequestTicket()
        client.addMediaToAcquisition(kind, { title: "Lantern Bay" }, options)
        client.endRequestTicket(ticket)
        return ticket
    }
    function refusedEntirely(ticket) {
        client.addAnswers({ created: true, existing: false, detail: { subscription: { subscriptionId: "sub-1" } } })
        client.turn()
        var end = ended(ticket)
        return end !== null && !end.ok && end.failures.length === 1
            && end.failures[0].message === "duplicate acquisition target key in request"
    }
    function test_an_add_whose_keys_repeat_is_refused_as_the_server_refuses_it() {
        var detail = null
        client.requestFailedDetailed.connect(function(endpoint, error) { detail = error })
        // The one key three times: in `targets`, as targetKey, and as season with episode.
        var ticket = addOf("series", { targets: [{ targetKey: "S01E02", seasonNumber: 1, episodeNumber: 2 }],
                                       target: { kind: "episode", title: "Lantern Bay", targetKey: "S01E02",
                                                 seasonNumber: 1, episodeNumber: 2, metadata: {} } })
        log = []
        verify(refusedEntirely(ticket), "the server's refusal, not its answer")
        compare(log, ["mediaAddLoading", "detailed bad_request",
                      "failed /api/v1/find/acquisition duplicate acquisition target key in request", "finished " + ticket])
        compare(detail, { endpoint: "/api/v1/find/acquisition", status: 400, code: "bad_request",
                          message: "duplicate acquisition target key in request" })
        compare(client.mediaAddResult.intentId, undefined, "nothing was added")

        // The same key spelt otherwise, trimmed and upper-cased; one the server makes itself.
        verify(refusedEntirely(addOf("series", { targets: [{ targetKey: " s01e02 " }, { seasonNumber: 1, episodeNumber: 2 }] })))
        verify(refusedEntirely(addOf("anime", { targets: [{ targetKey: "A0005" }], target: { targetKeys: ["a5"] } })))
        verify(refusedEntirely(addOf("anime", { target: { absoluteEpisodeNumber: 7, absoluteEpisodeStart: 5, absoluteEpisodeEnd: 9 } })))
        verify(refusedEntirely(addOf("series", { target: { targetKeys: ["S02E03"], seasonNumber: 2, episodeStart: 4, episodeEnd: 1 } })))
        verify(refusedEntirely(addOf("series", { target: { targets: [{ targetKey: "S01E01" }], targetKey: "S01E01" } })))
        verify(refusedEntirely(addOf("movie", { targets: [{ targetKey: "movie" }], target: { kind: "movie" } })))
        verify(refusedEntirely(addOf("series", { targets: [{ airDate: "2024-05-01" }, { targetKey: "date:2024-05-01" }] })))
    }
    function test_an_add_whose_keys_differ_is_answered() {
        function answered(ticket) {
            client.addAnswers({ created: true, existing: false, detail: { subscription: { subscriptionId: "sub-" + ticket } } })
            client.turn()
            return ended(ticket) !== null && ended(ticket).ok && client.mediaAddResult.intentId === "sub-" + ticket
        }
        // The one key once: in `targets`, and `target` names no key of its own.
        verify(answered(addOf("series", { targets: [{ targetKey: "S01E02", seasonNumber: 1, episodeNumber: 2 }],
                                          target: { kind: "episode", title: "Lantern Bay", metadata: {} } })))
        // Keys inside the target's metadata are the client's own notes: the server does not
        // expand them.
        verify(answered(addOf("series", { target: { kind: "selected", metadata: { targetKeys: ["S01E01", "S01E01"] },
                                                    targetKeys: ["S01E01", "S01E02"] } })))
        // A key the server keeps as it was given is not the one it makes from the numbers.
        verify(answered(addOf("series", { target: { targetKey: "S1E2", seasonNumber: 1, episodeNumber: 2 } })))
        // A movie's own key is made only when nothing else names one.
        verify(answered(addOf("movie", { target: { kind: "movie" } })))
        verify(answered(addOf("movie", ({}))))
        // A refusal the test plays itself is still its own.
        var failed = addOf("series", { targets: [{ targetKey: "S01E01" }, { targetKey: "S01E01" }] })
        client.addFails("The server did not answer.", undefined, { status: 0 })
        client.turn()
        compare(ended(failed).failures[0].message, "The server did not answer.")
    }

    // ---- an add whose numbers the server does not take ----

    // subscriptions.rs validate_target_input 3048-3077, run by validate_new_targets on each
    // target before its key is compared (1522-1535), and the same words while
    // targets_from_scope makes targets from `target` (episode_intent_target 2847-2875,
    // absolute_intent_target 2877-2903, target_from_key 2905-2935, validate_target_range); every
    // one of these words is a 400 (map_acquisition_input_error: "must", "cannot", "targetKey",
    // "required"). The first refusal in that order is the one answered.
    // The words the add ended with when the test answered it as taken ("taken" when it was).
    function endOf(ticket) {
        client.addAnswers({ created: true, existing: false, detail: { subscription: { subscriptionId: "sub-1" } } })
        client.turn()
        var end = ended(ticket)
        return end === null ? "not ended" : end.ok ? "taken" : end.failures.map(function(f) { return f.message }).join(" | ")
    }
    function test_an_add_whose_numbers_the_server_does_not_take_is_refused_with_its_words() {
        var zero = "seasonNumber and episodeNumber must be greater than zero"
        var together = "seasonNumber and episodeNumber must be provided together"
        var film = "movie acquisition targets cannot include episode numbers"
        var absolute = "absoluteEpisodeNumber must be greater than zero"
        var detail = null
        client.requestFailedDetailed.connect(function(endpoint, error) { detail = error })

        // An episode of the Specials, as Get episodes sends one: refused, and nothing added.
        var special = addOf("series", { targets: [{ targetKey: "S00E01", seasonNumber: 0, episodeNumber: 1 }],
                                        target: { kind: "episode", title: "Lantern Bay", metadata: {} } })
        compare(endOf(special), zero, "the server's refusal, not its answer")
        compare(detail, { endpoint: "/api/v1/find/acquisition", status: 400, code: "bad_request", message: zero })
        compare(client.mediaAddResult.intentId, undefined, "nothing was added")
        // Every missing episode of the Specials, and an episode 0.
        compare(endOf(addOf("series", { targets: [{ targetKey: "S00E01", seasonNumber: 0, episodeNumber: 1 },
                                                  { targetKey: "S00E02", seasonNumber: 0, episodeNumber: 2 }] })), zero)
        compare(endOf(addOf("series", { targets: [{ seasonNumber: 1, episodeNumber: 0 }] })), zero)
        compare(endOf(addOf("series", { targets: [{ targetKey: "S01E06", seasonNumber: -1, episodeNumber: 6 }] })), zero)
        // One number without the other.
        compare(endOf(addOf("series", { targets: [{ targetKey: "S01E06", seasonNumber: 1 }] })), together)
        compare(endOf(addOf("series", { targets: [{ targetKey: "S01E06", episodeNumber: 6 }] })), together)
        // An absolute number of zero or below.
        compare(endOf(addOf("anime", { targets: [{ absoluteEpisodeNumber: 0 }] })), absolute)
        // A film's target with numbers, by the request's kind or the target's own.
        compare(endOf(addOf("movie", { targets: [{ targetKey: "movie", seasonNumber: 1, episodeNumber: 1 }] })), film)
        compare(endOf(addOf("movie", { targets: [{ absoluteEpisodeNumber: 3 }] })), film)
        compare(endOf(addOf("series", { targets: [{ targetKey: "S01E06", mediaType: "movie", seasonNumber: 1, episodeNumber: 6 }] })), film)
        compare(endOf(addOf("movie", { target: { targetKey: "S01E01" } })), film)

        // From `target`: a key is read as numbers, and so are the numbers given there.
        compare(endOf(addOf("series", { target: { kind: "episode", targetKey: "S00E05" } })), zero)
        compare(endOf(addOf("series", { target: { targetKeys: ["S01E01", "s-1e02"] } })), zero)
        compare(endOf(addOf("anime", { target: { targetKeys: ["A0"] } })), absolute)
        compare(endOf(addOf("series", { target: { seasonNumber: 0, episodeNumber: 2 } })), zero)
        compare(endOf(addOf("anime", { target: { absoluteEpisodeNumber: -4 } })), absolute)
        compare(endOf(addOf("series", { target: { seasonNumber: 0, episodeStart: 1, episodeEnd: 3 } })), zero)
        // The rest of what targets_from_scope refuses, each with words of its own.
        compare(endOf(addOf("series", { target: { seasonNumber: 1, episodeStart: 0, episodeEnd: 3 } })),
                      "episode range values must be greater than zero")
        compare(endOf(addOf("series", { target: { seasonNumber: 1, episodeStart: 1, episodeEnd: 2500 } })),
                      "episode range is too large")
        compare(endOf(addOf("anime", { target: { absoluteEpisodeStart: 3, absoluteEpisodeEnd: 0 } })),
                      "absolute episode range values must be greater than zero")
        compare(endOf(addOf("series", { target: { kind: "episode", title: "Lantern Bay" } })),
                      "target scope 'episode' requires targetKey, targetKeys, episodeNumber, episode range, absoluteEpisodeNumber, absolute episode range, or targets")
        compare(endOf(addOf("series", { target: { targetKey: "  " } })), "targetKey cannot be empty")
        compare(endOf(addOf("series", { targets: [{ targetKey: " ", seasonNumber: 1, episodeNumber: 6 }] })), "targetKey cannot be empty")

        // The order: each target's numbers are checked before its key, one target after another,
        // and what `target` makes is made before any of that.
        compare(endOf(addOf("series", { targets: [{ targetKey: "S01E06", seasonNumber: 1, episodeNumber: 6 },
                                                  { targetKey: "s01e06 ", seasonNumber: 1, episodeNumber: 6 },
                                                  { targetKey: "S00E01", seasonNumber: 0, episodeNumber: 1 }] })),
                      "duplicate acquisition target key in request")
        compare(endOf(addOf("series", { targets: [{ targetKey: "S00E01", seasonNumber: 0, episodeNumber: 1 },
                                                  { targetKey: "S00E01", seasonNumber: 0, episodeNumber: 1 }] })), zero)
        compare(endOf(addOf("series", { targets: [{ targetKey: "S01E06" }, { targetKey: "S01E06" }],
                                        target: { targetKey: "S00E05" } })), zero)
    }
    function test_an_add_whose_numbers_the_server_takes_is_answered() {
        function answered(ticket) {
            client.addAnswers({ created: true, existing: false, detail: { subscription: { subscriptionId: "sub-" + ticket } } })
            client.turn()
            return ended(ticket) !== null && ended(ticket).ok && client.mediaAddResult.intentId === "sub-" + ticket
        }
        // A special's key alone in `targets` carries no numbers, so the server checks none.
        verify(answered(addOf("series", { targets: [{ targetKey: "S00E05" }] })))
        // A key the server cannot read as numbers is kept as a plain key.
        verify(answered(addOf("series", { target: { targetKeys: ["S1E2E3", "SPECIAL", "S01E99999999999"] } })))
        // A film's own key, and the numbers of an episode of season 1.
        verify(answered(addOf("movie", { targets: [{ targetKey: "movie" }] })))
        verify(answered(addOf("series", { targets: [{ targetKey: "S01E06", seasonNumber: 1, episodeNumber: 6 }],
                                          target: { kind: "episode", title: "Lantern Bay", metadata: {} } })))
        // A scope that names nothing is taken when `targets` names some, or when it is no
        // scope of episodes.
        verify(answered(addOf("series", { target: { kind: "series" } })))
        verify(answered(addOf("anime", ({}))))
    }

    // ---- the downloads that wait for review reach these stores as the client's ----

    // ApiClient.h: the review list is a QVariantList property, the detail, the coverage and
    // the protection status QVariantMap properties, and a decision's detail a signal's map.
    function test_review_values_are_the_clients() {
        function isClientsList(list) {
            return !Array.isArray(list) && list instanceof Array
        }
        var ticket = client.beginRequestTicket()
        client.fetchAcquisitionReleases("review_required", "", 50)
        client.endRequestTicket(ticket)
        client.reviewsArrive([{ release: { releaseId: "r1", title: "Winter Almanac", files: [{ name: "a.mkv" }] } }])
        var reviews = client.acquisitionReviewReleases
        verify(isClientsList(reviews), "the review list")
        verify(isClientsList(reviews[0].release.files))
        verify(reviews[0] !== reviews[0], "an item is fresh on each read")
        reviews[0].release.title = "Changed"
        compare(reviews[0].release.title, "Winter Almanac", "a write is lost")
        var told = 0
        client.acquisitionReviewChanged.connect(function() { told += 1 })
        client.fetchAcquisitionReleases("review_required", "", 50)
        client.reviewsArrive([{ release: { releaseId: "r1", title: "Winter Almanac", files: [{ name: "a.mkv" }] } }])
        compare(told, 0, "the same list again says nothing")
        client.fetchAcquisitionReleases("review_required", "", 50)
        client.reviewsArrive([{ release: { releaseId: "r2", title: "Copper Sky" } }])
        compare(told, 1)
        compare(reviews[0].release.title, "Copper Sky", "a kept list reads the next answer")

        var asked = client.beginRequestTicket()
        client.fetchAcquisitionRelease("r2")
        client.endRequestTicket(asked)
        client.releaseArrives({ release: { releaseId: "r2" }, files: [{ name: "b.mkv" }], coverage: [{ key: "S01E01" }] })
        var detail = client.acquisitionReviewDetail
        verify(isClientsList(detail.files), "the detail")
        detail.mine = 1
        verify(detail.mine === undefined)

        var decisions = []
        client.acquisitionReviewActionCompleted.connect(function(id, kind, decided) { decisions.push(decided) })
        var press = client.beginRequestTicket()
        client.approveAcquisitionRelease("r2", ({}))
        client.endRequestTicket(press)
        client.decided("r2", "approve", { release: { releaseId: "r2", state: "ready" }, files: [{ name: "b.mkv" }] })
        compare(decisions.length, 1)
        verify(isClientsList(decisions[0].files), "a decision's detail")
        decisions[0].mine = 1
        verify(decisions[0].mine === undefined)
        compare(client.acquisitionReviewDetail.release.state, "ready")

        client.says({ acquisitionSubscriptionCoverage: { targets: [{ key: "S01E01" }] } })
        verify(isClientsList(client.acquisitionSubscriptionCoverage.targets), "the coverage")

        var protect = client.beginRequestTicket()
        client.fetchNetworkProtectionStatus()
        client.endRequestTicket(protect)
        client.protectionArrives({ state: "protected", checks: [{ name: "dns" }] })
        verify(isClientsList(client.networkProtectionStatus.checks), "the protection status")
        client.networkProtectionStatus.state = "open"
        compare(client.networkProtectionStatus.state, "protected")
    }

    // ---- rights set by a test ----

    // TicketClient sends sessionStateChanged when capabilities change, before this stand-in
    // has made the value a view: a value set by hand is first told as a plain array.
    // setCapabilities() tells once, with the client's list.
    function test_rights_set_through_the_helper_tell_once_as_the_clients_list() {
        var plain = []
        client.sessionStateChanged.connect(function() { plain.push(Array.isArray(client.capabilities)) })
        client.setCapabilities(["settings_view"])
        compare(plain, [false])
        verify(client.capabilities instanceof Array)
        compare(client.capabilities.indexOf("settings_view"), 0)
        compare(client.capabilities.length, 1)
    }

    // ---- the Details calls ----

    Component { id: detailsMaker; Support.DetailsFindClient {} }

    // DetailsFindClient.startOver: what a test before did to the sign-in is undone.
    function test_details_client_starts_over_signed_in() {
        var details = createTemporaryObject(detailsMaker, testCase)
        var rights = details.capabilities.slice()
        details.setCapabilities(["settings_view"])
        details.hasRefreshToken = true
        details.findMedia("lantern", "series", [])
        details.fetchFindMediaScopePreview("series", { title: "Lantern Bay" }, "p-t")
        details.fetchExtensionsCatalog()
        details.catalogArrives({ installed: [{ extension_id: "a" }], available: [], core_extensions: [] })
        details.signOut()
        details.refreshInFlight = true
        details.baseUrl = "http://10.0.0.9:44301"
        verify(details.mediaFindLoading && details.mediaScopePreviewLoading, "a sign-out leaves the flags up")

        details.startOver()
        compare(details.authToken, "token")
        compare(details.hasRefreshToken, false)
        compare(details.refreshInFlight, false)
        compare(details.baseUrl, "http://192.168.1.20:44301")
        compare(details.homeRole, "owner")
        compare(details.activeProfileName, "Sam")
        compare(details.capabilities.slice(), rights)
        verify(!Array.isArray(details.capabilities))
        compare(details.mediaFindLoading, false)
        compare(details.mediaScopePreviewLoading, false)
        compare(details.mediaAddLoading, false)
        compare(details.extensionsInstalled.length, 0)
    }

    // ApiClient.cpp:1306-1327: the genres come from the metadata when the details carry no
    // list of them: a list as it is, a string as a list of one, else the one genre; an empty
    // list falls back to the one genre.
    function test_details_genres_are_taken_as_the_client_takes_them() {
        var details = createTemporaryObject(detailsMaker, testCase)
        var got = []
        details.mediaDetailsReceived.connect(function(one) { got.push(one.genres === undefined ? null : one.genres.slice()) })
        var given = [
            { id: "m1", genres: ["Drama"], metadata: { genres: ["Other"] } },
            { id: "m2", metadata: { genres: ["Mystery", "Crime"] } },
            { id: "m3", metadata: { genres: "Western" } },
            { id: "m4", metadata: { genres: [], genre: "Comedy" } },
            { id: "m5", genres: [], metadata: { genre: "Horror" } },
            { id: "m6", metadata: { genres: 5 } },
            { id: "m7", genres: "Lonely", metadata: {} }
        ]
        for (var i = 0; i < given.length; ++i) {
            details.fetchMediaDetails(given[i].id)
            details.detailsArrive(given[i])
        }
        compare(got, [["Drama"], ["Mystery", "Crime"], ["Western"], ["Comedy"], ["Horror"], null, "Lonely"])
    }

    // ApiClient.cpp:1287-1296: the library's answer is told as a list from the C++, or the
    // client's words when it is not a list, and the ticket ends.
    function test_details_library_is_answered() {
        var details = createTemporaryObject(detailsMaker, testCase)
        var lists = []
        var ends = []
        details.libraryReceived.connect(function(list) { lists.push(list) })
        details.requestFinished.connect(function(ticket, ok) { ends.push(ticket + " " + ok) })
        var ticket = details.beginRequestTicket()
        details.fetchLibrary()
        details.endRequestTicket(ticket)
        compare(details.libraryArrives([{ id: "m1", title: "Lantern Bay" }]), ticket)
        details.turn()
        compare(lists.length, 1)
        verify(!Array.isArray(lists[0]) && lists[0] instanceof Array)
        compare(lists[0][0].title, "Lantern Bay")
        compare(ends, [ticket + " true"])

        var words = []
        details.requestFailed.connect(function(endpoint, error) { words.push(endpoint + " " + error) })
        details.fetchLibrary()
        details.libraryArrives({ items: [] })
        compare(words, ["/api/v1/library/items Library response was not a list."])
    }
}
