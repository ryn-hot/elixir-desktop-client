import QtQuick

// A stand-in for apiClient in the tests of the rebuilt Settings screen: everything any of the
// screen's stores reads, listens to or calls. Every call only notes itself (see TicketClient);
// the test gives the server's answer.
//
// To give an answer the way the real client does, put the new values in with `says()` and then
// answer the ticket:
//     apiClient.says({ networkProtectionStatus: { state: "protected" } })
//     apiClient.answer()
// `says()` matters because the real client tells of several values through one shared signal
// (everything about download protection and the download routes through
// networkProtectionChanged, the graphics card through playbackHardwareChanged, the add-ons
// through extensionsCatalogChanged), and the stores listen to those. Setting a property by hand
// does not send them.
//
// A test adds what only it needs when it declares the client:
//     Support.SettingsClient { id: apiClient; property int refusals: 0 }
TicketClient {
    id: root
    property string activeProfileId: "profile-1"
    onActiveProfileIdChanged: sessionStateChanged()      // as the real client: another profile is a change of session
    signal requestFailedDetailed(string endpoint, var error)
    // As the real client: with a sign-in, log-out is a request to the server; with the sign-in
    // already forgotten it sends nothing and drops every request that is under way, a renewal
    // of the sign-in among them.
    // Signing out the new way: the sign-in is forgotten at once and everything under way is
    // dropped, as the real client does, and the server is told in the background. A test says
    // how that went with serverToldOfSignOut(true, "") or (false, "why").
    signal serverToldOfSignOut(bool told, string problem)
    function signOutTellingServer(timeoutMs) {
        if (authToken === "") {
            logout()
            return
        }
        note("signOutTellingServer", [timeoutMs])
        dropped += 1
        refreshInFlight = false
        authToken = ""
    }
    property int dropped: 0
    function logout() {
        if (authToken !== "") {
            note("logout", [])
            return
        }
        dropped += 1
        refreshInFlight = false
    }

    // ---- Elixir's own download apps: how hard they work, and how each is doing ----
    // Written from the real client's two calls. Each is one request of the speed profile. A
    // speed of nothing but spaces is refused before anything is sent, with the client's own
    // words, and its ticket ends failed. The seven values are told by ONE
    // extensionsDownloaderSettingsChanged, and only when one of them differs. No read follows a
    // change. Unlike the real client, the two lists are handed out as plain arrays: they pass
    // Array.isArray, two reads give the same array, and a write to an item is kept. On this client
    // the download apps' store runs only under the Settings page's rows, which read the store's
    // own values; the store reads the lists by length and index and copies each item, so nothing
    // here depends on the difference. Its reading of the lists is held by the download apps' own
    // tests, on a client that hands them out as the real one does.
    //     apiClient.answerDownloaders(apiClient.sampleDownloaders())   // the newest read or change
    // As with the real client, the values are told in the answer's own turn and the ticket ends a
    // turn later.
    property string extensionsDownloaderProfile: ""
    property string extensionsDownloaderDefaultProfile: ""
    property string extensionsDownloaderProfileSource: ""
    property string extensionsDownloaderProfileUpdatedAt: ""
    property int extensionsDownloaderPendingUpdateCount: 0
    property var extensionsDownloaderProfileOptions: []
    property var extensionsDownloaderTelemetry: []
    signal extensionsDownloaderSettingsChanged()
    readonly property string downloaderProfilePath: "/api/v1/extensions/downloaders/profile"
    function fetchDownloaderProfile() { note("fetchDownloaderProfile", []) }
    function updateDownloaderProfile(profile) {
        var chosen = String(profile === undefined || profile === null ? "" : profile).trim().toLowerCase()
        note("updateDownloaderProfile", [chosen])
        if (chosen === "") {
            var ticket = openTicket
            requestFailed(downloaderProfilePath, "Downloader profile is required.")
            if (ticket !== 0) {
                Qt.callLater(function() { root.answer("Downloader profile is required.", ticket, root.downloaderProfilePath) })
            }
        }
    }
    // Answers the newest download apps' read or change still waiting, or the ticket named, with
    // the server's camelCase body. Returns the ticket, 0 when none was waiting.
    function answerDownloaders(body, ticket) {
        var which = ticket !== undefined && ticket !== null ? ticket : 0
        for (var i = calls.length - 1; which === 0 && i >= 0; --i) {
            if ((calls[i].name === "fetchDownloaderProfile" || calls[i].name === "updateDownloaderProfile")
                    && waiting.indexOf(calls[i].ticket) >= 0) {
                which = calls[i].ticket
            }
        }
        if (which === 0 || waiting.indexOf(which) < 0) {
            return 0
        }
        var given = JSON.parse(JSON.stringify(body || ({})))
        var values = {
            extensionsDownloaderProfile: String(given.profile || ""),
            extensionsDownloaderDefaultProfile: String(given.defaultProfile || ""),
            extensionsDownloaderProfileSource: String(given.source || ""),
            extensionsDownloaderProfileUpdatedAt: String(given.updatedAt || ""),
            extensionsDownloaderPendingUpdateCount: Number(given.pendingUpdateCount) || 0,
            extensionsDownloaderProfileOptions: (given.profiles instanceof Array) ? given.profiles : [],
            extensionsDownloaderTelemetry: (given.downloaders instanceof Array) ? given.downloaders : []
        }
        var changed = false
        for (var name in values) {
            if (JSON.stringify(root[name]) !== JSON.stringify(values[name])) {
                root[name] = values[name]
                changed = true
            }
        }
        if (changed) {
            extensionsDownloaderSettingsChanged()
        }
        Qt.callLater(function() { root.answer(undefined, which) })
        return which
    }
    // The sample server's answer, trimmed: two speeds, two download apps.
    function sampleDownloaders() {
        function app(id, name, change) {
            var one = { name: name, extensionId: "elixir.modules." + name.toLowerCase(), instanceId: id, instanceName: "default",
                        healthState: "healthy", syncState: "up_to_date", downloadRateBps: null, activeItems: null,
                        telemetryError: null }
            for (var key in change) {
                one[key] = change[key]
            }
            return one
        }
        return {
            profile: "balanced", defaultProfile: "balanced", source: "config", updatedAt: null, pendingUpdateCount: 1,
            profiles: [
                { id: "balanced", label: "Balanced",
                  description: "Current default tuning. Strong throughput without pushing CPU, disk, or network limits as hard." },
                { id: "aggressive", label: "Aggressive",
                  description: "Higher concurrency and cache sizes for faster downloading on stronger hardware and networks." }],
            downloaders: [
                app("85c34e30", "NZBGet", { healthState: "unhealthy", syncState: "pending_bootstrap" }),
                app("25dc0b1c", "qBittorrent", { downloadRateBps: 15800000, activeItems: 3 })]
        }
    }

    // ---- playback and the library ----
    property var playbackInteractionPreferences: ({})
    function fetchPlaybackInteractionPreferences() { note("fetchPlaybackInteractionPreferences", []) }
    function updatePlaybackInteractionPreferences(change) { note("updatePlaybackInteractionPreferences", [change]) }
    function runScan(forceMetadata) { note("runScan", [forceMetadata]) }
    signal scanCompleted()

    // ---- download protection, adding a VPN, where each download goes ----
    property var networkProtectionStatus: ({})
    property var networkProtectionProfiles: ({})
    property var networkProtectionWarpDiagnostics: ({})
    property var networkProtectionListenPortSyncPlan: ({})
    property var networkProtectionSwitchResult: ({})
    property var networkProtectionProviderPresets: ({})
    property var networkProtectionImportResult: ({})
    property var downloadBrokerRoutes: ({})
    signal networkProtectionChanged()
    function fetchNetworkProtectionStatus() { note("fetchNetworkProtectionStatus", []) }
    function fetchNetworkProtectionProfiles() { note("fetchNetworkProtectionProfiles", []) }
    function fetchNetworkProtectionWarpDiagnostics() { note("fetchNetworkProtectionWarpDiagnostics", []) }
    function fetchNetworkProtectionListenPortSyncPlan() { note("fetchNetworkProtectionListenPortSyncPlan", []) }
    function fetchNetworkProtectionProviderPresets() { note("fetchNetworkProtectionProviderPresets", []) }
    function fetchDownloadBrokerRoutes() { note("fetchDownloadBrokerRoutes", []) }
    function applyFirstRunDownloadSetup(choice) { note("applyFirstRunDownloadSetup", [choice]) }
    function switchNetworkProtectionProfile(id, apply) { note("switchNetworkProtectionProfile", [id, apply]) }
    function resetCloudflareWarpProfile(recreate) { note("resetCloudflareWarpProfile", [recreate]) }
    function applyNetworkProtectionListenPortSync() { note("applyNetworkProtectionListenPortSync", []) }
    function importWireGuardProfileWithOptions(name, config, provider, port, protocol, source) {
        note("importWireGuardProfileWithOptions", [name, config, provider, port, protocol, source])
    }
    function importOpenVpnProfileWithOptions(name, config, username, password, provider, port, protocol, source) {
        note("importOpenVpnProfileWithOptions", [name, config, username, password, provider, port, protocol, source])
    }
    // Correcting a saved VPN in place: the same as the two above, with the id of the VPN to replace.
    function replaceWireGuardProfile(profileId, name, config, provider, port, protocol, source) {
        note("replaceWireGuardProfile", [profileId, name, config, provider, port, protocol, source])
    }
    function replaceOpenVpnProfile(profileId, name, config, username, password, provider, port, protocol, source) {
        note("replaceOpenVpnProfile", [profileId, name, config, username, password, provider, port, protocol, source])
    }
    function updateDownloadBrokerRouteKeeping(logicalId, bindingKind, ownerId, keep) {
        note("updateDownloadBrokerRouteKeeping", [logicalId, bindingKind, ownerId, keep])
    }

    // ---- where titles come from, the language of downloads, the sources, the add-ons ----
    property var mediaManagerPreferences: ({})
    property var extensionsInstalled: []
    property string extensionsLastRefreshedAt: ""
    property string extensionsLastRefreshSuccessAt: ""
    property string extensionsLastRefreshError: ""
    signal extensionsCatalogChanged()
    function fetchManagerPreferences() { note("fetchManagerPreferences", []) }
    function updateManagerPreferences(movie, series, anime, movieSource, seriesSource, animeSource, language) {
        note("updateManagerPreferences", [movie, series, anime, movieSource, seriesSource, animeSource, language])
    }
    function updateStreamHttpEgressPolicy(policy) { note("updateStreamHttpEgressPolicy", [policy]) }
    function fetchExtensionsCatalog() { note("fetchExtensionsCatalog", []) }
    function refreshExtensionsCatalog() { note("refreshExtensionsCatalog", []) }
    function setExtensionInstanceEnabled(instanceId, enabled) { note("setExtensionInstanceEnabled", [instanceId, enabled]) }

    // ---- what the server's hardware can do ----
    property var playbackHardwareReadiness: ({})
    property var playbackHardwareWarnings: []
    property var animeInferenceSettings: ({})
    signal playbackHardwareChanged()
    function refreshPlaybackHardwareStatus(diagnostics) { note("refreshPlaybackHardwareStatus", [diagnostics]) }
    function fetchAnimeInferenceSettings() { note("fetchAnimeInferenceSettings", []) }
    function setAnimeInferenceSlowHardwareEnabled(enabled) { note("setAnimeInferenceSlowHardwareEnabled", [enabled]) }

    // ---- the state of Live TV's protection, which the keeper of Live TV set-up reads ----
    // Played as the real client plays it (fetchLiveEgressStatus, setLiveEgressLoading,
    // updateLiveEgressStatus, emitRequestError), as unkind as it:
    //   - fetchLiveEgressStatus() raises liveEgressLoading (told only when it was down) and
    //     sends one request, outside any ticket. There is no number to tell two reads apart.
    //   - a good answer lowers liveEgressLoading FIRST (told), then keeps the status and tells
    //     liveEgressChanged ONLY when the value differs from what was held: the same answer
    //     again says nothing more than the busy mark falling.
    //   - an answer of the wrong shape lowers the busy mark, then tells requestFailed alone,
    //     with "Live egress status response was invalid.", and keeps what was held.
    //   - a refusal lowers the busy mark first, then tells requestFailedDetailed with the
    //     server's code, then requestFailed with its sentence; the status held is KEPT.
    // The test's helpers, each answering a read that is out (or one the client made by itself
    // after a change) and returning whether there was one to answer:
    //     apiClient.egressAnswer(apiClient.egressStatus("off", "require_protected"))
    //     apiClient.egressFail()               by default 404 LIVE_PROVIDER_NOT_FOUND: Live switched off
    //     apiClient.egressInvalid()
    // Where it still differs from the real client: the status is handed out as a plain object
    // (its lists pass Array.isArray, two reads give the same object, a write to it is kept), and
    // a value written into liveEgressStatus by hand tells nothing.
    property var liveEgressStatus: ({})
    property bool liveEgressLoading: false
    signal liveEgressChanged()
    readonly property string egressPath: "/api/v1/live/admin/egress"
    property int egressReadsOut: 0
    function fetchLiveEgressStatus() {
        note("fetchLiveEgressStatus", [])
        egressReadsOut += 1
        liveEgressLoading = true
    }
    function egressEnds() {
        if (egressReadsOut > 0) {
            egressReadsOut -= 1
        }
        liveEgressLoading = false
    }
    function egressAnswer(status) {
        var had = egressReadsOut > 0
        egressEnds()
        if (!egressShapeOk(status)) {
            requestFailed(egressPath, "Live egress status response was invalid.")
            return had
        }
        var value = JSON.parse(JSON.stringify(status))
        if (!sameValue(value, liveEgressStatus)) {
            liveEgressStatus = value
            liveEgressChanged()
        }
        return had
    }
    function egressInvalid() {
        var had = egressReadsOut > 0
        egressEnds()
        requestFailed(egressPath, "Live egress status response was invalid.")
        return had
    }
    function egressFail(words, detail) {
        var had = egressReadsOut > 0
        var message = words === undefined || words === null || String(words).trim() === "" ? "The Live resource was not found." : String(words)
        var error = { endpoint: egressPath, message: message, status: 404, code: "LIVE_PROVIDER_NOT_FOUND", retryable: false }
        for (var key in (detail || ({}))) {
            error[key] = detail[key]
        }
        egressEnds()
        requestFailedDetailed(egressPath, error)
        requestFailed(egressPath, message)
        return had
    }
    function egressShapeOk(status) {
        if (status === null || status === undefined || typeof status !== "object" || status instanceof Array) {
            return false
        }
        return Object.keys(status).sort().join(",") === "activeBindings,assignments,availableCapacity,defaultPolicy,enabled,profiles,ready"
            && typeof status.enabled === "boolean" && typeof status.ready === "boolean"
            && typeof status.activeBindings === "number" && typeof status.availableCapacity === "number"
            && status.defaultPolicy !== null && typeof status.defaultPolicy === "object"
            && (status.profiles instanceof Array) && (status.assignments instanceof Array)
    }
    // Equal as the client's maps are equal: the same keys and values, in any order.
    function sameValue(a, b) {
        if (a === b) {
            return true
        }
        if (a === null || b === null || a === undefined || b === undefined || typeof a !== "object" || typeof b !== "object") {
            return false
        }
        if ((a instanceof Array) !== (b instanceof Array)) {
            return false
        }
        var keysA = Object.keys(a).sort()
        var keysB = Object.keys(b).sort()
        if (keysA.join(",") !== keysB.join(",")) {
            return false
        }
        for (var i = 0; i < keysA.length; ++i) {
            if (!sameValue(a[keysA[i]], b[keysA[i]])) {
                return false
            }
        }
        return true
    }
    // A status in the server's shape: the server's own default `mode`, and a rule saved for
    // everyone when `saved` is given.
    function egressStatus(mode, saved) {
        var own = mode === undefined || mode === null ? "off" : String(mode)
        var rows = []
        if (saved !== undefined && saved !== null) {
            rows.push({ id: "e1f2a3b4-c5d6-4e7f-8091-a2b3c4d5e6f7", scopeType: "server_default", scopeKey: "server", mode: String(saved),
                        policyId: saved === "off" ? null : "warp", allowFallback: false, revision: 1 })
        }
        return { enabled: true, ready: true, activeBindings: 0, availableCapacity: 4,
                 defaultPolicy: { mode: own, policyId: own === "off" ? null : "warp", allowFallback: false },
                 profiles: [{ id: "warp", name: "Cloudflare WARP", kind: "warp", selectableByProfiles: true }],
                 assignments: rows }
    }

    // ---- videos playing now ----
    property var playbackAdminDiagnostics: ({})
    property bool playbackAdminDiagnosticsLoading: false
    function fetchPlaybackAdminDiagnostics() { note("fetchPlaybackAdminDiagnostics", []) }
    function stopPlaybackAdminSession(id) { note("stopPlaybackAdminSession", [id]) }
    // The stop that never signs the person out: when the server no longer knows the video it
    // says so with this signal, asks for the list again and ends the ticket as a success.
    signal playbackSessionAlreadyEnded(string sessionId)
    function stopPlaybackSessionIfStillThere(id) { note("stopPlaybackSessionIfStillThere", [id]) }

    // What the page itself asks for when it opens, for the lines in its list of groups: how
    // downloads are protected and which sources work. A test of one group answers these with
    // this and takes them out of the note, so that it counts only the group's own requests.
    // Call it right after the page is made, before the group's own requests are answered.
    function settleFacts() {
        var names = ["fetchNetworkProtectionStatus", "fetchManagerPreferences"]
        for (var i = 0; i < names.length; ++i) {
            for (var c = 0; c < calls.length; ++c) {
                if (calls[c].name === names[i] && waiting.indexOf(calls[c].ticket) >= 0) {
                    answer(undefined, calls[c].ticket)
                    break                               // the first of each is the page's own
                }
            }
        }
        var left = []
        var taken = ({})
        for (var k = 0; k < calls.length; ++k) {
            if (names.indexOf(calls[k].name) >= 0 && taken[calls[k].name] !== true) {
                taken[calls[k].name] = true
                continue
            }
            left.push(calls[k])
        }
        calls = left
    }

    // The values the real client announces through a signal they share.
    readonly property var sharedSignals: ({
        "networkProtectionStatus": "networkProtectionChanged", "networkProtectionProfiles": "networkProtectionChanged",
        "networkProtectionWarpDiagnostics": "networkProtectionChanged", "networkProtectionListenPortSyncPlan": "networkProtectionChanged",
        "networkProtectionSwitchResult": "networkProtectionChanged", "networkProtectionProviderPresets": "networkProtectionChanged",
        "networkProtectionImportResult": "networkProtectionChanged", "downloadBrokerRoutes": "networkProtectionChanged",
        "playbackHardwareReadiness": "playbackHardwareChanged", "playbackHardwareWarnings": "playbackHardwareChanged",
        "extensionsInstalled": "extensionsCatalogChanged"
    })
    // Takes new values from "the server" and sends the signals the real client would.
    function says(values) {
        var send = ({})
        for (var name in values) {
            root[name] = values[name]
            if (sharedSignals[name] !== undefined) {
                send[sharedSignals[name]] = true
            }
        }
        for (var signalName in send) {
            root[signalName]()
        }
    }
}
