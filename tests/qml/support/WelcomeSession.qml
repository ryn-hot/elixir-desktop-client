import QtQuick

// A stand-in for sessionManager in the tests of the Welcome page, written from
// src/backend/SessionManager.cpp and the wiring in src/main.cpp. Give it the other three:
//     Support.WelcomeSession { id: sessionManager; client: apiClient; online: controlPlaneClient; discovery: serverDiscovery }
// and call setUp({...}) once all four exist (it plays main.cpp's start: the kept values, then
// apiClient, controlPlaneClient and serverDiscovery are given theirs).
//
// What it imitates, by the C++ function each part follows:
//   - baseUrl (setBaseUrl, setBaseUrlInternal, normalizeServerUrl). A write is tidied: spaces
//     trimmed, "http://" put in front when the text does not start with "http://" or "https://"
//     (case counts, as in the C++), scheme and host lower-cased, a short IPv4 host written out
//     ("1" reads "0.0.0.1"), the path, query, user and fragment dropped, the port kept; text that
//     is no address reads "". Only when the tidied text differs from the one in use, in this
//     order: the sign-in in use ends under the OLD address (authToken "", expiry, session
//     fields: clearRuntimeSession), the kept sign-in in memory goes ("" to apiClient, the
//     keychain keeps it), the address is saved, baseUrlChanged is told (apiClient hears it
//     first and cancels everything under way: see WelcomeClient), the new address's stored
//     sign-in is wiped, and only then that server's kept sign-in is loaded
//     (loadRefreshTokenForCurrentServer): so a listener of baseUrlChanged still reads
//     hasRefreshToken false, and the line after the write reads the new server's.
//   - hasRefreshToken (READ, notified by refreshTokenChanged): the kept sign-in of the address
//     in use. setRefreshToken writes or removes the keychain's item for the address in use.
//   - the keychain (CredentialStore): one kept sign-in per tidied address, kept across address
//     changes; removed only by setRefreshToken("") (a refused renewal, clearAuth).
//   - authToken, accessTokenExpiresAt: what apiClient holds (main.cpp, both ways).
//   - email, networkType, registryUrl, selectedServerId, controlPlaneEmail, controlPlaneToken,
//     controlPlaneExpiresAt: saved at once, told only when they differ (their setters).
//     networkType goes to apiClient and serverDiscovery; registryUrl to controlPlaneClient and
//     serverDiscovery (registryUrl does NOT follow baseUrl); controlPlaneToken to
//     controlPlaneClient and serverDiscovery; controlPlaneClient's token comes back here.
//   - clearAuth(): the kept sign-in of this address removed, then the sign-in in use ends.
//     Nothing is sent. clearControlPlaneAuth(): the online account's token and expiry go.
//
// For the tests:
//   setUp({ baseUrl, email, registryUrl, networkType, selectedServerId, kept: [addresses],
//           signedIn, controlPlaneEmail, controlPlaneToken })   the start, as main.cpp plays it
//   keepSignIn(address) / forgetSignIn(address) / keeps(address)  the keychain, by address
//   calls                 [{ name, args }] every call made to it, in order
//   saved                 [{ key, value }] every value it saved, in order
//   called(name)          how many times a call was made
//   journal               when a test gives one array to all four, every call goes there too
//
// Where it still differs from the real one, and so proves nothing:
//   - Each property tells of its change through its own "...Changed" signal here; the real
//     one tells the session fields through sessionStateChanged too. hasRefreshToken has a
//     hasRefreshTokenChanged here that the real one does not have: listen to
//     refreshTokenChanged.
//   - QUrl's tidying is copied for the cases a person types (see tidyServer); its handling of
//     hex and octal IPv4 numbers and of names in other scripts is not.
//   - A write of baseUrl made while a listener of baseUrlChanged is still running is taken
//     only after that listener returns.
//   - The stored (not kept) sign-in of a server is not modelled: the real one is wiped at each
//     change of address anyway.
QtObject {
    id: root

    property var client: null
    property var online: null
    property var discovery: null
    property var journal: null

    property string baseUrl: "http://127.0.0.1:44301"
    property string authToken: ""
    property string accessTokenExpiresAt: ""
    readonly property bool hasRefreshToken: priv.refreshToken !== ""
    readonly property bool secureCredentialStorage: true
    property string email: ""
    property string networkType: "auto"
    property string registryUrl: "http://127.0.0.1:44301"
    property string selectedServerId: ""
    property string controlPlaneEmail: ""
    property string controlPlaneToken: ""
    property string controlPlaneExpiresAt: ""
    signal refreshTokenChanged()
    signal credentialStorageError(string message)

    property var calls: []
    property var saved: []

    property QtObject priv: QtObject {
        property bool quiet: false
        property bool changing: false
        property string refreshToken: ""
        property var kept: ({})
        property int lastKept: 0
    }

    // ---- the address: setBaseUrlInternal, in the C++'s order ----
    Behavior on baseUrl {
        id: addressWrite
        enabled: !root.priv.quiet
        SequentialAnimation {
            ScriptAction { script: root.beforeAddress(addressWrite.targetValue) }
            PropertyAction { target: root; property: "baseUrl"; value: root.tidyServer(addressWrite.targetValue) }
            ScriptAction { script: root.afterAddress() }
        }
    }
    function beforeAddress(raw) {
        var next = tidyServer(raw)
        priv.changing = next !== baseUrl
        if (!priv.changing) {
            return
        }
        clearRuntimeSession()
        setRefreshTokenInMemory("")
        save("baseUrl", next)
    }
    function afterAddress() {
        if (!priv.changing) {
            return
        }
        priv.changing = false
        clearRuntimeSession()
        loadKeptSignIn()
    }
    // apiClient's setBaseUrl is the first to hear of the change (main.cpp connects it first).
    onBaseUrlChanged: if (client) client.takeBaseUrl(baseUrl)

    // normalizeServerUrl, as QUrl does it for what a person types.
    function tidyServer(value) {
        var text = String(value === undefined || value === null ? "" : value).trim()
        if (text === "") {
            return ""
        }
        if (text.indexOf("http://") !== 0 && text.indexOf("https://") !== 0) {
            text = "http://" + text
        }
        var parts = /^([A-Za-z][A-Za-z0-9+.\-]*):\/\/([^\/?#]*)/.exec(text)
        if (parts === null) {
            return ""
        }
        var scheme = parts[1].toLowerCase()
        if (scheme !== "http" && scheme !== "https") {
            return ""
        }
        var authority = parts[2]
        var at = authority.lastIndexOf("@")
        if (at >= 0) {
            authority = authority.slice(at + 1)
        }
        var host = authority
        var port = ""
        var hostPort = /^(\[[0-9A-Fa-f:.]+\]|[^:\[\]]*)(?::(.*))?$/.exec(authority)
        if (hostPort === null) {
            return ""
        }
        host = hostPort[1]
        if (hostPort[2] !== undefined) {
            port = hostPort[2]
            if (!/^\d*$/.test(port) || (port !== "" && Number(port) > 65535)) {
                return ""
            }
            if (port !== "") {
                port = String(Number(port))
            }
        }
        if (host === "" || (host.charAt(0) !== "[" && !/^[A-Za-z0-9.\-_~%]+$/.test(host))) {
            return ""
        }
        host = ipv4(host.toLowerCase())
        return scheme + "://" + host + (port !== "" ? ":" + port : "")
    }
    // QUrl writes a short IPv4 number out in full: "1" is 0.0.0.1, "192.168" is 192.0.0.168.
    function ipv4(host) {
        if (!/^\d+(\.\d+){0,3}$/.test(host)) {
            return host
        }
        var numbers = host.split(".").map(Number)
        var bytes = []
        for (var i = 0; i < numbers.length - 1; ++i) {
            if (numbers[i] > 255) {
                return host
            }
            bytes.push(numbers[i])
        }
        var rest = numbers[numbers.length - 1]
        var left = 4 - bytes.length
        if (rest >= Math.pow(256, left)) {
            return host
        }
        var tail = []
        for (var j = 0; j < left; ++j) {
            tail.unshift(rest % 256)
            rest = Math.floor(rest / 256)
        }
        return bytes.concat(tail).join(".")
    }

    // ---- the sign-in (clearRuntimeSession, setRefreshToken, loadRefreshTokenForCurrentServer) ----
    function clearRuntimeSession() {
        authToken = ""
        accessTokenExpiresAt = ""
        if (client) {
            client.takeSessionCleared()
        }
    }
    function setRefreshTokenInMemory(value) {
        if (priv.refreshToken === value) {
            return
        }
        priv.refreshToken = value
        if (client) {
            client.setRefreshToken(value)
        }
        refreshTokenChanged()
    }
    // What apiClient hands over (main.cpp): kept in memory and in the keychain for this address.
    function setRefreshToken(value) {
        if (priv.refreshToken === value) {
            return
        }
        setRefreshTokenInMemory(value)
        if (baseUrl === "") {
            if (value !== "") {
                credentialStorageError("Cannot persist a refresh token without secure server storage.")
            }
            return
        }
        var all = copyOf(priv.kept)
        if (value === "") {
            delete all[baseUrl]
        } else {
            all[baseUrl] = value
        }
        priv.kept = all
    }
    function loadKeptSignIn() {
        var kept = baseUrl !== "" && priv.kept[baseUrl] !== undefined ? priv.kept[baseUrl] : ""
        setRefreshTokenInMemory(kept)
    }
    function takeAuthToken(value) { authToken = value }
    function takeAccessTokenExpiresAt(value) { accessTokenExpiresAt = value }
    onAuthTokenChanged: {
        save("accessToken", authToken === "" ? "" : "given")
        if (client) client.setAuthToken(authToken)
    }
    onAccessTokenExpiresAtChanged: if (client) client.setAccessTokenExpiresAt(accessTokenExpiresAt)

    function clearAuth() {
        note("clearAuth", [])
        setRefreshToken("")
        clearRuntimeSession()
    }
    function clearControlPlaneAuth() {
        note("clearControlPlaneAuth", [])
        controlPlaneToken = ""
        controlPlaneExpiresAt = ""
    }

    // ---- the kept values and where main.cpp sends them ----
    onEmailChanged: save("email", email)
    onSelectedServerIdChanged: save("selectedServerId", selectedServerId)
    onControlPlaneEmailChanged: save("controlPlaneEmail", controlPlaneEmail)
    onNetworkTypeChanged: {
        save("networkType", networkType)
        if (client) client.networkType = networkType
        if (discovery) discovery.setPreferredNetworkType(networkType)
    }
    onRegistryUrlChanged: {
        save("registryUrl", registryUrl)
        if (discovery) discovery.setRegistryBaseUrl(registryUrl)
        if (online) online.setBaseUrl(registryUrl)
    }
    onControlPlaneTokenChanged: {
        save("controlPlaneToken", controlPlaneToken === "" ? "" : "given")
        if (online) online.authToken = controlPlaneToken
        if (discovery) discovery.setAuthToken(controlPlaneToken)
    }
    onControlPlaneExpiresAtChanged: {
        save("controlPlaneExpiresAt", controlPlaneExpiresAt)
        if (online) online.accessTokenExpiresAt = controlPlaneExpiresAt
    }

    // ---- for the tests ----
    function keepSignIn(address) {
        var key = tidyServer(address)
        priv.lastKept += 1
        var all = copyOf(priv.kept)
        all[key] = "kept-refresh-" + priv.lastKept
        priv.kept = all
        if (key === baseUrl) {
            setRefreshTokenInMemory(all[key])
        }
    }
    function forgetSignIn(address) {
        var key = tidyServer(address)
        var all = copyOf(priv.kept)
        delete all[key]
        priv.kept = all
    }
    function keeps(address) { return priv.kept[tidyServer(address)] !== undefined }
    // The start, in main.cpp's order: the values kept on this computer, then the three others
    // are given theirs. Nothing here is a write a person made, so nothing is recorded.
    function setUp(options) {
        var o = options || ({})
        priv.quiet = true
        baseUrl = tidyServer(o.baseUrl !== undefined ? o.baseUrl : "http://127.0.0.1:44301")
        priv.quiet = false
        email = o.email || ""
        networkType = o.networkType || "auto"
        registryUrl = o.registryUrl !== undefined ? o.registryUrl : baseUrl
        selectedServerId = o.selectedServerId || ""
        controlPlaneEmail = o.controlPlaneEmail || ""
        controlPlaneToken = o.controlPlaneToken || ""
        var kept = o.kept || []
        for (var i = 0; i < kept.length; ++i) {
            keepSignIn(kept[i])
        }
        loadKeptSignIn()
        if (client) {
            client.takeStart(baseUrl, priv.refreshToken, o.signedIn === true)
        }
        if (online) {
            online.setBaseUrl(registryUrl)
            online.authToken = controlPlaneToken
        }
        if (discovery) {
            discovery.setRegistryBaseUrl(registryUrl)
            discovery.setAuthToken(controlPlaneToken)
            discovery.setPreferredNetworkType(networkType)
        }
        calls = []
        saved = []
    }
    function note(name, args) {
        calls = calls.concat([{ name: name, args: args }])
        if (journal) {
            journal.push({ who: "sessionManager", name: name, args: args })
        }
    }
    function save(key, value) { saved = saved.concat([{ key: key, value: value }]) }
    function called(name) { return calls.filter(function(one) { return one.name === name }).length }
    function copyOf(map) {
        var out = ({})
        for (var key in map) {
            out[key] = map[key]
        }
        return out
    }
}
