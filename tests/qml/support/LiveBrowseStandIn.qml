import QtQuick

// A stand-in for liveApiClient in the tests of Live TV and of one programme's page: the four
// calls those pages read through (browseProviders, browseCatalogs, browseCatalogItems,
// browseItem), cancel and cancelAll, and the signals they listen to. It is written from the real
// client (src/live/LiveApiClient.cpp, LiveTypes.cpp), way by way, as the real one behaves with
// its calls for the new pages, and it is not kind. A store that falls for one of these must fail
// its tests:
//   - every call returns a new request number at once, never 0, and answers NOTHING until the
//     test says so (enqueue). An answer comes only on browseAnswered, with its own number and
//     generation; never on the four older answer signals, which this stand-in does not have.
//   - a failure the test gives comes one turn later (turn(), wait(0), tryVerify): the C++ posts
//     most of its own (or the reply finishes later). A number gets an answer or a failure or a
//     cancellation, never two of them.
//   - but the C++ can also refuse a request INSIDE the call that sends it, before the call
//     returns its number: a line of requests waiting for a renewed sign-in that is full
//     (queueForAuthRefresh: LIVE_CLIENT_AUTH_QUEUE_FULL), a sign-in it cannot renew
//     (LIVE_AUTH_REQUIRED "The Live session cannot be refreshed."), a server address it cannot use
//     (dispatch: LIVE_CLIENT_BASE_URL_INVALID, LIVE_CLIENT_ENDPOINT_INVALID); and a renewal that
//     fails at once can cancel everything inside the call. Off by default: with refuseInside set
//     to an error map (authQueueFull(), cannotRenew(), baseUrlInvalid(), endpointInvalid()) every
//     call that would go on the wire is refused inside itself with that map; with "cancel" it is
//     cancelled inside itself. refuseInsideKinds, when not empty, names the only kinds refused so.
//     Such a call is noted with wire false and inside true. Bad input still fails a turn later.
//   - bad input (a provider id that is not a UUID, a list or filter id the client refuses, more
//     than 12 filters, a filter value that is not a string, a bool or a list of strings, a value
//     over 512 characters, a list over 200 values, a place for "more" over 2048 characters, a
//     limit outside 1 to 100, a key the client refuses) sends nothing and fails one turn later
//     with LIVE_CLIENT_INVALID_REQUEST, at "/api/v1/live/catalogs" or "/api/v1/live/items"
//     (endpointForCatalogPage, getItem). Bad input wins over no sign-in, as in enqueue.
//   - with no sign-in nothing is sent and the call fails one turn later with LIVE_AUTH_REQUIRED
//     "Sign in to browse Live content." (enqueue).
//   - cancel(id) on a request not on the wire (refused, or with no sign-in) tells
//     requestCancelled inside the call, and its failure never comes. On the wire it tells inside
//     the call too (an abort finishes the reply at once), unless abortsFinishLater is set: then
//     it tells when the test calls finishAborted(id), or when the test answers or fails it (the
//     reply that finished is the aborted one). Either way its answer is never delivered.
//     cancelAll() cancels every request out, in no promised order (here the newest first).
//   - a change of server, of account sign-in, of profile or of rights (changeContext()): the new
//     context taken as the one in force first (so the same change told again from inside it is
//     no change), then signInEnding, then every request cancelled (each told), then
//     authContextInvalidated. A sign-out (dropSignIn(), as clearAuthenticationState): the
//     sign-in goes first (signInEnding while it still holds, then every request cancelled, the
//     handler of authTokenChanged), then the session goes, which is a change of context
//     (signInEnding again, every request cancelled again, then authContextInvalidated). A
//     request asked for between the two is cancelled by the second. Nothing when nobody is
//     signed in.
//   - a refusal in Live's own form with a code the client knows comes with the server's map
//     (code, message, retryable, and retryAfterSeconds and providerId only when sent). One in
//     Live's own form with a code it does not know and a status of 400 or more comes as an
//     answer it does not understand,
//     exactly six keys: LIVE_CLIENT_UNKNOWN_ANSWER, "The server answered in a way Elixir doesn't
//     understand.", retryable true whatever the server said, the status (500 when the test gives
//     none), and the server's own code (trimmed, at most 128 characters) and words (trimmed, at
//     most 512) for the details only (complete). A blank code, or a code it does not know with a
//     status below 400, is no refusal in Live's form to the client. A refusal NOT in Live's form
//     (a proxy's page, an empty 502) is the client's LIVE_CLIENT_NETWORK "The Live request could not be completed.",
//     retryable: Qt reports an error for every status of 400 and over, so "The Live request
//     failed with HTTP <n>." is reached only by a status below 400 (refusedWithStatus). An answer
//     the client cannot read is refused whole, with LIVE_CLIENT_CONTRACT_INVALID and the JSON
//     path as its message (the parsers of LiveTypes).
//   - the server seals a programme's key, its pictures' ids and its pictures' keys anew at
//     every answer, so nothing it sends stays the same from read to read. With freshKeys (on by
//     default) every answer here is handed out with new keys and ids; seal(item) does the same
//     for a test's own answer, and sealFixed(item) keeps one item's keys as they are.
//   - what an answer hands out is not plain JavaScript: a list is not an array to
//     Array.isArray (instanceof Array is true, slice, map and filter give real arrays,
//     [].concat spreads it); each read of an item or a list gives a fresh object; a write into
//     it is lost; a time is a Date, a fresh one at every read, under six names (startsAt,
//     endsAt, startsAtUtc, endsAtUtc, startsAtLocal, endsAtLocal), and a time the server did not
//     send is named and reads undefined. A signal's argument has no property behind it, so an
//     answer is a snapshot.
//   - a generation below browseGenerationStart is NOT refused by the C++ (it would only move the
//     fault); here such a call fails the test (failWith, else testCase.fail) and sends nothing,
//     so that a store that forgets to start at browseGenerationStart fails its own tests.
//
// Every call is noted in `sent`, oldest first: { id, generation, kind, endpoint, wire, args,
// providerId, catalogId, filters, cursor, limit, itemKey }. `endpoint` is the address as sent (as
// the failure's endpoint names it); `wire` is false for a call refused for its input or for no
// sign-in. A call with a refused generation is noted in `refusedCalls` and not in `sent`.
//
// The answers are the test's to give, each by the request's number (not answering is a delay;
// answering an older request after a newer one is the other order):
//     answer(id, data)            browseAnswered(id, generation, kind, data); true when told. The
//                                 data is the C++'s map for the kind: { providers, stale,
//                                 partial, errors }, { catalogs, stale, partial, errors },
//                                 { providerId, catalogId, items, cursor, hasMore, stale,
//                                 partial, errors }, { item, streams, stale, errors }. What is
//                                 left out is filled as the C++ fills it; hasMore is always
//                                 cursor !== "". Times may be given as Dates or milliseconds.
//     fail(id, error)             requestFailed(id, generation, endpoint, error) one turn later;
//                                 error { code, message, retryable, retryAfterSeconds?,
//                                 providerId?, status? }: `status` is handed out only with a
//                                 code the client does not know (see above).
//     answerLatest(kind, data) / failLatest(kind, error)   the newest request of a kind still out
//     finishAborted(id)           an aborted reply finishes (with abortsFinishLater)
//     turn()                      lets the waiting failures come now; returns how many came
//     changeContext()             a change of server, account sign-in, profile or rights
//     dropSignIn()                a sign-out: the sign-in, then the session (and signedIn false)
//     handed(id)                  a plain copy of what was handed out for that number
//     isOut(id), outIds(), lastSent(kind), sentOf(kind)
// The failures the server sends, as error maps for fail(): serverError(code, message,
// retryable, extra), switchedOff(), notAllowed(), unavailable(), timedOut(providerId),
// accountRequired(providerId), runOut(), itemGone(providerId), rateLimited(seconds),
// unknownTo(status); and the client's own: noAnswer(), refusedWithStatus(status), and for
// refuseInside authQueueFull(), cannotRenew(), baseUrlInvalid(), endpointInvalid().
//
// With `account` set to an account client (LiveAccountClient), the client follows it as the real
// one follows apiClient: signedIn reads its sign-in; its signInEnding is told again here; its
// sign-in becoming empty, and its authExpired, cancel everything; a change of its server, session,
// profile or rights
// number (baseUrlChanged, sessionStateChanged) is a change of context. So a sign-out of the
// account comes here in the same order as dropSignIn(): the account empties its sign-in, then its
// session.
//
// Samples (plain data, fresh at every call, times counted from `now`): ids.localChannels (the
// sample server's one add-on, ready), ids.nightSports (a second add-on that needs its account);
// sampleProviders(), sampleTwoProviders(), sampleCatalogs() (Sports with a single choice "Sport"
// and the on/off "Live now", News, Movie channels), sampleCatalogsPartial() (no list: the add-on
// timed out), sampleCatalogsNeedingAccount() (both add-ons: Local Channels' three lists, and the
// second's LIVE_ACCOUNT_REQUIRED), samplePage("sports" | "news" | "movies", { liveNow, cursor }),
// sampleLongPage(catalogId, from, count, cursor) ("Match <n>", for "Show more"),
// sampleItem(title or key) (with its two pictures when it is on now, none otherwise).
//
// Where this stand-in still differs from the real client, and so proves nothing:
//   - The real client's request numbers are one counter for every Live request of the app (the
//     classic model's and the player's too); here only these calls count.
//   - There is no network and no time limit: the tests give every failure. A sign-in near its
//     end (a request held while it is renewed) and a 401 retried after a renewal are not played;
//     only their refusal inside the call is (refuseInside).
//   - The order of listeners: the real client's own handlers of apiClient's signals were
//     connected when the app started, before any page; here they are connected when `account`
//     is set. With `account`, a change of the session's keys told in several signals is a
//     change of context at the first signal that shows a new key.
//   - An address's query is encoded close to the client's, not byte for byte.
//   - An answer is checked for the keys and kinds the client checks most, not every rule of the
//     contract: a test hands only answers the client takes, unless it means to test a refusal.
QtObject {
    id: root

    // ---- what the pages read (LiveApiClient.h) ----
    readonly property double browseGenerationStart: 1099511627776   // 2 to the 40th, as the C++
    signal browseAnswered(double requestId, double generation, string kind, var data)
    signal requestFailed(double requestId, double generation, string endpoint, var error)
    signal requestCancelled(double requestId, double generation)
    signal authContextInvalidated()
    signal signInEnding()

    // ---- what the test sets ----
    property bool signedIn: true
    property var account: null
    property bool freshKeys: true
    property bool abortsFinishLater: false
    // null (off), an error map, or "cancel": see the head.
    property var refuseInside: null
    property var refuseInsideKinds: []
    property double now: Date.now()
    property var testCase: null
    property var failWith: null

    // ---- what the test reads ----
    property var sent: []
    property var refusedCalls: []
    property double nextId: 0

    property var requests: ({})      // id -> { id, generation, kind, endpoint, wire, state }
    property var handedOut: ({})     // id -> a plain copy of what was handed out
    property var waitingFailures: [] // failures given, to come at the next turn
    property var fixedKeys: ({})     // keys a test asked to keep from answer to answer
    property double sealCount: 0
    property string contextKey: ""
    property var followed: null

    readonly property var ids: ({
        localChannels: "c73b56e8-4bc0-55af-ae3f-54de82a88137",
        localChannelsInstance: "8c88b24e-5c29-55e9-9bce-ce7a0a6a5c63",
        localChannelsExtension: "elx:standinpublisheraaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/m3u-xmltv-live",
        nightSports: "5d0f8a52-3c1e-4b7a-9e2d-6f4a1c8b7e30",
        nightSportsInstance: "2a6c9e14-7b3d-4f81-a5c2-0d9e8f7b6a14",
        nightSportsExtension: "elx:standinpublisherbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb/night-sports-live"
    })

    // The server's codes the client knows (parseErrors), with the three it learns to know.
    readonly property var knownCodes: [
        "LIVE_INVALID_REQUEST", "LIVE_CONTRACT_INVALID", "LIVE_AUTH_REQUIRED", "LIVE_CSRF_REQUIRED",
        "LIVE_CAPABILITY_REQUIRED", "LIVE_PROVIDER_FORBIDDEN", "LIVE_PROVIDER_NOT_FOUND", "LIVE_ACCOUNT_REQUIRED",
        "LIVE_PROVIDER_UNAVAILABLE", "LIVE_PROVIDER_TIMEOUT", "LIVE_ITEM_NOT_FOUND", "LIVE_STREAM_UNAVAILABLE",
        "LIVE_STREAM_EXPIRED", "LIVE_PROTOCOL_UNSUPPORTED", "LIVE_EGRESS_REQUIRED", "LIVE_EGRESS_UNAVAILABLE",
        "LIVE_RELAY_CAPACITY", "LIVE_REMUX_CAPACITY", "LIVE_RATE_LIMITED", "LIVE_SESSION_NOT_FOUND",
        "LIVE_SESSION_EXPIRED", "LIVE_SESSION_FORBIDDEN", "LIVE_SESSION_CONFLICT", "LIVE_REVISION_CONFLICT",
        "LIVE_DESTINATION_RULE_CONFLICT", "LIVE_IDEMPOTENCY_CONFLICT", "LIVE_UPSTREAM_REJECTED",
        "LIVE_UPSTREAM_AUTH_FAILED", "LIVE_UPSTREAM_STALLED", "LIVE_FAILOVER_EXHAUSTED",
        "LIVE_CONTROL_LEASE_UNAVAILABLE", "LIVE_INTERNAL_ERROR",
        "LIVE_CLEANUP_INCOMPLETE", "LIVE_KEY_NOT_CONFIGURED", "LIVE_KEY_ROTATION_INCOMPLETE"
    ]

    onAccountChanged: follow(account)

    // ---- the four calls (browseProviders, browseCatalogs, browseCatalogItems, browseItem) ----
    function browseProviders(generation) {
        return enqueue("providers", "/api/v1/live/providers", "", generation, { args: [generation] })
    }
    function browseCatalogs(generation) {
        return enqueue("catalogs", "/api/v1/live/catalogs", "", generation, { args: [generation] })
    }
    function browseCatalogItems(providerId, catalogId, filters, cursor, limit, generation) {
        var place = catalogPage(providerId, catalogId, filters, cursor, limit)
        return enqueue("page", place.endpoint, place.error, generation, {
            args: [providerId, catalogId, plain(filters), cursor, limit, generation],
            providerId: text(providerId), catalogId: text(catalogId), filters: plain(filters),
            cursor: text(cursor), limit: limit
        })
    }
    function browseItem(providerId, itemKey, generation) {
        var error = "", endpoint = ""
        if (!validUuid(providerId)) {
            error = "Provider id is invalid."
        } else if (!/^[A-Za-z0-9._~-]{16,2048}$/.test(text(itemKey))) {
            error = "Item key is invalid."
        } else {
            endpoint = "/api/v1/live/items/" + encodeURIComponent(providerId) + "/" + encodeURIComponent(itemKey)
        }
        return enqueue("item", endpoint, error, generation, {
            args: [providerId, itemKey, generation], providerId: text(providerId), itemKey: text(itemKey)
        })
    }

    // enqueue: a new number at once; a call refused for its input sends nothing and fails a turn
    // later (before the sign-in is looked at); with no sign-in, the same with LIVE_AUTH_REQUIRED.
    function enqueue(kind, endpoint, inputError, generation, extra) {
        if (!(typeof generation === "number") || !isFinite(generation) || generation < browseGenerationStart) {
            var reason = "A browse call was made with generation " + generation + ", below browseGenerationStart ("
                       + browseGenerationStart + "): the classic model's cancellations would reach it."
            refusedCalls = refusedCalls.concat([{ kind: kind, generation: generation, reason: reason }])
            if (typeof failWith === "function") {
                failWith(reason)
            } else if (testCase !== null) {
                testCase.fail(reason)
            } else {
                console.error(reason)
            }
            return 0
        }
        nextId += 1
        var id = nextId
        var refusedFor = inputError !== ""
        var inside = !refusedFor && signedInNow() && refusesInside(kind)
        var wire = !refusedFor && !inside && signedInNow()
        var failureEndpoint = refusedFor ? (kind === "item" ? "/api/v1/live/items" : "/api/v1/live/catalogs") : endpoint
        var request = { id: id, generation: generation, kind: kind, endpoint: failureEndpoint, wire: wire, state: "out" }
        requests[id] = request
        var note = { id: id, generation: generation, kind: kind, endpoint: refusedFor ? "" : endpoint, wire: wire,
                     inside: inside }
        for (var name in extra) {
            note[name] = extra[name]
        }
        sent = sent.concat([note])
        if (inside) {
            // Told before the number is handed back, as the C++'s fail() inside enqueue/dispatch.
            finish(request)
            if (refuseInside === "cancel") {
                requestCancelled(id, generation)
            } else {
                requestFailed(id, generation, failureEndpoint, foreign(failureMap(refuseInside)))
            }
        } else if (refusedFor) {
            later(id, { code: "LIVE_CLIENT_INVALID_REQUEST", message: inputError, retryable: false })
        } else if (!wire) {
            later(id, { code: "LIVE_AUTH_REQUIRED", message: "Sign in to browse Live content.", retryable: false })
        }
        return id
    }

    function refusesInside(kind) {
        if (refuseInside === null || refuseInside === undefined) {
            return false
        }
        var kinds = refuseInsideKinds
        return kinds === null || kinds === undefined || kinds.length === 0 || kinds.indexOf(kind) >= 0
    }

    // endpointForCatalogPage, check by check, in its order.
    function catalogPage(providerId, catalogId, filters, cursor, limit) {
        var idPattern = /^[A-Za-z0-9][A-Za-z0-9._~-]{0,127}$/
        var given = (filters !== null && typeof filters === "object") ? filters : ({})
        var keys = Object.keys(given)
        var count = Math.trunc(Number(limit))
        if (!validUuid(providerId)) {
            return { error: "Provider id is invalid.", endpoint: "" }
        }
        if (!idPattern.test(text(catalogId))) {
            return { error: "Catalog id is invalid.", endpoint: "" }
        }
        if (!(count >= 1 && count <= 100) || keys.length > 12 || text(cursor).length > 2048) {
            return { error: "Catalog query bounds are invalid.", endpoint: "" }
        }
        var query = ["limit=" + count]
        if (text(cursor) !== "") {
            query.push("cursor=" + queryPart(text(cursor)))
        }
        keys.sort()
        for (var i = 0; i < keys.length; ++i) {
            if (!idPattern.test(keys[i])) {
                return { error: "A filter id is invalid.", endpoint: "" }
            }
            var value = given[keys[i]]
            var values = []
            if (value instanceof Array) {
                if (value.length > 200) {
                    return { error: "A filter has too many values.", endpoint: "" }
                }
                for (var v = 0; v < value.length; ++v) {
                    if (typeof value[v] !== "string") {
                        return { error: "A filter list contains an unsupported value.", endpoint: "" }
                    }
                    values.push(value[v])
                }
            } else if (typeof value === "boolean") {
                values.push(value ? "true" : "false")
            } else if (typeof value === "string") {
                values.push(value)
            } else {
                return { error: "A filter has an unsupported value type.", endpoint: "" }
            }
            for (var e = 0; e < values.length; ++e) {
                if (values[e].length > 512) {
                    return { error: "A filter value is too long.", endpoint: "" }
                }
                query.push("filters[" + keys[i] + "]=" + queryPart(values[e]))
            }
        }
        var endpoint = "/api/v1/live/catalogs/" + encodeURIComponent(providerId) + "/" + encodeURIComponent(catalogId)
                     + "/items?" + query.join("&")
        if (endpoint.length > 8192) {
            return { error: "The catalog query is too large.", endpoint: "" }
        }
        return { error: "", endpoint: endpoint }
    }
    // Close to QUrlQuery's full encoding: a space is %20 and a plus sign %2B.
    function queryPart(value) {
        return encodeURIComponent(value).replace(/%3A/g, ":").replace(/%2F/g, "/").replace(/%40/g, "@")
                                         .replace(/%2C/g, ",").replace(/%3B/g, ";").replace(/%24/g, "$")
    }
    function validUuid(value) {
        return /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$/.test(text(value))
    }
    function signedInNow() {
        return account !== null && account !== undefined ? text(account.authToken) !== "" : signedIn
    }

    // ---- cancel and cancelAll ----
    function cancel(requestId) {
        var request = requests[requestId]
        if (request === undefined || request.state === "done") {
            return
        }
        if (request.state === "aborting") {
            return
        }
        if (request.wire && abortsFinishLater) {
            request.state = "aborting"
            return
        }
        finish(request)
        requestCancelled(request.id, request.generation)
    }
    function cancelAll() {
        var out = outIds().slice().sort(function(a, b) { return b - a })
        for (var i = 0; i < out.length; ++i) {
            cancel(out[i])
        }
    }
    function finishAborted(requestId) {
        var request = requests[requestId]
        if (request === undefined || request.state !== "aborting") {
            return false
        }
        finish(request)
        requestCancelled(request.id, request.generation)
        return true
    }

    // ---- the answers ----
    // complete(): a reply that finishes after an abort tells the cancellation; an answer the
    // client cannot read fails at once; else the answer is handed out, with new keys when
    // freshKeys is on.
    function answer(requestId, data) {
        var request = requests[requestId]
        if (request === undefined || !request.wire) {
            return false
        }
        if (request.state === "aborting") {
            // The reply that finished is the aborted one: the cancellation is told, not this.
            finishAborted(requestId)
            return false
        }
        if (request.state !== "out") {
            return false
        }
        var shaped = shape(request.kind, data)
        var refusal = refusalOf(request.kind, shaped)
        finish(request)
        if (refusal !== "") {
            requestFailed(request.id, request.generation, request.endpoint,
                          foreign({ code: "LIVE_CLIENT_CONTRACT_INVALID", message: refusal, retryable: false }))
            return false
        }
        var given = freshKeys ? resealed(request.kind, shaped) : shaped
        handedOut[request.id] = clone(given)
        browseAnswered(request.id, request.generation, request.kind, foreign(given))
        return true
    }
    function fail(requestId, error) {
        var request = requests[requestId]
        if (request === undefined || !request.wire) {
            return false
        }
        if (request.state === "aborting") {
            // The reply that finished is the aborted one: the cancellation is told, not this.
            finishAborted(requestId)
            return false
        }
        if (request.state !== "out") {
            return false
        }
        request.state = "failing"
        later(requestId, failureMap(error))
        return true
    }
    function answerLatest(kind, data) {
        var request = latestOut(kind)
        return request === null ? false : answer(request.id, data)
    }
    function failLatest(kind, error) {
        var request = latestOut(kind)
        return request === null ? false : fail(request.id, error)
    }
    // A failure the C++ would post: told at the next turn, only if its request is still waiting
    // for it (a cancellation in between wins).
    function later(requestId, error) {
        waitingFailures = waitingFailures.concat([{ id: requestId, error: error }])
        Qt.callLater(root.turn)
    }
    function turn() {
        var due = waitingFailures
        waitingFailures = []
        var told = 0
        for (var i = 0; i < due.length; ++i) {
            var request = requests[due[i].id]
            if (request === undefined || (request.state !== "out" && request.state !== "failing")) {
                continue
            }
            finish(request)
            requestFailed(request.id, request.generation, request.endpoint, foreign(due[i].error))
            told += 1
        }
        return told
    }
    function finish(request) {
        request.state = "done"
    }
    // The failure map as the client gives it (complete(), unreadRefusal()): the server's own for
    // a code it knows, whatever the status; the client's own codes pass as given. For a code it
    // does not know, in Live's own form: from a status of 400 up (500 when the test gives none),
    // its answer it does not understand with the status and the server's own code and words kept
    // beside it, marked worth trying again as the client marks it. A blank code (or one of
    // spaces) is no code to the client, and a status below 400 is never read for one: both are
    // its network failure, "could not be completed" from 400 up (Qt reports an error there) and
    // "failed with HTTP <n>." below. A refusal that breaks another bound of the client's parse (a
    // message over 256 characters, more than 50 errors) is not played: a test that needs it gives
    // the map itself.
    function failureMap(error) {
        var given = (error !== null && typeof error === "object") ? error : ({})
        var code = text(given.code)
        var known = code.indexOf("LIVE_CLIENT_") === 0 || knownCodes.indexOf(code) >= 0
        var status = typeof given.status === "number" ? Math.trunc(given.status) : 500
        if (!known && (code.trim() === "" || status < 400)) {
            return status < 400 ? refusedWithStatus(status) : noAnswer()
        }
        if (!known) {
            return {
                code: "LIVE_CLIENT_UNKNOWN_ANSWER",
                message: "The server answered in a way Elixir doesn't understand.",
                retryable: true,
                status: status,
                serverCode: code.trim().slice(0, 128),
                serverMessage: typeof given.message === "string" ? given.message.trim().slice(0, 512) : ""
            }
        }
        var map = { code: code, message: text(given.message), retryable: given.retryable === true }
        if (typeof given.retryAfterSeconds === "number") {
            map.retryAfterSeconds = Math.trunc(given.retryAfterSeconds)
        }
        if (text(given.providerId) !== "") {
            map.providerId = text(given.providerId)
        }
        return map
    }

    // ---- a change of context, and the sign-in going (authContextChanged, authTokenChanged) ----
    function changeContext() {
        signInEnding()
        cancelAll()
        authContextInvalidated()
    }
    // The sign-in emptied as a sign-out empties it: the sign-in first (its ending told while it
    // holds, then everything cancelled at authTokenChanged), then the session (the context
    // changes: told again, everything cancelled, then authContextInvalidated). Nothing when
    // nobody is signed in.
    function dropSignIn() {
        if (!signedIn) {
            return
        }
        signInEnding()
        signedIn = false
        cancelAll()
        signInEnding()
        cancelAll()
        authContextInvalidated()
    }
    function follow(client) {
        if (followed !== null) {
            followed.signInEnding.disconnect(root.relayEnding)
            followed.authTokenChanged.disconnect(root.tokenChanged)
            if (followed.authExpired !== undefined) {
                followed.authExpired.disconnect(root.cancelAll)
            }
            followed.sessionStateChanged.disconnect(root.contextMaybeChanged)
            followed.baseUrlChanged.disconnect(root.contextMaybeChanged)
        }
        followed = client === undefined ? null : client
        if (followed === null) {
            return
        }
        contextKey = keyOf(followed)
        followed.signInEnding.connect(root.relayEnding)
        followed.authTokenChanged.connect(root.tokenChanged)
        // A sign-in that ran out cancels everything, as the C++ connects authExpired.
        if (followed.authExpired !== undefined) {
            followed.authExpired.connect(root.cancelAll)
        }
        followed.sessionStateChanged.connect(root.contextMaybeChanged)
        followed.baseUrlChanged.connect(root.contextMaybeChanged)
    }
    function relayEnding() { signInEnding() }
    function tokenChanged() {
        if (followed !== null && text(followed.authToken) === "") {
            cancelAll()
        }
    }
    function contextMaybeChanged() {
        if (followed === null) {
            return
        }
        var next = keyOf(followed)
        if (next === contextKey) {
            return
        }
        // The new context is in force first, then the ending is told, then everything is
        // cancelled: the same change told again from inside them is no change.
        contextKey = next
        signInEnding()
        cancelAll()
        authContextInvalidated()
    }
    function keyOf(client) {
        return [text(client.baseUrl), text(client.sessionId), text(client.activeProfileId),
                String(client.capabilityRevision === undefined ? 0 : client.capabilityRevision)].join("\n")
    }

    // ---- looking up ----
    function isOut(requestId) {
        var request = requests[requestId]
        return request !== undefined && request.state !== "done"
    }
    function outIds() {
        var out = []
        for (var key in requests) {
            if (requests[key].state !== "done") {
                out.push(requests[key].id)
            }
        }
        return out
    }
    function lastSent(kind) {
        for (var i = sent.length - 1; i >= 0; --i) {
            if (kind === undefined || sent[i].kind === kind) {
                return sent[i]
            }
        }
        return null
    }
    function sentOf(kind) {
        return sent.filter(function(one) { return one.kind === kind })
    }
    function latestOut(kind) {
        for (var i = sent.length - 1; i >= 0; --i) {
            var request = requests[sent[i].id]
            if (sent[i].kind === kind && request.wire && request.state === "out") {
                return request
            }
        }
        return null
    }
    function handed(requestId) {
        return handedOut[requestId] === undefined ? null : clone(handedOut[requestId])
    }

    // ---- the answer as the C++ shapes it (the browse helpers, toVariantMap) ----
    function shape(kind, data) {
        var given = (data !== null && typeof data === "object") ? clone(data) : ({})
        var out = { stale: given.stale === true, errors: listOf(given.errors).map(function(one) { return root.failureMapAsSent(one) }) }
        if (kind !== "item") {
            out.partial = given.partial === true
        }
        if (kind === "providers") {
            out.providers = listOf(given.providers).map(providerOf)
        } else if (kind === "catalogs") {
            out.catalogs = listOf(given.catalogs).map(catalogOf)
        } else if (kind === "page") {
            out.providerId = text(given.providerId)
            out.catalogId = text(given.catalogId)
            out.items = listOf(given.items).map(itemOf)
            out.cursor = text(given.cursor)
            out.hasMore = out.cursor !== ""
        } else {
            out.item = itemOf(given.item)
            out.streams = listOf(given.streams).map(streamOf)
        }
        return out
    }
    // An entry of an answer's errors: kept as sent, so that a code the client does not know can
    // be refused whole.
    function failureMapAsSent(one) {
        var given = (one !== null && typeof one === "object") ? one : ({})
        var map = { code: text(given.code), message: text(given.message), retryable: given.retryable === true }
        if (typeof given.retryAfterSeconds === "number") {
            map.retryAfterSeconds = Math.trunc(given.retryAfterSeconds)
        }
        if (text(given.providerId) !== "") {
            map.providerId = text(given.providerId)
        }
        return map
    }
    function providerOf(one) {
        var given = one || ({})
        return {
            providerId: text(given.providerId), instanceId: text(given.instanceId), extensionId: text(given.extensionId),
            name: text(given.name), readiness: text(given.readiness), disabledReason: text(given.disabledReason),
            accountState: text(given.accountState), contractVersion: given.contractVersion === undefined ? 1 : given.contractVersion,
            itemTypes: given.itemTypes === undefined ? ["event"] : listOf(given.itemTypes),
            protocols: given.protocols === undefined ? ["hls"] : listOf(given.protocols)
        }
    }
    function catalogOf(one) {
        var given = one || ({})
        return {
            providerId: text(given.providerId), catalogId: text(given.catalogId), name: text(given.name),
            description: text(given.description), itemTypes: given.itemTypes === undefined ? ["event"] : listOf(given.itemTypes),
            presentation: given.presentation === undefined ? "landscape" : text(given.presentation),
            order: given.order === undefined ? 0 : given.order,
            filters: listOf(given.filters).map(function(filter) {
                return { id: text(filter.id), label: text(filter.label), type: text(filter.type), required: filter.required === true,
                         "default": filter["default"] === undefined ? null : filter["default"],
                         options: listOf(filter.options).map(function(option) {
                             return { value: text(option.value), label: text(option.label) }
                         }) }
            })
        }
    }
    function itemOf(one) {
        var given = (one !== null && typeof one === "object") ? one : ({})
        var starts = instant(given.startsAt), ends = instant(given.endsAt)
        return {
            providerId: text(given.providerId), itemKey: text(given.itemKey), itemType: text(given.itemType),
            title: text(given.title), subtitle: text(given.subtitle), description: text(given.description),
            status: text(given.status),
            startsAt: starts, endsAt: ends, startsAtUtc: starts, endsAtUtc: ends, startsAtLocal: starts, endsAtLocal: ends,
            poster: artworkOf(given.poster), background: artworkOf(given.background), logo: artworkOf(given.logo),
            categories: listOf(given.categories), badges: listOf(given.badges),
            facts: listOf(given.facts).map(function(fact) { return { label: text(fact.label), value: text(fact.value) } })
        }
    }
    function artworkOf(one) {
        if (one === null || one === undefined || typeof one !== "object") {
            return undefined
        }
        return { artworkId: text(one.artworkId), url: text(one.url), kind: text(one.kind) }
    }
    function streamOf(one) {
        var given = one || ({})
        return { streamOptionKey: text(given.streamOptionKey), label: text(given.label), quality: text(given.quality),
                 language: text(given.language), protocolHint: text(given.protocolHint),
                 priority: given.priority === undefined ? 0 : given.priority }
    }
    // A time as a Date: from a Date, milliseconds or the server's text; undefined when not sent.
    function instant(value) {
        if (value instanceof Date) {
            return isNaN(value.getTime()) ? undefined : new Date(value.getTime())
        }
        if (typeof value === "number" && isFinite(value)) {
            return new Date(value)
        }
        if (typeof value === "string" && value !== "") {
            var parsed = new Date(value)
            return isNaN(parsed.getTime()) ? undefined : parsed
        }
        return undefined
    }

    // What the client's parsers refuse (the most of LiveTypes' checks a page could meet): the
    // JSON path of the first fault, or "".
    function refusalOf(kind, data) {
        var opaque = /^[A-Za-z0-9._~-]+$/
        for (var e = 0; e < data.errors.length; ++e) {
            if (knownCodes.indexOf(data.errors[e].code) < 0) {
                return "$.errors[" + e + "].code: unknown Live error code"
            }
        }
        if (kind === "providers") {
            for (var p = 0; p < data.providers.length; ++p) {
                var provider = data.providers[p]
                if (!validUuid(provider.providerId) || !validUuid(provider.instanceId)) {
                    return "$.data[" + p + "].providerId: expected UUID"
                }
                if (["ready", "degraded", "needs_account", "unavailable", "disabled"].indexOf(provider.readiness) < 0) {
                    return "$.data[" + p + "].readiness: unexpected value"
                }
                if (["not_required", "needs_account", "connected"].indexOf(provider.accountState) < 0) {
                    return "$.data[" + p + "].accountState: unexpected value"
                }
                if (provider.name.length > 256) {
                    return "$.data[" + p + "].name: too long"
                }
            }
        } else if (kind === "catalogs") {
            for (var c = 0; c < data.catalogs.length; ++c) {
                var filters = data.catalogs[c].filters
                for (var f = 0; f < filters.length; ++f) {
                    if (["toggle", "single_select", "multi_select", "search", "date"].indexOf(filters[f].type) < 0) {
                        return "$.data[" + c + "].filters[" + f + "].type: unexpected value"
                    }
                }
            }
        } else if (kind === "page") {
            if (data.items.length > 100) {
                return "$.data.items: too many items"
            }
            for (var i = 0; i < data.items.length; ++i) {
                var fault = itemFault(data.items[i], opaque)
                if (fault !== "") {
                    return "$.data.items[" + i + "]" + fault
                }
                if (data.items[i].providerId !== data.providerId) {
                    return "$.data.items[" + i + "].providerId: does not match the page"
                }
            }
        } else {
            var itemFaultText = itemFault(data.item, opaque)
            if (itemFaultText !== "") {
                return "$.data.item" + itemFaultText
            }
            if (data.streams.length > 20) {
                return "$.data.streams: too many streams"
            }
            var seen = ({})
            for (var s = 0; s < data.streams.length; ++s) {
                var key = data.streams[s].streamOptionKey
                if (!opaque.test(key) || seen[key] === true) {
                    return "$.data.streams[" + s + "].streamOptionKey: invalid or repeated"
                }
                seen[key] = true
            }
        }
        return ""
    }
    function itemFault(item, opaque) {
        if (!opaque.test(item.itemKey)) {
            return ".itemKey: invalid opaque key"
        }
        if (["event", "channel"].indexOf(item.itemType) < 0) {
            return ".itemType: unexpected value"
        }
        if (["scheduled", "live", "ended", "unavailable", "unknown"].indexOf(item.status) < 0) {
            return ".status: unexpected value"
        }
        if (item.title.length > 256) {
            return ".title: too long"
        }
        if (item.badges.length > 20 || item.categories.length > 20) {
            return ".badges: too many"
        }
        return ""
    }

    // ---- keys sealed anew, as the server seals them at every answer ----
    function resealed(kind, data) {
        var out = clone(data)
        if (kind === "page") {
            out.items = out.items.map(function(item) { return root.sealItem(item) })
        } else if (kind === "item") {
            var fixed = fixedKeys[out.item.itemKey] === true
            out.item = sealItem(out.item)
            if (!fixed) {
                out.streams = out.streams.map(function(stream) {
                    stream.streamOptionKey = root.newKey("stream")
                    return stream
                })
            }
        }
        return out
    }
    function sealItem(item) {
        if (fixedKeys[item.itemKey] === true) {
            return item
        }
        item.itemKey = newKey("item")
        ;["poster", "background", "logo"].forEach(function(name) {
            if (item[name] !== undefined && item[name] !== null) {
                var id = root.newArtworkId()
                item[name].artworkId = id
                item[name].url = "/api/v1/live/artwork/" + id
            }
        })
        return item
    }
    function seal(item) {
        var copy = clone(item)
        if (copy !== null && typeof copy === "object") {
            delete fixedKeys[copy.itemKey]
            copy = sealItem(copy)
        }
        return copy
    }
    function sealFixed(item) {
        var copy = clone(item)
        if (copy !== null && typeof copy === "object" && text(copy.itemKey) !== "") {
            fixedKeys[copy.itemKey] = true
        }
        return copy
    }
    function newKey(kind) {
        sealCount += 1
        return "lvk1." + kind + "." + sealCount + "." + randomText(22)
    }
    function newArtworkId() {
        sealCount += 1
        var hex = "0123456789abcdef"
        var out = ""
        for (var i = 0; i < 32; ++i) {
            out += hex.charAt(Math.floor(Math.random() * 16))
        }
        return out.substr(0, 8) + "-" + out.substr(8, 4) + "-4" + out.substr(13, 3) + "-a" + out.substr(17, 3) + "-" + out.substr(20, 12)
    }
    function randomText(length) {
        var letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
        var out = ""
        for (var i = 0; i < length; ++i) {
            out += letters.charAt(Math.floor(Math.random() * letters.length))
        }
        return out
    }

    // ---- the failures the server sends (the browse routes' refusals) ----
    function serverError(code, message, retryable, extra) {
        var error = { code: code, message: message, retryable: retryable === true }
        for (var name in extra) {
            error[name] = extra[name]
        }
        return error
    }
    // Live switched off, or its lists: every browse route answers so.
    function switchedOff() { return serverError("LIVE_PROVIDER_NOT_FOUND", "The Live resource was not found.", false, { status: 404 }) }
    function notAllowed() { return serverError("LIVE_CAPABILITY_REQUIRED", "The active profile cannot browse Live providers.", false, { status: 403 }) }
    function unavailable() { return serverError("LIVE_PROVIDER_UNAVAILABLE", "The Live provider service is unavailable.", true, { status: 503 }) }
    function timedOut(providerId) {
        return serverError("LIVE_PROVIDER_TIMEOUT", "The Live provider did not respond in time.", true,
                           providerId === undefined ? { status: 504 } : { status: 504, providerId: providerId })
    }
    function accountRequired(providerId) {
        return serverError("LIVE_ACCOUNT_REQUIRED", "Connect or reconnect this Live provider account.", false,
                           { status: 409, providerId: providerId === undefined ? ids.nightSports : providerId })
    }
    // A key or a place for "more" that ran out, was tampered with or belongs to someone else.
    function runOut() { return serverError("LIVE_INVALID_REQUEST", "The Live request is invalid.", false, { status: 400 }) }
    function itemGone(providerId) {
        return serverError("LIVE_ITEM_NOT_FOUND", "The Live item was not found.", false,
                           providerId === undefined ? { status: 404 } : { status: 404, providerId: providerId })
    }
    function rateLimited(seconds) {
        return serverError("LIVE_RATE_LIMITED", "Too many Live requests. Try again later.", true,
                           { status: 429, retryAfterSeconds: seconds === undefined ? 30 : seconds })
    }
    // An answer of the server in a code the client does not know.
    function unknownTo(status) { return serverError("LIVE_SOMETHING_NEW", "Something new.", false, { status: status === undefined ? 500 : status }) }
    // The client's own: nothing answered in time, or a refusal not in Live's form. Qt reports an
    // error for every status of 400 and over, so only a status below 400 is named in the words.
    function noAnswer() { return { code: "LIVE_CLIENT_NETWORK", message: "The Live request could not be completed.", retryable: true } }
    function refusedWithStatus(status) {
        if (typeof status === "number" && status >= 400) {
            return noAnswer()
        }
        return { code: "LIVE_CLIENT_NETWORK", message: "The Live request failed with HTTP " + status + ".", retryable: true }
    }
    // The client's own refusals told inside the call (for refuseInside).
    function authQueueFull() {
        return { code: "LIVE_CLIENT_AUTH_QUEUE_FULL", message: "Too many Live requests are waiting for authentication.",
                 retryable: true }
    }
    function cannotRenew() { return { code: "LIVE_AUTH_REQUIRED", message: "The Live session cannot be refreshed.", retryable: false } }
    function baseUrlInvalid() { return { code: "LIVE_CLIENT_BASE_URL_INVALID", message: "The server URL is invalid.", retryable: false } }
    function endpointInvalid() { return { code: "LIVE_CLIENT_ENDPOINT_INVALID", message: "The Live endpoint is invalid.", retryable: false } }

    // ---- the samples: the sample server's Live world, as plain data ----
    function at(seconds) { return now + seconds * 1000 }
    function providerSample(which) {
        if (which === "nightSports") {
            return { providerId: ids.nightSports, instanceId: ids.nightSportsInstance, extensionId: ids.nightSportsExtension,
                     name: "Night Sports", readiness: "needs_account", disabledReason: "account_required",
                     accountState: "needs_account", contractVersion: 1, itemTypes: ["event", "channel"], protocols: ["hls"] }
        }
        return { providerId: ids.localChannels, instanceId: ids.localChannelsInstance, extensionId: ids.localChannelsExtension,
                 name: "Local Channels", readiness: "ready", disabledReason: "", accountState: "not_required",
                 contractVersion: 1, itemTypes: ["event"], protocols: ["hls", "http_progressive"] }
    }
    function sampleProviders() {
        return { providers: [providerSample("localChannels")], stale: false, partial: false, errors: [] }
    }
    function sampleTwoProviders() {
        return { providers: [providerSample("localChannels"), providerSample("nightSports")], stale: false, partial: false, errors: [] }
    }
    function catalogSamples() {
        return [
            { providerId: ids.localChannels, catalogId: "sports", name: "Sports",
              description: "Live and upcoming matches, races and highlights.", itemTypes: ["event"], presentation: "landscape",
              order: 1, filters: [
                  { id: "sport", label: "Sport", type: "single_select", required: false, "default": null, options: [
                      { value: "football", label: "Football" }, { value: "motorsport", label: "Motorsport" },
                      { value: "tennis", label: "Tennis" }, { value: "athletics", label: "Athletics" }] },
                  { id: "live_now", label: "Live now", type: "toggle", required: false, "default": false, options: [] }] },
            { providerId: ids.localChannels, catalogId: "news", name: "News", description: "Bulletins and weather from News 1.",
              itemTypes: ["event"], presentation: "compact_list", order: 2, filters: [] },
            { providerId: ids.localChannels, catalogId: "movies", name: "Movie channels",
              description: "Films showing on the movie channel tonight.", itemTypes: ["event"], presentation: "poster",
              order: 3, filters: [] }
        ]
    }
    function sampleCatalogs() {
        return { catalogs: catalogSamples(), stale: false, partial: false, errors: [] }
    }
    function sampleCatalogsPartial() {
        return { catalogs: [], stale: false, partial: true, errors: [
            { code: "LIVE_PROVIDER_TIMEOUT", message: "The Live provider did not respond in time.", retryable: true,
              providerId: ids.localChannels }] }
    }
    function sampleCatalogsNeedingAccount() {
        return { catalogs: catalogSamples(), stale: false, partial: true, errors: [
            { code: "LIVE_ACCOUNT_REQUIRED", message: "Connect or reconnect this Live provider account.", retryable: false,
              providerId: ids.nightSports }] }
    }
    // The eight programmes, with their times in seconds from now.
    function programmeSamples() {
        return [
            { id: "b0dd198a-c35e-5d79-8405-a361b34f2695", catalog: "sports", title: "Harbor City FC vs Northgate United",
              subtitle: "League · Matchday 14", description: "Harbor City host Northgate United in a top-of-the-table match.",
              status: "live", starts: -2100, ends: 4500, art: "59409a93-8c4c-560a-8f96-1c1f535df57d", categories: ["Football"],
              badges: ["HD"], facts: [{ label: "Venue", value: "Harbor City Ground" }, { label: "Channel", value: "Sports 1" }] },
            { id: "f1993f97-0762-52a8-bd91-dfad3f89e218", catalog: "sports", title: "Coast Road Rally, Stage 6", subtitle: "Rally",
              description: "The sixth stage runs along the coast road, 42 km against the clock.", status: "live",
              starts: -3900, ends: 1500, art: "afcc86ec-930b-5f7e-bb0c-b2fa48da5e6c", categories: ["Motorsport"], badges: ["HD"],
              facts: [{ label: "Stage", value: "6 of 9" }, { label: "Channel", value: "Sports 2" }] },
            { id: "ab66f3db-61b4-5fb4-a4b8-f0b9f5b5f6d7", catalog: "sports", title: "Evening Open, Quarter-finals", subtitle: "Tennis",
              description: "Two quarter-final matches from the Evening Open.", status: "scheduled", starts: 3300, ends: 14100,
              art: "d009cfe5-313e-51c5-9fc9-f142c7157b9c", categories: ["Tennis"], badges: [],
              facts: [{ label: "Court", value: "Centre Court" }, { label: "Channel", value: "Sports 1" }] },
            { id: "d5fa4627-f677-5d9a-8864-b4aaacd9090b", catalog: "sports", title: "City Marathon Highlights", subtitle: "Athletics",
              description: "The best moments of this morning's City Marathon.", status: "ended", starts: -14700, ends: -11100,
              art: "6ab7a8ce-ab2a-5401-a5fb-9109b1b6bf5b", categories: ["Athletics"], badges: ["Replay"],
              facts: [{ label: "Channel", value: "Sports 2" }] },
            { id: "a6d4e40b-1a81-56df-92cd-e52bf14dbf96", catalog: "news", title: "Evening Bulletin", subtitle: "News 1",
              description: "The day's main stories, at home and abroad.", status: "live", starts: -300, ends: 1500,
              art: "538f3ca6-c94d-5608-bc37-80cb2ab5c322", categories: ["News"], badges: ["HD", "Subtitles"],
              facts: [{ label: "Channel", value: "News 1" }] },
            { id: "806a37b2-5d98-51d2-a39e-7fcaa3e4b027", catalog: "news", title: "The Weather Hour", subtitle: "News 1",
              description: "The week's weather, region by region.", status: "scheduled", starts: 1500, ends: 5100,
              art: "1d6f5428-090c-55d5-9d6a-3c90c41b4b19", categories: ["Weather"], badges: [],
              facts: [{ label: "Channel", value: "News 1" }] },
            { id: "63a8ed79-4a47-58fb-846b-4a460d51c2f8", catalog: "movies", title: "Classic Cinema: The Paper Boat",
              subtitle: "Movie Channel", description: "A restored print of the 1950s classic about two brothers and a paper boat.",
              status: "live", starts: -3300, ends: 3600, art: "254053b2-1033-59bd-938c-9cc568517bca",
              categories: ["Drama", "Classic"], badges: ["HD"],
              facts: [{ label: "Year", value: "1954" }, { label: "Channel", value: "Movie Channel" }] },
            { id: "aea09e8d-4cf3-5bca-890d-1d96533e19bd", catalog: "movies", title: "Late Feature: Harbour Lights",
              subtitle: "Movie Channel", description: "A night ferry, a lost letter and the lights of a small harbour town.",
              status: "scheduled", starts: 10500, ends: 17700, art: "917522fb-7b60-5d28-9f2a-07937f9c9bd6",
              categories: ["Drama"], badges: [], facts: [{ label: "Year", value: "1988" }, { label: "Channel", value: "Movie Channel" }] }
        ]
    }
    function programmeItem(one) {
        return {
            providerId: ids.localChannels, itemKey: "standin-item-" + one.id, itemType: "event", title: one.title,
            subtitle: one.subtitle, description: one.description, status: one.status,
            startsAt: at(one.starts), endsAt: at(one.ends),
            poster: { artworkId: one.art, url: "/api/v1/live/artwork/" + one.art, kind: "poster" },
            background: { artworkId: one.art, url: "/api/v1/live/artwork/" + one.art, kind: "background" },
            logo: null, categories: one.categories.slice(), badges: one.badges.slice(),
            facts: one.facts.map(function(fact) { return { label: fact.label, value: fact.value } })
        }
    }
    function samplePage(catalogId, options) {
        var given = options || ({})
        var items = programmeSamples().filter(function(one) {
            return one.catalog === catalogId && (given.liveNow !== true || one.status === "live")
        }).map(programmeItem)
        var cursor = given.cursor === undefined ? "" : String(given.cursor)
        return { providerId: ids.localChannels, catalogId: catalogId, items: items, cursor: cursor,
                 hasMore: cursor !== "", stale: false, partial: false, errors: [] }
    }
    // A list long enough for "Show more": "Match <n>" from from + 1, each half an hour after the
    // one before, the first on now.
    function sampleLongPage(catalogId, from, count, cursor) {
        var items = []
        for (var i = 0; i < count; ++i) {
            var n = from + i + 1
            var starts = (n - 1) * 1800 - 600
            items.push({ providerId: ids.localChannels, itemKey: "standin-item-match-" + catalogId + "-" + n, itemType: "event",
                         title: "Match " + n, subtitle: "League", description: "", status: n === 1 ? "live" : "scheduled",
                         startsAt: at(starts), endsAt: at(starts + 1800), poster: null, background: null, logo: null,
                         categories: [], badges: [], facts: [] })
        }
        var next = cursor === undefined ? "" : String(cursor)
        return { providerId: ids.localChannels, catalogId: catalogId, items: items, cursor: next, hasMore: next !== "",
                 stale: false, partial: false, errors: [] }
    }
    // One programme's answer, by its title or its sample key: a programme on now has two
    // pictures, "Main feed" and "Backup feed"; the others have none.
    function sampleItem(which) {
        var all = programmeSamples()
        for (var i = 0; i < all.length; ++i) {
            if (all[i].title === which || "standin-item-" + all[i].id === which || all[i].id === which) {
                var streams = all[i].status !== "live" ? [] : [
                    { streamOptionKey: "standin-stream-main-" + all[i].id, label: "Main feed", quality: "1080p", language: "en",
                      protocolHint: "http_progressive", priority: 100 },
                    { streamOptionKey: "standin-stream-backup-" + all[i].id, label: "Backup feed", quality: "720p", language: "en",
                      protocolHint: "http_progressive", priority: 80 }]
                return { item: programmeItem(all[i]), streams: streams, stale: false, errors: [] }
            }
        }
        return null
    }

    // ---- what the real client hands a page is not plain JavaScript ----
    // Measured in the real app on Qt 6.9: a list that comes out of the C++ fails Array.isArray
    // (instanceof Array is true; slice, map and filter give real arrays; [].concat spreads it);
    // each read of an item gives a fresh object; a write into it is lost without a word. A
    // signal's argument has no property behind it and stays as it was. So every answer is
    // handed out as a view of a copy of its own, all the way down; a time as a fresh Date at
    // each read. Where it cannot be the same it is harsher: a push throws here.
    function foreign(value) {
        if (value === null || value === undefined || typeof value !== "object") {
            return value
        }
        var kept = clone(value)
        return view(function() { return kept }, [])
    }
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
            Object.defineProperty(out, "toJSON", { enumerable: false, value: function() { return root.clone(root.reach(source, path)) } })
            Object.defineProperty(out, Symbol.isConcatSpreadable, { value: true })
        } else {
            out = ({})
            for (var key in now) {
                lend(out, source, path, key)
            }
        }
        return Object.preventExtensions(out)
    }
    function lend(to, source, path, name) {
        var where = path.concat([name])
        Object.defineProperty(to, name, { enumerable: true, configurable: false, get: function() {
            var value = root.reach(source, where)
            if (value instanceof Date) {
                return new Date(value.getTime())
            }
            return value !== null && typeof value === "object" ? root.view(source, where) : value
        } })
    }
    function reach(source, path) {
        var value = source()
        for (var i = 0; i < path.length; ++i) {
            if (value === null || value === undefined || typeof value !== "object"
                    || !Object.prototype.hasOwnProperty.call(value, path[i])) {
                return undefined
            }
            value = value[path[i]]
        }
        return value
    }
    // A deep copy that keeps Dates as Dates and keys whose value is undefined.
    function clone(value) {
        if (value instanceof Date) {
            return new Date(value.getTime())
        }
        if (value instanceof Array) {
            var list = []
            for (var i = 0; i < value.length; ++i) {
                list.push(clone(value[i]))
            }
            return list
        }
        if (value !== null && typeof value === "object") {
            var map = ({})
            for (var key in value) {
                map[key] = clone(value[key])
            }
            return map
        }
        return value
    }
    function plain(value) {
        return clone(value)
    }
    function listOf(value) {
        return value instanceof Array ? clone(value) : []
    }
    function text(value) {
        return value === null || value === undefined ? "" : String(value)
    }
}
