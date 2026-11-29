import QtQuick

// A stand-in for controlPlaneClient (the online account) in the tests of the Welcome page,
// written from src/backend/ControlPlaneClient.cpp and .h and src/main.cpp. Its address comes
// from sessionManager.registryUrl and its token goes back to sessionManager.controlPlaneToken
// (give the session `online: controlPlaneClient`; give this one `session: sessionManager`).
//
// What it imitates, by the C++ function each part follows:
//   - login and signup (no number, no queue, no time limit, no renewal): a second call while
//     one is out sends a second request. With no address, loginFailed("Base URL is not set.")
//     and requestFailed inside the call (sendRequest).
//   - A failure (a status that is not 2xx, or nothing answered): the text is the RAW BODY of the
//     answer when it has one (the server's JSON as text, such as
//     {"code":"unauthorized","message":"invalid credentials"}), else Qt's words; loginFailed with
//     it, then requestFailed. A 401 to these sign-in routes forgets nothing and tells no
//     authExpired.
//   - A 2xx that is not JSON, or is a bare JSON value such as "ok" (QJsonDocument takes only an
//     object or an array): "Invalid JSON: illegal value" on loginFailed then requestFailed.
//     JSON that is not an object: loginFailed("Unexpected login response.") or "Unexpected
//     signup response." only.
//   - An object: its access_token, when there is one, becomes authToken (told only when it
//     differs; it goes to sessionManager.controlPlaneToken and on to serverDiscovery), then
//     access_expires_at, then loginSucceeded, also when the answer had no token.
//   - baseUrl tidied (http:// put in front, slashes at the end dropped), told only when it
//     differs; set by the session, a page's write to it fails here.
//
// For the tests:
//   answerOnline(reply, which)  the oldest request out, or the one whose number `which` names
//     reply: {}                                   the good answer (a token)
//            { status: 401, code: "unauthorized", message: "invalid credentials" }  its JSON body
//            { status: 409, code: "conflict", message: "email already registered" }
//            { status: 0, error: "Connection refused" }  nothing answered
//            { status: 502, body: "<html>Bad gateway</html>" }  any raw body
//            { status: 200, body: "not json" } / { status: 200, json: [1] }
//   onlineWorks(which) / onlineRefused(status, code, message, which) / onlineNoAnswer(error, which)
//   outstanding()                numbers of the requests out (the stand-in's own numbers)
//   requestOf(number)            { id, kind ("login" or "signup"), path, email, state }
//   calls / called(name)         every call made, in order; a password is { given, length }
//   journal                      when a test gives one array to all four, every call goes there too
//
// Where it still differs from the real one, and so proves nothing:
//   - The real body text is the server's bytes as sent; here it is JSON.stringify of
//     { code, message } in that order.
QtObject {
    id: root

    property var session: null
    property var journal: null

    readonly property string baseUrl: priv.baseUrl
    property string authToken: ""
    property string accessTokenExpiresAt: ""
    signal loginSucceeded()
    signal loginFailed(string error)
    signal authExpired(string message)
    signal requestFailed(string endpoint, string error)

    property var calls: []

    property QtObject priv: QtObject {
        property string baseUrl: ""
        property var requests: []
        property double last: 0
        property int tokens: 0
    }

    onAuthTokenChanged: if (session) session.controlPlaneToken = authToken
    onAccessTokenExpiresAtChanged: if (session) session.controlPlaneExpiresAt = accessTokenExpiresAt

    function setBaseUrl(value) {
        var text = String(value === undefined || value === null ? "" : value).trim()
        if (text !== "" && text.indexOf("http://") !== 0 && text.indexOf("https://") !== 0) {
            text = "http://" + text
        }
        priv.baseUrl = text.replace(/\/+$/, "")
    }
    function login(email, password) {
        note("login", [email, secret(password)])
        send("login", "/api/v1/auth/login", email)
    }
    function signup(email, password) {
        note("signup", [email, secret(password)])
        send("signup", "/api/v1/auth/signup", email)
    }
    function send(kind, path, email) {
        if (priv.baseUrl.trim() === "") {
            loginFailed("Base URL is not set.")
            requestFailed(path, "Base URL is not set.")
            return
        }
        priv.last += 1
        priv.requests = priv.requests.concat([{ id: priv.last, kind: kind, path: path, email: String(email).trim(), state: "out" }])
    }

    function answerOnline(reply, which) {
        var request = null
        for (var i = 0; i < priv.requests.length && request === null; ++i) {
            var one = priv.requests[i]
            if (one.state === "out" && (which === undefined || which === null || one.id === which)) {
                request = one
            }
        }
        if (request === null) {
            return false
        }
        request.state = "done"
        var r = reply || ({})
        var status = r.status === undefined ? 200 : Number(r.status)
        if (status < 200 || status >= 300) {
            var body = r.body !== undefined ? String(r.body)
                : r.code !== undefined || r.message !== undefined ? JSON.stringify({ code: r.code || "", message: r.message || "" })
                : ""
            var text = body !== "" ? body : String(r.error || "Connection refused")
            if (status === 401 && request.path.indexOf("/api/v1/auth/") !== 0) {
                authToken = ""
                accessTokenExpiresAt = ""
                authExpired(text)
            }
            loginFailed(text)
            requestFailed(request.path, text)
            return true
        }
        var words = request.kind === "login" ? "Unexpected login response." : "Unexpected signup response."
        if (r.body !== undefined) {
            loginFailed("Invalid JSON: illegal value")
            requestFailed(request.path, "Invalid JSON: illegal value")
            return true
        }
        var doc = r.json
        if (doc !== undefined && (doc === null || typeof doc !== "object")) {
            // QJsonDocument parses only an object or an array: a bare value is invalid JSON.
            loginFailed("Invalid JSON: illegal value")
            requestFailed(request.path, "Invalid JSON: illegal value")
            return true
        }
        if (doc === undefined) {
            priv.tokens += 1
            doc = { access_token: "online-access-" + priv.tokens,
                    access_expires_at: new Date(Date.now() + 86400000).toISOString() }
        }
        if (doc === null || typeof doc !== "object" || doc instanceof Array) {
            loginFailed(words)
            return true
        }
        if (String(doc.access_token || "") !== "") {
            authToken = String(doc.access_token)
        }
        if (String(doc.access_expires_at || "") !== "") {
            accessTokenExpiresAt = String(doc.access_expires_at)
        }
        loginSucceeded()
        return true
    }
    function onlineWorks(which) { return answerOnline({}, which) }
    function onlineRefused(status, code, message, which) { return answerOnline({ status: status, code: code, message: message }, which) }
    function onlineNoAnswer(error, which) { return answerOnline({ status: 0, error: error || "Connection refused" }, which) }
    function outstanding() {
        return priv.requests.filter(function(one) { return one.state === "out" }).map(function(one) { return one.id })
    }
    function requestOf(number) {
        for (var i = 0; i < priv.requests.length; ++i) {
            if (priv.requests[i].id === number) {
                var one = priv.requests[i]
                return { id: one.id, kind: one.kind, path: one.path, email: one.email, state: one.state }
            }
        }
        return null
    }
    function note(name, args) {
        calls = calls.concat([{ name: name, args: args }])
        if (journal) {
            journal.push({ who: "controlPlaneClient", name: name, args: args })
        }
    }
    function called(name) { return calls.filter(function(one) { return one.name === name }).length }
    function secret(text) { return { given: text !== undefined && text !== null && String(text) !== "", length: String(text === undefined || text === null ? "" : text).length } }
}
