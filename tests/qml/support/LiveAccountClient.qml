import QtQuick

// A stand-in for the part of apiClient the Live TV pages read: the person (the role, the rights,
// the profile, sessionStateChanged), the sign-in and its roads, an add-on's account set-up told
// (extensionAccountSetupCompleted): all of it AddonsClient's, which this IS. To it is added Live's
// network settings' read, written from the real client (src/backend/ApiClient.cpp:
// fetchLiveEgressStatus, setLiveEgressLoading, updateLiveEgressStatus, emitRequestError, and the
// emptying beside clearExtensionsState), as unkind as it is. A store that falls for one of these
// must fail its tests:
//   - fetchLiveEgressStatus() raises liveEgressLoading (told only when it was down) and sends
//     one request; two calls send two requests. There is no ticket and no number to tell them
//     apart.
//   - a good answer lowers liveEgressLoading FIRST (told), then keeps the status and tells
//     liveEgressChanged, only when the value differs from what was held: the same answer twice
//     says nothing more.
//   - an answer of the wrong shape lowers the busy mark, then tells requestFailed alone, with
//     "Live egress status response was invalid.", and keeps what was held.
//   - a refusal lowers the busy mark first (the request's own failure handler), then tells
//     requestFailedDetailed with the server's code and its status, and its retryable and its
//     wait only when the server sent them (never the raw answer), then requestFailed with the
//     server's own sentence; it keeps what was held. A 401 is the client's: the sign-in ends
//     (AddonsClient's road).
//   - the status is handed out as the real client hands out a property: a view of the client's
//     own copy, so a value a page kept reads the next answer, its lists fail Array.isArray, every
//     read is a fresh object and a write is lost.
//   - at a sign-out, when the sign-in is forgotten, at a change of server and at a change of
//     profile the settings are emptied right after the add-on slots (clearLiveEgressState): the
//     status and the busy mark emptied first, then liveEgressChanged told only if a status was
//     held, then liveEgressLoadingChanged only if a read was out, both before authTokenChanged;
//     nothing when both were already empty. A read out at that moment is dropped (its answer
//     never comes). A read asked for from inside those signals is turned away with the reason
//     ("Signed out.", "Server changed.", "Profile changed."): the busy mark up and down again,
//     the two failure signals, and nothing sent.
//   - signInEnding is told while the sign-in that ends still holds: first when a sign-in is
//     forgotten, before anything of it is emptied (setAuthToken); at the top of a sign-out
//     (beginLogout, as logout()), before the cancel and before the server is asked; and at a
//     change of profile (selectProfile) after the id is checked, before the cancel. Never when
//     nobody is signed in.
//   - a forgotten sign-in goes as clearAuthenticationState: the sign-in first (signInEnding,
//     the emptying, authTokenChanged), then the person; the session's keys (session, home,
//     profile, rights number) are emptied before anything of the person is told, so the first
//     sessionStateChanged already shows the change of context. The person signed in by default
//     has a session, as every person signed in on the server has.
//
// The test's helpers, each answering the newest read still out, or the one `which` names (its
// id, or "/api/v1/live/admin/egress"), and returning the ticket whose end it posted (0 when the
// read had none, or no such read was out):
//     egressAnswer(status, which)          the server's `data`: { enabled, ready, activeBindings,
//                                          availableCapacity, defaultPolicy, profiles, assignments }
//     egressFail(words, which, detail)     detail { status, code, retryable, retryAfterSeconds };
//                                          by default 404 LIVE_PROVIDER_NOT_FOUND "The Live
//                                          resource was not found." (Live switched off)
//     sampleEgress(options)                a status: { ready, mode, allowFallback, assignments }
//                                          options; enabled, ready, mode "off" by default
// The person is AddonsClient's: the owner by default, with live_manage and settings_manage.
//
// Where this stand-in still differs from the real client, and so proves nothing (with
// AddonsClient's own list):
//   - liveEgressLoading is a property here, so while the settings are emptied it still reads
//     raised at liveEgressChanged, where the client's reads lowered already; its own change
//     signal is the client's. liveEgressStatus has its own change signal here
//     (liveEgressStatusChanged), which the client does not have: listen to liveEgressChanged.
//   - updateLiveEgressPolicy (a change of a rule) is not played.
//   - While a forgotten sign-in's slots and settings are emptied, authToken here still reads the
//     sign-in that ends; the client's reads empty already (its change signal comes after).
//   - cancelOutstanding, forgetSignIn, beginLogout and selectProfile are copies of
//     AddonsClient's with Live's part added (QML cannot call the base): if AddonsClient's
//     change, these must follow.
AddonsClient {
    id: root

    // A person signed in has a session, so that a sign-out changes the Live client's context.
    sessionId: "3c9e1f20-5a7b-4d8c-9e0f-1a2b3c4d5e6f"

    property var liveEgressStatus: ({})
    property bool liveEgressLoading: false
    signal liveEgressChanged()
    signal signInEnding()

    readonly property string egressPath: "/api/v1/live/admin/egress"

    Component.onCompleted: keep("liveEgressStatus", liveEgressStatus)
    onLiveEgressStatusChanged: adopt("liveEgressStatus")

    // ---- fetchLiveEgressStatus ----
    function fetchLiveEgressStatus() {
        record("fetchLiveEgressStatus", [])
        setEgressLoading(true)
        send("egress", "GET", egressPath, ({}), { key: egressPath })
    }
    function setEgressLoading(loading) {
        if (liveEgressLoading !== loading) {
            liveEgressLoading = loading
        }
    }
    function egressAnswer(status, which) {
        var request = pick(["egress"], which)
        if (request === null) {
            return 0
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
    function egressShapeOk(status) {
        if (!isObject(status)) {
            return false
        }
        var keys = Object.keys(status).sort().join(",")
        return keys === "activeBindings,assignments,availableCapacity,defaultPolicy,enabled,profiles,ready"
            && typeof status.enabled === "boolean" && typeof status.ready === "boolean"
            && typeof status.activeBindings === "number" && typeof status.availableCapacity === "number"
            && isObject(status.defaultPolicy) && (status.profiles instanceof Array) && (status.assignments instanceof Array)
    }
    // A refusal in Live's own form, read as the client reads it on Live's routes: the code, the
    // sentence and retryable of the first error; no raw answer. A 401 goes AddonsClient's road.
    function egressFail(words, which, detail) {
        var request = pick(["egress"], which)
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
        // Only what the server sent: retryable when it is a truth, the wait when it is a number.
        if (typeof given.retryable === "boolean") {
            error.retryable = given.retryable
        }
        if (typeof given.retryAfterSeconds === "number") {
            error.retryAfterSeconds = Math.trunc(given.retryAfterSeconds)
        }
        return failWith(request, message, error)
    }
    // emitRequestError: the request's own failure handler first (for this read: the busy mark
    // lowered), then requestFailedDetailed, then requestFailed. Every other request as FindClient.
    function failWith(request, message, error) {
        runAnswer(request, function() {
            if (request.kind === "egress") {
                root.setEgressLoading(false)
            } else {
                root.failureOf(request)
            }
            root.requestFailedDetailed(request.path, root.foreign(error))
            root.requestFailed(request.path, message)
        })
        return settle(request, false)
    }

    // ---- the emptying (clearLiveEgressState), right after the add-on slots ----
    function clearLiveEgress(reason) {
        var status = Object.keys(raw.liveEgressStatus || ({})).length > 0
        var loading = liveEgressLoading
        if (!status && !loading) {
            return
        }
        // Emptied first: every view handed out before reads empty from here.
        raw.liveEgressStatus = ({})
        var was = emptying, wasReason = emptyingReason
        emptying = true
        emptyingReason = reason
        if (status) {
            keep("liveEgressStatus", ({}))
            liveEgressChanged()
        }
        if (loading) {
            liveEgressLoading = false
        }
        emptying = was
        emptyingReason = wasReason
    }
    // AddonsClient's cancelOutstanding, with Live's settings emptied at its end.
    function cancelOutstanding(reason, options) {
        catalogRequestId += 1
        controlRequestId += 1
        emptyStoreSlots(reason, false)
        signingOut = false
        profileSwitching = false
        cutting = true
        cutOff = []
        lowerControl()
        if (raw.extensionUninstallingIds.length > 0) {
            keep("extensionUninstallingIds", [])
            extensionUninstallingChanged()
        }
        cutting = false
        var cut = cutOff
        cutOff = []
        for (var i = 0; i < cut.length; ++i) {
            if (out.indexOf(cut[i].id) >= 0) {
                fail(cut[i], "Operation canceled", { status: 0 })
            }
        }
        var ending = dropEverything(reason, options)
        emptyAddOnSlots(reason)
        clearLiveEgress(reason)
        return ending
    }
    // AddonsClient's forgetSignIn (setAuthToken("")), with signInEnding told first while the
    // sign-in still holds, and Live's settings emptied after the add-on slots, before the
    // sign-in goes.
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
        // Then the person goes, as setSessionState with nothing: the session's keys are emptied
        // before anything of it is told, so that the first sessionStateChanged already shows
        // the change of context (the Live client tells its ending again, cancels and tells
        // authContextInvalidated there).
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
    }

    // AddonsClient's beginLogout (logout()), with signInEnding told first while a sign-in holds:
    // before the server is asked to end it, which it may do before anything sent later.
    function beginLogout(options) {
        record("logout", [])
        if (authToken !== "") {
            signInEnding()
        }
        var ending = cancelOutstanding("Signed out.", options)
        endDropped(ending)
        if (authToken === "") {
            forgetSignIn()
            logoutCompleted()
            return
        }
        signingOut = true
        send("logout", "POST", "/api/v1/auth/logout", ({}), { key: "logout" })
    }
    // AddonsClient's selectProfile, with signInEnding told after the id is checked and before
    // the cancel, while the sign-in of the profile being left still holds.
    function selectProfile(profileId, pin) {
        record("selectProfile", [profileId, text(pin) === "" ? "" : "<hidden>"])
        var trimmed = text(profileId).trim()
        if (trimmed === "") {
            requestFailed("/api/v1/profiles", "Profile id is required.")
            return
        }
        if (authToken !== "") {
            signInEnding()
        }
        var ending = cancelOutstanding("Profile changed.")
        endDropped(ending)
        profileSwitching = true
        var body = {}, prints = []
        if (text(pin) !== "") {
            body.pin = "<hidden>"
            prints.push(fingerprint(text(pin)))
        }
        send("selectProfile", "POST", "/api/v1/profiles/" + encoded(trimmed) + "/select", body,
             { key: trimmed, profileId: trimmed, hidden: prints })
    }

    // ---- a sample status ----
    function sampleEgress(options) {
        var given = options || ({})
        return {
            enabled: given.enabled === undefined ? true : given.enabled === true,
            ready: given.ready === undefined ? true : given.ready === true,
            activeBindings: 0,
            availableCapacity: 4,
            defaultPolicy: { mode: given.mode === undefined ? "off" : String(given.mode), policyId: null,
                             allowFallback: given.allowFallback === undefined ? true : given.allowFallback === true },
            profiles: [],
            assignments: (given.assignments instanceof Array) ? given.assignments : []
        }
    }
}
