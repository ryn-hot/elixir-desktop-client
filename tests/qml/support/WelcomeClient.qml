import QtQuick

// A stand-in for apiClient in the tests of the Welcome page, written from
// src/backend/ApiClient.cpp and .h (with the calls the Welcome page uses: signIn, createAccount,
// askPasswordReset, finishPasswordReset, checkServer, signInKeptUnanswered,
// accountRequestFinished, serverChecked, the plain "ok" of a reset and a refused renewal), its tests in
// tests/AuthTransportTests.cpp, and src/main.cpp. Give it the session: `session: sessionManager`.
//
// What it imitates, by the C++ function each part follows:
//   - The five new calls hand back a number, never 0, from one counter they share. Their two
//     signals, accountRequestFinished and serverChecked, are QUEUED (Qt::QueuedConnection): they
//     never come inside the call that gave the number, nor inside the answer or the change that
//     ended the request. They come at the next turn of the event loop (a Timer of 0 here), in
//     the order they were posted, or at once when a test calls deliver().
//   - signIn / createAccount (sendAccountSignIn): a second call while one is out sends a second
//     request; neither stops the other. A refusal before sending (no address: base_url_missing;
//     a sign-out under way: auth_context_transition; submitRequest) tells loginFailed,
//     requestFailedDetailed and requestFailed inside the call; its accountRequestFinished comes
//     later, with status 0 and code "".
//   - A failure tells loginFailed, requestFailedDetailed, requestFailed, then (queued)
//     accountRequestFinished (emitRequestError). A 2xx whose body is not JSON, or is a bare JSON
//     value such as "ok" (QJsonDocument takes only an object or an array), fails on all three
//     with code invalid_json; a 2xx JSON array, or a token answer the client cannot take
//     (applyTokenResponse), tells only loginFailed.
//   - A sign-in that is taken (applyTokenResponse): authTokenChanged, accessTokenExpiresAt,
//     refreshTokenChanged, sessionStateChanged; only then the session check goes out (stage
//     "session"). That check is an authorised request: a 401 to it, with a kept sign-in, waits
//     for a renewal (dispatchRequest's 401 road). The check taken: sessionStateChanged,
//     signInKeptUnansweredChanged (only when it was true), loginSucceeded, then
//     accountRequestFinished ok with stage "request". The check refused or unreadable: the
//     sign-in is forgotten (authTokenChanged "", refreshTokenChanged, sessionStateChanged),
//     loginFailed (with the shared signals when it was an error), then stage "session".
//   - detail (noteAccountAnswer, finishAccountRequest): kind, stage, status, code, message,
//     answered, readable, cancelled. status, code and readable are those of the LAST answer to
//     any of the press's requests: a sign-in whose check waited for a renewal that then failed
//     finishes with the check's own 401 and "unauthorized", not with the renewal's failure.
//     code is filled only from an Elixir refusal ({code, message}), never from the client's
//     own words (base_url_missing, invalid_json, auth_refresh_failed give ""). message is the
//     server's message of that refusal, else the failure's text (at most 500 characters), ""
//     on success. A dropped request: status 0, code "", readable false, message "The request
//     was dropped.", cancelled true.
//   - askPasswordReset (sendPasswordResetStart): passwordResetStarted(code, expiresAt) for any
//     JSON object; ok and readable when it hands back no code and says {"status": "accepted"} (a
//     server that gives the code through the person who runs it: resetCode "" in detail), or a
//     code with its expires_at (then resetCode and expiresAt in detail); a code without its
//     expiry, or any other answer, is neither.
//     finishPasswordReset (sendPasswordResetComplete):
//     the server's plain "ok" tells passwordResetCompleted and ok; a JSON object
//     or array tells passwordResetCompleted too but ok false and readable false; a web page or
//     any other bare value fails with invalid_json (passwordResetFailed and the shared signals).
//   - checkServer: a request of its own, several at once, nothing of the app's touched, never
//     cut by a change of address or a sign-out. One serverChecked(number, result) each:
//     address (as asked), answered, status, isElixir (only for a 2xx), name (trimmed), error,
//     timedOut. An address that cannot be tidied is answered by itself ("The address is not
//     valid."), still queued.
//   - createAccount and signup take a third value, the first account's set-up code: sent (as
//     setup_code, trimmed) only when it is not empty after trimming; otherwise the request is
//     exactly the one without it (sendAccountSignIn).
//   - detail.retryAfterSeconds: the last answer's Retry-After in whole seconds, 0 when it gave
//     none or a date (retryAfterSecondsOf). The shared requestFailedDetailed's error carries
//     retryAfterSeconds too, only when it is above 0; and the add-on shop's "set-up needed"
//     answer (409, "conflict", its own message) has its message said in one plain line there and
//     on loginFailed and requestFailed (addAnswerWords), on the routes saysSetUpNeededPlainly
//     names only: none of this stand-in's own requests, so here it always keeps its words.
//   - setBaseUrl, as sessionManager's baseUrlChanged reaches it (main.cpp; the session has
//     already emptied the kept sign-in in memory, which ended signInKeptUnanswered): when the
//     address had been set, everything under way is cut off (cancelOutstandingRequests):
//     refreshInFlight drops; a request on its way tells nothing on the old signals; a request
//     that waited for a renewal tells loginFailed (for a sign-in check), requestFailedDetailed
//     (auth_refresh_failed) and requestFailed with "Server changed."; the sign-in is
//     forgotten; signInKeptUnanswered false; baseUrlChanged. Each cut press's
//     accountRequestFinished (cancelled) comes later, after all of that.
//   - restoreSession / refreshAuth / the renewal a 401 starts (beginRefresh): one renewal at a
//     time, refreshInFlight shared. Taken: the token's signals, a session check, then
//     refreshInFlight false, signInKeptUnanswered false, sessionRestored (for a restore, or
//     when signInKeptUnanswered was true), then the waiting requests are sent again.
//   - a renewal that fails (finishRefreshFailure): refused (400, 401, 403): refreshInFlight false, the
//     sign-in and the keychain's item forgotten, waiting requests failed, sessionRestoreFailed
//     for a restore, authExpired. Anything else (nothing answered, a 5xx, an answer it cannot
//     read): refreshInFlight false, signInKeptUnanswered true, the access token, its expiry and
//     the session state let go (authTokenChanged "" only when one was held), the kept sign-in
//     and the keychain kept, the waiting requests failed, sessionRestoreFailed for a restore,
//     no authExpired. A sign-in check that waited forgets the new kept sign-in as it fails, so
//     signInKeptUnanswered turns true and then false again. Then the renewal's own shared
//     signals. signInKeptUnanswered goes false whenever the kept sign-in is emptied (a sign-out,
//     clearAuth, a change of address, a refusal), at a renewal that worked, at a sign-in by hand
//     that worked, and at setBaseUrl.
//   - logout (cuts everything off with "Signed out."; with no sign-in, forgets and tells
//     logoutCompleted at once; else everything else is refused until its answer) and
//     signOutTellingServer (cuts off, forgets, logoutCompleted at once; serverToldOfSignOut
//     later, by the test).
//   - Lists and maps handed out in signals are as the C++ hands them out: they fail
//     Array.isArray, an item read twice is two objects, a write into one is lost (foreign()).
//
// For the tests (a "number" is what the call handed back; the renewal and the logout are
// answered without one):
//   deliver()                      every queued accountRequestFinished and serverChecked now;
//                                  gives how many. Left alone they come at the next turn of
//                                  the event loop (wait(0), tryCompare).
//   undelivered()                  how many are queued
//   answer(number, reply)          the request of that number that is out (either stage)
//   answerSignIn / answerCreate / answerResetStart / answerResetComplete(number, reply)
//                                  the same, false when the number is of another kind
//   answerSession(number, reply)   the session check of a sign-in or a creation
//   signInWorks(number, reply)     both: the token answer, then the check
//   wrongPassword(number)          the server's 401 unauthorized "invalid credentials"
//   noAnswer(number, error)        nothing answered (status 0, Qt's words, for the record)
//   reply: {}                      the server's good answer for that request
//          { status: 401, code: "unauthorized", message: "invalid credentials" }  a refusal
//          { status: 0, error: "Connection refused" }                            no answer
//          { status: 404, page: "<html>…</html>" }    a body that is not JSON (a web page)
//          { status: 200, json: [1] }                 any JSON body of the test's own
//          { status: 429, code: "too_many_tries", message: "…", retryAfter: "120" }  with its header
//          { profileName: "Riley", role: "member", resetCode: "…", expiresAt: "…" }
//                                                     changes to the good one
//   answerRenewal(reply)           the renewal out (its token answer, then its session check)
//   restoreWorks() / restoreRefused() / restoreUnanswered(error)   both stages / a 401 / status 0
//   answerLogout()                 logout's answer
//   toldOfSignOut(told, problem)   signOutTellingServer's late answer
//   answerCheck(number, result)    { status: 200, isElixir: true, name: "Living Room Server" }
//   checkFindsElixir(number, name) / checkNotElixir(number, status) / checkNoAnswer(number, error)
//   checkTimesOut(number)          the 8 seconds ran out
//   Nothing answers until the test says so: leave a number unanswered to let nothing answer;
//   answer two numbers in either order.
//   outstanding(kind)              numbers out ("" for all), oldest first
//   waiting()                      numbers waiting for a renewal
//   requestOf(number)              a copy: { id, kind, stage, path, state, email, address, restoring,
//                                  setupCodeSent, setupCodeLength }
//   calls / called(name) / lastCall(name)   every call made, in order, with its arguments; a
//                                  password, a new password, a reset code or a set-up code is recorded as
//                                  { given: true, length: n }, never as text
//   journal                        when a test gives one array to all four, every call goes there too
//   nearExpiry                     what accessTokenNearExpiry() says (false)
//
// Where it still differs from the real one, and so proves nothing:
//   - The properties carry their own change signals here (hasRefreshTokenChanged,
//     activeProfileNameChanged, homeRoleChanged, capabilitiesChanged); the real one tells them
//     only through refreshTokenChanged and sessionStateChanged. Listen to those.
//   - No request tickets, no other request of the app (fetchLibrary and the downloads' calls
//     only note themselves), no 256-request limit, no profile switch, no 30-second limits.
//   - The renewals and the logout take numbers from the same counter here, so the numbers a
//     test sees may skip; the real counter moves only for the five new calls.
//   - A logout answered with a failure is taken as an answer (no renewal for it).
QtObject {
    id: root

    property var session: null
    property var journal: null

    // ---- what a page reads (each a READ of the C++) ----
    readonly property string baseUrl: priv.baseUrl
    property string authToken: ""
    property string accessTokenExpiresAt: ""
    readonly property bool hasRefreshToken: priv.refreshToken !== ""
    readonly property bool refreshInFlight: priv.refreshing
    readonly property bool signInKeptUnanswered: priv.keptUnanswered
    readonly property string sessionId: priv.state.session_id || ""
    readonly property string homeId: priv.state.home_id || ""
    readonly property string activeProfileId: priv.state.active_profile_id || ""
    readonly property string activeProfileName: priv.state.active_profile_name || ""
    readonly property string activeProfileType: priv.state.active_profile_type || ""
    readonly property string homeRole: priv.state.role || ""
    readonly property var capabilities: foreign(priv.state.capabilities || [])
    property string networkType: "auto"
    property bool nearExpiry: false

    signal refreshTokenChanged()
    signal sessionStateChanged()
    signal loginSucceeded()
    signal loginFailed(string error)
    signal sessionRestored()
    signal sessionRestoreFailed(string error)
    signal logoutCompleted()
    signal serverToldOfSignOut(bool told, string problem)
    signal authExpired(string message)
    signal passwordResetStarted(string token, string expiresAt)
    signal passwordResetCompleted()
    signal passwordResetFailed(string error)
    signal requestFailed(string endpoint, string error)
    signal requestFailedDetailed(string endpoint, var error)
    signal libraryReceived(var items)
    signal accountRequestFinished(double id, bool ok, var detail)
    signal serverChecked(double id, var result)

    property var calls: []

    property QtObject priv: QtObject {
        property string baseUrl: ""
        property string refreshToken: ""
        property bool refreshing: false
        property bool restoring: false
        property bool keptUnanswered: false
        property bool logoutOut: false
        property bool toldOut: false
        property var state: ({})
        property var requests: []
        property double last: 0
        property int tokens: 0
        property var posted: []
    }
    // The queued connection of the two new signals: posted, then told at the next turn.
    property Timer poster: Timer {
        interval: 0
        onTriggered: root.deliver()
    }
    function post(signalName, id, first, second) {
        priv.posted = priv.posted.concat([{ name: signalName, id: id, first: first, second: second }])
        poster.start()
    }
    function deliver() {
        var told = 0
        while (priv.posted.length > 0) {
            var now = priv.posted
            priv.posted = []
            for (var i = 0; i < now.length; ++i) {
                told += 1
                if (now[i].name === "accountRequestFinished") {
                    accountRequestFinished(now[i].id, now[i].first, now[i].second)
                } else {
                    serverChecked(now[i].id, now[i].first)
                }
            }
        }
        return told
    }
    function undelivered() { return priv.posted.length }

    // ---- what main.cpp copies in at the start, and the wiring both ways ----
    function takeStart(address, refreshToken, signedIn) {
        priv.baseUrl = address
        setRefreshToken(refreshToken)
        if (signedIn) {
            priv.tokens += 1
            setAuthToken("access-" + priv.tokens)
            setAccessTokenExpiresAt(later(1))
            setSessionState(goodState({}, "session-" + priv.tokens, true))
        }
    }
    onAuthTokenChanged: if (session) session.takeAuthToken(authToken)
    onAccessTokenExpiresAtChanged: if (session) session.takeAccessTokenExpiresAt(accessTokenExpiresAt)
    function setAuthToken(value) { authToken = value }
    function setAccessTokenExpiresAt(value) { accessTokenExpiresAt = value }
    function setRefreshToken(value) {
        if (priv.refreshToken === value) {
            return
        }
        priv.refreshToken = value
        if (session) {
            session.setRefreshToken(value)
        }
        refreshTokenChanged()
        if (value === "") {
            // No kept sign-in is left to wait for.
            priv.keptUnanswered = false
        }
    }
    function setSessionState(state) {
        if (JSON.stringify(canonical(state)) === JSON.stringify(canonical(priv.state))) {
            return
        }
        priv.state = state
        sessionStateChanged()
    }
    function takeSessionCleared() { setSessionState({}) }
    // setBaseUrl, as sessionManager's change of address reaches it.
    function takeBaseUrl(address) {
        if (priv.baseUrl === address) {
            return
        }
        if (priv.baseUrl !== "") {
            cancelOutstanding("Server changed.")
            clearAuthentication(true)
        }
        priv.keptUnanswered = false
        priv.baseUrl = address
    }
    function accessTokenNearExpiry(skew) { return nearExpiry }
    function accessTokenExpired(skew) { return authToken === "" || nearExpiry }

    // ---- the four account requests ----
    function signIn(email, password) {
        note("signIn", [email, secret(password)])
        return start("signIn", "/api/v1/auth/login", { email: String(email).trim() }, true)
    }
    function createAccount(email, password, setupCode) {
        note("createAccount", [email, secret(password), secret(setupCode)])
        return start("createAccount", "/api/v1/auth/signup", { email: String(email).trim(), setupCode: setupCode }, true)
    }
    function askPasswordReset(email) {
        note("askPasswordReset", [email])
        return start("resetStart", "/api/v1/auth/reset/start", { email: String(email).trim() }, true)
    }
    function finishPasswordReset(code, newPassword) {
        note("finishPasswordReset", [secret(code), secret(newPassword)])
        return start("resetComplete", "/api/v1/auth/reset/complete", {}, true)
    }
    // The old calls: the same requests, no number and no accountRequestFinished.
    function login(email, password) {
        note("login", [email, secret(password)])
        start("signIn", "/api/v1/auth/login", { email: String(email).trim() }, false)
    }
    function signup(email, password, setupCode) {
        note("signup", [email, secret(password), secret(setupCode)])
        start("createAccount", "/api/v1/auth/signup", { email: String(email).trim(), setupCode: setupCode }, false)
    }
    function startPasswordReset(email) {
        note("startPasswordReset", [email])
        start("resetStart", "/api/v1/auth/reset/start", { email: String(email).trim() }, false)
    }
    function completePasswordReset(code, newPassword) {
        note("completePasswordReset", [secret(code), secret(newPassword)])
        start("resetComplete", "/api/v1/auth/reset/complete", {}, false)
    }
    function checkServer(address) {
        note("checkServer", [address])
        priv.last += 1
        var text = String(address === undefined || address === null ? "" : address)
        var tidied = session ? session.tidyServer(text) : text.trim()
        if (tidied === "") {
            // normalizeBaseUrl gave nothing: answered by itself, still queued.
            post("serverChecked", priv.last, foreign({ address: text, answered: false, status: 0, isElixir: false,
                                                       name: "", error: "The address is not valid.", timedOut: false }))
            return priv.last
        }
        var request = { id: priv.last, kind: "check", stage: "request", path: "/health", state: "out",
                        numbered: true, address: text, email: "", restoring: false, retry: 0, authorised: false,
                        last: answerNone() }
        priv.requests = priv.requests.concat([request])
        return request.id
    }
    function answerNone() { return { status: 0, code: "", message: "", readable: false, retryAfterSeconds: 0 } }
    // What the app sends after a sign-in; noted only.
    function fetchLibrary() { note("fetchLibrary", []) }
    function fetchMediaAcquisition(limit) { note("fetchMediaAcquisition", [limit]) }
    function fetchAcquisitionReleases(state, query, limit) { note("fetchAcquisitionReleases", [state, query, limit]) }

    function start(kind, path, fields, numbered) {
        priv.last += 1
        var code = String(fields.setupCode === undefined || fields.setupCode === null ? "" : fields.setupCode).trim()
        var request = { id: priv.last, kind: kind, stage: "request", path: path, state: "new", numbered: numbered,
                        email: fields.email || "", address: "", restoring: false, retry: 0, authorised: false,
                        last: answerNone(), setupCodeSent: code !== "", setupCodeLength: code.length }
        priv.requests = priv.requests.concat([request])
        submit(request)
        return numbered ? request.id : undefined
    }
    // submitRequest: the refusals before anything is sent.
    function submit(request) {
        if (priv.logoutOut && request.kind !== "logout") {
            request.state = "done"
            fail(request, { endpoint: request.path, code: "auth_context_transition", message: "Sign-out is in progress." },
                 "Sign-out is in progress.", 0)
            return
        }
        if (priv.baseUrl.trim() === "") {
            request.state = "done"
            fail(request, { endpoint: request.path, code: "base_url_missing", message: "Base URL is not set." },
                 "Base URL is not set.", 0)
            return
        }
        if (request.authorised && hasRefreshToken && nearExpiry) {
            request.state = "waiting"
            beginRenewal(false)
            return
        }
        request.state = "out"
    }

    // ---- the answers ----
    function answer(number, reply) {
        var request = find(number)
        if (request === null || request.state !== "out" || request.kind === "check") {
            return false
        }
        var r = reply || ({})
        var status = r.status === undefined ? 200 : Number(r.status)
        var body = bodyOf(r)
        noteAnswer(request, status, body)
        request.last.retryAfterSeconds = retryAfterOf(r)
        if (status < 200 || status >= 300) {
            var detail = errorDetail(request.path, r, status, body)
            var message = detail.message
            if (status === 401 && request.authorised && request.retry === 0 && hasRefreshToken) {
                request.retry = 1
                request.state = "waiting"
                beginRenewal(false)
                return true
            }
            if (status === 401 && request.authorised && !priv.refreshing) {
                clearAuthentication(true)
                authExpired(message === "" ? "This device was signed out." : message)
            }
            request.state = "done"
            fail(request, detail, message, status)
            return true
        }
        if (body === undefined) {
            body = goodBody(request, r)
        }
        // QJsonDocument holds only an object or an array: a page or a bare value does not parse.
        var parses = body !== null && typeof body === "object" && !body.isPage
        if (!parses) {
            var plainOk = request.kind === "resetComplete"
                && (body === "ok" || (body !== null && typeof body === "object" && body.isPage && body.text.trim() === '"ok"'))
            if (request.kind === "logout" || plainOk) {
                taken(request, null, r, false)
                return true
            }
            request.state = "done"
            fail(request, { endpoint: request.path, code: "invalid_json", message: "Invalid JSON: illegal value" },
                 "Invalid JSON: illegal value", status)
            return true
        }
        taken(request, body, r, true)
        return true
    }
    // The body a reply stands for: a page as { isPage, text }, a JSON value, a refusal's
    // { code, message }, or undefined for "the good answer" (a 2xx) or no body at all.
    function bodyOf(r) {
        if (r.page !== undefined) {
            return { isPage: true, text: String(r.page) }
        }
        if (r.json !== undefined) {
            return r.json
        }
        if (r.code !== undefined || r.message !== undefined) {
            var refusal = ({})
            if (r.code !== undefined) refusal.code = r.code
            if (r.message !== undefined) refusal.message = r.message
            return refusal
        }
        return undefined
    }
    // noteAccountAnswer: what the last answer to one of the press's requests said.
    function noteAnswer(request, status, body) {
        request.last = answerNone()
        request.last.status = status
        if (status > 0 && (status < 200 || status >= 300) && elixirRefusal(body)) {
            request.last.readable = true
            request.last.code = String(body.code).trim()
            request.last.message = String(body.message).trim()
        }
    }
    function elixirRefusal(body) {
        return isObject(body) && !body.isPage && typeof body.code === "string" && body.code.trim() !== ""
            && typeof body.message === "string"
    }
    function answerOf(kind, number, reply) {
        var request = find(number)
        return request !== null && request.kind === kind ? answer(number, reply) : false
    }
    function answerSignIn(number, reply) { return answerOf("signIn", number, reply) }
    function answerCreate(number, reply) { return answerOf("createAccount", number, reply) }
    function answerResetStart(number, reply) { return answerOf("resetStart", number, reply) }
    function answerResetComplete(number, reply) { return answerOf("resetComplete", number, reply) }
    function answerSession(number, reply) {
        var request = find(number)
        return request !== null && request.stage === "session" ? answer(number, reply) : false
    }
    function signInWorks(number, reply) { return answer(number, reply) && answerSession(number, reply) }
    function wrongPassword(number) { return answer(number, { status: 401, code: "unauthorized", message: "invalid credentials" }) }
    function noAnswer(number, error) { return answer(number, { status: 0, error: error || "Connection refused" }) }

    function renewal() {
        for (var i = priv.requests.length - 1; i >= 0; --i) {
            if (priv.requests[i].kind === "renewal" && priv.requests[i].state === "out") {
                return priv.requests[i].id
            }
        }
        return 0
    }
    function answerRenewal(reply) { var id = renewal(); return id !== 0 && answer(id, reply) }
    function restoreWorks() { return answerRenewal({}) && answerRenewal({}) }
    function restoreRefused() { return answerRenewal({ status: 401, code: "unauthorized", message: "invalid refresh token or account session" }) }
    function restoreUnanswered(error) { return answerRenewal({ status: 0, error: error || "Connection refused" }) }
    function answerLogout() {
        for (var i = 0; i < priv.requests.length; ++i) {
            if (priv.requests[i].kind === "logout" && priv.requests[i].state === "out") {
                return answer(priv.requests[i].id, { page: "" })
            }
        }
        return false
    }
    function toldOfSignOut(told, problem) {
        if (!priv.toldOut) {
            return false
        }
        priv.toldOut = false
        serverToldOfSignOut(told === true, told === true ? "" : String(problem || "The server did not answer in time."))
        return true
    }

    // ---- the checks of an address ----
    function answerCheck(number, result) {
        var request = find(number)
        if (request === null || request.kind !== "check" || request.state !== "out") {
            return false
        }
        request.state = "done"
        var r = result || ({})
        var timedOut = r.timedOut === true
        var status = timedOut || r.status === undefined ? 0 : Number(r.status)
        var elixir = !timedOut && r.isElixir === true && status >= 200 && status < 300
        post("serverChecked", number, foreign({
            address: request.address,
            answered: status > 0,
            status: status,
            isElixir: elixir,
            name: elixir && r.name !== undefined && r.name !== null ? String(r.name).trim() : "",
            error: timedOut ? "No answer within 8 seconds." : (r.error === undefined ? "" : String(r.error)),
            timedOut: timedOut
        }))
        return true
    }
    function checkFindsElixir(number, name) { return answerCheck(number, { status: 200, isElixir: true, name: name || "" }) }
    function checkNotElixir(number, status) {
        var code = status === undefined ? 200 : status
        return answerCheck(number, { status: code, isElixir: false, error: code >= 200 && code < 300 ? "" : "Error transferring - server replied: Not Found" })
    }
    function checkNoAnswer(number, error) { return answerCheck(number, { status: 0, error: error || "Connection refused" }) }
    function checkTimesOut(number) { return answerCheck(number, { timedOut: true }) }

    // ---- an answer that came in good: the success handlers of each call ----
    function taken(request, body, reply, isJson) {
        var kind = request.kind
        if (kind === "resetComplete") {
            // Reached with isJson false only for the plain "ok"; a JSON object or array is told
            // as completed, as it always was, but is not the Elixir server's own answer.
            request.state = "done"
            passwordResetCompleted()
            request.last.readable = !isJson
            finish(request, !isJson)
            return
        }
        if (kind === "logout") {
            request.state = "done"
            priv.logoutOut = false
            clearAuthentication(true)
            logoutCompleted()
            return
        }
        if (kind === "resetStart") {
            request.state = "done"
            if (!isObject(body)) {
                passwordResetFailed("Reset response was not an object.")
                request.last.message = "Reset response was not an object."
                finish(request, false)
                return
            }
            var code = typeof body.token === "string" ? body.token : ""
            var expiresAt = typeof body.expires_at === "string" ? body.expires_at : ""
            passwordResetStarted(code, expiresAt)
            request.last.readable = code === "" ? body.status === "accepted" : expiresAt !== ""
            finish(request, request.last.readable, request.last.readable ? { resetCode: code, expiresAt: expiresAt } : ({}))
            return
        }
        if (kind === "renewal") {
            if (request.stage === "request") {
                if (!isObject(body)) {
                    request.state = "done"
                    renewalFails(request, "Unexpected refresh response.", false)
                    return
                }
                if (!takeToken(body)) {
                    request.state = "done"
                    renewalFails(request, "Invalid authentication response.", false)
                    return
                }
                request.stage = "session"
                request.path = "/api/v1/auth/session"
                request.authorised = true
                request.retry = 1
                return
            }
            request.state = "done"
            var renewalSaid = sessionWords(body)
            if (renewalSaid !== "") {
                renewalFails(request, renewalSaid, false)
                return
            }
            var keptWas = priv.keptUnanswered
            var restoring = priv.restoring
            priv.refreshing = false
            priv.restoring = false
            priv.keptUnanswered = false
            if (restoring || keptWas) {
                sessionRestored()
            }
            replayWaiting()
            return
        }
        // signIn and createAccount
        var words = kind === "signIn" ? "login" : "signup"
        if (request.stage === "request") {
            if (!isObject(body)) {
                request.state = "done"
                loginFailed("Unexpected " + words + " response.")
                request.last.message = "Unexpected " + words + " response."
                finish(request, false)
                return
            }
            if (!takeToken(body)) {
                request.state = "done"
                clearAuthentication(true)
                loginFailed("Invalid authentication response.")
                request.last.message = "Invalid authentication response."
                finish(request, false)
                return
            }
            request.stage = "session"
            request.path = "/api/v1/auth/session"
            request.authorised = true
            request.state = "new"
            submit(request)
            return
        }
        request.state = "done"
        var said = sessionWords(body)
        if (said !== "") {
            clearAuthentication(true)
            loginFailed(said)
            request.last.message = said
            finish(request, false)
            return
        }
        priv.keptUnanswered = false
        loginSucceeded()
        request.stage = "request"     // "session" is for a check that failed
        request.last.readable = true
        finish(request, true)
    }

    // applyTokenResponse: checked, then set in this order.
    function takeToken(body) {
        var now = Date.now()
        var profile = isObject(body.profile) ? body.profile : ({})
        var ok = safe(body.access_token) && safe(body.refresh_token)
            && Date.parse(body.access_expires_at) > now && Date.parse(body.refresh_expires_at) > now
            && nonEmpty(body.session_id) && nonEmpty(body.home_id) && nonEmpty(body.profile_id) && nonEmpty(body.role)
            && profile.id === body.profile_id && String(profile.display_name || "").trim() !== ""
            && nonEmpty(profile.profile_type)
        if (!ok) {
            return false
        }
        var state = copy(priv.state)
        if (state.active_profile_id !== body.profile_id) {
            state.capabilities = []
            state.capability_revision = 0
        }
        state.session_id = body.session_id
        state.home_id = body.home_id
        state.active_profile_id = body.profile_id
        state.active_profile_name = profile.display_name
        state.active_profile_type = profile.profile_type
        state.role = body.role
        setAuthToken(body.access_token)
        setAccessTokenExpiresAt(body.access_expires_at)
        setRefreshToken(body.refresh_token)
        setSessionState(state)
        return true
    }
    // applySessionResponse: "" when taken, else the client's own words.
    function takeSession(body) {
        var profile = isObject(body.profile) ? body.profile : ({})
        var caps = body.capabilities instanceof Array ? body.capabilities : []
        var ok = nonEmpty(body.session_id) && nonEmpty(body.home_id) && nonEmpty(body.active_profile_id) && nonEmpty(body.role)
            && Date.parse(body.access_expires_at) > Date.now() && profile.id === body.active_profile_id
            && String(profile.display_name || "").trim() !== "" && nonEmpty(profile.profile_type)
            && Number(body.capability_revision) > 0
            && (sessionId === "" || sessionId === body.session_id) && (homeId === "" || homeId === body.home_id)
        if (!ok) {
            return "Invalid account-session response."
        }
        var unique = ({})
        for (var i = 0; i < caps.length; ++i) {
            var one = String(caps[i]).trim()
            if (one === "" || unique[one] === true) {
                return "Invalid account-session capabilities."
            }
            unique[one] = true
        }
        setAccessTokenExpiresAt(body.access_expires_at)
        setSessionState({
            session_id: body.session_id, home_id: body.home_id, active_profile_id: body.active_profile_id,
            active_profile_name: profile.display_name, active_profile_type: profile.profile_type, role: body.role,
            capabilities: caps.map(function(c) { return String(c).trim() }), capability_revision: Number(body.capability_revision)
        })
        return ""
    }
    function sessionWords(body) {
        return isObject(body) ? takeSession(body) : "Unexpected account-session response."
    }
    function goodBody(request, r) {
        if (request.kind === "resetStart") {
            return { token: r.resetCode || ("8c1e6f2a-4b3d-4e5f-9a70-" + String(100000000000 + request.id)),
                     expires_at: r.expiresAt || later(1 / 96) }
        }
        if (request.kind === "resetComplete") {
            return "ok"
        }
        var name = r.profileName || "Sam"
        var profileId = "profile-" + name.toLowerCase()
        if (request.stage === "request") {
            priv.tokens += 1
            var sessionName = request.kind === "renewal" && sessionId !== "" ? sessionId : "session-" + priv.tokens
            return { access_token: "access-" + priv.tokens, access_expires_at: later(1),
                     refresh_token: "refresh-" + priv.tokens, refresh_expires_at: later(180),
                     token_type: "bearer", session_id: sessionName, home_id: homeId !== "" ? homeId : "home-1",
                     profile_id: profileId, role: r.role || "owner", csrf_token: "csrf",
                     profile: { id: profileId, display_name: name, profile_type: "standard" } }
        }
        return goodState(r, sessionId, false)
    }
    function goodState(r, session, asState) {
        var name = r.profileName || activeProfileName || "Sam"
        var profileId = activeProfileId !== "" ? activeProfileId : "profile-" + name.toLowerCase()
        var caps = ["settings_view", "settings_manage", "library_scan"]
        if (asState) {
            return { session_id: session, home_id: "home-1", active_profile_id: profileId, active_profile_name: name,
                     active_profile_type: "standard", role: r.role || "owner", capabilities: caps, capability_revision: 1 }
        }
        return { session_id: session, home_id: homeId, active_profile_id: profileId, role: homeRole || "owner",
                 capability_revision: 1, capabilities: caps, access_expires_at: later(1),
                 profile: { id: profileId, display_name: activeProfileName || name, profile_type: "standard" } }
    }

    // ---- a failure (emitRequestError: the request's own handler, then the shared signals,
    // then, queued, the press's end) ----
    function fail(request, detail, message, status) {
        if (request.kind === "renewal") {
            renewalFails(request, message, refusal(status))
        } else if (request.kind === "signIn" || request.kind === "createAccount") {
            if (request.stage === "session") {
                clearAuthentication(true)
            }
            loginFailed(message)
        } else if (request.kind === "resetStart" || request.kind === "resetComplete") {
            passwordResetFailed(message)
        } else if (request.kind === "logout") {
            priv.logoutOut = false
            clearAuthentication(true)
            logoutCompleted()
        }
        requestFailedDetailed(request.path, foreign(detail))
        requestFailed(request.path, message)
        if (request.numbered) {
            if (request.last.message === "") {
                request.last.message = String(message).slice(0, 500)
            }
            finish(request, false)
        }
    }
    function refusal(status) { return status === 400 || status === 401 || status === 403 }
    // finishRefreshFailure: a refusal forgets the sign-in, anything else keeps it.
    function renewalFails(request, message, refused) {
        var detail = String(message || "").trim() === "" ? "This device was signed out." : String(message).trim()
        var restoring = priv.restoring
        priv.refreshing = false
        priv.restoring = false
        if (refused) {
            priv.keptUnanswered = false
            clearAuthentication(true)
            failWaiting(detail, false)
            if (restoring) {
                sessionRestoreFailed(detail)
            }
            authExpired(detail)
            return
        }
        // Not turned down: the kept sign-in stays; only this sign-in's access is let go.
        priv.keptUnanswered = true
        clearAuthentication(false)
        failWaiting(detail, false)
        if (restoring) {
            sessionRestoreFailed(detail)
        }
    }
    function beginRenewal(restoring) {
        if (priv.refreshing) {
            priv.restoring = priv.restoring || restoring
            return
        }
        if (!hasRefreshToken) {
            renewalFails(null, "No remembered session is available.", true)
            return
        }
        priv.restoring = restoring
        priv.refreshing = true
        priv.last += 1
        priv.requests = priv.requests.concat([{ id: priv.last, kind: "renewal", stage: "request", path: "/api/v1/auth/refresh",
                                                state: "out", numbered: false, email: "", address: "", restoring: restoring,
                                                retry: 1, authorised: false, last: answerNone() }])
    }
    function replayWaiting() {
        priv.requests.forEach(function(request) {
            if (request.state === "waiting") {
                request.state = "out"
            }
        })
    }
    // failPendingRequests: those that waited for a renewal. Failed: the press ends with the
    // last answer it had. Dropped: the old signals as before, then the press ends cancelled.
    function failWaiting(reason, dropped) {
        var all = priv.requests.filter(function(request) { return request.state === "waiting" })
        all.forEach(function(request) {
            request.state = "done"
            var detail = { endpoint: request.path, code: "auth_refresh_failed", message: reason }
            if (request.kind === "signIn" || request.kind === "createAccount") {
                clearAuthentication(true)
                loginFailed(reason)
            }
            requestFailedDetailed(request.path, foreign(detail))
            requestFailed(request.path, reason)
            if (!request.numbered) {
                return
            }
            if (dropped) {
                dropped_(request)
            } else {
                if (request.last.message === "") {
                    request.last.message = String(reason).slice(0, 500)
                }
                finish(request, false)
            }
        })
    }
    // dropAccountRequest.
    function dropped_(request) {
        request.last = answerNone()
        request.last.message = "The request was dropped."
        finish(request, false, { cancelled: true })
    }
    // cancelOutstandingRequests: every reply aborted (a cut request tells nothing old, only,
    // later, that it was cancelled), then those that waited fail on the shared signals.
    function cancelOutstanding(reason) {
        priv.refreshing = false
        priv.restoring = false
        priv.logoutOut = false
        priv.requests.forEach(function(request) {
            if (request.state === "out" && request.kind !== "check") {
                request.state = "done"
                if (request.numbered) {
                    dropped_(request)
                }
            }
        })
        failWaiting(reason, true)
    }
    function clearAuthentication(clearRefresh) {
        priv.logoutOut = false
        setAuthToken("")
        setAccessTokenExpiresAt("")
        if (clearRefresh) {
            setRefreshToken("")
        }
        setSessionState({})
    }
    // finishAccountRequest: queued, never inside the call or the answer that ended it.
    function finish(request, ok, extra) {
        if (!request.numbered || request.finished === true) {
            return
        }
        request.finished = true
        var last = request.last || answerNone()
        var detail = { kind: request.kind, stage: request.stage, status: last.status, code: last.code,
                       message: last.message, answered: last.status > 0, readable: last.readable, cancelled: false,
                       retryAfterSeconds: last.retryAfterSeconds || 0 }
        var more = extra || ({})
        for (var key in more) {
            detail[key] = more[key]
        }
        post("accountRequestFinished", request.id, ok, foreign(detail))
    }
    // parseApiErrorPayload.
    function errorDetail(path, r, status, body) {
        var detail = parsedDetail(path, r, status, body)
        // addAnswerWords
        var wait = retryAfterOf(r)
        if (wait > 0) {
            detail.retryAfterSeconds = wait
        }
        var method = path === "/api/v1/auth/session" ? "GET" : "POST"
        if (saysSetUpNeededPlainly(method, path)
                && detail.status === 409 && detail.code === "conflict" && detail.message === shopSetUpNeeded) {
            detail.message = "This server needs setting up on its own computer before this can be changed. Ask the person who runs it."
        }
        return detail
    }
    readonly property string shopSetUpNeeded: "marketplace owner setup is ambiguous; trusted local setup is required"
    // saysSetUpNeededPlainly: the add-on routes, network protection's routes, an add-on's set-up
    // retried, and the library's delete and restore routes. None of this stand-in's own requests
    // is one of them.
    function saysSetUpNeededPlainly(method, path) {
        var route = String(path).split("?")[0]
        if (route.indexOf("/api/v1/extensions/") === 0 || route.indexOf("/api/v1/network/protection/") === 0) return true
        if (method === "POST") {
            return route === "/api/v1/extension-setup/retry"
                || /^\/api\/v1\/library\/(items\/[^\/]+\/restore-blocked-episodes|episodes\/[^\/]+\/restore)$/.test(route)
        }
        if (method === "DELETE") return /^\/api\/v1\/library\/(items|episodes)\/[^\/]+$/.test(route)
        return false
    }
    // retryAfterSecondsOf: whole seconds only (a date, or nothing, is 0).
    function retryAfterOf(r) {
        var text = r.retryAfter === undefined || r.retryAfter === null ? "" : String(r.retryAfter).trim()
        return /^[0-9]{1,9}$/.test(text) ? Number(text) : 0
    }
    function parsedDetail(path, r, status, body) {
        var detail = { endpoint: path }
        if (status > 0) {
            detail.status = status
        }
        if (isObject(body) && !body.isPage) {
            var code = typeof body.code === "string" ? body.code.trim() : ""
            if (code !== "") {
                detail.code = code
            }
            var said = typeof body.message === "string" ? body.message.trim() : ""
            if (said === "" && typeof body.error === "string") {
                said = body.error.trim()
            }
            if (said !== "") {
                detail.message = said
                return detail
            }
        }
        var text = body === undefined ? "" : (isObject(body) && body.isPage ? body.text : JSON.stringify(body)).trim()
        if (text !== "") {
            detail.rawText = text
            if (detail.message === undefined) {
                detail.message = text
            }
            return detail
        }
        var fallback = String(r.error || (status > 0 ? "Error transferring - server replied: " + status : "Connection refused")).trim()
        detail.message = fallback === "" ? "Request failed." : fallback
        return detail
    }

    // ---- the renewals and the sign-outs ----
    function restoreSession() {
        note("restoreSession", [])
        if (!hasRefreshToken) {
            sessionRestoreFailed("No remembered session is available.")
            return
        }
        beginRenewal(true)
    }
    function refreshAuth() {
        note("refreshAuth", [])
        if (!hasRefreshToken) {
            clearAuthentication(true)
            authExpired("This device is no longer signed in.")
            return
        }
        beginRenewal(false)
    }
    function logout() {
        note("logout", [])
        signOutNow()
    }
    function signOutNow() {
        cancelOutstanding("Signed out.")
        if (authToken === "") {
            clearAuthentication(true)
            logoutCompleted()
            return
        }
        priv.logoutOut = true
        priv.last += 1
        priv.requests = priv.requests.concat([{ id: priv.last, kind: "logout", stage: "request", path: "/api/v1/auth/logout",
                                                state: "out", numbered: false, email: "", address: "", restoring: false,
                                                retry: 1, authorised: false }])
    }
    function signOutTellingServer(timeoutMs) {
        note("signOutTellingServer", [timeoutMs])
        if (authToken === "") {
            signOutNow()
            return
        }
        var hasServer = priv.baseUrl.trim() !== ""
        cancelOutstanding("Signed out.")
        clearAuthentication(true)
        logoutCompleted()
        if (!hasServer) {
            serverToldOfSignOut(false, "Base URL is not set.")
            return
        }
        priv.toldOut = true
    }

    // ---- for the tests ----
    function find(number) {
        for (var i = 0; i < priv.requests.length; ++i) {
            if (priv.requests[i].id === number) {
                return priv.requests[i]
            }
        }
        return null
    }
    function outstanding(kind) {
        return priv.requests.filter(function(request) {
            return request.state === "out" && (kind === undefined || kind === "" || request.kind === kind)
        }).map(function(request) { return request.id })
    }
    function waiting() {
        return priv.requests.filter(function(request) { return request.state === "waiting" }).map(function(request) { return request.id })
    }
    function requestOf(number) {
        var request = find(number)
        return request === null ? null : { id: request.id, kind: request.kind, stage: request.stage, path: request.path,
                                           state: request.state, email: request.email, address: request.address,
                                           restoring: request.restoring, setupCodeSent: request.setupCodeSent === true,
                                           setupCodeLength: request.setupCodeLength || 0 }
    }
    function note(name, args) {
        calls = calls.concat([{ name: name, args: args }])
        if (journal) {
            journal.push({ who: "apiClient", name: name, args: args })
        }
    }
    function called(name) { return calls.filter(function(one) { return one.name === name }).length }
    function lastCall(name) {
        for (var i = calls.length - 1; i >= 0; --i) {
            if (calls[i].name === name) {
                return calls[i]
            }
        }
        return null
    }
    function secret(text) { return { given: text !== undefined && text !== null && String(text) !== "", length: String(text === undefined || text === null ? "" : text).length } }
    function later(days) { return new Date(Date.now() + days * 86400000).toISOString() }
    function safe(text) { return typeof text === "string" && /^[A-Za-z0-9\-_.~]{1,8192}$/.test(text) }
    function nonEmpty(text) { return typeof text === "string" && text !== "" }
    function isObject(value) { return value !== null && typeof value === "object" && !(value instanceof Array) }
    function canonical(value) {
        if (value instanceof Array) {
            return value.map(canonical)
        }
        if (isObject(value)) {
            var out = ({})
            Object.keys(value).sort().forEach(function(key) { out[key] = canonical(value[key]) })
            return out
        }
        return value
    }
    function copy(value) { return value === undefined ? undefined : JSON.parse(JSON.stringify(value)) }

    // What the real client hands a page is not made of JavaScript's own arrays and objects
    // (measured in the real app, Qt 6.9): a list fails Array.isArray (instanceof Array holds,
    // the array methods work, slice and map give real arrays, concat spreads it); each read of
    // an item gives a fresh object; a write into one is lost. A signal's argument is a copy of
    // its own, made so here.
    function foreign(value) {
        if (value === null || value === undefined || typeof value !== "object") {
            return value
        }
        var kept = copy(value)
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
            Object.defineProperty(out, "toJSON", { enumerable: false, value: function() { return root.copy(root.reach(source, path)) } })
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
            return value !== null && typeof value === "object" ? root.view(source, where) : value
        } })
    }
    function reach(source, path) {
        var value = source()
        for (var i = 0; i < path.length; ++i) {
            if (value === null || value === undefined || !(path[i] in Object(value))) {
                return undefined
            }
            value = value[path[i]]
        }
        return value
    }
}
