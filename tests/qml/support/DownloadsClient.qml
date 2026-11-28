import QtQuick

// A stand-in for apiClient in the tests of the rebuilt Downloads and review pages: everything
// the two pages and their stores read, listen to or call. Every call only notes itself (see
// TicketClient); the test gives the server's answer.
//
// The real client keeps the downloads list and the waiting list as properties and tells of a
// change with a signal, then ends the request's ticket. The helpers below do both, in that
// order:
//     apiClient.downloadsArrive({ items: [...], downloadingCount: 2, needsAttentionCount: 1 })
//     apiClient.reviewsArrive([ { release: { releaseId: "r1", title: "Winter Almanac" } } ])
//     apiClient.releaseArrives({ release: { releaseId: "r1" }, files: [...], coverage: [...] })
//     apiClient.decided("r1", "approve", { release: { releaseId: "r1", state: "ready" } })
// Each answers the ticket of the newest matching call that still waits (or the oldest waiting
// ticket when no such call was made under a ticket) and returns the ticket it answered. To fail
// a request, use TicketClient's answer("the server's words", ticket).
//
// The frame's own regular looks are the test's to play: set the property and send the signal
// with says(), with no ticket, as the real poll does.
//     apiClient.says({ mediaAcquisitionItems: [...] })
//
// Like the real client, a list or a detail tells of itself only when it differs from the one
// held: the downloads' answer carries the server's time (updatedAt), so give each new answer a
// new one; the waiting list and a detail carry none, so the same one arriving again says
// nothing. The review requests share ONE loading flag (acquisitionReviewLoading): a list, a
// detail and each decision raise it when sent, and a detail's or a decision's answer lowers it
// even while a list is still out.
//
// Two more of the real client's ways are there for a test that asks for them:
//     folds: true      a list asked for while one of its kind is still out is not sent under
//                      the asker's ticket (that ticket ends "not sent"). The client sends it by
//                      itself once the first has ended, from inside that one's handler: so it
//                      runs under the first one's ticket (under none when that one had none),
//                      and that ticket ends only when both have. End each one that is out with
//                      downloadsArrive / downloadsFail or reviewsArrive / reviewsFail.
//     followUps: true  after a decision's answer the client asks for both lists again by itself
//                      under the decision's ticket, which ends only when those have ended:
//                      decided() then leaves the ticket waiting; end it with listsFollow().
//                      After stop, remove, retry and find another it asks for the downloads
//                      (limit 12) the same way: answer such a press with actionDone(name).
//
// A test adds what only it needs when it declares the client:
//     Support.DownloadsClient { id: apiClient; property int extra: 0 }
TicketClient {
    id: root
    property bool folds: false
    property bool followUps: false

    // ---- the downloads list ----
    property var mediaAcquisitionStatus: ({})
    property var mediaAcquisitionItems: []
    property int mediaAcquisitionActiveCount: 0
    property int mediaAcquisitionDownloadingCount: 0
    property int mediaAcquisitionNeedsAttentionCount: 0
    // The real client's one signal for all five (the properties' own "...Changed" signals of
    // this stand-in are not what the pages listen to).
    signal mediaAcquisitionChanged()
    property bool downloadsOut: false          // with folds: a downloads request is in flight
    property int downloadsQueued: 0            // with folds: the limit of the one waiting behind it, 0 for none
    function fetchMediaAcquisition(limit) {
        var wanted = limit === undefined ? 12 : limit
        if (folds && downloadsOut) {
            downloadsQueued = wanted
            return
        }
        downloadsOut = true
        note("fetchMediaAcquisition", [wanted])
    }
    // The real client's call: each download of the list as one line of compact JSON, in the
    // list's order. What comes back is a list as the client's C++ gives one (it fails
    // Array.isArray, and array methods work), never a plain array. `itemTextsGiven`, when a
    // test sets it, is handed out in its place (a text that cannot be read, say). With
    // `textsOffered` false the call gives nothing, as a client with no such call would: the
    // store then copies the list itself.
    property var itemTextsGiven: null
    property int itemTextsAsked: 0
    property bool textsOffered: true
    function mediaAcquisitionItemTexts() {
        itemTextsAsked += 1
        if (!textsOffered) {
            return null
        }
        var texts = Object.create(Array.prototype)
        var given = itemTextsGiven
        var items = mediaAcquisitionItems || []
        var count = given !== null ? given.length : items.length
        for (var i = 0; i < count; ++i) {
            texts.push(given !== null ? String(given[i]) : JSON.stringify(items[i]))
        }
        return texts
    }
    // Sets the list and the counts the way the real client does, and tells of it once, when the
    // answer differs from the one held (the real client compares the whole answer).
    function setDownloads(status) {
        var whole = status || ({})
        if (JSON.stringify(whole) === JSON.stringify(mediaAcquisitionStatus)) {
            return
        }
        mediaAcquisitionStatus = whole
        mediaAcquisitionItems = whole.items || []
        mediaAcquisitionActiveCount = Number(whole.activeCount || 0)
        mediaAcquisitionDownloadingCount = Number(whole.downloadingCount || 0)
        mediaAcquisitionNeedsAttentionCount = Number(whole.needsAttentionCount || 0)
        mediaAcquisitionChanged()
    }
    function downloadsArrive(status) {
        var ticket = ticketToAnswer("fetchMediaAcquisition")
        setDownloads(status)
        return endList("downloads", ticket, "", "/api/v1/find/acquisition")
    }
    function downloadsFail(words) {
        var ticket = ticketToAnswer("fetchMediaAcquisition")
        return endList("downloads", ticket, words || "The server did not answer.", "/api/v1/find/acquisition")
    }

    // ---- how a list request ends ----
    property var heldFailures: ({})            // ticket -> the first request's own failure, while the one behind it runs
    property var followUpOut: ({})             // ticket -> true: the call out under it now is one the client sent by itself
    // The list request that is out has ended (ticket as ticketToAnswer gives it; words "" when it
    // worked). One that waited behind it goes out now, under the same ticket, and the ticket
    // goes on waiting; else the ticket ends: failed when the first request failed, failed "as a
    // follow-up" when only the one behind it did. Returns the ticket ended, or 0.
    function endList(kind, ticket, words, endpoint) {
        var queued = kind === "downloads" ? (downloadsQueued > 0 ? [downloadsQueued] : null) : reviewsQueued
        if (kind === "downloads") {
            downloadsOut = false
            downloadsQueued = 0
        } else {
            reviewsOut = false
            reviewsQueued = null
        }
        if (queued !== null) {
            var under = ticket > 0 ? ticket : 0
            if (under !== 0) {
                if (words !== "" && heldFailures[under] === undefined) {
                    heldFailures[under] = { words: words, endpoint: endpoint }
                }
                followUpOut[under] = true
            }
            sendUnder(under, function() {
                if (kind === "downloads") {
                    root.fetchMediaAcquisition(queued[0])
                } else {
                    root.fetchAcquisitionReleases(queued[0], queued[1], queued[2])
                }
            })
            return 0
        }
        if (kind === "reviews") {
            acquisitionReviewLoading = false
        }
        if (ticket < 0) {
            return 0
        }
        if (ticket === 0) {
            return words === "" ? answer() : 0   // tests that made no such call: the oldest waiting ticket
        }
        var held = heldFailures[ticket]
        var followed = followUpOut[ticket] === true
        delete heldFailures[ticket]
        delete followUpOut[ticket]
        if (held !== undefined) {
            return answer(held.words, ticket, held.endpoint)
        }
        return words !== "" ? answer(words, ticket, endpoint, followed) : answer(undefined, ticket)
    }

    // ---- what a person can do to one download ----
    function findAnotherRelease(intentId) { note("findAnotherRelease", [intentId]) }
    function retryAcquisitionRequest(subscriptionId, reason) {
        note("retryAcquisitionRequest", [subscriptionId, reason === undefined ? "" : reason])
    }
    function cancelAcquisitionSubscription(subscriptionId, mode, reason, deleteFiles) {
        note("cancelAcquisitionSubscription", [subscriptionId, mode === undefined ? "" : mode, reason === undefined ? "" : reason, deleteFiles === true])
    }
    // The server's answer to stop, remove, retry or find another (name is the call's name). With
    // followUps the client then asks for the downloads again by itself, with limit 12, under the
    // press's ticket, which ends when that list has (downloadsArrive / downloadsFail). When that
    // request folds behind a look in flight, nothing more runs under the press's ticket and it
    // ends now. Returns the ticket ended, or 0 while it still waits.
    function actionDone(name) {
        var ticket = waitingTicketOf(name)
        if (ticket === 0) {
            return 0
        }
        if (!followUps) {
            return answer(undefined, ticket)
        }
        var before = calls.length
        sendUnder(ticket, function() { root.fetchMediaAcquisition(12) })
        if (calls.length === before) {
            return answer(undefined, ticket)
        }
        followUpOut[ticket] = true
        return 0
    }
    // An add-on's own page, opened by an action that names one.
    function fetchExtensionControlSurface(extensionId) { note("fetchExtensionControlSurface", [extensionId]) }

    // ---- the downloads that wait for review ----
    property var acquisitionReviewReleases: []
    property var acquisitionReviewDetail: ({})
    property var acquisitionSubscriptionCoverage: ({})
    property bool acquisitionReviewLoading: false
    // The detail, the coverage and the loading flag tell of a change through their own
    // "...Changed" signals, as QML properties do; the list uses the client's own signal name.
    signal acquisitionReviewChanged()
    signal acquisitionReviewActionCompleted(string releaseId, string action, var detail)
    property bool reviewsOut: false            // with folds: a request for the waiting list is in flight
    property var reviewsQueued: null           // with folds: the arguments of the one waiting behind it
    function fetchAcquisitionReleases(state, subscriptionId, limit) {
        var args = [state === undefined ? "" : state, subscriptionId === undefined ? "" : subscriptionId, limit === undefined ? 50 : limit]
        if (folds && reviewsOut) {
            reviewsQueued = args
            return
        }
        reviewsOut = true
        acquisitionReviewLoading = true
        note("fetchAcquisitionReleases", args)
    }
    // Stores a detail as the real client does: it tells of it only when it differs from the one
    // held. The same detail arriving again says nothing.
    function setDetail(detail) {
        var next = detail || ({})
        if (JSON.stringify(next) === JSON.stringify(acquisitionReviewDetail)) {
            return
        }
        acquisitionReviewDetail = next
    }
    // As the real client: the stored detail is emptied before the request goes out (which says
    // so only when there was one).
    function fetchAcquisitionRelease(releaseId) {
        setDetail(({}))
        acquisitionReviewLoading = true
        if (openTicket !== 0) {
            flagTickets[openTicket] = true
        }
        note("fetchAcquisitionRelease", [releaseId])
    }
    function fetchAcquisitionSubscriptionCoverage(subscriptionId) { note("fetchAcquisitionSubscriptionCoverage", [subscriptionId]) }
    // The four decisions and a detail request raise the shared loading flag when sent; their
    // answer lowers it, whatever it is and whatever else is still out.
    property var flagTickets: ({})
    function decision(name, releaseId, request) {
        acquisitionReviewLoading = true
        if (openTicket !== 0) {
            flagTickets[openTicket] = true
        }
        note(name, [releaseId, request || ({})])
    }
    function inspectAcquisitionRelease(releaseId, request) { decision("inspectAcquisitionRelease", releaseId, request) }
    function approveAcquisitionRelease(releaseId, request) { decision("approveAcquisitionRelease", releaseId, request) }
    function rejectAcquisitionRelease(releaseId, request) { decision("rejectAcquisitionRelease", releaseId, request) }
    function retryAcquisitionRelease(releaseId, request) { decision("retryAcquisitionRelease", releaseId, request) }
    // A decision or a detail answered with answer("words", ticket), a failure: the flag goes
    // down then too, also while a list is still out (as in the real client).
    onRequestFinished: function(ticket, ok, result) {
        if (flagTickets[ticket] === true) {
            delete flagTickets[ticket]
            if (!ok) {
                acquisitionReviewLoading = false
            }
        }
    }
    // As the real client: the same list arriving again says nothing.
    function setReviews(releases) {
        var list = releases || []
        if (JSON.stringify(list) === JSON.stringify(acquisitionReviewReleases)) {
            return
        }
        acquisitionReviewReleases = list
        acquisitionReviewChanged()
    }
    function reviewsArrive(releases) {
        var ticket = ticketToAnswer("fetchAcquisitionReleases")
        setReviews(releases)
        return endList("reviews", ticket, "", "/api/v1/acquisition/releases")
    }
    function reviewsFail(words) {
        var ticket = ticketToAnswer("fetchAcquisitionReleases")
        return endList("reviews", ticket, words || "The server did not answer.", "/api/v1/acquisition/releases")
    }
    // One download's detail, as the answer to fetchAcquisitionRelease.
    function releaseArrives(detail) {
        var ticket = waitingTicketOf("fetchAcquisitionRelease")
        acquisitionReviewLoading = false
        setDetail(detail)
        return answer(undefined, ticket !== 0 ? ticket : undefined)
    }
    // The server's answer to one of the four decisions: the loading flag goes down, the fresh
    // detail is stored, the client says which decision was answered, then the ticket ends. kind
    // is "approve", "inspect", "reject" or "retry".
    function decided(releaseId, kind, detail) {
        var name = kind === "approve" ? "approveAcquisitionRelease" : kind === "inspect" ? "inspectAcquisitionRelease"
                 : kind === "reject" ? "rejectAcquisitionRelease" : "retryAcquisitionRelease"
        var ticket = waitingTicketOf(name)
        acquisitionReviewLoading = false
        setDetail(detail)
        acquisitionReviewActionCompleted(releaseId, kind, detail || ({}))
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
    // With followUps: the two lists the client asked for after a decision have arrived (or one
    // failed, with words): the lists are set and the decision's ticket ends.
    property double followTicket: 0
    function listsFollow(releases, status, failedWords) {
        var ticket = followTicket
        followTicket = 0
        if (releases !== undefined && releases !== null) {
            setReviews(releases)
        }
        if (status !== undefined && status !== null) {
            setDownloads(status)
        }
        reviewsOut = false
        reviewsQueued = null
        downloadsOut = false
        downloadsQueued = 0
        acquisitionReviewLoading = false
        if (ticket === 0) {
            return 0
        }
        return failedWords ? answer(failedWords, ticket, "/api/v1/acquisition/releases", true) : answer(undefined, ticket)
    }

    // ---- protection ----
    property var networkProtectionStatus: ({})
    signal networkProtectionChanged()
    function fetchNetworkProtectionStatus() { note("fetchNetworkProtectionStatus", []) }
    function protectionArrives(status) {
        var ticket = waitingTicketOf("fetchNetworkProtectionStatus")
        networkProtectionStatus = status || ({})
        networkProtectionChanged()
        return answer(undefined, ticket !== 0 ? ticket : undefined)
    }

    // ---- helpers ----
    // Which ticket an arriving list answers: the ticket of the newest call of this name when it
    // still waits; 0 when that call went out with no ticket (nothing to answer) or, for tests
    // written before this file knew of such calls, when no call of this name was made (the
    // oldest waiting ticket is then answered); -1 when the newest call's ticket is already
    // answered.
    function ticketToAnswer(name) {
        for (var i = calls.length - 1; i >= 0; --i) {
            if (calls[i].name !== name) {
                continue
            }
            if (calls[i].ticket === 0) {
                return -1
            }
            return waiting.indexOf(calls[i].ticket) >= 0 ? calls[i].ticket : -1
        }
        return 0
    }
    // Makes calls the way the client does by itself: with no ticket, or under a given one.
    function sendOutside(calling) { sendUnder(0, calling) }
    function sendUnder(ticket, calling) {
        var open = openTicket
        openTicket = ticket
        calling()
        openTicket = open
    }
    // The ticket of the newest call of this name that is still waiting for its answer, or 0.
    function waitingTicketOf(name) {
        for (var i = calls.length - 1; i >= 0; --i) {
            if (calls[i].name === name && calls[i].ticket !== 0 && waiting.indexOf(calls[i].ticket) >= 0) {
                return calls[i].ticket
            }
        }
        return 0
    }
    // Sets values the way the frame's own regular looks do: the value, then the client's signal,
    // with no ticket. As with the real client, a waiting list that equals the one held says
    // nothing (the downloads always tell: their answer carries the server's time).
    function says(values) {
        var reviewsDiffer = values.acquisitionReviewReleases !== undefined
            && JSON.stringify(values.acquisitionReviewReleases) !== JSON.stringify(acquisitionReviewReleases)
        for (var key in values) {
            root[key] = values[key]
        }
        if (values.mediaAcquisitionItems !== undefined || values.mediaAcquisitionStatus !== undefined) {
            mediaAcquisitionChanged()
        }
        if (reviewsDiffer) {
            acquisitionReviewChanged()
        }
        if (values.networkProtectionStatus !== undefined) {
            networkProtectionChanged()
        }
    }
}
