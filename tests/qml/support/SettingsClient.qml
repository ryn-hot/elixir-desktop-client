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

    // ---- the Live TV block, whose state the page loads for it ----
    property var liveEgressStatus: ({})
    property bool liveEgressLoading: false
    function fetchLiveEgressStatus() { note("fetchLiveEgressStatus", []) }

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
