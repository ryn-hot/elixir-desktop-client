import QtQuick

// A stand-in for the two clients the Live TV set-up page talks to, as one file so that a change
// made through one has its effect on the other's next read, and a change of the sign-in runs
// through both in the real order. A test sets `apiClient = standIn` and
// `liveApiClient = standIn.live`.
//
// The root IS LiveAccountClient (the person, the sign-in's roads, the read of Live's network
// settings, the tickets), with the apiClient calls the page adds. `live` is LiveBrowseStandIn
// (the watching pages' calls, the request numbers, cancel and the change of context), following
// the root as the real Live client follows apiClient, with the Live client's administration calls
// added. Both are written from the real client, way by way (src/live/LiveApiClient.cpp,
// LiveTypes.cpp; src/backend/ApiClient.cpp, ApiClientTickets.cpp), and neither is kind. A store
// that falls for one of these must fail its tests:
//
// The administration calls (live):
//   - each of the twelve returns a new request number at once, never 0, from the one counter the
//     watching calls use, and answers NOTHING until the test says so (enqueue, enqueueAdmin).
//     Nothing is folded: a second call while a first is out is a second request.
//   - bad input is the C++'s, check by check, each with its own sentence (a provider, rule,
//     session or profile id that is not a UUID, a number below 1, a rule that is not exactly the
//     eight keys, a port given as text, a host with a space at either end or with / ? # @, a path
//     not starting with / or with ? or #, a port over 65535, credentials or disclosure without
//     https and fetching, RTMP or SRT without fetching or with credentials or disclosure, a home
//     network address told to the player, play without browse, a key's domain other than
//     envelope, token_hash and audit, a key name outside [A-Za-z0-9._~-]{1,32} with nothing
//     trimmed): nothing sent, and one turn later LIVE_CLIENT_INVALID_REQUEST at the route's base
//     (invalidAdminRequest). Bad input wins over no sign-in. With no sign-in a good call fails one
//     turn later with LIVE_AUTH_REQUIRED "Sign in to browse Live content.".
//   - an answer comes only on adminResponseReceived, with its own number, generation and
//     operation ("adminProviders", "adminSessions", "keyState", "destinationRules",
//     "destinationRuleCreate", "destinationRuleUpdate", "destinationRuleDelete",
//     "providerDisable", "grantSet", "grantRevoke", "sessionTerminate", "keyRotate:<domain>"),
//     and only after the answer passed the C++'s own checks (validAdminData, validAdminMutation,
//     containsForbiddenAdminField): an answer it would refuse is refused with
//     LIVE_CLIENT_CONTRACT_INVALID "Live admin response data is invalid." or "Live admin response
//     contained sensitive fields.", so a fixture is never kinder than the client. Every time is
//     a TEXT, a null comes as null, nothing is dropped.
//   - a failure comes one turn later, with the map the real network gives: for a code the client
//     knows, the server's own map; for a code it does not know, in Live's own form, the six keys
//     of an answer it does not understand (LIVE_CLIENT_UNKNOWN_ANSWER, its sentence, retryable
//     true, the status, the server's own code and words); for no answer or a page not in Live's
//     form, LIVE_CLIENT_NETWORK "The Live request could not be completed.", retryable. Never
//     "failed with HTTP <n>" for a status of 400 and over.
//   - with live.refuseInsideCall or live.cancelInsideCall on, a call with good input ends INSIDE
//     the call, before it returns its number, as the C++'s fail() in enqueue and dispatch does
//     (nothing sent; requestFailed or requestCancelled told with that number).
//   - cancel, cancelAll, the change of context and the sign-in going are LiveBrowseStandIn's:
//     the ending, every request cancelled (each told), then authContextInvalidated.
//   - what is handed out is not plain JavaScript (lists fail Array.isArray, every read is a
//     fresh object, a write is lost), as LiveBrowseStandIn hands out every answer.
//
// The apiClient calls the page adds (the root):
//   - updateLiveEgressPolicy has no number and shares the one busy flag of the VPN rule's read.
//     Its shape is checked INSIDE the call, the values trimmed first (a scope and its id, the
//     mode, the VPN for every mode but "off", playing without it only with "Use the VPN when it
//     works", a number not below 0): a refusal tells requestFailed alone, "Live egress policy
//     selection is invalid.", raises nothing and sends nothing (under a ticket: no request, one
//     failure). Its answer lowers the busy flag, is DROPPED, and the client reads the status again
//     under the same ticket, as a follow-up. A refusal lowers the busy flag, then tells
//     requestFailedDetailed with the server's code (any code, as itself), status and retryable,
//     then requestFailed with the server's words. A ticket's end carries no code.
//   - fetchProfiles has no number; every answer replaces the list and tells profilesChanged then
//     profilesReceived, equal or not; a wrong shape tells requestFailed alone, "Unexpected
//     profiles response.". The list is emptied at a sign-out and a change of server, after the
//     session, and told only when it held something; NOT at a change of profile.
//   - setExtensionInstanceEnabled has no number: an empty id is refused inside the call
//     ("Instance id is required."); else the change is sent and its answer makes the client read
//     the copies and the preferences under the same ticket, as follow-ups. Its refusals are not
//     in Live's form: 403 owner_only for anyone but the owner, 400 bad_request when the copy
//     lacks its key, 404 not_found; the failure's endpoint is the path as sent.
//
// The world (answers from the server). With no answer given, each helper answers as the server
// would, from `world`, and the change has its effect on the next read (unless `effects` is false):
//   - turning an add-on off turns its copy off, moves its number, fails its playbacks under way
//     (LIVE_PROVIDER_UNAVAILABLE) and the watching pages' list says it is off; a copy already off
//     answers with the same number. Turning the copy on (through apiClient) makes it ready again.
//   - who can watch: the add-on's number moves, unless nothing changed; a narrowing fails the
//     restricted profile's playbacks of that add-on (LIVE_PROVIDER_GRANT_REVOKED); an owner's or
//     admin's own profile may always watch.
//   - a stop ends the playback and it leaves the list; a playback that already failed is answered
//     and stays failed. beat() is a heartbeat: every playback under way gets a new number.
//   - an address added moves the add-on's number; changed or removed moves the rule's number and
//     the add-on's and fails the add-on's playbacks (LIVE_DESTINATION_POLICY_CHANGED).
//   - a key: the name in use changes and the number moves, only when it is another name; the
//     sign-in links' key fails every playback the server delivers itself
//     (LIVE_TOKEN_KEY_ROTATED) and counts them. A name the server does not hold is refused.
//   - the VPN rule: the scope's row saved (0 for a scope with no row, else the row's number).
//   - a stale number is refused 409, each route with its own sentence (LIVE_REVISION_CONFLICT;
//     LIVE_SESSION_CONFLICT, retryable, for the VPN rule).
//   - refusals by person, as the server checks them: the Live right for the add-ons' and the
//     playbacks' lists and a stop; the add-ons right to turn one off; the sharing right for who
//     can watch; the right for secrets for the keys; the owner with the Live right and the
//     settings right for the addresses and the VPN rule (403 LIVE_CAPABILITY_REQUIRED with the
//     route's sentence). With `liveOff` every Live route answers 404 LIVE_PROVIDER_NOT_FOUND
//     before any right is looked at; with `listsOff` the watching pages' list does.
//
// Persons (person(kind)): "owner" (every right), "admin" (an admin as made), "viewer" (a viewer
// as made), and three the server's rules of rights allow but no screen or route of today's
// server can make, since nothing but the server's own tests writes a person's rights: "liveAdmin"
// (an admin given the Live right), "liveOnly" (an admin given the Live right, with the sharing and
// add-ons rights taken away) and "secretsOnly" (an admin given the right for secrets). So today
// the owner is the only person a real server makes with the Live right, the settings right or
// the right for secrets. Under those rules an admin may be given the Live right and the right for
// secrets beyond the role's own, and any right may be taken away; a viewer can be given nothing
// beyond the role's own, so no viewer has the Live right: person() refuses any other kind and
// fails the test.
//
// The test's helpers:
//   live.answerAdmin(id, data)            the answer, or from the world when data is left out
//   live.answerLatestAdmin(operation, data)
//   live.answerWorld(id)                  the watching pages' list of add-ons, or an
//                                         administration request, from the world
//   unreachable                           true: every read answered from the world gets no
//                                         answer (a server switched off or out of reach)
//   live.failAdmin(id, error) / live.failNoAnswer(id)   one turn later; error as LiveBrowseStandIn's
//   live.beat()                           a heartbeat of every playback under way
//   live.refuseInsideCall(error, operations, times) / live.cancelInsideCall(operations, times) /
//   live.insideCallOff()                  the end told inside the call, as fail() in enqueue and
//                                         dispatch tells it (queueFull() by default)
//   egressAnswer(status, which)           the read of the VPN rule; from the world when left out
//   egressPolicyAnswer(saved, which)      the change of the VPN rule; from the world when left out
//   egressPolicyFail(words, which, detail)   detail { status, code, retryable, retryAfterSeconds }
//   profileListArrives(list, which)       the list of profiles; from the world when left out
//   profilesFail(words, which, detail)
//   instanceEnabledAnswers(which, body)   the add-on's copy turned on or off; from the world when
//                                         the body is left out
//   instanceEnabledFails(code, words, status, which)
//   person(kind), changeRights(list), changeProfile(profileId), signOut(), changeServer(url)
//   beginProfileChange(profileId), profileChangeArrives()   the two halves of a change of profile
//   sampleWorld(options)                  { twoAddOns, offInAddOns, copyOff, missingKey, watching,
//                                         faults, relayed, rules, noVpn, untrusted, starting,
//                                         serverAsks, everyone }
//   adminProviderSample(), auditSample(), rightsOf(kind), setupIds
//
// Where this stand-in still differs from the real client, and so proves nothing (with the lists
// of LiveAccountClient and LiveBrowseStandIn):
//   - There is no network and no time limit; one turn stands for "later". A refusal that breaks
//     a bound of the client's parse (a message over 256 characters) is not played.
//   - The order of listeners on requestCancelled and requestFailed is not the app's.
//   - Of the server's checks only those above are played: a VPN rule for a profile or add-on not
//     of this household, the limit of addresses, the limits of requests and the services being
//     down are the test's to give.
//   - Ids the server makes are made here at random; the server's audit records are samples.
LiveAccountClient {
    id: root

    // ---- the person signed in by default: the owner ----
    homeId: "6f1c2a3b-4d5e-4f60-8a71-92b3c4d5e6f7"
    activeProfileId: "1b2c3d4e-5f60-4a71-8b92-a3b4c5d6e7f8"
    activeProfileName: "Sam"
    capabilityRevision: 1
    capabilities: ["server_admin", "users_manage", "sharing_manage", "devices_manage_own", "devices_manage_all",
                   "library_read", "media_play", "media_delete", "library_scan", "review_queue_manage",
                   "acquisition_request", "acquisition_manage", "extensions_view", "extensions_manage",
                   "secrets_manage", "settings_view", "settings_manage", "live_browse", "live_play", "live_manage"]

    // ---- what the page reads of apiClient (ApiClient.h) ----
    // `profiles` is handed out as the client hands out a property; its change signal is the
    // client's own, told at every answer.
    property var profiles: []
    signal profilesReceived(var profiles)

    // ---- what the test sets ----
    property var world: ({})
    property bool effects: true
    property bool liveOff: false
    property bool listsOff: false
    // The server gives no answer at all: every read answered from the world fails as no answer
    // (the Live client's LIVE_CLIENT_NETWORK; apiClient's failure with no status and no code).
    property bool unreachable: false
    property string personKind: "owner"

    readonly property string instancesPath: "/api/v1/extensions/instances/:id"
    readonly property var setupIds: ({
        home: "6f1c2a3b-4d5e-4f60-8a71-92b3c4d5e6f7",
        ownerUser: "2c3d4e5f-6071-4b82-9ca3-b4c5d6e7f809",
        adminUser: "3d4e5f60-7182-4c93-8db4-c5d6e7f8091a",
        viewerUser: "4e5f6071-8293-4da4-9ec5-d6e7f8091a2b",
        ownerProfile: "1b2c3d4e-5f60-4a71-8b92-a3b4c5d6e7f8",
        adminProfile: "c6d7e8f9-0a1b-4c5c-86ed-5e6f708192a3",
        viewerProfile: "5f607182-93a4-4eb5-8fd6-e7f8091a2b3c",
        kidsProfile: "60718293-a4b5-4fc6-a0e7-f8091a2b3c4d",
        ownerSession: "3c9e1f20-5a7b-4d8c-9e0f-1a2b3c4d5e6f",
        adminSession: "718293a4-b5c6-4d07-b1f8-091a2b3c4d5e",
        viewerSession: "8293a4b5-c6d7-4e18-82a9-1a2b3c4d5e6f",
        sessionOne: "93a4b5c6-d7e8-4f29-93ba-2b3c4d5e6f70",
        sessionTwo: "a4b5c6d7-e8f9-4a3a-a4cb-3c4d5e6f7081",
        ruleOne: "b5c6d7e8-f90a-4b4b-b5dc-4d5e6f708192"
    })
    // The rights a role is made with (the server's own lists).
    readonly property var adminRights: ["users_manage", "sharing_manage", "devices_manage_own", "devices_manage_all",
                                        "library_read", "media_play", "media_delete", "library_scan",
                                        "review_queue_manage", "acquisition_request", "acquisition_manage",
                                        "extensions_view", "extensions_manage", "settings_view", "settings_manage",
                                        "live_browse", "live_play"]
    readonly property var viewerRights: ["devices_manage_own", "library_read", "media_play", "live_browse", "live_play"]

    Component.onCompleted: {
        keep("profiles", [])
        world = sampleWorld({})
        live.account = root
    }
    onProfilesChanged: adopt("profiles")

    // ================= the Live client, with its administration calls =================
    readonly property QtObject live: LiveBrowseStandIn {
        id: liveHalf

        // adminResponseReceived(requestId, generation, operation, data) (LiveApiClient.h)
        signal adminResponseReceived(double requestId, double generation, string operation, var data)

        readonly property string providersBase: "/api/v1/live/admin/providers"
        readonly property string sessionsBase: "/api/v1/live/admin/sessions"
        readonly property string keysBase: "/api/v1/live/admin/keys"

        // ---- the twelve calls, each check in the C++'s order ----
        function listAdminProviders(generation) {
            return liveHalf.enqueueAdmin("adminProviders", "GET", liveHalf.providersBase, "", liveHalf.providersBase, generation, {})
        }
        function listAdminSessions(generation) {
            return liveHalf.enqueueAdmin("adminSessions", "GET", liveHalf.sessionsBase, "", liveHalf.sessionsBase, generation, {})
        }
        function getAdminKeyState(generation) {
            return liveHalf.enqueueAdmin("keyState", "GET", liveHalf.keysBase, "", liveHalf.keysBase, generation, {})
        }
        function listAdminDestinationRules(providerId, generation) {
            var error = liveHalf.validUuid(providerId) ? "" : "Live provider id is invalid."
            return liveHalf.enqueueAdmin("destinationRules", "GET", liveHalf.rulesPath(providerId, ""), error,
                                         liveHalf.providersBase, generation, { subjectId: liveHalf.text(providerId) })
        }
        function createAdminDestinationRule(providerId, expectedProviderRevision, rule, generation) {
            var ok = liveHalf.validUuid(providerId) && liveHalf.atLeastOne(expectedProviderRevision) && liveHalf.draftOk(rule)
            var body = ok ? liveHalf.draftBody(rule) : null
            if (ok) {
                body.expectedProviderRevision = Math.trunc(Number(expectedProviderRevision))
            }
            return liveHalf.enqueueAdmin("destinationRuleCreate", "POST", liveHalf.rulesPath(providerId, ""),
                                         ok ? "" : "Live destination rule is invalid.", liveHalf.providersBase, generation,
                                         { subjectId: liveHalf.text(providerId), body: body })
        }
        function updateAdminDestinationRule(providerId, ruleId, expectedRevision, rule, generation) {
            var ok = liveHalf.validUuid(providerId) && liveHalf.validUuid(ruleId) && liveHalf.atLeastOne(expectedRevision)
                     && liveHalf.draftOk(rule)
            var body = ok ? liveHalf.draftBody(rule) : null
            if (ok) {
                body.expectedRevision = Math.trunc(Number(expectedRevision))
            }
            return liveHalf.enqueueAdmin("destinationRuleUpdate", "PUT", liveHalf.rulesPath(providerId, ruleId),
                                         ok ? "" : "Live destination rule is invalid.", liveHalf.providersBase, generation,
                                         { subjectId: liveHalf.text(providerId), secondaryId: liveHalf.text(ruleId), body: body })
        }
        function deleteAdminDestinationRule(providerId, ruleId, expectedRevision, generation) {
            var ok = liveHalf.validUuid(providerId) && liveHalf.validUuid(ruleId) && liveHalf.atLeastOne(expectedRevision)
            return liveHalf.enqueueAdmin("destinationRuleDelete", "DELETE", liveHalf.rulesPath(providerId, ruleId),
                                         ok ? "" : "Live destination rule identity is invalid.", liveHalf.providersBase, generation,
                                         { subjectId: liveHalf.text(providerId), secondaryId: liveHalf.text(ruleId),
                                           body: { expectedRevision: Math.trunc(Number(expectedRevision)) } })
        }
        function disableAdminProvider(providerId, expectedRevision, generation) {
            var ok = liveHalf.validUuid(providerId) && liveHalf.atLeastOne(expectedRevision)
            return liveHalf.enqueueAdmin("providerDisable", "POST",
                                         liveHalf.providersBase + "/" + encodeURIComponent(liveHalf.text(providerId)) + "/disable",
                                         ok ? "" : "Live provider is invalid.", liveHalf.providersBase, generation,
                                         { subjectId: liveHalf.text(providerId), body: { expectedRevision: Math.trunc(Number(expectedRevision)) } })
        }
        function setAdminProviderGrant(providerId, profileId, canBrowse, canPlay, expectedRevision, generation) {
            var browse = !!canBrowse, play = !!canPlay
            var ok = liveHalf.validUuid(providerId) && liveHalf.validUuid(profileId) && liveHalf.atLeastOne(expectedRevision)
                     && !(!browse && play)
            return liveHalf.enqueueAdmin("grantSet", "PUT", liveHalf.grantPath(providerId, profileId),
                                         ok ? "" : "Live provider grant is invalid.", liveHalf.providersBase, generation,
                                         { subjectId: liveHalf.text(providerId), secondaryId: liveHalf.text(profileId),
                                           body: { canBrowse: browse, canPlay: play, expectedRevision: Math.trunc(Number(expectedRevision)) } })
        }
        function revokeAdminProviderGrant(providerId, profileId, expectedRevision, generation) {
            var ok = liveHalf.validUuid(providerId) && liveHalf.validUuid(profileId) && liveHalf.atLeastOne(expectedRevision)
            return liveHalf.enqueueAdmin("grantRevoke", "DELETE", liveHalf.grantPath(providerId, profileId),
                                         ok ? "" : "Live provider grant identity is invalid.", liveHalf.providersBase, generation,
                                         { subjectId: liveHalf.text(providerId), secondaryId: liveHalf.text(profileId),
                                           body: { expectedRevision: Math.trunc(Number(expectedRevision)) } })
        }
        function terminateAdminSession(sessionId, expectedRevision, generation) {
            var ok = liveHalf.validUuid(sessionId) && liveHalf.atLeastOne(expectedRevision)
            return liveHalf.enqueueAdmin("sessionTerminate", "POST",
                                         liveHalf.sessionsBase + "/" + encodeURIComponent(liveHalf.text(sessionId)) + "/terminate",
                                         ok ? "" : "Live session identity is invalid.", liveHalf.sessionsBase, generation,
                                         { subjectId: liveHalf.text(sessionId), body: { expectedRevision: Math.trunc(Number(expectedRevision)) } })
        }
        // The domain is the C++'s ("token_hash" with an underscore); the address takes a hyphen.
        function rotateAdminKey(keyDomain, keyId, expectedRevision, generation) {
            var domain = liveHalf.text(keyDomain)
            var ok = ["envelope", "token_hash", "audit"].indexOf(domain) >= 0 && liveHalf.keyName(keyId)
                     && liveHalf.atLeastOne(expectedRevision)
            var route = domain === "token_hash" ? "token-hash" : domain
            return liveHalf.enqueueAdmin("keyRotate:" + domain, "POST", liveHalf.keysBase + "/" + encodeURIComponent(route) + "/rotate",
                                         ok ? "" : "Live key rotation is invalid.", liveHalf.keysBase, generation,
                                         { subjectId: liveHalf.text(keyId),
                                           body: { expectedRevision: Math.trunc(Number(expectedRevision)), keyId: liveHalf.text(keyId) } })
        }

        function rulesPath(providerId, ruleId) {
            var path = liveHalf.providersBase + "/" + encodeURIComponent(liveHalf.text(providerId)) + "/destination-rules"
            return ruleId === "" ? path : path + "/" + encodeURIComponent(liveHalf.text(ruleId))
        }
        function grantPath(providerId, profileId) {
            return liveHalf.providersBase + "/" + encodeURIComponent(liveHalf.text(providerId)) + "/grants/"
                   + encodeURIComponent(liveHalf.text(profileId))
        }
        // A whole number of 1 or more, as the C++'s qint64 argument is compared.
        function atLeastOne(value) {
            var number = Number(value)
            return typeof value === "number" && isFinite(number) && Math.trunc(number) >= 1
        }

        // enqueue and invalidAdminRequest: a new number at once; a call refused for its input sends
        // nothing and fails a turn later at the route's base (before the sign-in is looked at);
        // with no sign-in, the same with LIVE_AUTH_REQUIRED. A generation below the start fails the
        // test, as the watching calls do.
        function enqueueAdmin(operation, method, endpoint, inputError, base, generation, extra) {
            if (!(typeof generation === "number") || !isFinite(generation) || generation < liveHalf.browseGenerationStart) {
                var reason = "An administration call was made with generation " + generation + ", below browseGenerationStart ("
                           + liveHalf.browseGenerationStart + "): the Live catalogue model's cancellations would reach it."
                liveHalf.refusedCalls = liveHalf.refusedCalls.concat([{ kind: "admin", operation: operation, generation: generation,
                                                                        reason: reason }])
                if (typeof liveHalf.failWith === "function") {
                    liveHalf.failWith(reason)
                } else if (liveHalf.testCase !== null) {
                    liveHalf.testCase.fail(reason)
                } else {
                    console.error(reason)
                }
                return 0
            }
            liveHalf.nextId += 1
            var id = liveHalf.nextId
            var refusedFor = inputError !== ""
            var wire = !refusedFor && liveHalf.signedInNow()
            var given = extra || ({})
            var request = { id: id, generation: generation, kind: "admin", operation: operation, method: method,
                            endpoint: refusedFor ? base : endpoint, wire: wire, state: "out",
                            subjectId: liveHalf.text(given.subjectId), secondaryId: liveHalf.text(given.secondaryId),
                            body: given.body === undefined || given.body === null ? null : liveHalf.clone(given.body) }
            liveHalf.requests[id] = request
            liveHalf.sent = liveHalf.sent.concat([{ id: id, generation: generation, kind: "admin", operation: operation,
                                                    endpoint: refusedFor ? "" : endpoint, method: method,
                                                    body: request.body === null ? null : liveHalf.clone(request.body), wire: wire }])
            if (refusedFor) {
                liveHalf.later(id, { code: "LIVE_CLIENT_INVALID_REQUEST", message: inputError, retryable: false })
            } else if (!wire) {
                liveHalf.later(id, { code: "LIVE_AUTH_REQUIRED", message: "Sign in to browse Live content.", retryable: false })
            } else if (liveHalf.takesInsideCall(operation)) {
                // fail() from enqueue or dispatch, before the call returns its number: nothing
                // reaches the network, and the end is told inside the call.
                var inside = liveHalf.insideCall
                if (inside.times > 0) {
                    inside.times -= 1
                    if (inside.times === 0) {
                        liveHalf.insideCall = null
                    }
                }
                request.wire = false
                liveHalf.sent[liveHalf.sent.length - 1].wire = false
                liveHalf.sent[liveHalf.sent.length - 1].insideCall = true
                liveHalf.finish(request)
                if (inside.cancel === true) {
                    liveHalf.requestCancelled(id, generation)
                } else {
                    liveHalf.requestFailed(id, generation, endpoint, liveHalf.foreign(liveHalf.failureMap(inside.error)))
                }
            }
            return id
        }

        // ---- the end told inside the call (fail() from enqueue and dispatch) ----
        // The real client can end a request before the call that sends it has returned its
        // number: too many requests waiting for a renewed sign-in (LIVE_CLIENT_AUTH_QUEUE_FULL),
        // a server address it cannot use (LIVE_CLIENT_BASE_URL_INVALID, LIVE_CLIENT_ENDPOINT_INVALID),
        // a sign-in it cannot renew (LIVE_AUTH_REQUIRED "The Live session cannot be refreshed.").
        // While the switch is on, each administration call of the operations named (all when none
        // are) whose input is good and whose sign-in holds is ended inside the call: refused with
        // the error (queueFull() when none is given), or cancelled. `times` calls (0: until
        // insideCallOff()).
        property var insideCall: null
        function refuseInsideCall(error, operations, times) {
            liveHalf.insideCall = { error: error === undefined || error === null ? liveHalf.queueFull() : error, cancel: false,
                                    operations: operations instanceof Array ? operations.slice() : [],
                                    times: typeof times === "number" ? Math.max(0, Math.trunc(times)) : 0 }
        }
        function cancelInsideCall(operations, times) {
            liveHalf.insideCall = { error: null, cancel: true, operations: operations instanceof Array ? operations.slice() : [],
                                    times: typeof times === "number" ? Math.max(0, Math.trunc(times)) : 0 }
        }
        function insideCallOff() {
            liveHalf.insideCall = null
        }
        function takesInsideCall(operation) {
            var inside = liveHalf.insideCall
            return inside !== null && (inside.operations.length === 0 || inside.operations.indexOf(operation) >= 0)
        }
        function queueFull() {
            return { code: "LIVE_CLIENT_AUTH_QUEUE_FULL", message: "Too many Live requests are waiting for authentication.",
                     retryable: true }
        }

        // ---- the answers ----
        // complete(): an aborted reply tells its cancellation; an answer the C++ would refuse is
        // refused at once; else adminResponseReceived. With no data the world answers, and a
        // refusal of the world comes a turn later, as any failure.
        function answerAdmin(requestId, data) {
            var request = liveHalf.requests[requestId]
            if (request === undefined || !request.wire || request.kind !== "admin") {
                return false
            }
            if (request.state === "aborting") {
                liveHalf.finishAborted(requestId)
                return false
            }
            if (request.state !== "out") {
                return false
            }
            if (data === undefined && root.unreachable) {
                request.state = "failing"
                liveHalf.later(requestId, liveHalf.failureMap(liveHalf.noAnswer()))
                return false
            }
            if (data === undefined) {
                var outcome = root.worldAnswer(request)
                if (outcome.error !== undefined) {
                    request.state = "failing"
                    liveHalf.later(requestId, liveHalf.failureMap(outcome.error))
                    return false
                }
                data = outcome.data
            }
            var refusal = liveHalf.adminRefusal(request, data)
            liveHalf.finish(request)
            if (refusal !== "") {
                liveHalf.requestFailed(request.id, request.generation, request.endpoint,
                                       liveHalf.foreign({ code: "LIVE_CLIENT_CONTRACT_INVALID", message: refusal, retryable: false }))
                return false
            }
            liveHalf.handedOut[request.id] = liveHalf.clone(data)
            liveHalf.adminResponseReceived(request.id, request.generation, request.operation, liveHalf.foreign(data))
            return true
        }
        function answerLatestAdmin(operation, data) {
            for (var i = liveHalf.sent.length - 1; i >= 0; --i) {
                var request = liveHalf.requests[liveHalf.sent[i].id]
                if (request.kind === "admin" && request.operation === operation && request.wire && request.state === "out") {
                    return liveHalf.answerAdmin(request.id, data)
                }
            }
            return false
        }
        function failAdmin(requestId, error) {
            return liveHalf.fail(requestId, error)
        }
        function failNoAnswer(requestId) {
            return liveHalf.fail(requestId, liveHalf.noAnswer())
        }
        // The watching pages' list of add-ons from the world (Live switched off or its lists off:
        // refused as the server refuses), or an administration request.
        function answerWorld(requestId) {
            var request = liveHalf.requests[requestId]
            if (request === undefined) {
                return false
            }
            if (request.kind === "admin") {
                return liveHalf.answerAdmin(requestId)
            }
            if (request.kind !== "providers") {
                return false
            }
            if (root.unreachable) {
                return liveHalf.fail(requestId, liveHalf.noAnswer())
            }
            if (root.liveOff || root.listsOff) {
                return liveHalf.fail(requestId, liveHalf.switchedOff())
            }
            return liveHalf.answer(requestId, root.worldBrowseProviders())
        }
        // A heartbeat of every playback under way: its number moves, as the server's does.
        function beat() {
            var list = root.world.sessions || []
            for (var i = 0; i < list.length; ++i) {
                if (root.underWay(list[i])) {
                    list[i].revision += 1
                    list[i].lastHeartbeatAt = root.iso(liveHalf.now)
                }
            }
        }

        // ---- the C++'s checks of an answer (validAdminEnvelope and the functions it calls) ----
        function adminRefusal(request, data) {
            if (liveHalf.forbiddenField(data)) {
                return "Live admin response contained sensitive fields."
            }
            return liveHalf.adminDataOk(request.operation, data, request.subjectId, request.secondaryId)
                   ? "" : "Live admin response data is invalid."
        }
        function forbiddenField(value) {
            var forbidden = ["authorization", "cookie", "cookies", "credential", "credentials", "descriptor", "headers",
                             "keymaterial", "material", "replaytoken", "sessiontoken", "sourceurl", "upstreamurl",
                             "valueencrypted"]
            if (value instanceof Array) {
                for (var i = 0; i < value.length; ++i) {
                    if (liveHalf.forbiddenField(value[i])) {
                        return true
                    }
                }
                return false
            }
            if (value === null || typeof value !== "object" || value instanceof Date) {
                return false
            }
            for (var key in value) {
                if (forbidden.indexOf(key.toLowerCase().replace(/[_-]/g, "")) >= 0 || liveHalf.forbiddenField(value[key])) {
                    return true
                }
            }
            return false
        }
        function isMap(value) {
            return value !== null && typeof value === "object" && !(value instanceof Array) && !(value instanceof Date)
        }
        function wholeAtLeast(value, least) {
            return typeof value === "number" && isFinite(value) && value >= least && Math.floor(value) === value
        }
        function utcText(value) {
            return typeof value === "string" && /Z$/.test(value) && !isNaN(Date.parse(value))
        }
        function keyName(value) {
            return typeof value === "string" && /^[A-Za-z0-9._~-]{1,32}$/.test(value)
        }
        function textOf(value) {
            return typeof value === "string" ? value : ""
        }
        function oneOf(value, list) {
            return typeof value === "string" && list.indexOf(value) >= 0
        }
        function auditOk(value) {
            if (!liveHalf.isMap(value)) {
                return false
            }
            var actor = liveHalf.isMap(value.actor) ? value.actor : ({})
            var action = liveHalf.textOf(value.action), targetType = liveHalf.textOf(value.targetType)
            var targetId = liveHalf.textOf(value.targetId), name = liveHalf.textOf(actor.displayName)
            return liveHalf.validUuid(value.auditId) && action !== "" && action.length <= 64 && targetType !== ""
                   && targetType.length <= 64 && targetId !== "" && targetId.length <= 256
                   && liveHalf.validUuid(actor.actorUserId) && name.trim() !== "" && name.length <= 256
                   && liveHalf.oneOf(actor.homeRole, ["owner", "admin", "manager", "viewer"])
                   && liveHalf.utcText(value.occurredAt) && /^[0-9a-f]{64}$/.test(liveHalf.textOf(value.recordHash))
        }
        function ruleOk(rule, expectedProviderId) {
            if (!liveHalf.isMap(rule)) {
                return false
            }
            var host = liveHalf.textOf(rule.host), path = liveHalf.textOf(rule.path)
            return liveHalf.validUuid(rule.ruleId) && liveHalf.validUuid(rule.providerId)
                   && (expectedProviderId === "" || rule.providerId === expectedProviderId)
                   && liveHalf.wholeAtLeast(rule.revision, 1) && liveHalf.oneOf(rule.scheme, ["http", "https", "rtmp", "srt"])
                   && host !== "" && host.length <= 253 && path.indexOf("/") === 0 && path.length <= 2048
                   && path.indexOf("?") < 0 && path.indexOf("#") < 0 && liveHalf.wholeAtLeast(rule.port, 1) && rule.port <= 65535
                   && liveHalf.oneOf(rule.networkScope, ["public", "private_lan"]) && typeof rule.allowFetch === "boolean"
                   && typeof rule.allowCredentials === "boolean" && typeof rule.allowClientDisclosure === "boolean"
                   && liveHalf.utcText(rule.createdAt) && liveHalf.utcText(rule.updatedAt)
        }
        function protocolsOk(list) {
            if (!(list instanceof Array) || list.length > 16) {
                return false
            }
            for (var i = 0; i < list.length; ++i) {
                if (!liveHalf.oneOf(list[i], ["hls", "dash", "http_progressive", "mpeg_ts", "rtmp", "srt"])) {
                    return false
                }
            }
            return true
        }
        function adminProviderOk(provider) {
            return liveHalf.isMap(provider) && liveHalf.validUuid(provider.providerId) && typeof provider.enabled === "boolean"
                   && liveHalf.oneOf(provider.readiness, ["ready", "degraded", "unavailable", "disabled"])
                   && (provider.disabledReason === null || typeof provider.disabledReason === "string")
                   && liveHalf.wholeAtLeast(provider.providerRevision, 1) && liveHalf.wholeAtLeast(provider.grantRevision, 1)
                   && liveHalf.wholeAtLeast(provider.activeSessions, 0) && liveHalf.protocolsOk(provider.effectiveProtocols)
        }
        function adminSessionOk(session) {
            return liveHalf.isMap(session) && liveHalf.validUuid(session.sessionId) && liveHalf.validUuid(session.profileId)
                   && liveHalf.validUuid(session.providerId)
                   && liveHalf.oneOf(session.deliveryMode, ["client_direct", "server_relay", "server_remux"])
                   && liveHalf.oneOf(session.protocol, ["hls", "dash", "http_progressive", "mpeg_ts", "rtmp", "srt"])
                   && liveHalf.oneOf(session.state, ["resolving", "planning", "provisioning_egress", "starting_remux", "ready",
                                                     "playing", "reconnecting", "refreshing", "failing_over", "ended",
                                                     "expired", "failed"])
                   && liveHalf.wholeAtLeast(session.revision, 1) && liveHalf.wholeAtLeast(session.sourceIndex, 0)
                   && liveHalf.wholeAtLeast(session.failoverCount, 0) && liveHalf.wholeAtLeast(session.refreshCount, 0)
                   && liveHalf.utcText(session.createdAt) && liveHalf.utcText(session.lastHeartbeatAt)
                   && liveHalf.utcText(session.expiresAt)
        }
        function listOk(data, most, each) {
            if (!(data instanceof Array) || data.length > most) {
                return false
            }
            for (var i = 0; i < data.length; ++i) {
                if (!each(data[i])) {
                    return false
                }
            }
            return true
        }
        function mutationOk(operation, data, subjectId, secondaryId) {
            if (!liveHalf.wholeAtLeast(data.revision, 1) || !liveHalf.auditOk(data.audit)) {
                return false
            }
            if (operation === "destinationRuleCreate" || operation === "destinationRuleUpdate" || operation === "destinationRuleDelete") {
                return data.providerId === subjectId && liveHalf.validUuid(data.ruleId)
                       && (operation === "destinationRuleCreate" || data.ruleId === secondaryId)
                       && typeof data.deleted === "boolean"
                       && (data.deleted ? data.rule === null : liveHalf.ruleOk(data.rule, subjectId))
            }
            if (operation === "providerDisable") {
                return data.providerId === subjectId && liveHalf.validUuid(data.operationId) && data.status === "accepted"
            }
            if (operation === "grantSet" || operation === "grantRevoke") {
                return data.providerId === subjectId && data.profileId === secondaryId
                       && typeof data.canBrowse === "boolean" && typeof data.canPlay === "boolean"
            }
            if (operation === "sessionTerminate") {
                return data.sessionId === subjectId && data.status === "completed" && data.state === "ended"
            }
            if (operation.indexOf("keyRotate:") === 0) {
                var domain = operation.slice(10)
                return ["envelope", "token_hash", "audit"].indexOf(domain) >= 0 && data.status === "completed"
                       && data.keyDomain === domain && data.primaryKeyId === subjectId
                       && liveHalf.keyName(data.previousPrimaryKeyId) && liveHalf.wholeAtLeast(data.reencryptedSessions, 0)
                       && liveHalf.wholeAtLeast(data.reencryptedReplays, 0) && liveHalf.wholeAtLeast(data.terminatedSessions, 0)
                       && liveHalf.wholeAtLeast(data.invalidatedCacheEntries, 0)
            }
            return false
        }
        function adminDataOk(operation, data, subjectId, secondaryId) {
            if (operation === "adminProviders") {
                return liveHalf.listOk(data, 200, liveHalf.adminProviderOk)
            }
            if (operation === "adminSessions") {
                return liveHalf.listOk(data, 200, liveHalf.adminSessionOk)
            }
            if (operation === "destinationRules") {
                return liveHalf.listOk(data, 256, function(rule) { return liveHalf.ruleOk(rule, subjectId) })
            }
            if (operation === "keyState") {
                return liveHalf.isMap(data) && liveHalf.keyName(data.envelopePrimaryKeyId)
                       && liveHalf.keyName(data.tokenHashPrimaryKeyId) && liveHalf.keyName(data.auditPrimaryKeyId)
                       && liveHalf.wholeAtLeast(data.revision, 1)
            }
            return liveHalf.isMap(data) && liveHalf.mutationOk(operation, data, subjectId, secondaryId)
        }

        // ---- the C++'s check of an address before sending (validDestinationDraft) ----
        // Exactly the eight keys; the port a number (a text "443" stays a text to the C++);
        // nothing trimmed.
        function draftOk(rule) {
            var required = ["allowClientDisclosure", "allowCredentials", "allowFetch", "host", "networkScope", "path", "port", "scheme"]
            if (!liveHalf.isMap(rule) || Object.keys(rule).sort().join(",") !== required.join(",")) {
                return false
            }
            var scheme = liveHalf.textOf(rule.scheme), host = liveHalf.textOf(rule.host), path = liveHalf.textOf(rule.path)
            var scope = liveHalf.textOf(rule.networkScope)
            var fetch = rule.allowFetch === true, credentials = rule.allowCredentials === true
            var disclosure = rule.allowClientDisclosure === true
            var stream = scheme === "rtmp" || scheme === "srt"
            if (["http", "https", "rtmp", "srt"].indexOf(scheme) < 0 || host.trim() !== host || host === "" || host.length > 253
                    || /[\/?#@]/.test(host) || path === "" || path.indexOf("/") !== 0 || path.length > 2048
                    || path.indexOf("?") >= 0 || path.indexOf("#") >= 0 || !liveHalf.wholeAtLeast(rule.port, 1)
                    || rule.port > 65535 || ["public", "private_lan"].indexOf(scope) < 0
                    || typeof rule.allowFetch !== "boolean" || typeof rule.allowCredentials !== "boolean"
                    || typeof rule.allowClientDisclosure !== "boolean"
                    || ((credentials || disclosure) && (scheme !== "https" || !fetch))
                    || (stream && (!fetch || credentials || disclosure))
                    || (scope === "private_lan" && disclosure)) {
                return false
            }
            return true
        }
        function draftBody(rule) {
            return { scheme: rule.scheme, host: rule.host, port: rule.port, path: rule.path, networkScope: rule.networkScope,
                     allowFetch: rule.allowFetch, allowCredentials: rule.allowCredentials,
                     allowClientDisclosure: rule.allowClientDisclosure }
        }
    }

    // ================= apiClient's calls the page adds =================

    // ---- the VPN rule's change: updateLiveEgressPolicy ----
    function updateLiveEgressPolicy(scopeType, scopeId, mode, policyId, allowFallback, expectedRevision) {
        record("updateLiveEgressPolicy", [scopeType, scopeId, mode, policyId, allowFallback, expectedRevision])
        var scope = text(scopeType).trim(), scopeKey = text(scopeId).trim()
        var wanted = text(mode).trim(), vpn = text(policyId).trim()
        var fallback = !!allowFallback
        var revision = Math.trunc(Number(expectedRevision))
        var scopeOk = scope === "server_default" ? scopeKey === ""
                                                 : (scope === "profile" || scope === "provider") && scopeKey !== ""
        var modeOk = wanted === "off" || wanted === "prefer_protected" || wanted === "require_protected"
        var shapeOk = wanted === "off" ? vpn === "" && !fallback
                                       : vpn !== "" && (wanted === "prefer_protected" || !fallback)
        if (!scopeOk || !modeOk || !shapeOk || !(revision >= 0)) {
            requestFailed(egressPath, "Live egress policy selection is invalid.")
            return
        }
        var body = { scopeType: scope, mode: wanted, allowFallback: fallback, expectedRevision: revision }
        if (scopeKey !== "") {
            body.scopeId = scopeKey
        }
        if (vpn !== "") {
            body.policyId = vpn
        }
        setEgressLoading(true)
        send("egressPolicy", "PUT", egressPath, body, { key: "egressPolicy" })
    }
    // Its answer: the busy flag down, the saved rule dropped (only "is it an object" is asked),
    // then the client reads the status again, under the same ticket.
    function egressPolicyAnswer(saved, which) {
        var request = pick(["egressPolicy"], which)
        if (request === null) {
            return 0
        }
        if (saved === undefined) {
            var outcome = worldEgressChange(request.body)
            if (outcome.error !== undefined) {
                return liveFormFail(request, outcome.error.message, outcome.error)
            }
            saved = outcome.data
        }
        runAnswer(request, function() {
            root.setEgressLoading(false)
            if (!root.isObject(saved)) {
                root.requestFailed(root.egressPath, "Live egress policy response was invalid.")
                return
            }
            root.fetchLiveEgressStatus()
        })
        return settle(request, false)
    }
    function egressPolicyFail(words, which, detail) {
        return liveFormFail(pick(["egressPolicy"], which), words, detail)
    }
    // LiveAccountClient's read of the status, answered from the world when no status is given.
    function egressAnswer(status, which) {
        var request = pick(["egress"], which)
        if (request === null) {
            return 0
        }
        if (status === undefined && unreachable) {
            return liveFormFail(request, "Connection refused", { status: 0 })
        }
        if (status === undefined) {
            var refusal = worldEgressRefusal()
            if (refusal !== null) {
                return liveFormFail(request, refusal.message, refusal)
            }
            status = copy(world.egress)
        }
        runAnswer(request, function() {
            root.setEgressLoading(false)
            if (!root.egressShapeOk(status)) {
                root.requestFailed(root.egressPath, "Live egress status response was invalid.")
                return
            }
            if (root.same(status, root.raw.liveEgressStatus)) {
                return
            }
            root.keep("liveEgressStatus", status)
            root.liveEgressChanged()
        })
        return settle(request, false)
    }
    // A refusal in Live's own form, as parseApiErrorPayload reads it on Live's routes: the first
    // error's code (any code, as itself), its words, its retryable and its wait when sent, and
    // the status. A 401 goes the sign-in's road.
    function liveFormFail(request, words, detail) {
        if (request === null) {
            return 0
        }
        var given = isObject(detail) ? detail : ({ status: 404, code: "LIVE_PROVIDER_NOT_FOUND", retryable: false })
        var message = text(words).trim() === "" ? "The Live resource was not found." : text(words).trim()
        var status = has(given, "status") ? whole(given.status) : 404
        if (status === 401) {
            return fail(request, message, given)
        }
        var error = { endpoint: request.path, message: message }
        if (status > 0) {
            error.status = status
        }
        if (text(given.code) !== "") {
            error.code = text(given.code)
        }
        if (typeof given.retryable === "boolean") {
            error.retryable = given.retryable
        }
        if (typeof given.retryAfterSeconds === "number") {
            error.retryAfterSeconds = Math.trunc(given.retryAfterSeconds)
        }
        return failWith(request, message, error)
    }
    // emitRequestError: the request's own failure handler first (the VPN rule's read and change
    // lower the busy flag), then requestFailedDetailed, then requestFailed.
    function failWith(request, message, error) {
        runAnswer(request, function() {
            if (request.kind === "egress" || request.kind === "egressPolicy") {
                root.setEgressLoading(false)
            } else {
                root.failureOf(request)
            }
            root.requestFailedDetailed(request.path, root.foreign(error))
            root.requestFailed(request.path, message)
        })
        return settle(request, false)
    }

    // ---- the household's profiles: fetchProfiles ----
    function fetchProfiles() {
        record("fetchProfiles", [])
        send("profileList", "GET", "/api/v1/profiles", ({}), { key: "profileList" })
    }
    // Every answer replaces the list and tells both signals, equal or not.
    function profileListArrives(list, which) {
        var request = pick(["profileList"], which)
        if (request === null) {
            return 0
        }
        if (list === undefined && unreachable) {
            return fail(request, "Connection refused", { status: 0 })
        }
        var given = list === undefined ? worldProfiles() : list
        runAnswer(request, function() {
            if (!(given instanceof Array)) {
                root.requestFailed("/api/v1/profiles", "Unexpected profiles response.")
                return
            }
            root.keep("profiles", given)
            root.profilesReceived(root.foreign(given))
        })
        return settle(request, false)
    }
    function profilesFail(words, which, detail) {
        return fail(pick(["profileList"], which), words, detail)
    }

    // ---- an add-on's copy turned on or off: setExtensionInstanceEnabled ----
    function setExtensionInstanceEnabled(instanceId, enabled) {
        record("setExtensionInstanceEnabled", [instanceId, enabled])
        var trimmed = text(instanceId).trim()
        if (trimmed === "") {
            requestFailed(instancesPath, "Instance id is required.")
            return
        }
        send("instanceEnabled", "PATCH", "/api/v1/extensions/instances/" + trimmed, { enabled: !!enabled },
             { key: trimmed, instanceId: trimmed, enabled: !!enabled })
    }
    // Its answer: the copies and the preferences read under the same ticket. With no body the
    // world answers: only the owner may; a copy that lacks its key is refused turning on.
    function instanceEnabledAnswers(which, body) {
        var request = pick(["instanceEnabled"], which)
        if (request === null) {
            return 0
        }
        if (body === undefined) {
            if (!(homeRole === "owner" && activeProfileType === "account")) {
                return refuseNotOwner("instanceEnabled", request.id)
            }
            var provider = providerByInstance(request.instanceId)
            if (provider === null) {
                return fail(request, "instance not found", { status: 404, code: "not_found" })
            }
            if (request.enabled && provider.missingKey === true) {
                return fail(request, "missing required secrets: account_token", { status: 400, code: "bad_request" })
            }
            if (effects) {
                provider.instanceOn = request.enabled
            }
            body = { instanceId: request.instanceId, enabled: request.enabled }
        }
        runAnswer(request, function() {
            if (!root.isObject(body)) {
                root.requestFailed(root.instancesPath, "Update instance response was not an object.")
                return
            }
            root.fetchExtensionInstances()
            root.fetchManagerPreferences()
        })
        return settle(request, false)
    }
    function instanceEnabledFails(code, words, status, which) {
        return fail(pick(["instanceEnabled"], which), words, { status: status === undefined ? 400 : status, code: text(code) })
    }

    // LiveAccountClient's forgetSignIn (clearAuthenticationState), with the profiles emptied at
    // its end, after the session, told only when the list held something.
    function forgetSignIn() {
        if (authToken !== "") {
            signInEnding()
        }
        signingOut = false
        profileSwitching = false
        emptyStoreSlots("Signed out.", false)
        if (authToken !== "") {
            emptyAddOnSlots("Signed out.")
            clearLiveEgress("Signed out.")
        }
        authToken = ""
        hasRefreshToken = false
        var told = sessionTold
        var keysChanged = homeId !== "" || activeProfileId !== "" || sessionId !== "" || capabilityRevision !== 0
        homeId = ""
        activeProfileId = ""
        sessionId = ""
        capabilityRevision = 0
        keep("capabilities", [])
        homeRole = ""
        activeProfileName = ""
        activeProfileType = ""
        if (keysChanged && sessionTold === told) {
            sessionStateChanged()
        }
        if ((raw.profiles || []).length > 0) {
            keep("profiles", [])
        }
    }

    // ================= persons =================
    // "liveAdmin", "liveOnly" and "secretsOnly" are persons the server's rules allow and no route
    // of today's server can make (see the head of this file).
    function rightsOf(kind) {
        function plus(list, more) { return list.concat(more) }
        function minus(list, less) { return list.filter(function(one) { return less.indexOf(one) < 0 }) }
        switch (kind) {
        case "owner": return ["server_admin"].concat(minus(adminRights, [])).concat(["secrets_manage", "live_manage"])
        case "liveAdmin": return plus(adminRights, ["live_manage"])
        case "liveOnly": return plus(minus(adminRights, ["sharing_manage", "extensions_manage"]), ["live_manage"])
        case "admin": return adminRights.slice()
        case "secretsOnly": return plus(adminRights, ["secrets_manage"])
        case "viewer": return viewerRights.slice()
        default: return null
        }
    }
    function householdEntry(profileId) {
        var list = world.household || []
        for (var i = 0; i < list.length; ++i) {
            if (list[i].id === profileId) {
                return list[i]
            }
        }
        return null
    }
    // A person as the server's sign-in gives it: the session's keys, the role, the rights and a
    // new rights number, told with sessionStateChanged (so the Live client's context changes).
    function person(kind) {
        var rights = rightsOf(kind)
        if (rights === null) {
            var reason = "No server can make the person \"" + kind + "\": a viewer can be given nothing beyond its role's"
                       + " own rights, and the Live right is not among them."
            if (typeof live.failWith === "function") {
                live.failWith(reason)
            } else if (live.testCase !== null) {
                live.testCase.fail(reason)
            } else {
                console.error(reason)
            }
            return false
        }
        var user = kind === "owner" ? "owner" : kind === "viewer" ? "viewer" : "admin"
        var profile = householdEntry(user === "owner" ? setupIds.ownerProfile : user === "viewer" ? setupIds.viewerProfile
                                                                                                   : setupIds.adminProfile)
        personKind = kind
        changeSession({ session_id: user === "owner" ? setupIds.ownerSession : user === "viewer" ? setupIds.viewerSession
                                                                                                 : setupIds.adminSession,
                        home_id: setupIds.home, active_profile_id: profile.id, active_profile_name: profile.display_name,
                        active_profile_type: profile.profile_type, role: profile.role, capabilities: rights,
                        capability_revision: capabilityRevision + 1 })
        return true
    }
    // The same person with other rights, and a new rights number.
    function changeRights(list) {
        changeSession({ session_id: sessionId, home_id: homeId, active_profile_id: activeProfileId,
                        active_profile_name: activeProfileName, active_profile_type: activeProfileType, role: homeRole,
                        capabilities: (list instanceof Array) ? list.slice() : [], capability_revision: capabilityRevision + 1 })
    }
    // Another profile of the household chosen, as the C++ plays it in two halves:
    // beginProfileChange is selectProfile (the ending, the cancel of apiClient's requests, the
    // VPN rule's status emptied; the profiles kept; the Live client's context NOT yet changed,
    // so its requests go on and answer); profileChangeArrives is its answer a round trip later,
    // with the new session's keys (the Live client's context changes then: its requests
    // cancelled, then authContextInvalidated). changeProfile does both in one breath, for a test
    // that does not look into the window between them.
    property string profileChanging: ""
    function beginProfileChange(profileId) {
        var entry = householdEntry(profileId)
        if (entry === null) {
            return false
        }
        selectProfile(profileId)
        profileChanging = entry.id
        return true
    }
    function profileChangeArrives() {
        var entry = householdEntry(profileChanging)
        if (entry === null) {
            return false
        }
        profileChanging = ""
        var rights = entry.profile_type === "managed" ? viewerRights.slice()
                   : entry.role === "owner" ? rightsOf("owner") : entry.role === "admin" ? adminRights.slice() : viewerRights.slice()
        profileSelectAnswers(authToken, entry.role, undefined, {
            session_id: sessionId, home_id: homeId, active_profile_id: entry.id, active_profile_name: entry.display_name,
            active_profile_type: entry.profile_type, role: entry.role, capabilities: rights,
            capability_revision: capabilityRevision + 1 })
        return true
    }
    function changeProfile(profileId) {
        return beginProfileChange(profileId) && profileChangeArrives()
    }

    // ================= the world: what the server holds and answers =================
    function iso(ms) { return new Date(ms).toISOString() }
    function underWay(session) { return ["ended", "expired", "failed"].indexOf(session.state) < 0 }
    function hex64() {
        var out = ""
        for (var i = 0; i < 64; ++i) {
            out += "0123456789abcdef".charAt(Math.floor(Math.random() * 16))
        }
        return out
    }
    function actor() {
        var role = ["owner", "admin", "manager", "viewer"].indexOf(homeRole) >= 0 ? homeRole : "viewer"
        var user = role === "owner" ? setupIds.ownerUser : role === "admin" ? setupIds.adminUser : setupIds.viewerUser
        return { actorUserId: user, displayName: text(activeProfileName).trim() === "" ? "Someone" : activeProfileName,
                 homeRole: role }
    }
    function auditOf(action, targetType, targetId) {
        return { auditId: newUuid(), action: action, targetType: targetType, targetId: targetId, actor: actor(),
                 occurredAt: iso(live.now), recordHash: hex64() }
    }
    function auditSample() { return auditOf("provider.disable", "provider", live.ids.localChannels) }
    function adminProviderSample() {
        return { providerId: live.ids.localChannels, enabled: true, readiness: "ready", disabledReason: null,
                 providerRevision: 3, grantRevision: 2, activeSessions: 0, effectiveProtocols: ["hls"] }
    }

    // A world for a test. options: twoAddOns (a second add-on that needs its account),
    // offInAddOns (the second turned off in Add-ons), copyOff (the first's copy turned off),
    // missingKey (the first's copy lacks its key), watching (playbacks under way: the first a
    // managed profile's, the second the owner's own; the managed profile may then watch the first
    // add-on, as a real server needs before it starts one), faults (playbacks stopped with a fault),
    // relayed (the playbacks delivered by the server itself), rules (allowed addresses of the
    // first), noVpn (no VPN set up on the server), untrusted (the first held as not trusted),
    // starting (the first still starting), serverAsks (the server's own default for everyone:
    // "off", "prefer_protected" or "require_protected"; by default "Use the VPN when it works"
    // with a VPN, else "Off"), everyone (the mode of a row saved for everyone, number 1).
    function sampleWorld(options) {
        var given = options || ({})
        var now = live.now
        var providers = [{ providerId: live.ids.localChannels, instanceId: live.ids.localChannelsInstance,
                           extensionId: live.ids.localChannelsExtension, name: "Local Channels", extensionOn: true,
                           instanceOn: given.copyOff !== true, health: given.starting === true ? "starting" : "healthy",
                           trusted: given.untrusted !== true, needsAccount: false,
                           missingKey: given.missingKey === true, providerRevision: 3, grantRevision: 2,
                           protocols: ["hls", "http_progressive"] }]
        if (given.twoAddOns === true || given.offInAddOns === true) {
            providers.push({ providerId: live.ids.nightSports, instanceId: live.ids.nightSportsInstance,
                             extensionId: live.ids.nightSportsExtension, name: "Night Sports",
                             extensionOn: given.offInAddOns !== true, instanceOn: true, health: "healthy", trusted: true,
                             needsAccount: true, missingKey: false, providerRevision: 1, grantRevision: 1, protocols: ["hls"] })
        }
        var sessions = []
        var watching = Math.max(0, Math.trunc(Number(given.watching || 0)))
        for (var w = 0; w < watching; ++w) {
            sessions.push({ sessionId: w === 0 ? setupIds.sessionOne : w === 1 ? setupIds.sessionTwo : newUuid(),
                            profileId: w === 1 ? setupIds.ownerProfile : setupIds.kidsProfile,
                            providerId: live.ids.localChannels,
                            deliveryMode: given.relayed === true ? "server_relay" : "client_direct", protocol: "hls",
                            state: "playing", revision: 7, sourceIndex: 0, failoverCount: 0, refreshCount: 0,
                            createdAt: iso(now - (w + 1) * 600000), lastHeartbeatAt: iso(now - 10000),
                            expiresAt: iso(now + 3600000), endedAt: null, errorCode: null })
        }
        var faults = Math.max(0, Math.trunc(Number(given.faults || 0)))
        for (var f = 0; f < faults; ++f) {
            sessions.push({ sessionId: newUuid(), profileId: setupIds.kidsProfile, providerId: live.ids.localChannels,
                            deliveryMode: "client_direct", protocol: "hls", state: "failed", revision: 4, sourceIndex: 0,
                            failoverCount: 2, refreshCount: 1, createdAt: iso(now - (f + 10) * 3600000),
                            lastHeartbeatAt: iso(now - (f + 10) * 3600000 + 60000),
                            expiresAt: iso(now - (f + 10) * 3600000 + 3600000),
                            endedAt: iso(now - (f + 10) * 3600000 + 120000), errorCode: "LIVE_UPSTREAM_STALLED" })
        }
        var rules = []
        var ruleCount = Math.max(0, Math.trunc(Number(given.rules || 0)))
        for (var r = 0; r < ruleCount; ++r) {
            rules.push({ ruleId: r === 0 ? setupIds.ruleOne : newUuid(), providerId: live.ids.localChannels, revision: 1,
                         scheme: "https", host: r === 0 ? "streams.example.org" : "streams" + r + ".example.org", port: 443,
                         path: "/hls", networkScope: "public", allowFetch: true, allowCredentials: false,
                         allowClientDisclosure: false,
                         createdBy: { actorUserId: setupIds.ownerUser, displayName: "Sam", homeRole: "owner" },
                         createdAt: iso(now - 86400000), updatedAt: iso(now - 86400000) })
        }
        var ruleMap = ({})
        ruleMap[live.ids.localChannels] = rules
        if (providers.length > 1) {
            ruleMap[live.ids.nightSports] = []
        }
        var vpns = given.noVpn === true ? [] : [{ id: "warp", name: "Cloudflare WARP", kind: "warp", selectableByProfiles: true }]
        // The server's own default for everyone, from its settings, and a row saved for everyone.
        var modes = ["off", "prefer_protected", "require_protected"]
        var serverAsks = modes.indexOf(given.serverAsks) >= 0 ? given.serverAsks : vpns.length > 0 ? "prefer_protected" : "off"
        var everyone = []
        if (modes.indexOf(given.everyone) >= 0) {
            everyone.push({ id: "d0e1f2a3-b4c5-4d6e-8f70-8192a3b4c5d6", scopeType: "server_default", scopeKey: "server",
                            mode: given.everyone, policyId: given.everyone !== "off" ? "warp" : null,
                            allowFallback: given.everyone === "prefer_protected", revision: 1 })
        }
        // A real server starts no playback of a managed profile without its right to watch the
        // add-on: with Kids watching, Kids may watch the first add-on.
        var grants = ({})
        if (watching > 0) {
            grants[live.ids.localChannels] = ({})
            grants[live.ids.localChannels][setupIds.kidsProfile] = { canBrowse: true, canPlay: true }
        }
        return {
            providers: providers,
            sessions: sessions,
            rules: ruleMap,
            grants: grants,
            keys: { envelope: "env-1", token_hash: "tok-1", audit: "aud-1", revision: 4,
                    held: { envelope: ["env-1", "env-2"], token_hash: ["tok-1", "tok-2"], audit: ["aud-1", "aud-2"] } },
            household: [
                { id: setupIds.ownerProfile, display_name: "Sam", profile_type: "account", has_pin: false, role: "owner",
                  avatar_color: null, user: "owner" },
                { id: setupIds.adminProfile, display_name: "Riley", profile_type: "account", has_pin: false, role: "admin",
                  avatar_color: null, user: "admin" },
                { id: setupIds.viewerProfile, display_name: "Guest", profile_type: "account", has_pin: false, role: "viewer",
                  avatar_color: null, user: "viewer" },
                { id: setupIds.kidsProfile, display_name: "Kids", profile_type: "managed", has_pin: true, role: "viewer",
                  avatar_color: "#3b82f6", user: "owner" }
            ],
            egress: { enabled: true, ready: vpns.length > 0, activeBindings: 0, availableCapacity: 4,
                      defaultPolicy: { mode: serverAsks, policyId: serverAsks !== "off" ? "warp" : null,
                                       allowFallback: serverAsks === "prefer_protected" },
                      profiles: vpns, assignments: everyone }
        }
    }

    // ---- reads of the world ----
    function providerByInstance(instanceId) {
        var list = world.providers || []
        for (var i = 0; i < list.length; ++i) {
            if (list[i].instanceId === instanceId) {
                return list[i]
            }
        }
        return null
    }
    function providerIn(w, providerId) {
        for (var i = 0; i < w.providers.length; ++i) {
            if (w.providers[i].providerId === providerId) {
                return w.providers[i]
            }
        }
        return null
    }
    // The administration list's readiness, in the server's order of reasons. It does not look at
    // trust; an add-on whose runtime has not finished starting is "unavailable", "driver_not_ready".
    function adminProviderOf(w, p) {
        var state = !p.extensionOn ? ["disabled", "extension_disabled"] : !p.instanceOn ? ["disabled", "instance_disabled"]
                  : p.health === "starting" ? ["unavailable", "driver_not_ready"]
                  : p.health === "degraded" ? ["degraded", "provider_degraded"]
                  : p.health !== "healthy" ? ["unavailable", "provider_unhealthy"] : ["ready", null]
        var active = w.sessions.filter(function(s) { return s.providerId === p.providerId && root.underWay(s) }).length
        return { providerId: p.providerId, enabled: p.extensionOn && p.instanceOn, readiness: state[0], disabledReason: state[1],
                 providerRevision: p.providerRevision, grantRevision: p.grantRevision, activeSessions: active,
                 effectiveProtocols: state[0] === "ready" || state[0] === "degraded" ? p.protocols.slice() : [] }
    }
    // The watching pages' list: the same add-ons with their names, which copy, and why one is off.
    // An add-on the server does not trust is off here ("provider_untrusted"). Where trust and a
    // start not finished fall among the other reasons is this sample's choice.
    function browseProviderOf(p) {
        var state = !p.extensionOn ? ["disabled", "extension_disabled"] : !p.instanceOn ? ["disabled", "instance_disabled"]
                  : p.trusted === false ? ["disabled", "provider_untrusted"]
                  : p.needsAccount ? ["needs_account", "account_required"]
                  : p.health === "starting" ? ["unavailable", "driver_not_ready"]
                  : p.health === "degraded" ? ["degraded", "provider_degraded"]
                  : p.health !== "healthy" ? ["unavailable", "provider_unhealthy"] : ["ready", ""]
        return { providerId: p.providerId, instanceId: p.instanceId, extensionId: p.extensionId, name: p.name,
                 readiness: state[0], disabledReason: state[1], accountState: p.needsAccount ? "needs_account" : "not_required",
                 contractVersion: 1, itemTypes: ["event"], protocols: p.protocols.slice() }
    }
    function worldBrowseProviders() {
        return { providers: (world.providers || []).map(browseProviderOf), stale: false, partial: false, errors: [] }
    }
    // Every playback not ended or expired: those under way first, then those that failed, each
    // newest first, at most 200.
    function listedSessions(w) {
        function newest(a, b) { return Date.parse(b.createdAt) - Date.parse(a.createdAt) }
        var going = w.sessions.filter(function(s) { return root.underWay(s) }).sort(newest)
        var failed = w.sessions.filter(function(s) { return s.state === "failed" }).sort(newest)
        return copy(going.concat(failed).slice(0, 200))
    }
    function worldProfiles() {
        var caller = householdEntry(activeProfileId)
        if (caller === null) {
            return []
        }
        var list = (world.household || []).filter(function(one) {
            return (one.user === caller.user && one.profile_type === "account") || one.profile_type === "managed"
        })
        return list.map(function(one) {
            return { id: one.id, display_name: one.display_name, profile_type: one.profile_type, has_pin: one.has_pin,
                     role: one.profile_type === "managed" ? "viewer" : one.role, avatar_color: one.avatar_color }
        })
    }
    // An owner's or admin's own account profile may always watch.
    function restricted(profileId) {
        var entry = householdEntry(profileId)
        return entry === null || entry.profile_type !== "account" || (entry.role !== "owner" && entry.role !== "admin")
    }
    function failSessions(w, test, code) {
        var count = 0
        for (var i = 0; i < w.sessions.length; ++i) {
            var s = w.sessions[i]
            if (root.underWay(s) && test(s)) {
                s.state = "failed"
                s.errorCode = code
                s.endedAt = iso(live.now)
                s.revision += 1
                count += 1
            }
        }
        return count
    }

    // ---- the server's checks, in its order: Live switched off, then the right ----
    function refusal(status, code, message, retryable) {
        return { error: { code: code, message: message, retryable: retryable === true, status: status } }
    }
    function ownerRule() {
        return homeRole === "owner" && hasRight("live_manage") && hasRight("settings_manage")
    }
    function gateOf(operation) {
        if (operation === "adminProviders" || operation === "adminSessions" || operation === "sessionTerminate") {
            return hasRight("live_manage") ? "" : "The active profile cannot administer Live providers."
        }
        if (operation === "providerDisable") {
            return hasRight("extensions_manage") ? "" : "The active profile cannot disable Live providers."
        }
        if (operation === "grantSet" || operation === "grantRevoke") {
            return hasRight("sharing_manage") ? "" : "The active profile cannot manage Live provider sharing."
        }
        if (operation === "keyState" || operation.indexOf("keyRotate:") === 0) {
            return hasRight("secrets_manage") ? "" : "The active profile cannot rotate Live cryptographic keys."
        }
        return ownerRule() ? "" : "Only an authorized home owner may manage Live destination rules."
    }
    function worldEgressRefusal() {
        if (liveOff) {
            return { status: 404, code: "LIVE_PROVIDER_NOT_FOUND", retryable: false, message: "The Live resource was not found." }
        }
        if (!ownerRule()) {
            return { status: 403, code: "LIVE_CAPABILITY_REQUIRED", retryable: false,
                     message: "Only an authorized home owner may manage Live destination rules." }
        }
        return null
    }
    function worldEgressChange(body) {
        var refused = worldEgressRefusal()
        if (refused !== null) {
            return { error: refused }
        }
        var w = effects ? world : copy(world)
        var vpn = text(body.policyId)
        if (vpn !== "" && w.egress.profiles.filter(function(one) { return one.id === vpn }).length === 0) {
            return refusal(400, "LIVE_INVALID_REQUEST", "The Live destination rule request is invalid.", false)
        }
        var scopeKey = body.scopeType === "server_default" ? "server" : text(body.scopeId)
        var rows = w.egress.assignments
        var at = -1
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i].scopeType === body.scopeType && rows[i].scopeKey === scopeKey) {
                at = i
            }
        }
        var expected = at >= 0 ? rows[at].revision : 0
        if (body.expectedRevision !== expected) {
            return refusal(409, "LIVE_SESSION_CONFLICT", "The Live egress policy changed. Refresh and retry.", true)
        }
        var row = { id: at >= 0 ? rows[at].id : newUuid(), scopeType: body.scopeType, scopeKey: scopeKey, mode: body.mode,
                    policyId: vpn === "" ? null : vpn, allowFallback: body.allowFallback === true, revision: expected + 1 }
        if (at >= 0) {
            rows[at] = row
        } else {
            rows.push(row)
        }
        return { data: copy(row) }
    }

    // The answer of an administration request, or the server's refusal of it.
    function worldAnswer(request) {
        if (liveOff) {
            return refusal(404, "LIVE_PROVIDER_NOT_FOUND", "The Live resource was not found.", false)
        }
        var gate = gateOf(request.operation)
        if (gate !== "") {
            return refusal(403, "LIVE_CAPABILITY_REQUIRED", gate, false)
        }
        var w = effects ? world : copy(world)
        var body = request.body || ({})
        var op = request.operation
        var p = null
        if (op === "adminProviders") {
            return { data: w.providers.map(function(one) { return root.adminProviderOf(w, one) }) }
        }
        if (op === "adminSessions") {
            return { data: listedSessions(w) }
        }
        if (op === "keyState") {
            return { data: { envelopePrimaryKeyId: w.keys.envelope, tokenHashPrimaryKeyId: w.keys.token_hash,
                             auditPrimaryKeyId: w.keys.audit, revision: w.keys.revision } }
        }
        if (op === "destinationRules" || op.indexOf("destinationRule") === 0) {
            return worldRules(w, request, body)
        }
        if (op === "providerDisable") {
            p = providerIn(w, request.subjectId)
            if (p === null) {
                return refusal(404, "LIVE_PROVIDER_NOT_FOUND", "The Live provider was not found.", false)
            }
            if (body.expectedRevision !== p.providerRevision) {
                return refusal(409, "LIVE_REVISION_CONFLICT", "The Live provider administrative revision changed.", false)
            }
            if (p.instanceOn) {
                p.instanceOn = false
                p.providerRevision += 1
                failSessions(w, function(s) { return s.providerId === p.providerId }, "LIVE_PROVIDER_UNAVAILABLE")
            }
            return { data: { operationId: newUuid(), status: "accepted", revision: p.providerRevision, providerId: p.providerId,
                             audit: auditOf("provider.disable", "provider", p.providerId) } }
        }
        if (op === "grantSet" || op === "grantRevoke") {
            p = providerIn(w, request.subjectId)
            if (p === null || householdEntry(request.secondaryId) === null) {
                return refusal(404, "LIVE_PROVIDER_NOT_FOUND", "The Live provider or target profile was not found.", false)
            }
            if (body.expectedRevision !== p.grantRevision) {
                return refusal(409, "LIVE_REVISION_CONFLICT", "The profile authorization revision changed.", false)
            }
            var byProvider = w.grants[p.providerId] || ({})
            var before = byProvider[request.secondaryId] || { canBrowse: false, canPlay: false }
            var after = op === "grantRevoke" ? { canBrowse: false, canPlay: false }
                                             : { canBrowse: body.canBrowse === true, canPlay: body.canPlay === true }
            if (before.canBrowse !== after.canBrowse || before.canPlay !== after.canPlay) {
                byProvider[request.secondaryId] = after
                w.grants[p.providerId] = byProvider
                p.grantRevision += 1
                var narrowed = (!after.canBrowse && before.canBrowse) || (!after.canPlay && before.canPlay)
                if (narrowed && restricted(request.secondaryId)) {
                    failSessions(w, function(s) { return s.providerId === p.providerId && s.profileId === request.secondaryId },
                                 "LIVE_PROVIDER_GRANT_REVOKED")
                }
            } else {
                after = before
            }
            return { data: { providerId: p.providerId, profileId: request.secondaryId, canBrowse: after.canBrowse,
                             canPlay: after.canPlay, revision: p.grantRevision,
                             audit: auditOf("provider.grant", "profile", request.secondaryId) } }
        }
        if (op === "sessionTerminate") {
            var session = null
            for (var i = 0; i < w.sessions.length; ++i) {
                if (w.sessions[i].sessionId === request.subjectId && w.sessions[i].state !== "ended"
                        && w.sessions[i].state !== "expired") {
                    session = w.sessions[i]
                }
            }
            if (session === null) {
                return refusal(404, "LIVE_SESSION_NOT_FOUND", "The Live session was not found.", false)
            }
            if (body.expectedRevision !== session.revision) {
                return refusal(409, "LIVE_REVISION_CONFLICT", "The Live session administrative revision changed.", false)
            }
            if (session.state !== "failed") {
                session.state = "ended"
                session.endedAt = iso(live.now)
                session.revision += 1
            }
            return { data: { status: "completed", revision: session.revision, sessionId: session.sessionId, state: "ended",
                             audit: auditOf("session.terminate", "session", session.sessionId) } }
        }
        if (op.indexOf("keyRotate:") === 0) {
            var domain = op.slice(10)
            if (body.expectedRevision !== w.keys.revision) {
                return refusal(409, "LIVE_REVISION_CONFLICT", "The Live key configuration revision changed.", false)
            }
            if ((w.keys.held[domain] || []).indexOf(body.keyId) < 0) {
                return refusal(404, "LIVE_KEY_NOT_CONFIGURED", "The requested Live key ID is not configured.", false)
            }
            var previous = w.keys[domain]
            var stopped = 0
            if (body.keyId !== previous) {
                w.keys[domain] = body.keyId
                w.keys.revision += 1
                if (domain === "token_hash") {
                    stopped = failSessions(w, function(s) {
                        return s.deliveryMode === "server_relay" || s.deliveryMode === "server_remux"
                    }, "LIVE_TOKEN_KEY_ROTATED")
                }
            }
            return { data: { status: "completed", revision: w.keys.revision, keyDomain: domain, primaryKeyId: body.keyId,
                             previousPrimaryKeyId: previous, reencryptedSessions: 0, reencryptedReplays: 0,
                             terminatedSessions: stopped, invalidatedCacheEntries: 0,
                             audit: auditOf("key.rotate", "key", domain) } }
        }
        return refusal(400, "LIVE_INVALID_REQUEST", "The Live destination rule request is invalid.", false)
    }
    // The allowed addresses of an add-on: read, added, changed, removed.
    function worldRules(w, request, body) {
        var notFound = refusal(404, "LIVE_PROVIDER_NOT_FOUND", "The Live provider or destination rule was not found.", false)
        var p = providerIn(w, request.subjectId)
        if (p === null) {
            return notFound
        }
        var rules = w.rules[p.providerId] || []
        w.rules[p.providerId] = rules
        var op = request.operation
        if (op === "destinationRules") {
            return { data: copy(rules) }
        }
        var fields = ["scheme", "host", "port", "path", "networkScope", "allowFetch", "allowCredentials", "allowClientDisclosure"]
        function sameAddress(rule) {
            return rule.scheme === body.scheme && String(rule.host).toLowerCase() === String(body.host).toLowerCase()
                   && rule.port === body.port && rule.path === body.path
        }
        if (op === "destinationRuleCreate") {
            if (body.expectedProviderRevision !== p.providerRevision) {
                return refusal(409, "LIVE_REVISION_CONFLICT", "The Live administrative revision changed.", false)
            }
            if (rules.filter(sameAddress).length > 0) {
                return refusal(409, "LIVE_DESTINATION_RULE_CONFLICT", "The normalized Live destination rule already exists.", false)
            }
            var made = { ruleId: newUuid(), providerId: p.providerId, revision: 1, createdBy: actor(),
                         createdAt: iso(live.now), updatedAt: iso(live.now) }
            fields.forEach(function(name) { made[name] = body[name] })
            rules.push(made)
            p.providerRevision += 1
            return { data: { providerId: p.providerId, ruleId: made.ruleId, revision: 1, deleted: false, rule: copy(made),
                             audit: auditOf("destination_rule.create", "destination_rule", made.ruleId) } }
        }
        var at = -1
        for (var i = 0; i < rules.length; ++i) {
            if (rules[i].ruleId === request.secondaryId) {
                at = i
            }
        }
        if (at < 0) {
            return notFound
        }
        if (body.expectedRevision !== rules[at].revision) {
            return refusal(409, "LIVE_REVISION_CONFLICT", "The Live administrative revision changed.", false)
        }
        var rule = rules[at]
        var revision = rule.revision + 1
        p.providerRevision += 1
        failSessions(w, function(s) { return s.providerId === p.providerId }, "LIVE_DESTINATION_POLICY_CHANGED")
        if (op === "destinationRuleDelete") {
            rules.splice(at, 1)
            return { data: { providerId: p.providerId, ruleId: rule.ruleId, revision: revision, deleted: true, rule: null,
                             audit: auditOf("destination_rule.delete", "destination_rule", rule.ruleId) } }
        }
        fields.forEach(function(name) { rule[name] = body[name] })
        rule.revision = revision
        rule.updatedAt = iso(live.now)
        return { data: { providerId: p.providerId, ruleId: rule.ruleId, revision: revision, deleted: false, rule: copy(rule),
                         audit: auditOf("destination_rule.update", "destination_rule", rule.ruleId) } }
    }
}
