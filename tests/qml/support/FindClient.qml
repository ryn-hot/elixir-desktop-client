import QtQuick

// A stand-in for apiClient in the tests of Find & Add, the sheet for how much of a show to add,
// "Get episodes" and "Fix match". It has the downloads list and everything else of
// DownloadsClient (the Find & Add page keeps a Downloads store), and what the Settings store
// for where new titles come from (settings/FindStore.qml) reads, calls and listens to.
//
// It is written from the real client (src/backend/ApiClient.cpp, ApiClientTickets.cpp), way by
// way, and it is not kind. Each way is marked with the lines of the C++ it copies. A store that
// falls for one of them must fail its tests:
//   - requestFinished never comes in the same turn as the answer: the client posts it to the
//     event loop (Tickets.cpp:162). Whatever else happens in that turn (another add's answer,
//     a findMedia("") from somewhere else) has happened by the time a ticket ends.
//   - mediaFindResult, mediaAddResult, mediaScopePreview and mediaManagerPreferences tell of a
//     change only when the new value differs from the client's own copy: the same answer twice
//     says nothing, and changing the object a page read changes nothing in the client.
//   - mediaFindLoading, mediaAddLoading and mediaScopePreviewLoading are shared, and stay up
//     after a sign-out or a change of server cut their request off.
//   - a search is two requests under the caller's ticket; a newer one does not stop an older
//     one; the older one's answer is dropped but its failure still arrives on requestFailed.
//     A ticket whose answer was dropped still ends ok.
//   - a failure of the search's second request is a "followUp" failure in the ticket, as in
//     the real client: Plain.onlyFollowUps() then says the press worked.
//   - mediaScopePreview is emptied, and says so, before every request for it.
//   - reviewDetailReceived carries no id of the request.
//   - nothing the client holds is emptied by a sign-out, a change of server or a sign-in that
//     ran out; after a 401 the other requests still out still answer.
//   - an add whose targets the server refuses (numbers it does not take, such as an episode of
//     season 0, or a key named twice) is refused as the server refuses it, with its words (see
//     refusalOf()), however the test answers it.
//
// Every call notes itself in `calls` (as TicketClient's note does) and every request the client
// would send is in `requests`, with its method, path and body, in the order sent:
//     apiClient.sent("findMedia")              calls made (one call can send two requests)
//     apiClient.sentTo("/api/v1/find/search")  requests sent whose path starts so
//     apiClient.lastRequest("search").body     the newest request of a kind
// The kinds: targets, search, preferences, savePreferences, saveStreams, addToManager,
// addToAcquisition, addScoped, preview, reviewQueue, reviewDetail, applyMatch, catalog,
// catalogRefresh.
//
// The server's answers are the test's to give. Each helper plays them in the real order: the
// property is set (only when it differs), the client's signals go, and the request is settled.
// The ticket's requestFinished is then POSTED: it arrives when the test lets a turn pass, with
// client.turn() (everything posted so far, in order), wait(0) or tryVerify. Each helper answers
// the newest request of its kind that is still out, or the one `which` names: a number is a
// request's own id (lastRequest(kind).id, or requests[i].id), a string is the search's words,
// the title of an add or a preview, the review entry's id, or a kind's name. Each returns the
// ticket whose end it posted, or 0 when that request had no ticket, its ticket still waits for
// another request, or no such request was out.
//
//     targetsArrive(targets, which)        the first half of a search: where an add can go.
//                                          For words, the client then sends the search itself,
//                                          from inside this answer, under the same ticket.
//                                          For no words, the result is replaced with no results.
//     searchArrives(answer, which)         the search's own answer ({ query, mediaType, results,
//                                          providerErrors }); the client merges the add-on lists
//                                          of the first half into it.
//     searchAnswers(targets, answer, w)    both halves, one after the other.
//     findFails(words, which, detail)      the half of a search that is out fails.
//     preferencesArrive(body, which)       the record of where titles come from, in the server's
//                                          shape (or the client's own; the client normalises it).
//     preferencesFail(words, which, detail)
//     addAnswers(answer, which)            an add's answer, in the server's shape; the client
//                                          adds intentId and the rest to it. An add the server
//                                          refuses (refusalOf) fails with its 400 instead.
//     addFails(words, which, detail)       detail { status, code, details } is what
//                                          requestFailedDetailed carries, e.g.
//                                          { status: 409, code: "manager_selection_required" }.
//                                          status 0 is a failure with no answer (no status).
//                                          status 401 is a sign-in that ran out: see below.
//     previewArrives(answer, which)        the list of seasons and episodes.
//     previewFails(words, which, detail)
//     queueArrives(list, which)            the review list (fetchReviewQueue).
//     queueFails(words, which, detail)
//     detailArrives(detail, which)         one review entry (fetchReviewQueueDetail).
//     detailFails(words, which, detail)
//     matchApplied(which)                  the server's plain "ok" to applyReviewMatch.
//     matchFails(words, which, detail)
//     catalogArrives(catalog, which)       the add-ons ({ installed, available, core_extensions }),
//                                          for fetchExtensionsCatalog or refreshExtensionsCatalog.
//     catalogFails(words, which, detail)
//     oddAnswer(which)                     a good status whose body is JSON of the wrong shape: the
//                                          client's own words on requestFailed, the path without
//                                          its query or id, and no requestFailedDetailed.
//     garbledAnswer(which)                 a good status whose body is not JSON: a failure on both
//                                          signals with code invalid_json (a match takes it as ok).
//     signOut(options)                     a sign-out, as signOutTellingServer does it.
//     changeServer(url, options)           a change of server's address, as setBaseUrl does it.
// For both, options.renewing lists the ids of requests that were waiting for a renewed sign-in
// (true for all of them); requests a 401 left waiting are counted in too. Those fail with
// "Signed out." (or "Server changed.") on the shared signals, as the real ones do, instead of
// only being dropped.
//
// A sign-in that runs out (a failure with status 401, as the real client's dispatchRequest
// takes it). Each request notes when it is sent whether it carried a sign-in:
//   - with hasRefreshToken true, a request not yet sent again waits for a renewed sign-in,
//     whether it carried one or not: nothing is said, it stays out, refreshInFlight goes up.
//     Then renewed(token) sends it again, now carrying the renewed sign-in (answer it as usual;
//     a 401 to that sending is judged as below), or renewalFails(words) fails every waiting
//     request under its own ticket with code auth_refresh_failed, after the sign-in is
//     forgotten, then sends authExpired.
//   - otherwise, sent with a sign-in, the server ended that sign-in: it is forgotten and
//     authExpired is sent BEFORE the request's own failure, even if the sign-in was let go by
//     hand since. Every other request stays out and can still be answered.
//   - otherwise, sent with no sign-in (asked for after a sign-out), its 401 is only its own
//     ordinary failure: nothing is forgotten and no authExpired is sent, even if a sign-in came
//     since.
//
// What the real client does that the helpers above do not need:
//   - With no server address a request fails at once, inside the call (baseUrl "").
//   - A call that refuses before sending (an add with no title or no source, a match with no
//     entry's id, a streams rule with no value) emits requestFailed inside the call and sends
//     nothing; its ticket ends a turn later with ok false, requests 0 and that one failure.
//   - A request started from inside an answer's signals (a store's slot) belongs to the
//     answer's ticket, as a followUp, and the ticket waits for it too.
//   - A ticket begun and never ended is ended by the client a turn later.
// Not covered: a ticket mixing these calls with DownloadsClient's under one ticket (each kind
// ends its own); TicketClient's answer() never ends a ticket of these calls.
//
// Where this stand-in still differs from the real client, and so proves nothing:
//   - A property read twice gives the same object here (a QML property cannot hand out a fresh
//     one on each read); the real client gives a fresh one each time. Never find a value of the
//     client again by identity, whichever it hands out.
//   - The properties carry their own change signals here; on the real client capabilities and
//     homeRole tell through sessionStateChanged, hasRefreshToken through refreshTokenChanged,
//     and the three add-on lists through extensionsCatalogChanged. A store that listens to
//     onCapabilitiesChanged, onExtensionsInstalledChanged or onHasRefreshTokenChanged works
//     here and is never told in the app.
//   - A value a test sets by hand on a property this file hands out as a view tells of its
//     change twice (see adopt()); one the client sets tells once. Rights set by hand
//     (capabilities = [...]) tell through sessionStateChanged once before they are a view, so a
//     store that reads them on that signal is first handed a plain array: set them with
//     setCapabilities([...]) instead, which tells once, with the client's list.
//   - The order of listeners on requestFailed: here the ticket counts a failure before any
//     store hears of it; the real client connects its counting at its first ticket, after the
//     stores' Connections, so a store's onRequestFailed runs first (ApiClientTickets.cpp:44-50).
//   - With a refresh token and a sign-in near its end the real client holds a new request,
//     without a word, until the sign-in is renewed (submitRequest 6328-6334); here it is sent
//     at once. Refusals while a profile is being switched are not played either.
//   - A view's keys are those there when it was read: a key a later answer adds is not seen
//     through a view kept from before (the real one most likely sees it). Never keep one.
//   - Of the server's refusals of an add only those of its targets are played (refusalOf()): the
//     rest of what it checks (the title, the source, a value it cannot read) is answered here.
DownloadsClient {
    id: root

    // ---- what the Settings store for where titles come from also uses ----
    property var extensionsInstalled: []
    property var extensionsAvailable: []
    property var extensionsCore: []
    signal extensionsCatalogChanged()
    signal extensionsInstancesChanged()
    signal requestFailedDetailed(string endpoint, var error)
    signal logoutCompleted()
    signal authExpired(string message)

    // ---- what the find calls keep ----
    property var mediaFindResult: ({})
    property bool mediaFindLoading: false
    property var mediaManagerPreferences: ({})
    property var mediaAddResult: ({})
    property bool mediaAddLoading: false
    property var mediaScopePreview: ({})
    property bool mediaScopePreviewLoading: false
    signal reviewQueueReceived(var items)
    signal reviewDetailReceived(var detail)
    signal reviewApplied(string reviewId)

    // The client's own plain copy of each value it holds as a property, which it compares an
    // answer with and which every value handed out from that property reads (see view()). A page
    // that changes what it read changes neither.
    property var raw: ({})
    // The view each such property holds now, to tell a value a test set by hand from one handed
    // out (see adopt()).
    property var shown: ({})
    readonly property var viewed: ["mediaFindResult", "mediaManagerPreferences", "mediaAddResult", "mediaScopePreview",
                                   "mediaAcquisitionStatus", "mediaAcquisitionItems", "capabilities",
                                   "extensionsInstalled", "extensionsAvailable", "extensionsCore",
                                   "acquisitionReviewReleases", "acquisitionReviewDetail",
                                   "acquisitionSubscriptionCoverage", "networkProtectionStatus"]
    Component.onCompleted: viewed.forEach(function(name) { root.keep(name, root[name]) })
    // A test that sets one of them by hand gets it handed out as the client would; the property
    // then tells of a change twice (once for the value set, once for its view).
    onMediaFindResultChanged: adopt("mediaFindResult")
    onMediaManagerPreferencesChanged: adopt("mediaManagerPreferences")
    onMediaAddResultChanged: adopt("mediaAddResult")
    onMediaScopePreviewChanged: adopt("mediaScopePreview")
    onMediaAcquisitionStatusChanged: adopt("mediaAcquisitionStatus")
    onMediaAcquisitionItemsChanged: adopt("mediaAcquisitionItems")
    onCapabilitiesChanged: adopt("capabilities")
    onExtensionsInstalledChanged: adopt("extensionsInstalled")
    onExtensionsAvailableChanged: adopt("extensionsAvailable")
    onExtensionsCoreChanged: adopt("extensionsCore")
    onAcquisitionReviewReleasesChanged: adopt("acquisitionReviewReleases")
    onAcquisitionReviewDetailChanged: adopt("acquisitionReviewDetail")
    onAcquisitionSubscriptionCoverageChanged: adopt("acquisitionSubscriptionCoverage")
    onNetworkProtectionStatusChanged: adopt("networkProtectionStatus")

    // The client's own counters: an answer to an older call is dropped by these.
    property double findRequestId: 0
    property double previewRequestId: 0
    property double catalogRequestId: 0

    property var requests: []                  // every request sent, oldest first
    property var out: []                       // ids of the requests still out
    property double lastRequestId: 0
    property var tickets: ({})                 // ticket -> { open, requests, failures, cancelled, outstanding }
    property var scopes: []                    // { ticket, followUp, handler }: what a request started now belongs to
    property var posted: []                    // what the client has posted to the event loop, oldest first

    // ---- the event loop: Tickets.cpp:56-57, 162-163 ----
    // The client posts a ticket's end, and the end of a ticket nobody ended. They are sent, in
    // the order posted, when a turn passes: turn() lets one pass now; otherwise one passes by
    // itself (wait(0), tryVerify). What a slot posts while they are sent waits for the next turn.
    function post(event) {
        posted = posted.concat([event])
        Qt.callLater(root.turn)
    }
    function turn() {
        var due = posted
        posted = []
        for (var i = 0; i < due.length; ++i) {
            if (due[i].end !== undefined) {
                endRequestTicket(due[i].end)
            } else {
                requestFinished(due[i].ticket, due[i].ok, foreign(due[i].result))
            }
        }
        return due.length
    }

    // ---- tickets, as ApiClientTickets.cpp ----
    // A request belongs to the ticket in force when it starts (adoptTicket, Tickets.cpp:77-90).
    // A ticket nobody ends is ended a turn later (56-57).
    function beginRequestTicket() {
        lastTicket += 1
        var ticket = lastTicket
        tickets[ticket] = { open: true, requests: 0, failures: [], cancelled: false, outstanding: 0 }
        scopes = scopes.concat([{ ticket: ticket, followUp: false, handler: false }])
        openTicket = ticket
        post({ end: ticket })
        return ticket
    }
    // The ticket ends once it is ended and nothing under it is out (Tickets.cpp:61-74, 146-164).
    // Nothing sent and nothing failed: it ends "not sent", a turn later like every end.
    function endRequestTicket(ticket) {
        for (var i = scopes.length - 1; i >= 0; --i) {
            if (scopes[i].ticket === ticket && !scopes[i].handler) {
                var left = scopes.slice()
                left.splice(i, 1)
                scopes = left
                break
            }
        }
        openTicket = scopes.length > 0 ? scopes[scopes.length - 1].ticket : 0
        var state = tickets[ticket]
        if (state === undefined || !state.open) {
            return
        }
        state.open = false
        if (state.requests === 0 && state.failures.length === 0 && waiting.indexOf(ticket) >= 0) {
            // Only DownloadsClient's calls went under it: its helpers end it.
            delete tickets[ticket]
            return
        }
        finishIfDone(ticket)
    }
    function finishIfDone(ticket) {
        var state = tickets[ticket]
        if (state === undefined || state.open || state.outstanding > 0) {
            return 0
        }
        var ok = state.requests > 0 && state.failures.length === 0 && !state.cancelled
        var result = {
            ticket: ticket, ok: ok, requests: state.requests, failed: state.failures.length,
            failures: state.failures, cancelled: state.cancelled,
            notSent: state.requests === 0 && state.failures.length === 0
        }
        delete tickets[ticket]
        waiting = waiting.filter(function(one) { return one !== ticket })
        post({ ticket: ticket, ok: ok, result: result })
        return ticket
    }
    // TicketClient's answer, for DownloadsClient's helpers: its end is posted too, and it never
    // ends a ticket of the calls in this file (those end only when their requests have).
    function answer(message, ticket, endpoint, followUp) {
        var which = 0
        if (ticket !== undefined && ticket !== null) {
            which = ticket
        } else {
            for (var w = 0; w < waiting.length && which === 0; ++w) {
                if (tickets[waiting[w]] === undefined) {
                    which = waiting[w]
                }
            }
        }
        if (which === 0 || waiting.indexOf(which) < 0 || tickets[which] !== undefined) {
            return 0
        }
        waiting = waiting.filter(function(one) { return one !== which })
        var count = 0
        for (var i = 0; i < calls.length; ++i) {
            if (calls[i].ticket === which) {
                count += 1
            }
        }
        var ok = message === undefined || message === null
        post({ ticket: which, ok: ok, result: {
            ticket: which, ok: ok, requests: count, failed: ok ? 0 : 1, cancelled: false, notSent: false,
            failures: ok ? [] : [{ endpoint: endpoint || "", message: String(message), followUp: followUp === true }]
        } })
        return which
    }
    // Every requestFailed is counted against the ticket in force, with the followUp of the
    // request whose answer is running (Tickets.cpp:43-50, 130-144).
    onRequestFailed: function(endpoint, error) {
        if (scopes.length === 0) {
            return
        }
        var scope = scopes[scopes.length - 1]
        var state = tickets[scope.ticket]
        if (scope.ticket === 0 || state === undefined) {
            return
        }
        state.failures = state.failures.concat([{ endpoint: endpoint, message: error, followUp: scope.followUp }])
    }
    // An answer runs with its request's ticket in force, so what it starts joins that ticket as
    // a followUp (finishTicketRequest, Tickets.cpp:94-110); then the request is settled.
    function runAnswer(request, handler) {
        var depth = scopes.length
        scopes = scopes.concat([{ ticket: request.ticket, followUp: request.followUp, handler: true }])
        openTicket = request.ticket
        handler()
        scopes = scopes.slice(0, depth)
        openTicket = scopes.length > 0 ? scopes[scopes.length - 1].ticket : 0
    }
    function settle(request, cancelled) {
        out = out.filter(function(id) { return id !== request.id })
        request.done = true
        if (request.ticket === 0) {
            return 0
        }
        var state = tickets[request.ticket]
        if (state === undefined) {
            return 0
        }
        if (cancelled) {
            state.cancelled = true
        }
        if (state.outstanding > 0) {
            state.outstanding -= 1
        }
        return finishIfDone(request.ticket)
    }
    // A call notes itself without counting as a request: one that refuses sends nothing.
    function record(name, args) {
        calls = calls.concat([{ name: name, args: args || [], ticket: openTicket }])
        if (openTicket === 0) {
            outsideTickets += 1
        }
    }
    // sendRequest and submitRequest: adopt the ticket in force, then with no server address fail
    // at once. Like the real client when it sends (dispatchRequest), the request notes
    // whether it went out carrying a sign-in (sentWithSignIn); only then does a 401 end it.
    function send(kind, method, path, body, extra) {
        lastRequestId += 1
        var request = { id: lastRequestId, kind: kind, method: method, path: path, body: body,
                        ticket: 0, followUp: false, done: false, key: "", renewing: false, retried: false,
                        sentWithSignIn: authToken !== "" }
        for (var name in extra) {
            request[name] = extra[name]
        }
        var scope = scopes.length > 0 ? scopes[scopes.length - 1] : null
        if (scope !== null && scope.ticket !== 0 && tickets[scope.ticket] !== undefined) {
            request.ticket = scope.ticket
            request.followUp = scope.handler
            tickets[scope.ticket].outstanding += 1
            tickets[scope.ticket].requests += 1
            if (waiting.indexOf(scope.ticket) < 0) {
                waiting = waiting.concat([scope.ticket])
            }
        }
        requests = requests.concat([request])
        out = out.concat([request.id])
        if (String(baseUrl).trim() === "") {
            failWith(request, "Base URL is not set.", { endpoint: path, code: "base_url_missing", message: "Base URL is not set." })
        }
        return request
    }
    // Keeps a value as the client does: told only when it differs from the client's own copy.
    function hold(name, value) {
        if (same(value, raw[name])) {
            return false
        }
        keep(name, value)
        return true
    }
    // The client's copy is replaced, and the property is given a new view of it, which tells.
    function keep(name, value) {
        raw[name] = copy(value)
        var fresh = view(function() { return root.raw[name] }, [])
        shown[name] = fresh
        root[name] = fresh
    }
    function adopt(name) {
        if (root[name] !== shown[name] && shown[name] !== undefined) {
            keep(name, root[name])
        }
    }
    // Rights as the client hands them out, told once (see the header).
    function setCapabilities(list) {
        keep("capabilities", (list instanceof Array) ? list : [])
    }
    // DownloadsClient's, compared with the client's own copy, and handed out as the real
    // client's two properties (ApiClient.h:122).
    function setDownloads(status) {
        var whole = status || ({})
        if (same(whole, raw.mediaAcquisitionStatus)) {
            return
        }
        keep("mediaAcquisitionStatus", whole)
        keep("mediaAcquisitionItems", whole.items || [])
        mediaAcquisitionActiveCount = Number(whole.activeCount || 0)
        mediaAcquisitionDownloadingCount = Number(whole.downloadingCount || 0)
        mediaAcquisitionNeedsAttentionCount = Number(whole.needsAttentionCount || 0)
        mediaAcquisitionChanged()
    }
    // DownloadsClient's waiting list, detail and protection status, held and handed out as the
    // real client's properties (ApiClient.h), and a decision's detail as a signal's map from it.
    function setReviews(releases) {
        var list = releases || []
        if (same(list, raw.acquisitionReviewReleases)) {
            return
        }
        keep("acquisitionReviewReleases", list)
        acquisitionReviewChanged()
    }
    function setDetail(detail) {
        var next = detail || ({})
        if (!same(next, raw.acquisitionReviewDetail)) {
            keep("acquisitionReviewDetail", next)
        }
    }
    function protectionArrives(status) {
        var ticket = waitingTicketOf("fetchNetworkProtectionStatus")
        keep("networkProtectionStatus", status || ({}))
        networkProtectionChanged()
        return answer(undefined, ticket !== 0 ? ticket : undefined)
    }
    function decided(releaseId, kind, detail) {
        var name = kind === "approve" ? "approveAcquisitionRelease" : kind === "inspect" ? "inspectAcquisitionRelease"
                 : kind === "reject" ? "rejectAcquisitionRelease" : "retryAcquisitionRelease"
        var ticket = waitingTicketOf(name)
        acquisitionReviewLoading = false
        setDetail(detail)
        acquisitionReviewActionCompleted(releaseId, kind, foreign(detail || ({})))
        if (followUps && ticket !== 0) {
            // The client now asks for both lists again by itself, under the decision's ticket.
            followTicket = ticket
            sendUnder(ticket, function() {
                root.fetchAcquisitionReleases("review_required", "", 50)
                root.fetchMediaAcquisition(12)
            })
            return ticket
        }
        return answer(undefined, ticket !== 0 ? ticket : undefined)
    }

    // ---- searching: findMedia, ApiClient.cpp:5054-5220 ----
    // A new call bumps the request id (5060): every answer to an older call is dropped (5078,
    // 5114, 5148, 5171, 5202, 5212), but its failure still reaches requestFailed (6801-6820).
    function findMedia(query, mediaType, providerIds) {
        record("findMedia", [query, mediaType, providerIds])
        var words = String(query === undefined || query === null ? "" : query).trim()
        var kind = mediaKind(mediaType)
        findRequestId += 1
        var id = findRequestId
        if (words === "") {
            // The flag says so even when it was already up (5061-5066).
            if (!mediaFindLoading) {
                mediaFindLoading = true
            } else {
                mediaFindLoadingChanged()
            }
        } else if (!mediaFindLoading) {
            // On a search it says so only when it goes up (5133-5136).
            mediaFindLoading = true
        }
        var providers = []
        var given = (providerIds instanceof Array) ? providerIds : []
        for (var i = 0; i < given.length; ++i) {
            var one = text(given[i]).trim()
            if (one !== "") {
                providers.push(one)
            }
        }
        send("targets", "GET", "/api/v1/find/targets?media_type=" + kind, ({}),
             { findId: id, query: words, mediaType: kind, providers: providers, empty: words === "", key: words })
    }
    // The client's lists of where an add can go, merged into the result from the first half's
    // answer; a key the first half lacks is taken out (5094-5100, 5183-5189).
    function mergeTargets(merged, targets) {
        var names = [["searchProviders", "searchProviders"], ["managerProviders", "managerCandidates"],
                     ["sourceProviders", "sourceCandidates"], ["defaultManagerProviderId", "defaultManagerProviderId"],
                     ["preferredManagerProviderId", "preferredManagerProviderId"],
                     ["defaultSourceProviderId", "defaultSourceProviderId"],
                     ["preferredSourceProviderId", "preferredSourceProviderId"]]
        for (var i = 0; i < names.length; ++i) {
            if (has(targets, names[i][1])) {
                merged[names[i][0]] = copy(targets[names[i][1]])
            } else {
                delete merged[names[i][0]]
            }
        }
        return merged
    }
    function lowerFind() {
        if (mediaFindLoading) {
            mediaFindLoading = false
        }
    }
    function targetsAnswer(request, body) {
        if (request.findId !== findRequestId) {
            return
        }
        if (!isObject(body)) {
            lowerFind()
            requestFailed("/api/v1/find/targets", "Targets response was not an object.")
            return
        }
        if (request.empty) {
            // No words: the result is replaced with no results (5090-5108).
            hold("mediaFindResult", mergeTargets({ query: "", mediaType: request.mediaType, results: [], providerErrors: [] }, body))
            lowerFind()
            return
        }
        // The search goes from inside this answer, so under the same ticket (5154-5168).
        var search = { mediaType: request.mediaType, query: request.query }
        if (request.providers.length > 0) {
            search.providers = request.providers.slice()
        }
        send("search", "POST", "/api/v1/find/search", search,
             { findId: request.findId, query: request.query, mediaType: request.mediaType, targets: copy(body), key: request.query })
    }
    function searchAnswer(request, body) {
        if (request.findId !== findRequestId) {
            return
        }
        if (!isObject(body)) {
            lowerFind()
            requestFailed("/api/v1/find/search", "Search response was not an object.")
            return
        }
        hold("mediaFindResult", mergeTargets(copy(body), request.targets))
        lowerFind()
    }
    function targetsArrive(targets, which) {
        return succeed(pick(["targets"], which), targets)
    }
    function searchArrives(answer, which) {
        return succeed(pick(["search"], which), answer)
    }
    function searchAnswers(targets, answer, which) {
        var first = pick(["targets"], which)
        if (first === null) {
            return 0
        }
        var ended = succeed(first, targets)
        if (first.empty || first.findId !== findRequestId || !isObject(targets)) {
            return ended
        }
        return succeed(newestOut(function(one) { return one.kind === "search" && one.findId === first.findId }), answer)
    }
    function findFails(words, which, detail) {
        return fail(pick(["targets", "search"], which), words, detail)
    }

    // ---- where new titles come from: ApiClient.cpp:5587-5605, 5986-6040, 6042-6066 ----
    // Every call sends; there is no flag, no guard and no failure handler, so a late answer
    // overwrites a newer one.
    function fetchManagerPreferences() {
        record("fetchManagerPreferences", [])
        send("preferences", "GET", "/api/v1/find/preferences", ({}), { key: "preferences" })
    }
    // All six ids are sent, an empty one as null; the language only when it is not empty
    // (5999-6024).
    function updateManagerPreferences(movie, series, anime, movieSource, seriesSource, animeSource, language) {
        record("updateManagerPreferences", [movie, series, anime, movieSource, seriesSource, animeSource, language])
        var body = {}
        var keys = ["moviesDefaultManagerProviderId", "tvDefaultManagerProviderId", "animeDefaultManagerProviderId",
                    "moviesDefaultSourceProviderId", "tvDefaultSourceProviderId", "animeDefaultSourceProviderId"]
        var values = [movie, series, anime, movieSource, seriesSource, animeSource]
        for (var i = 0; i < keys.length; ++i) {
            var one = text(values[i]).trim()
            body[keys[i]] = one === "" ? null : one
        }
        if (isObject(language) && Object.keys(language).length > 0) {
            body.languagePreference = copy(language)
        }
        send("savePreferences", "PATCH", "/api/v1/find/preferences", body, { key: "savePreferences" })
    }
    function updateStreamHttpEgressPolicy(policy) {
        record("updateStreamHttpEgressPolicy", [policy])
        var wanted = text(policy).trim().toLowerCase()
        if (wanted === "") {
            requestFailed("/api/v1/find/preferences", "Stream HTTP egress policy is required.")
            return
        }
        send("saveStreams", "PATCH", "/api/v1/find/preferences", { streamHttpEgressPolicy: wanted }, { key: "saveStreams" })
    }
    function preferencesAnswer(request, body) {
        if (!isObject(body)) {
            requestFailed("/api/v1/find/preferences", request.kind === "preferences"
                ? "Manager preferences response was not an object."
                : request.kind === "savePreferences" ? "Manager preferences update response was not an object."
                : "Stream egress policy update response was not an object.")
            return
        }
        hold("mediaManagerPreferences", normalisePreferences(body))
    }
    function preferencesArrive(body, which) {
        return succeed(pick(["preferences", "savePreferences", "saveStreams"], which), body)
    }
    function preferencesFail(words, which, detail) {
        return fail(pick(["preferences", "savePreferences", "saveStreams"], which), words, detail)
    }
    // normalizeFindMediaPreferencesPayload, ApiClient.cpp:347-453: the first of each list of
    // spellings that is there; none there leaves the key with no value.
    function normalisePreferences(payload) {
        var pref = isObject(payload.preferences) ? payload.preferences : ({})
        function pickOf(from, names, fallback) {
            for (var i = 0; i < names.length; ++i) {
                if (has(from, names[i])) {
                    return copy(from[names[i]])
                }
            }
            return fallback
        }
        return {
            preferences: {
                movieProviderId: pickOf(pref, ["moviesDefaultManagerProviderId", "movies_default_manager_provider_id", "movieProviderId", "movie_provider_id"]),
                seriesProviderId: pickOf(pref, ["tvDefaultManagerProviderId", "tv_default_manager_provider_id", "seriesProviderId", "series_provider_id"]),
                animeProviderId: pickOf(pref, ["animeDefaultManagerProviderId", "anime_default_manager_provider_id", "animeProviderId", "anime_provider_id"]),
                movieSourceProviderId: pickOf(pref, ["moviesDefaultSourceProviderId", "movies_default_source_provider_id", "movieSourceProviderId", "movie_source_provider_id"]),
                seriesSourceProviderId: pickOf(pref, ["tvDefaultSourceProviderId", "tv_default_source_provider_id", "seriesSourceProviderId", "series_source_provider_id"]),
                animeSourceProviderId: pickOf(pref, ["animeDefaultSourceProviderId", "anime_default_source_provider_id", "animeSourceProviderId", "anime_source_provider_id"]),
                languagePreference: pickOf(pref, ["languagePreference", "language_preference"], ({})),
                streamHttpEgressPolicy: pickOf(pref, ["streamHttpEgressPolicy", "stream_http_egress_policy"], "auto_http_only")
            },
            movieProviders: pickOf(payload, ["moviesManagerCandidates", "movies_manager_candidates", "movieProviders", "movie_providers"]),
            seriesProviders: pickOf(payload, ["tvManagerCandidates", "tv_manager_candidates", "seriesProviders", "series_providers"]),
            animeProviders: pickOf(payload, ["animeManagerCandidates", "anime_manager_candidates", "animeProviders", "anime_providers"]),
            movieSourceProviders: pickOf(payload, ["moviesSourceCandidates", "movies_source_candidates", "movieSourceProviders", "movie_source_providers"]),
            seriesSourceProviders: pickOf(payload, ["tvSourceCandidates", "tv_source_candidates", "seriesSourceProviders", "series_source_providers"]),
            animeSourceProviders: pickOf(payload, ["animeSourceCandidates", "anime_source_candidates", "animeSourceProviders", "anime_source_providers"]),
            sourceSuiteProviders: pickOf(payload, ["sourceSuiteProviders", "source_suite_providers"])
        }
    }

    // ---- adding: ApiClient.cpp:5222-5271, 5273-5431, 5496-5585 ----
    // One flag for all three: raised only when down (5238, 5373, 5525), lowered by whichever
    // answers first. One result, told only when it differs (5256, 5416, 5570). No guard.
    function raiseAdd() {
        if (!mediaAddLoading) {
            mediaAddLoading = true
        }
    }
    function lowerAdd() {
        if (mediaAddLoading) {
            mediaAddLoading = false
        }
    }
    function addMediaToManager(mediaType, item, managerProviderId, options) {
        record("addMediaToManager", [mediaType, item, managerProviderId, options])
        var body = { mediaType: mediaKind(mediaType), item: isObject(item) ? copy(item) : ({}) }
        var manager = text(managerProviderId).trim()
        if (manager !== "") {
            body.managerProviderId = manager
        }
        if (isObject(options) && Object.keys(options).length > 0) {
            body.options = copy(options)
        }
        raiseAdd()
        send("addToManager", "POST", "/api/v1/find/add", body, { key: itemTitle(item) })
    }
    function addMediaToAcquisition(mediaType, item, options) {
        record("addMediaToAcquisition", [mediaType, item, options])
        var requested = text(mediaType).trim().toLowerCase()
        var kind = requested === "series" || requested === "tv" ? "series" : requested === "anime" ? "anime" : "movie"
        var title = itemTitle(item)
        if (title === "") {
            // Refused before anything is sent, and before the flag (5284-5288).
            requestFailed("/api/v1/find/acquisition", "Title is required.")
            return
        }
        var given = isObject(item) ? item : ({})
        var opts = isObject(options) ? options : ({})
        var body = { mediaType: kind, title: title }
        if (positive(given.year) > 0) {
            body.year = positive(given.year)
        }
        var ids = has(given, "externalIds") && given.externalIds !== null ? given.externalIds : given.external_ids
        if (isObject(ids)) {
            body.externalIds = copy(ids)
        }
        // Options are taken only when given and not empty (5306-5371).
        var plain = ["sourceProviderId", "sourceSelectionRoute", "sourceSelectionMode", "sourceSuiteId", "routePolicy",
                     "requestMode", "requestScope", "metadataPolicy", "completionPolicy", "idempotencyKey", "monitorPolicy"]
        for (var i = 0; i < plain.length; ++i) {
            var value = text(opts[plain[i]]).trim()
            if (has(opts, plain[i]) && value !== "") {
                body[plain[i]] = value
            }
        }
        if (has(opts, "releaseDelaySeconds")) {
            body.releaseDelaySeconds = whole(opts.releaseDelaySeconds)
        }
        if (isObject(opts.scope)) {
            body.scope = copy(opts.scope)
        }
        if (isObject(opts.animeAudioPreference) && Object.keys(opts.animeAudioPreference).length > 0) {
            body.animeAudioPreference = copy(opts.animeAudioPreference)
        }
        if (isObject(opts.target)) {
            body.target = copy(opts.target)
        }
        if (has(opts, "targets")) {
            body.targets = (opts.targets instanceof Array) ? copy(opts.targets) : []
        }
        raiseAdd()
        send("addToAcquisition", "POST", "/api/v1/find/acquisition", body,
             { key: title, title: title, acquisitionType: kind, refusal: refusalOf(body) })
    }
    // What the server answers an add to Elixir with when it refuses its targets, or "" (elixir-server
    // acquisition/subscriptions.rs, in its order, stopping at the first refusal):
    // intent_explicit_targets 2722-2737 joins the body's `targets` with what `target` makes, its
    // own targets and then targets_from_scope 2739-2795 (targetKey and each of targetKeys through
    // target_from_key 2905-2935, which reads an SxxEyy or A key as numbers; season with episode; the
    // absolute number; the two ranges, validate_target_range; a movie's own key when it names none;
    // a scope of episodes that names nothing is refused), each refusing numbers of zero or below
    // while it is made (episode_intent_target 2847, absolute_intent_target 2877). Then
    // validate_new_targets 1522-1535 takes the targets one by one: validate_target_input 3048-3077
    // (a film's target with numbers, a season or episode of zero or below, one without the other,
    // an absolute number of zero or below), then the key, trimmed and upper-cased (the one the
    // server makes when a target carries none), must not be blank or seen before. Every one of
    // these words is a 400 (map_acquisition_input_error). The keys a target keeps in its metadata
    // are not expanded.
    function refusalOf(body) {
        var media = text(body.mediaType)
        try {
            var targets = (body.targets instanceof Array) ? body.targets.slice() : []
            var scope = body.target
            if (isObject(scope)) {
                var payload = targets.length > 0 || ((scope.targets instanceof Array) && scope.targets.length > 0)
                var made = []
                var given = typeof scope.targetKey === "string" ? [scope.targetKey] : []
                given = given.concat((scope.targetKeys instanceof Array) ? scope.targetKeys : [])
                for (var k = 0; k < given.length; ++k) {
                    if (typeof given[k] === "string") {
                        made.push(targetFromKey(given[k]))
                    }
                }
                if (number(scope.seasonNumber) && number(scope.episodeNumber)) {
                    made.push(episodeTarget(scope.seasonNumber, scope.episodeNumber))
                }
                if (number(scope.absoluteEpisodeNumber)) {
                    made.push(absoluteTarget(scope.absoluteEpisodeNumber))
                }
                var span = function(start, end, label, make) {
                    var last = number(end) ? end : start
                    if (start <= 0 || last <= 0) {
                        throw label + " range values must be greater than zero"
                    }
                    if (Math.abs(start - last) > 2000) {
                        throw label + " range is too large"
                    }
                    for (var n = Math.min(start, last); n <= Math.max(start, last); ++n) {
                        made.push(make(n))
                    }
                }
                if (number(scope.seasonNumber) && number(scope.episodeStart)) {
                    span(scope.episodeStart, scope.episodeEnd, "episode", function(n) { return episodeTarget(scope.seasonNumber, n) })
                }
                if (number(scope.absoluteEpisodeStart)) {
                    span(scope.absoluteEpisodeStart, scope.absoluteEpisodeEnd, "absolute episode", absoluteTarget)
                }
                var kind = typeof scope.kind === "string" ? scope.kind : null
                if (made.length === 0 && (media === "movie" || (kind || "").toLowerCase() === "movie")) {
                    made.push({ targetKey: "movie", mediaType: "movie" })
                }
                var named = ["episode", "selected", "selected_targets", "absolute_episode", "anime_arc", "anime-arc", "arc"]
                if (made.length === 0 && !payload && named.indexOf((kind || "").trim().toLowerCase()) >= 0) {
                    throw "target scope '" + (kind !== null ? kind : "selected") + "' requires targetKey, targetKeys, "
                          + "episodeNumber, episode range, absoluteEpisodeNumber, absolute episode range, or targets"
                }
                targets = targets.concat((scope.targets instanceof Array) ? scope.targets : [], made)
            }
            if (targets.length === 0 && media === "movie") {
                targets.push({ targetKey: "movie" })
            }
            var seen = []
            for (var i = 0; i < targets.length; ++i) {
                var one = isObject(targets[i]) ? targets[i] : ({})
                targetInput(one, media)
                var key = (typeof one.targetKey === "string" ? one.targetKey : madeKey(media, one)).trim().toUpperCase()
                if (key === "") {
                    throw "targetKey cannot be empty"
                }
                if (seen.indexOf(key) >= 0) {
                    return "duplicate acquisition target key in request"
                }
                seen.push(key)
            }
        } catch (words) {
            if (typeof words !== "string") {
                throw words
            }
            return words
        }
        return ""
    }
    // validate_target_input, on the target's own kind or else the request's.
    function targetInput(target, media) {
        var season = number(target.seasonNumber), episode = number(target.episodeNumber)
        var absolute = number(target.absoluteEpisodeNumber)
        if ((text(target.mediaType) || media) === "movie" && (season || episode || absolute)) {
            throw "movie acquisition targets cannot include episode numbers"
        }
        if (season && episode) {
            if (target.seasonNumber <= 0 || target.episodeNumber <= 0) {
                throw "seasonNumber and episodeNumber must be greater than zero"
            }
        } else if (season || episode) {
            throw "seasonNumber and episodeNumber must be provided together"
        }
        if (absolute && target.absoluteEpisodeNumber <= 0) {
            throw "absoluteEpisodeNumber must be greater than zero"
        }
    }
    // A target made from `target` has the request's own kind (episode_intent_target and the rest).
    function episodeTarget(season, episode, key) {
        if (season <= 0 || episode <= 0) {
            throw "seasonNumber and episodeNumber must be greater than zero"
        }
        return { targetKey: key !== undefined ? key : "S" + padded(season, 2) + "E" + padded(episode, 2),
                 seasonNumber: season, episodeNumber: episode }
    }
    function absoluteTarget(absolute) {
        if (absolute <= 0) {
            throw "absoluteEpisodeNumber must be greater than zero"
        }
        return { targetKey: "A" + padded(absolute, 4), absoluteEpisodeNumber: absolute }
    }
    // target_from_key: a season-and-episode key is kept as given, with its numbers; an absolute
    // one is made anew (parse_season_episode_key splits at the first E; a number is read as
    // Rust's i32 reads it: a sign and digits, in range).
    function targetFromKey(given) {
        var key = given.trim().toUpperCase()
        if (key === "") {
            throw "targetKey cannot be empty"
        }
        var split = key.indexOf("E", 1)
        if (key.charAt(0) === "S" && split > 0) {
            var season = keyNumber(key.substring(1, split)), episode = keyNumber(key.substring(split + 1))
            if (season !== null && episode !== null) {
                return episodeTarget(season, episode, key)
            }
        }
        if (key.charAt(0) === "A" && keyNumber(key.substring(1)) !== null) {
            return absoluteTarget(keyNumber(key.substring(1)))
        }
        return { targetKey: key }
    }
    function keyNumber(digits) {
        if (!/^[+-]?[0-9]+$/.test(digits)) {
            return null
        }
        var value = parseInt(digits, 10)
        return value >= -2147483648 && value <= 2147483647 ? value : null
    }
    function number(value) { return typeof value === "number" }
    function padded(value, width) {
        var digits = String(value)
        while (digits.length < width) {
            digits = "0" + digits
        }
        return digits
    }
    // generated_target_key, subscriptions.rs:3079-3095.
    function madeKey(mediaType, target) {
        if (number(target.seasonNumber) && number(target.episodeNumber)) {
            return "S" + padded(target.seasonNumber, 2) + "E" + padded(target.episodeNumber, 2)
        }
        if (number(target.absoluteEpisodeNumber)) {
            return "A" + padded(target.absoluteEpisodeNumber, 4)
        }
        if (text(target.airDate).trim() !== "") {
            return "date:" + text(target.airDate).trim()
        }
        return mediaType === "movie" ? "movie" : "series"
    }
    function addScopedMediaFromFind(mediaType, item, sourceProviderId, scope, routePolicy, animeAudioPreference) {
        record("addScopedMediaFromFind", [mediaType, item, sourceProviderId, scope, routePolicy, animeAudioPreference])
        var provider = text(sourceProviderId).trim()
        if (provider === "") {
            // Refused before anything is sent, and before the flag (5503-5509).
            requestFailed("/api/v1/find-media/scoped-add", "Install or enable an acquisition source before adding scoped media.")
            return
        }
        var kind = acquisitionKind(mediaType)
        var body = { providerId: provider, mediaType: kind, result: scopedIdentity(kind, item),
                     scope: isObject(scope) ? copy(scope) : ({}) }
        var route = text(routePolicy).trim()
        if (route !== "") {
            body.routePolicy = route
        }
        if (isObject(animeAudioPreference) && Object.keys(animeAudioPreference).length > 0) {
            body.animeAudioPreference = copy(animeAudioPreference)
        }
        raiseAdd()
        send("addScoped", "POST", "/api/v1/find-media/scoped-add", body,
             { key: itemTitle(item), item: isObject(item) ? copy(item) : ({}), acquisitionType: kind })
    }
    function addAnswer(request, body) {
        var endpoints = { addToManager: ["/api/v1/find/add", "Add response was not an object."],
                          addToAcquisition: ["/api/v1/find/acquisition", "Acquisition response was not an object."],
                          addScoped: ["/api/v1/find-media/scoped-add", "Scoped add response was not an object."] }
        if (!isObject(body)) {
            lowerAdd()
            requestFailed(endpoints[request.kind][0], endpoints[request.kind][1])
            return
        }
        var result = copy(body)
        if (request.kind === "addToAcquisition") {
            // What the client adds (5390-5414).
            var detail = isObject(result.detail) ? result.detail : ({})
            var subscription = isObject(detail.subscription) ? detail.subscription : ({})
            var subscriptionId = text(valueOf(subscription, "subscriptionId", subscription.subscription_id))
            if (subscriptionId !== "") {
                result.intentId = subscriptionId
                result.intent_id = subscriptionId
            }
            result.title = text(valueOf(subscription, "title", request.title))
            result.mediaType = text(valueOf(subscription, "mediaType", request.acquisitionType))
            result.managerLabel = "Elixir acquisition"
            result.manager_label = "Elixir acquisition"
            result.nativeAcquisition = true
            var mode = text(valueOf(subscription, "requestMode", valueOf(subscription, "request_mode", "monitored")))
            result.requestMode = mode
            result.requestScope = text(valueOf(subscription, "requestScope", valueOf(subscription, "request_scope", "subscription")))
            result.oneShot = mode === "one_shot"
        } else if (request.kind === "addScoped") {
            // What the client adds (5545-5568).
            var scopedId = text(valueOf(result, "subscriptionId", result.subscription_id))
            if (scopedId !== "") {
                result.intentId = scopedId
                result.intent_id = scopedId
            }
            result.title = text(valueOf(request.item, "title", valueOf(request.item, "name", "Media")))
            result.mediaType = request.acquisitionType
            result.managerLabel = "Elixir acquisition"
            result.manager_label = "Elixir acquisition"
            result.nativeAcquisition = true
            result.scopedFindMedia = true
            var scopedMode = text(valueOf(result, "requestMode", valueOf(result, "request_mode", "one_shot")))
            result.requestMode = scopedMode
            result.requestScope = text(valueOf(result, "requestScope", valueOf(result, "request_scope", "selected_targets")))
            result.oneShot = scopedMode === "one_shot"
        }
        hold("mediaAddResult", result)
        lowerAdd()
    }
    function addAnswers(answer, which) {
        return succeed(pick(["addToManager", "addToAcquisition", "addScoped"], which), answer)
    }
    function addFails(words, which, detail) {
        return fail(pick(["addToManager", "addToAcquisition", "addScoped"], which), words, detail)
    }

    // ---- how much of a show: fetchFindMediaScopePreview, ApiClient.cpp:5433-5494 ----
    // Emptied, and told, before every request (5449-5450); its flag rises only when down
    // (5451); an older call's answer is dropped (5461, 5486), its failure is not.
    function fetchFindMediaScopePreview(mediaType, item, sourceProviderId) {
        record("fetchFindMediaScopePreview", [mediaType, item, sourceProviderId])
        var kind = acquisitionKind(mediaType)
        var body = { mediaType: kind, result: scopedIdentity(kind, item) }
        var provider = text(sourceProviderId).trim()
        if (provider !== "") {
            body.providerId = provider
        }
        previewRequestId += 1
        var id = previewRequestId
        keep("mediaScopePreview", ({}))
        if (!mediaScopePreviewLoading) {
            mediaScopePreviewLoading = true
        }
        send("preview", "POST", "/api/v1/find-media/scope-preview", body, { previewId: id, key: itemTitle(item) })
    }
    function lowerPreview() {
        if (mediaScopePreviewLoading) {
            mediaScopePreviewLoading = false
        }
    }
    function previewAnswer(request, body) {
        if (request.previewId !== previewRequestId) {
            return
        }
        if (!isObject(body)) {
            lowerPreview()
            requestFailed("/api/v1/find-media/scope-preview", "Scope preview response was not an object.")
            return
        }
        hold("mediaScopePreview", copy(body))
        lowerPreview()
    }
    function previewArrives(answer, which) {
        return succeed(pick(["preview"], which), answer)
    }
    function previewFails(words, which, detail) {
        return fail(pick(["preview"], which), words, detail)
    }

    // ---- Fix match: ApiClient.cpp:1882-1954 ----
    // No ids of the request, no comparison, no flag, no guard, no failure handler: every answer
    // is told.
    function fetchReviewQueue(status, limit, offset) {
        record("fetchReviewQueue", [status, limit, offset])
        var parts = []
        var wanted = text(status).trim()
        if (wanted !== "") {
            parts.push("status=" + encodeURIComponent(wanted))
        }
        if (whole(limit) > 0) {
            parts.push("limit=" + whole(limit))
        }
        if (whole(offset) > 0) {
            parts.push("offset=" + whole(offset))
        }
        send("reviewQueue", "GET", "/api/v1/library/review/queue" + (parts.length > 0 ? "?" + parts.join("&") : ""), ({}), { key: wanted })
    }
    // An empty id sends nothing and says nothing (1910-1912): its ticket ends "not sent". The id
    // goes into the path as it was given.
    function fetchReviewQueueDetail(reviewId) {
        record("fetchReviewQueueDetail", [reviewId])
        if (text(reviewId).trim() === "") {
            return
        }
        send("reviewDetail", "GET", "/api/v1/library/review/queue/" + text(reviewId), ({}), { key: text(reviewId) })
    }
    // An empty id is refused inside the call (1928-1931). Only ids with a value are sent
    // (1936-1941). The plain "ok" is taken as it is (allowNonJson, 1943-1953).
    function applyReviewMatch(reviewId, libraryType, externalIds, normalizedKey) {
        record("applyReviewMatch", [reviewId, libraryType, externalIds, normalizedKey])
        if (text(reviewId).trim() === "") {
            requestFailed("/api/v1/library/review/queue/:id/apply", "Review id is required.")
            return
        }
        var body = { library_type: text(libraryType).trim() }
        if (text(normalizedKey).trim() !== "") {
            body.normalized_key = text(normalizedKey).trim()
        }
        var ids = {}
        var given = isObject(externalIds) ? externalIds : ({})
        for (var name in given) {
            if (given[name] !== undefined && text(given[name]).trim() !== "") {
                ids[name] = copy(given[name])
            }
        }
        body.external_ids = ids
        send("applyMatch", "POST", "/api/v1/library/review/queue/" + text(reviewId) + "/apply", body,
             { key: text(reviewId), reviewId: text(reviewId) })
    }
    function reviewAnswer(request, body) {
        if (request.kind === "reviewQueue") {
            if (!(body instanceof Array)) {
                requestFailed("/api/v1/library/review/queue", "Review queue response was not a list.")
                return
            }
            reviewQueueReceived(foreign(body))
        } else if (request.kind === "reviewDetail") {
            if (!isObject(body)) {
                requestFailed("/api/v1/library/review/queue/:id", "Review detail response was not an object.")
                return
            }
            reviewDetailReceived(foreign(body))
        } else {
            reviewApplied(request.reviewId)
        }
    }
    function queueArrives(list, which) { return succeed(pick(["reviewQueue"], which), list) }
    function queueFails(words, which, detail) { return fail(pick(["reviewQueue"], which), words, detail) }
    function detailArrives(detail, which) { return succeed(pick(["reviewDetail"], which), detail) }
    function detailFails(words, which, detail) { return fail(pick(["reviewDetail"], which), words, detail) }
    function matchApplied(which) { return succeed(pick(["applyMatch"], which), "ok") }
    function matchFails(words, which, detail) { return fail(pick(["applyMatch"], which), words, detail) }

    // ---- the add-ons: ApiClient.cpp:1956-1990, 6068-6080 ----
    // A look for new add-ons (refreshExtensionsCatalog) and the list share one counter: only the
    // newest call's answer is taken, and the lists tell of themselves only when they differ.
    function fetchExtensionsCatalog() {
        record("fetchExtensionsCatalog", [])
        catalogRequestId += 1
        send("catalog", "GET", "/api/v1/extensions/catalog", ({}), { catalogId: catalogRequestId })
    }
    function refreshExtensionsCatalog() {
        record("refreshExtensionsCatalog", [])
        catalogRequestId += 1
        send("catalogRefresh", "POST", "/api/v1/extensions/registries/refresh", ({}), { catalogId: catalogRequestId })
    }
    function catalogAnswer(request, body) {
        if (request.catalogId !== catalogRequestId) {
            return
        }
        if (!isObject(body)) {
            if (request.kind === "catalog") {
                requestFailed("/api/v1/extensions/catalog", "Extensions catalog response was not an object.")
            } else {
                requestFailed("/api/v1/extensions/registries/refresh", "Extensions refresh response was not an object.")
            }
            return
        }
        var installed = (body.installed instanceof Array) ? copy(body.installed) : []
        var available = (body.available instanceof Array) ? copy(body.available) : []
        var core = (body.core_extensions instanceof Array) ? copy(body.core_extensions) : []
        if (!same(installed, raw.extensionsInstalled) || !same(available, raw.extensionsAvailable)
                || !same(core, raw.extensionsCore)) {
            keep("extensionsInstalled", installed)
            keep("extensionsAvailable", available)
            keep("extensionsCore", core)
            extensionsCatalogChanged()
        }
    }
    function catalogArrives(catalog, which) { return succeed(pick(["catalog", "catalogRefresh"], which), catalog) }
    function catalogFails(words, which, detail) { return fail(pick(["catalog", "catalogRefresh"], which), words, detail) }

    // ---- how a request ends ----
    function answerOf(request, body) {
        switch (request.kind) {
        case "targets": return targetsAnswer(request, body)
        case "search": return searchAnswer(request, body)
        case "preferences": case "savePreferences": case "saveStreams": return preferencesAnswer(request, body)
        case "addToManager": case "addToAcquisition": case "addScoped": return addAnswer(request, body)
        case "preview": return previewAnswer(request, body)
        case "catalog": case "catalogRefresh": return catalogAnswer(request, body)
        default: return reviewAnswer(request, body)
        }
    }
    // What each request's own failure handler does: the flags come down, but an older search or
    // preview leaves the flag as it is (5112-5121, 5200-5219, 5264-5270, 5484-5493). The other
    // calls have none.
    function failureOf(request) {
        if (request.kind === "targets" || request.kind === "search") {
            if (request.findId === findRequestId) {
                lowerFind()
            }
        } else if (request.kind === "preview") {
            if (request.previewId === previewRequestId) {
                lowerPreview()
            }
        } else if (request.kind === "addToManager" || request.kind === "addToAcquisition" || request.kind === "addScoped") {
            lowerAdd()
        }
    }
    function succeed(request, body) {
        if (request === null) {
            return 0
        }
        if (text(request.refusal) !== "") {
            // ApiError::BadRequest: { code: "bad_request", message } with 400.
            return fail(request, request.refusal, { status: 400, code: "bad_request" })
        }
        runAnswer(request, function() { root.answerOf(request, body) })
        return settle(request, false)
    }
    // emitRequestError (ApiClient.cpp:6801-6820): inside the request's answer, its own handler,
    // then requestFailedDetailed, then requestFailed; then the request is settled.
    function failWith(request, message, error) {
        runAnswer(request, function() {
            root.failureOf(request)
            root.requestFailedDetailed(request.path, root.foreign(error))
            root.requestFailed(request.path, message)
        })
        return settle(request, false)
    }
    // A failed answer. The detail is as parseApiErrorPayload builds it. A 401, as the
    // real client takes it: with a refresh token, a request not yet sent again waits for a
    // renewed sign-in and nothing is said. Otherwise, if the request went out carrying a sign-in,
    // the server ended that sign-in: it is forgotten and authExpired is told before the request's
    // own failure. A request that went out with no sign-in only fails, as any other would.
    function fail(request, words, detail) {
        if (request === null) {
            return 0
        }
        var message = text(words).trim() === "" ? "Request failed." : text(words).trim()
        var given = isObject(detail) ? detail : ({})
        var status = has(given, "status") ? whole(given.status) : 500
        if (status === 401 && !request.retried && hasRefreshToken) {
            request.retried = true
            request.renewing = true
            refreshInFlight = true
            return 0
        }
        var error = { endpoint: request.path, message: message }
        if (status > 0) {
            error.status = status
        }
        if (text(given.code).trim() !== "") {
            error.code = text(given.code).trim()
        }
        if (isObject(given.details)) {
            error.details = copy(given.details)
            if (has(given.details, "retry")) {
                error.retry = copy(given.details.retry)
            }
            if (has(given.details, "fallback")) {
                error.fallback = copy(given.details.fallback)
            }
        }
        if (status === 401 && request.sentWithSignIn && !refreshInFlight) {
            forgetSignIn()
            authExpired(message)
        }
        return failWith(request, message, error)
    }
    function oddAnswer(which) {
        var kinds = ["targets", "search", "preferences", "savePreferences", "saveStreams", "addToManager",
                     "addToAcquisition", "addScoped", "preview", "reviewQueue", "reviewDetail", "catalog", "catalogRefresh"]
        var request = pick(kinds, which)
        return succeed(request, request !== null && request.kind === "reviewQueue" ? ({}) : [])
    }
    // A body that is not JSON (6457-6476): both signals, code invalid_json and no status, and the
    // request's own handler runs. A match takes any body as its "ok" (allowNonJson).
    function garbledAnswer(which) {
        var request = pick(["targets", "search", "preferences", "savePreferences", "saveStreams", "addToManager",
                            "addToAcquisition", "addScoped", "preview", "reviewQueue", "reviewDetail", "applyMatch",
                            "catalog", "catalogRefresh"], which)
        if (request === null) {
            return 0
        }
        if (request.kind === "applyMatch") {
            return succeed(request, "")
        }
        var words = "Invalid JSON: illegal value"
        return failWith(request, words, { endpoint: request.path, code: "invalid_json", message: words })
    }

    // ---- a sign-in that ran out and was renewed or not: the real client's renewal ----
    // The renewal worked: the new sign-in is taken and every waiting request is sent again. Each
    // is out again under its own ticket; answer it as usual. Sent again, each notes afresh that
    // it now carries a sign-in, as the real client does at every sending.
    function renewed(token) {
        authToken = text(token).trim() !== "" ? text(token).trim() : authToken + "-renewed"
        refreshInFlight = false
        for (var i = 0; i < requests.length; ++i) {
            if (requests[i].renewing && out.indexOf(requests[i].id) >= 0) {
                requests[i].sentWithSignIn = authToken !== ""
            }
            requests[i].renewing = false
        }
    }
    // The renewal failed (finishRefreshFailure): the sign-in is forgotten, then every
    // waiting request fails under its own ticket, then authExpired.
    function renewalFails(words) {
        var message = text(words).trim() !== "" ? text(words).trim() : "This device was signed out."
        refreshInFlight = false
        forgetSignIn()
        var waited = requests.filter(function(one) { return one.renewing && root.out.indexOf(one.id) >= 0 })
        for (var i = 0; i < waited.length; ++i) {
            waited[i].renewing = false
            failWith(waited[i], message, { endpoint: waited[i].path, code: "auth_refresh_failed", message: message })
        }
        authExpired(message)
        return waited.length
    }

    // ---- a sign-out and a change of server: ApiClient.cpp:1125-1140, 501-511, 6604-6672 ----
    // Every request out is dropped: its ticket ends cancelled, with no failure, and its own
    // failure handler does not run, so the shared flags stay up (6338-6341, 6403-6407). One that
    // was waiting for a renewed sign-in runs its failure handler and fails on the shared signals,
    // counted under no ticket, and its ticket ends cancelled all the same (6604-6623). Nothing
    // the client holds is emptied; the sign-in is forgotten; the tickets end a turn later.
    function signOut(options) {
        var ending = dropEverything("Signed out.", options)
        forgetSignIn()
        logoutCompleted()
        endDropped(ending)
    }
    function changeServer(url, options) {
        var next = serverAddress(url)
        if (next === baseUrl) {
            return
        }
        var ending = []
        if (baseUrl !== "") {
            ending = dropEverything("Server changed.", options)
            forgetSignIn()
        }
        baseUrl = next
        endDropped(ending)
    }
    // normalizeBaseUrl (6248-6270): http:// when no scheme is given, the scheme and host in
    // lower case, no path; something that is no address becomes "".
    function serverAddress(value) {
        var given = text(value).trim()
        if (given === "") {
            return ""
        }
        if (!/^https?:\/\//i.test(given)) {
            given = "http://" + given
        }
        var parts = /^(https?):\/\/(?:[^@\/?#]*@)?([^\/?#:]+)(:\d+)?/i.exec(given)
        return parts === null ? "" : parts[1].toLowerCase() + "://" + parts[2].toLowerCase() + (parts[3] || "")
    }
    function dropEverything(reason, options) {
        var renewing = options && options.renewing !== undefined ? options.renewing : []
        var dropped = [], waited = []
        for (var i = 0; i < requests.length; ++i) {
            var one = requests[i]
            if (out.indexOf(one.id) < 0) {
                continue
            }
            if (one.renewing || renewing === true || ((renewing instanceof Array) && renewing.indexOf(one.id) >= 0)) {
                waited.push(one)
            } else {
                dropped.push(one)
            }
        }
        var ending = []
        function drop(request) {
            out = out.filter(function(id) { return id !== request.id })
            request.done = true
            request.renewing = false
            var state = tickets[request.ticket]
            if (request.ticket !== 0 && state !== undefined) {
                state.cancelled = true
                state.outstanding = Math.max(0, state.outstanding - 1)
                if (ending.indexOf(request.ticket) < 0) {
                    ending.push(request.ticket)
                }
            }
        }
        for (var d = 0; d < dropped.length; ++d) {
            drop(dropped[d])
        }
        // The folds and the review flag are reset (6637-6641).
        downloadsOut = false
        downloadsQueued = 0
        reviewsOut = false
        reviewsQueued = null
        heldFailures = ({})
        followUpOut = ({})
        flagTickets = ({})
        followTicket = 0
        acquisitionReviewLoading = false
        refreshInFlight = false
        for (var w = 0; w < waited.length; ++w) {
            var request = waited[w]
            runAnswer({ ticket: 0, followUp: request.followUp }, function() {
                root.failureOf(request)
                root.requestFailedDetailed(request.path, root.foreign({ endpoint: request.path, code: "auth_refresh_failed", message: reason }))
                root.requestFailed(request.path, reason)
            })
            drop(request)
        }
        // DownloadsClient's calls under a ticket are dropped too.
        for (var t = 0; t < waiting.length; ++t) {
            if (tickets[waiting[t]] === undefined && ending.indexOf(waiting[t]) < 0) {
                ending.push(waiting[t])
            }
        }
        return ending
    }
    function forgetSignIn() {
        authToken = ""
        hasRefreshToken = false
        keep("capabilities", [])
        homeRole = ""
        activeProfileName = ""
    }
    function endDropped(ending) {
        for (var i = 0; i < ending.length; ++i) {
            var ticket = ending[i]
            if (tickets[ticket] !== undefined) {
                finishIfDone(ticket)
                continue
            }
            var count = 0
            for (var c = 0; c < calls.length; ++c) {
                if (calls[c].ticket === ticket) {
                    count += 1
                }
            }
            waiting = waiting.filter(function(one) { return one !== ticket })
            post({ ticket: ticket, ok: false, result: { ticket: ticket, ok: false, requests: count, failed: 0, failures: [],
                                                        cancelled: true, notSent: false } })
        }
    }

    // ---- looking up ----
    // Forgets the calls and the requests that have ended; what is still out can still be
    // answered.
    function forget() {
        calls = []
        outsideTickets = 0
        requests = requests.filter(function(one) { return root.out.indexOf(one.id) >= 0 })
        var kept = []
        for (var i = 0; i < requests.length; ++i) {
            if (requests[i].ticket !== 0 && kept.indexOf(requests[i].ticket) < 0) {
                kept.push(requests[i].ticket)
            }
        }
        waiting = kept
    }
    function sentTo(path) {
        var count = 0
        for (var i = 0; i < requests.length; ++i) {
            if (String(requests[i].path).indexOf(path) === 0) {
                count += 1
            }
        }
        return count
    }
    function lastRequest(kind) {
        for (var i = requests.length - 1; i >= 0; --i) {
            if (requests[i].kind === kind) {
                return requests[i]
            }
        }
        return null
    }
    function isOut(id) { return out.indexOf(id) >= 0 }
    function newestOut(test) {
        for (var i = requests.length - 1; i >= 0; --i) {
            if (out.indexOf(requests[i].id) >= 0 && !requests[i].renewing && test(requests[i])) {
                return requests[i]
            }
        }
        return null
    }
    function pick(kinds, which) {
        return newestOut(function(one) {
            if (kinds.indexOf(one.kind) < 0) {
                return false
            }
            if (typeof which === "number") {
                return one.id === which
            }
            if (typeof which === "string") {
                return one.key === which || one.kind === which
            }
            return true
        })
    }

    // ---- the client's own conversions ----
    function mediaKind(value) {             // normalizeMediaType, ApiClient.cpp:290-302
        var kind = text(value).trim().toLowerCase()
        return kind === "movie" || kind === "movies" ? "movies" : kind === "series" || kind === "tv" ? "tv"
             : kind === "anime" ? "anime" : "movies"
    }
    function acquisitionKind(value) {       // normalizeAcquisitionMediaType, 304-316
        var kind = text(value).trim().toLowerCase()
        return kind === "movie" || kind === "movies" ? "movie" : kind === "series" || kind === "tv" ? "series"
             : kind === "anime" ? "anime" : "movie"
    }
    function scopedIdentity(kind, item) {   // findMediaScopedIdentity, 318-345
        var given = isObject(item) ? item : ({})
        var result = copy(given)
        result.kind = kind
        var title = itemTitle(given)
        if (title !== "") {
            result.title = title
        }
        if (positive(given.year) > 0) {
            result.year = positive(given.year)
        }
        var ids = has(given, "externalIds") && given.externalIds !== null ? given.externalIds : given.external_ids
        if (isObject(ids)) {
            result.externalIds = copy(ids)
        }
        return result
    }
    // item.value("title", item.value("name")): a title that is there wins, even when empty.
    function itemTitle(item) {
        return text(valueOf(item, "title", isObject(item) ? item.name : undefined)).trim()
    }
    function valueOf(from, name, fallback) { return has(from, name) ? from[name] : fallback }
    function has(from, name) { return from !== null && typeof from === "object" && Object.prototype.hasOwnProperty.call(from, name) }
    function isObject(value) { return value !== null && typeof value === "object" && !(value instanceof Array) }
    // QVariant::toString: nothing for nothing, an object or a list.
    function text(value) {
        if (value === undefined || value === null || typeof value === "object") {
            return ""
        }
        return String(value)
    }
    // QVariant::toInt: a number, or a string of digits; else 0.
    function whole(value) {
        if (typeof value === "number") {
            return isFinite(value) ? Math.trunc(value) : 0
        }
        if (typeof value === "boolean") {
            return value ? 1 : 0
        }
        if (typeof value === "string" && /^\s*[+-]?\d+\s*$/.test(value)) {
            return parseInt(value, 10)
        }
        return 0
    }
    function positive(value) {
        var number = whole(value)
        return number > 0 ? number : 0
    }
    function copy(value) {
        return value === undefined ? undefined : JSON.parse(JSON.stringify(value))
    }
    // What the real client hands a page is not made of JavaScript's own arrays and objects.
    // Measured in the real app on Qt 6.9 (probes on the sample server, 2026-11-27):
    //
    //  - A list that comes out of the C++ (a property, a list inside a property, a signal's
    //    argument) has a length, its items by number and every method of an array; slice(),
    //    map() and filter() give real arrays, [].concat(list) spreads it and JSON.stringify
    //    writes it as a list: but Array.isArray() says FALSE for it. `value instanceof Array`
    //    is true for both kinds.
    //  - Each read of an item of such a list gives a fresh object: `list[0] === list[0]` is
    //    false, so an item cannot be found again by asking whether it is the same one.
    //  - A write into what the client gave is lost without a word: `item.shown = true` leaves
    //    `item.shown` undefined, and `list.push(x)` leaves the list as long as it was.
    //  - What is kept from a PROPERTY is a window onto the property, not a snapshot: after the
    //    client's next answer a kept map, a kept list and even a kept item read the new answer
    //    (a kept results[0].title went from "Lighthouse Road" to "Copper Sky"). Only a copy
    //    keeps what it was. A signal's argument has no property behind it and stays as it was.
    //
    // A store that leans on any of these works in the tests and fails in the app, so every value
    // this stand-in hands out is made the same way, all the way down: a property holds a view of
    // the client's own copy (keep()), a signal's argument a view of a copy of its own
    // (foreign()). Where it cannot be exactly the same it is harsher, never kinder: a push
    // throws here (the real list stays as long as it was, without a word), an in-place sort
    // does nothing or throws, and a list read twice from one kept map is two objects.
    function foreign(value) {
        if (value === null || value === undefined || typeof value !== "object") {
            return value
        }
        var kept = copy(value)
        return view(function() { return kept }, [])
    }
    // A view of what `source()` holds at `path`, read at the time of every read, so a view
    // kept from before reads what is there now, and nothing where there is nothing. Its keys
    // are the ones there when it was made (the engine gives no way to change them later), but
    // a list's length is read afresh.
    function view(source, path) {
        var now = reach(source, path)
        var out
        if (now instanceof Array) {
            out = Object.create(Array.prototype)
            for (var i = 0; i < now.length; ++i) {
                lend(out, source, path, String(i))
            }
            Object.defineProperty(out, "length", { enumerable: false, get: function() {
                var list = root.reach(source, path)
                return list instanceof Array ? list.length : undefined
            } })
            Object.defineProperty(out, "toJSON", { enumerable: false, value: function() { return root.copy(root.reach(source, path)) } })
            // The engine spreads the client's lists in concat as it does arrays.
            Object.defineProperty(out, Symbol.isConcatSpreadable, { value: true })
        } else {
            out = ({})
            for (var key in now) {
                lend(out, source, path, key)
            }
        }
        return Object.preventExtensions(out)
    }
    // One item or field of a view: read afresh each time, a fresh view for a map or a list,
    // and never written.
    function lend(to, source, path, name) {
        var where = path.concat([name])
        Object.defineProperty(to, name, { enumerable: true, configurable: false, get: function() {
            var value = root.reach(source, where)
            return value !== null && typeof value === "object" ? root.view(source, where) : value
        } })
    }
    function reach(source, path) {
        var value = source()
        for (var i = 0; i < path.length; ++i) {
            if (!has(value, path[i])) {
                return undefined
            }
            value = value[path[i]]
        }
        return value
    }
    // The client compares maps whole, key by key, whatever their order.
    function same(a, b) { return canonical(a) === canonical(b) }
    function canonical(value) {
        if (value instanceof Array) {
            return "[" + value.map(canonical).join(",") + "]"
        }
        if (isObject(value)) {
            var keys = Object.keys(value).filter(function(key) { return value[key] !== undefined }).sort()
            return "{" + keys.map(function(key) { return JSON.stringify(key) + ":" + canonical(value[key]) }).join(",") + "}"
        }
        return value === undefined ? "null" : JSON.stringify(value)
    }
}
