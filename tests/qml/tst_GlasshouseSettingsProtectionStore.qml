import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The store behind "Downloads & privacy" and the VPN check-up, alone, on a stand-in client.
// What it asks for and when, the words it says for each state the server can report, what each
// action sends, and how each action reads the server's answer before it says "done".
TestCase {
    id: testCase
    name: "GlasshouseSettingsProtectionStore"
    when: windowShown

    Support.TicketClient {
        id: apiClient
        property var networkProtectionStatus: ({})
        property var networkProtectionProfiles: ({})
        property var networkProtectionWarpDiagnostics: ({})
        property var networkProtectionListenPortSyncPlan: ({})
        property var networkProtectionSwitchResult: ({})
        property var downloadBrokerRoutes: ({})
        signal networkProtectionChanged()
        function fetchNetworkProtectionStatus() { note("fetchNetworkProtectionStatus", []) }
        function fetchNetworkProtectionProfiles() { note("fetchNetworkProtectionProfiles", []) }
        function fetchNetworkProtectionWarpDiagnostics() { note("fetchNetworkProtectionWarpDiagnostics", []) }
        function fetchNetworkProtectionListenPortSyncPlan() { note("fetchNetworkProtectionListenPortSyncPlan", []) }
        function fetchDownloadBrokerRoutes() { note("fetchDownloadBrokerRoutes", []) }
        function applyFirstRunDownloadSetup(choice) { note("applyFirstRunDownloadSetup", [choice]) }
        function switchNetworkProtectionProfile(id, apply) { note("switchNetworkProtectionProfile", [id, apply]) }
        function resetCloudflareWarpProfile(recreate) { note("resetCloudflareWarpProfile", [recreate]) }
        function applyNetworkProtectionListenPortSync() { note("applyNetworkProtectionListenPortSync", []) }
        // What the server now has, as the real client would hold it, then the ticket's answer.
        function serverSays(change, ticket) {
            take(change)
            return answer(undefined, ticket)
        }
        function take(change) {
            var c = change || ({})
            if (c.status !== undefined) networkProtectionStatus = c.status
            if (c.profiles !== undefined) networkProtectionProfiles = { profiles: c.profiles }
            if (c.diagnostics !== undefined) networkProtectionWarpDiagnostics = c.diagnostics
            if (c.plan !== undefined) networkProtectionListenPortSyncPlan = c.plan
            if (c.switchResult !== undefined) networkProtectionSwitchResult = c.switchResult
            networkProtectionChanged()
        }
        // The action's own request worked, but a list the client fetched after it failed.
        function answerFollowUpFailure(message) {
            var which = waiting[0]
            waiting = waiting.filter(function(one) { return one !== which })
            requestFinished(which, false, {
                ticket: which, ok: false, requests: 2, failed: 1, cancelled: false, notSent: false,
                failures: [{ endpoint: "/api/v1/network/protection/warp/diagnostics", message: String(message), followUp: true }]
            })
            return which
        }
        // Signed out while the request was out.
        function answerCancelled() {
            var which = waiting[0]
            waiting = waiting.filter(function(one) { return one !== which })
            requestFinished(which, false, { ticket: which, ok: false, requests: 1, failed: 0, cancelled: true, notSent: false, failures: [] })
            return which
        }
    }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: storeComponent; Settings.ProtectionStore {} }
    // The store that adds a VPN, as far as this store looks at it.
    Component { id: partnerComponent; Item { property bool changing: false } }

    // ---- what the server says, in its own shapes (trimmed) ----
    function check(code, status) { return { code: code, status: status, severity: status === "pass" ? "info" : "warning", detail: "Server words about " + code + "." } }
    function profile(id, name, kind, status) {
        return { id: id, name: name, kind: kind, enabled: true, strict: kind !== "external_only" && kind !== "direct",
                 scope: "managed_downloaders", provider: null, gateway_runtime: "", status: status || "unknown" }
    }
    readonly property string wgId: "imported-wireguard-3502fc367d5d593bb063479d28684653"
    readonly property string ovpnId: "imported-openvpn-4351b6a5fecb5b8a9fbf961030442200"
    function statusOf(active, state, extra) {
        var out = {
            mode: active.kind, state: state, strict: active.strict, protected_apps: [],
            server_public_ip: null, downloader_public_ip: null, gateway: null,
            torrent_reachability: { state: "not_applicable", can_accept_inbound: false, listen_port: null, forwarded_port: null, detail: "No external downloader provider is registered for Elixir to observe." },
            managed_downloaders: { qbittorrent: true, nzbget: true, external_count: 0 },
            active_profile: active, checks: [check("managed_downloaders_detected", "pass")], blocker: null
        }
        return Object.assign(out, extra || ({}))
    }
    function warp(state, blocker) {
        return statusOf(profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp", state === "protected" ? "protected" : "blocked"),
                        state, {
            protected_apps: state === "protected" ? ["qbittorrent", "nzbget"] : [],
            torrent_reachability: { state: "no_forwarded_port", can_accept_inbound: false, listen_port: null, forwarded_port: null, detail: "Cloudflare WARP provides downloader egress privacy but does not provide a forwarded inbound torrent port." },
            checks: [check("managed_downloaders_detected", "pass"), check("warp_runtime_health", state === "protected" ? "pass" : "fail"),
                     check("kill_switch", "pass"), check("torrent_reachability_no_forwarded_port", "warn")],
            blocker: blocker || null
        })
    }
    function wireguard(state) {
        return statusOf(profile(wgId, "My own VPN file", "wireguard_config", state), state, {
            protected_apps: ["qbittorrent", "nzbget"],
            torrent_reachability: { state: "forwarded_port", can_accept_inbound: true, listen_port: 47213,
                forwarded_port: { port: 47213, protocol: "tcp", source: "provider_portal", expires_at: null },
                detail: "Provider evidence reports forwarded tcp port 47213 for torrent reachability." },
            checks: [check("managed_downloaders_detected", "pass"), check("wireguard_config_secret", "pass"), check("torrent_reachability_forwarded_port", "pass")]
        })
    }
    function externalStack() { return statusOf(profile("external-only", "Existing Download Stack", "external_only"), "unknown") }
    function downloadsSkipped() { return statusOf(profile("downloads-skipped", "Downloads Skipped", "external_only"), "unknown") }
    function legacyDirect() {
        return statusOf(profile("legacy-direct", "Legacy Direct", "direct", "direct"), "direct",
                        { checks: [check("managed_downloaders_detected", "pass"), check("legacy_profile_projection", "pass")] })
    }
    function allProfiles() {
        return [profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp", "protected"),
                profile("imported-wireguard-07042ed90fdc51b9bfaf1444b734407f", "Imported WireGuard", "wireguard_config"),
                profile(ovpnId, "Imported OpenVPN", "openvpn_config", "blocked"),
                profile(wgId, "My own VPN file", "wireguard_config"),
                profile("external-only", "Existing Download Stack", "external_only")]
    }
    function diagnostics(events, checks) {
        return { profile: profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp", "protected"), enrollment: null,
                 checks: checks || [check("warp_enrollment_present", "pass"), check("warp_runtime_health", "pass")],
                 blocker: null, recentEvents: events || [] }
    }
    function event(id, operation, status, evidence, at) {
        return { id: id, profileId: null, operation: operation, status: status, evidence: evidence || ({}), startedAt: at || "2026-11-18T20:40:00Z", finishedAt: at || "2026-11-18T20:40:00Z" }
    }
    function readyPlan() {
        return { status: "ready", targetProviderId: "f40d6b91-eb45-59c6-b27b-696d6ccb704e", targetInstanceId: "25dc0b1c-74ca-5e3b-aaf0-8bfd3984ce0b",
                 targetPort: 47213, capability: "downloader.torrent", patch: { op: "set_preferences", listen_port: 47213 }, requiresOrchestrator: true,
                 detail: "qBittorrent should use forwarded tcp port 47213." }
    }
    function notApplicablePlan() {
        return { status: "not_applicable", targetProviderId: null, targetInstanceId: null, targetPort: null, capability: null, patch: null,
                 requiresOrchestrator: false, detail: "Cloudflare WARP provides downloader egress privacy but does not provide a forwarded inbound torrent port." }
    }
    function applied(target) {
        return { operationId: "b06489ea", status: "applied", applyRequested: true, readyToApply: true, applied: true,
                 previousProfile: profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp"), targetProfile: profile(target, "", "wireguard_config"),
                 checks: [], phases: [], blocker: null }
    }
    function blocked(code, target) {
        return { operationId: "c1", status: "blocked", applyRequested: true, readyToApply: false, applied: false,
                 previousProfile: profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp"), targetProfile: profile(target || "x", "", "wireguard_config"),
                 checks: [], phases: [], blocker: { code: code, title: "Server title", detail: "Server detail for " + code + ".", severity: "critical" } }
    }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.networkProtectionStatus = ({})
        apiClient.networkProtectionProfiles = ({})
        apiClient.networkProtectionWarpDiagnostics = ({})
        apiClient.networkProtectionListenPortSyncPlan = ({})
        apiClient.networkProtectionSwitchResult = ({})
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function makeStore() {
        var store = createTemporaryObject(storeComponent, host)
        verify(store !== null)
        return store
    }
    // A store with the full load in, as the server said it.
    function loadedStore(said) {
        var store = makeStore()
        store.load()
        apiClient.serverSays(Object.assign({ status: warp("protected"), profiles: allProfiles(), diagnostics: diagnostics(), plan: notApplicablePlan() }, said || ({})))
        verify(store.loaded)
        apiClient.forget()
        return store
    }
    function args(name) { return JSON.stringify(apiClient.last(name).args) }
    function rows(model) { return model.toList() }

    // ---- asking ----

    function test_nothing_is_asked_until_told_and_nothing_when_signed_out() {
        var store = makeStore()
        wait(20)
        compare(apiClient.calls.length, 0)
        verify(!store.loading)
        compare(store.summary, "")
        compare(store.statusWord, "")
        apiClient.authToken = ""
        store.load()
        store.loadStatus()
        verify(!store.choose("builtin"))
        verify(!store.useVpn(wgId))
        verify(!store.matchPort())
        verify(!store.repair())
        compare(apiClient.calls.length, 0)
        verify(!store.loading)
    }

    function test_the_light_load_asks_only_for_the_status_and_only_once() {
        var store = makeStore()
        store.loadStatus()
        compare(apiClient.calls.length, 1)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
        compare(apiClient.outsideTickets, 0)
        compare(apiClient.ticketOf("fetchNetworkProtectionStatus"), store.statusTicket)
        compare(store.statusWord, "Checking")
        compare(store.statusTone, "busy")
        verify(store.checking)
        store.loadStatus()
        compare(apiClient.calls.length, 1)              // one at a time
        apiClient.serverSays({ status: warp("protected") })
        compare(store.summary, "Protected by the built-in VPN")
        compare(store.statusWord, "On")
        compare(store.statusTone, "good")
        verify(!store.checking)
        verify(!store.loaded)                           // the rows' load has not been asked for
    }

    function test_the_full_load_asks_for_everything_once() {
        var store = makeStore()
        store.load()
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 1)
        compare(apiClient.sent("fetchNetworkProtectionWarpDiagnostics"), 1)
        compare(apiClient.sent("fetchNetworkProtectionListenPortSyncPlan"), 1)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 0)     // the routes are another store's
        compare(apiClient.calls.length, 4)
        compare(apiClient.outsideTickets, 0)
        compare(apiClient.waiting.length, 1)            // all under one ticket
        verify(store.loading)
        store.load()
        store.loadStatus()                              // the load already asks for the status
        compare(apiClient.calls.length, 4)
        apiClient.serverSays({ status: warp("protected"), profiles: allProfiles(), diagnostics: diagnostics(), plan: notApplicablePlan() })
        verify(store.loaded)
        verify(!store.loading)
        verify(!store.failed)
        // asked again later, it asks again and keeps showing what it has meanwhile
        store.load()
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 2)
        verify(store.loaded)
        verify(!store.loading)
        compare(store.summary, "Protected by the built-in VPN")
    }

    function test_a_full_load_while_the_light_one_is_out_waits_for_its_status() {
        var store = makeStore()
        store.loadStatus()
        var statusTicket = apiClient.ticketOf("fetchNetworkProtectionStatus")
        store.load()
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)  // not asked twice
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 1)
        var loadTicket = apiClient.ticketOf("fetchNetworkProtectionProfiles")
        verify(loadTicket !== statusTicket)
        apiClient.serverSays({ profiles: allProfiles(), diagnostics: diagnostics(), plan: notApplicablePlan() }, loadTicket)
        verify(!store.loaded)                           // the status is not in yet
        verify(store.loading)
        apiClient.serverSays({ status: wireguard("protected") }, statusTicket)
        verify(store.loaded)
        verify(!store.loading)
        compare(store.way, "own-vpn")
    }

    function test_a_failed_first_load_says_so_and_a_failed_refresh_changes_nothing() {
        var store = makeStore()
        store.load()
        apiClient.answer("The server did not answer")
        verify(store.failed)
        verify(!store.loaded)
        verify(!store.loading)
        compare(store.failure, "The server did not answer")
        compare(store.failedWords, "Could not check how downloads are protected.")
        compare(store.summary, "Could not check download protection")
        compare(store.statusWord, "")
        store.load()                                    // tried again
        verify(store.loading)
        apiClient.serverSays({ status: warp("protected"), profiles: allProfiles(), diagnostics: diagnostics(), plan: notApplicablePlan() })
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
        // a later refresh that fails takes nothing away
        store.load()
        apiClient.answer("The server is busy")
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
        compare(store.summary, "Protected by the built-in VPN")
        compare(store.statusWord, "On")
        store.loadStatus()
        apiClient.answer("Still busy")
        compare(store.summary, "Protected by the built-in VPN")
    }

    function test_the_light_load_failing_first_claims_nothing() {
        var store = makeStore()
        store.loadStatus()
        apiClient.answer("No answer")
        compare(store.summary, "Could not check download protection")
        compare(store.statusWord, "")
        compare(store.statusTone, "quiet")
        verify(!store.failed)                           // the rows' load was never asked for
    }

    // A status the server refused to give says why in the group's line, in a few plain words
    // that fit it: the person is not the one who runs the server, or the server needs setting
    // up. Any other failure keeps its "Could not" words.
    function test_a_refused_status_says_why_in_the_groups_line_data() {
        return [
            { tag: "not the one who runs it, light load", light: true,
              said: "Only the person who runs this server can do that.", summary: "Only for the person who runs this server" },
            { tag: "needs setting up, light load", light: true,
              said: "This server needs setting up on its own computer before this can be changed. Ask the person who runs it.",
              summary: "Needs setting up on the server's computer" },
            { tag: "not the one who runs it, full load", light: false,
              said: "Only the person who runs this server can do that.", summary: "Only for the person who runs this server" },
            { tag: "needs setting up, full load", light: false,
              said: "This server needs setting up on its own computer before this can be changed. Ask the person who runs it.",
              summary: "Needs setting up on the server's computer" },
            { tag: "any other failure, light load", light: true, said: "Connection refused", summary: "Could not check download protection" },
            { tag: "any other failure, full load", light: false, said: "Connection refused", summary: "Could not check download protection" }
        ]
    }
    function test_a_refused_status_says_why_in_the_groups_line(data) {
        var store = makeStore()
        if (data.light) {
            store.loadStatus()
        } else {
            store.load()
        }
        apiClient.answer(data.said)
        compare(store.summary, data.summary)
        compare(store.statusWord, "")
        compare(store.statusTone, "quiet")
        // the status that comes in later says how downloads stand, as before
        store.loadStatus()
        apiClient.serverSays({ status: warp("protected") })
        compare(store.summary, "Protected by the built-in VPN")
    }

    function test_a_signed_out_answer_is_not_a_failure() {
        var store = makeStore()
        store.load()
        apiClient.answerCancelled()
        verify(!store.failed)
        compare(store.failure, "")
        verify(!store.loading)
    }

    // ---- the words for each state ----

    function test_each_state_the_server_reports_has_its_own_words() {
        var store = loadedStore()
        var cases = [
            { said: warp("protected"), way: "builtin", protection: "protected", summary: "Protected by the built-in VPN", word: "On", tone: "good",
              words: "Downloads are going through the built-in VPN.", cover: "It covers torrents and Usenet." },
            { said: wireguard("protected"), way: "own-vpn", protection: "protected", summary: "Protected by your own VPN", word: "On", tone: "good",
              words: "Downloads are going through your VPN “My own VPN file”.", cover: "It covers torrents and Usenet." },
            { said: warp("blocked", { code: "warp_runtime_pending", title: "t", detail: "A per-server WARP profile exists.", severity: "critical" }),
              way: "builtin", protection: "waiting", summary: "The built-in VPN is not connected", word: "Needs you", tone: "attention",
              words: "Downloads are waiting until the VPN is connected.", reason: "The built-in VPN is still starting. This can take a minute the first time.",
              detail: "A per-server WARP profile exists." },
            { said: statusOf(profile(wgId, "Home", "wireguard_config"), "blocked", { blocker: { code: "gateway_dns_failed", title: "t", detail: "d", severity: "critical" } }),
              way: "own-vpn", protection: "waiting", summary: "Your VPN is not connected", word: "Needs you", tone: "attention",
              words: "Downloads are waiting until the VPN is connected.", reason: "The VPN is not reaching the internet." },
            { said: externalStack(), way: "own-apps", protection: "own-apps", summary: "Your own download apps", word: "Your setup", tone: "quiet",
              words: "Elixir does not put downloads through a VPN. Protecting them is up to your own download apps." },
            { said: downloadsSkipped(), way: "none", protection: "off", summary: "Downloads are off", word: "Off", tone: "quiet",
              words: "Downloads are off. Streaming still works." },
            { said: legacyDirect(), way: "", protection: "direct", summary: "Not protected", word: "Needs you", tone: "attention",
              words: "Downloads are not protected: they go out without a VPN." },
            { said: statusOf(profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp"), "unknown"), way: "builtin", protection: "unknown",
              summary: "Protection not confirmed", word: "Needs you", tone: "attention", words: "Elixir cannot tell right now whether downloads are protected." },
            // not knowing is never said as "Not protected", whatever the way
            { said: statusOf(profile("legacy-debrid", "Debrid", "debrid_only"), "unknown"), way: "", protection: "unknown",
              summary: "Protection not confirmed", word: "Needs you", tone: "attention", words: "Elixir cannot tell right now whether downloads are protected." },
            // an older setup that leaves downloads to the person's own apps is that, not a problem
            { said: statusOf(profile("legacy-external-only", "Legacy", "external_only"), "externally_managed"), way: "", protection: "own-apps",
              summary: "Your own download apps", word: "Your setup", tone: "quiet", words: "Elixir does not put downloads through a VPN. Protecting them is up to your own download apps." }
        ]
        for (var i = 0; i < cases.length; ++i) {
            var one = cases[i]
            apiClient.take({ status: one.said })
            compare(store.way, one.way, "way " + i)
            compare(store.protection, one.protection, "protection " + i)
            compare(store.summary, one.summary, "summary " + i)
            compare(store.statusWord, one.word, "word " + i)
            compare(store.statusTone, one.tone, "tone " + i)
            compare(store.statusWords, one.words, "words " + i)
            compare(store.statusReason, one.reason || "", "reason " + i)
            compare(store.statusReasonDetail, one.detail || (one.reason ? "d" : ""), "detail " + i)
            compare(store.coverWords, one.cover || "", "cover " + i)
        }
    }

    function test_a_reason_this_app_does_not_know_gets_a_neutral_sentence() {
        var store = makeStore()
        apiClient.take({ status: warp("blocked", { code: "something_new", title: "New", detail: "Raw server words", severity: "critical" }) })
        compare(store.statusReason, "Something on the server is in the way.")
        compare(store.statusReasonDetail, "Raw server words")
        var known = ["wireguard_config_secret_missing", "openvpn_config_secret_invalid", "openvpn_auth_incomplete", "warp_enrollment_missing",
                     "protected_downloaders_missing", "active_profile_disabled", "download_network_leak_detected", "download_network_kill_switch_failed",
                     "gateway_runtime_unsupported", "downloader_dns_failed", "download_network_leak_check_missing", "download_network_profile_invalid",
                     "warp_runtime_unavailable", "profile_switch_rollback_failed", "active_profile_changed", "profile_switch_orchestrator_apply_failed"]
        for (var i = 0; i < known.length; ++i) {
            var words = store.reasonWords(known[i])
            verify(words !== "Something on the server is in the way.", known[i])
            verify(!/_|WARP|egress|provider|gateway/i.test(words), known[i] + ": " + words)
        }
    }

    function test_the_way_in_use_is_worked_out_and_other_setups_are_none_of_the_four() {
        var store = makeStore()
        compare(store.wayOptions.map(function(o) { return o.label }),
                ["Free built-in VPN (recommended)", "My own VPN", "My own download apps (I protect them myself)", "No downloads"])
        verify(!store.wayOther)                         // nothing said yet: nothing claimed
        store.loadStatus()
        apiClient.serverSays({ status: legacyDirect() })
        compare(store.way, "")
        verify(store.wayOther)
        compare(store.wayOtherWords, "Downloads are set up to go out without a VPN. Pick one of these to change it.")
        // an older WireGuard setup is not "My own VPN", whatever its kind
        apiClient.take({ status: statusOf(profile("legacy-wireguard", "Legacy WireGuard", "wireguard_config"), "protected") })
        compare(store.way, "")
        compare(store.wayOtherWords, "Downloads were set up some other way. Pick one of these to change it.")
        compare(store.summary, "Protected by a VPN")
        apiClient.take({ status: statusOf(profile("debrid", "Debrid", "debrid_only"), "unknown") })
        compare(store.way, "")
        compare(store.wayOtherWords, "Downloads are set up to use a debrid service only. Pick one of these to change it.")
        apiClient.take({ status: statusOf(profile("legacy-external-only", "External Only", "external_only"), "externally_managed") })
        compare(store.way, "")
        compare(store.wayOtherWords, "Downloads are set up to use your own download apps. Pick one of these to change it.")
        apiClient.take({ status: statusOf(profile("preset-x", "Preset", "provider_preset"), "blocked") })
        compare(store.way, "own-vpn")
        verify(!store.wayOther)
        compare(store.wayOtherWords, "")
        // the status this app makes up itself uses the other spelling
        apiClient.take({ status: { mode: "unknown", state: "blocked", strict: true, protectedApps: [], activeProfile: profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp"), checks: [], blocker: null } })
        compare(store.way, "builtin")
        compare(store.protection, "waiting")
    }

    // ---- choosing the way ----

    function test_choosing_a_way_sends_the_servers_choice_and_says_done_only_when_made() {
        var store = loadedStore()
        verify(!store.choose("own-vpn"))                // sends nothing by itself
        verify(!store.choose("nonsense"))
        compare(apiClient.calls.length, 0)
        verify(store.choose("builtin"))
        compare(args("applyFirstRunDownloadSetup"), JSON.stringify(["protected_downloads"]))
        compare(apiClient.outsideTickets, 0)
        compare(apiClient.ticketOf("applyFirstRunDownloadSetup"), store.choosing.ticket)
        verify(store.choosing.busy)
        compare(store.choosingWords, "Setting up the built-in VPN. This can take a minute the first time.")
        verify(!store.choose("none"))                   // one at a time
        compare(apiClient.calls.length, 1)
        compare(store.way, "builtin")                   // nothing pretends a change happened
        apiClient.serverSays({ switchResult: applied("cloudflare-warp"), status: warp("protected") })
        verify(store.choosing.done)
        compare(store.choosing.error, "")
        compare(apiClient.calls.length, 1)              // the client's own answer brought the lists again
        // the other two
        verify(store.choose("own-apps"))
        compare(args("applyFirstRunDownloadSetup"), JSON.stringify(["existing_stack"]))
        compare(store.choosingWords, "Changing how downloads are protected…")
        apiClient.serverSays({ switchResult: applied("external-only"), status: externalStack() })
        compare(store.way, "own-apps")
        verify(store.choose("none"))
        compare(args("applyFirstRunDownloadSetup"), JSON.stringify(["skip_downloads"]))
    }

    function test_a_choice_that_did_not_finish_says_why_and_that_the_default_app_changed() {
        var store = loadedStore()
        store.choose("builtin")
        apiClient.serverSays({ switchResult: blocked("warp_runtime_pending", "cloudflare-warp"), status: warp("blocked", { code: "warp_runtime_pending", title: "t", detail: "d", severity: "critical" }) })
        verify(!store.choosing.done)
        compare(store.choosing.error, "The change did not finish. The built-in VPN is still starting. This can take a minute the first time. The default app for torrents and Usenet was changed anyway.")
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 0)    // the answer already brought them
        // no "Try again": the change is made again from the choice itself, which asks first
        verify(!store.choosing.offersRetry)
        verify(!store.choosing.retry())
        compare(apiClient.sent("applyFirstRunDownloadSetup"), 1)
    }

    function test_a_choice_whose_request_failed_asks_again_what_is_true() {
        var store = loadedStore()
        store.choose("own-apps")
        var first = apiClient.ticketOf("applyFirstRunDownloadSetup")
        apiClient.answer("storing default first-run route")
        compare(store.choosing.error, "Could not change how downloads are protected. The server said: \u201Cstoring default first-run route\u201D.")
        verify(!store.choosing.busy)
        // the server may have changed the routes before it failed: they and the status are asked again
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
        verify(apiClient.ticketOf("fetchDownloadBrokerRoutes") !== first)
        compare(apiClient.ticketOf("fetchDownloadBrokerRoutes"), store.followTicket)
        apiClient.answer("Still down")                  // that refresh failing changes nothing shown
        compare(store.choosing.error, "Could not change how downloads are protected. The server said: \u201Cstoring default first-run route\u201D.")
        compare(store.summary, "Protected by the built-in VPN")
        verify(!store.choosing.retry())                 // asked again only through the choice
        compare(apiClient.sent("applyFirstRunDownloadSetup"), 1)
    }

    function test_a_choice_that_worked_while_a_list_after_it_failed_is_done_and_says_it_may_be_out_of_date() {
        var store = loadedStore()
        store.choose("none")
        apiClient.take({ switchResult: applied("downloads-skipped"), status: downloadsSkipped() })
        apiClient.answerFollowUpFailure("diagnostics failed")
        compare(store.choosing.error, "")               // good news is not shown as a failure
        verify(store.choosing.done)
        verify(store.choosing.stale)
        verify(!store.choosing.offersRetry)             // nothing to make again
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 0)
        compare(store.way, "none")
    }

    function test_a_choice_cut_short_by_signing_out_says_nothing() {
        var store = loadedStore()
        store.choose("builtin")
        apiClient.answerCancelled()
        compare(store.choosing.error, "")
        verify(!store.choosing.done)
        compare(apiClient.calls.length, 1)              // no refresh either
    }

    function test_each_way_has_a_question_to_ask_first() {
        var store = makeStore()
        var ways = ["builtin", "own-apps", "none"]
        for (var i = 0; i < ways.length; ++i) {
            var q = store.wayQuestion(ways[i])
            verify(q.title !== "" && q.confirm !== "", ways[i])
            verify(q.body.indexOf("default app for torrents and Usenet") >= 0, ways[i])
        }
        compare(store.wayQuestion("builtin").title, "Use the free built-in VPN?")
        compare(store.wayQuestion("own-vpn").title, "")  // nothing to ask: it sends nothing
        compare(apiClient.calls.length, 0)
    }

    // ---- your VPNs ----

    function test_the_vpns_listed_are_the_ones_added_with_the_one_in_use_first() {
        var store = loadedStore({ status: wireguard("protected") })
        compare(store.vpnCount, 3)                      // not the built-in VPN, not the server's own setups
        var listed = rows(store.vpns)
        compare(listed.map(function(r) { return r.id }), [wgId, "imported-wireguard-07042ed90fdc51b9bfaf1444b734407f", ovpnId])
        compare(listed[0].name, "My own VPN file")
        verify(listed[0].inUse)
        compare(listed[0].note, "In use")
        compare(listed[0].kindWords, "WireGuard")
        verify(!listed[1].inUse)
        compare(listed[1].note, "")
        compare(listed[2].kindWords, "OpenVPN")
        compare(listed[2].note, "Did not pass its last check")
        compare(store.vpnInUse, wgId)
        verify(store.vpnsShown)
        // another one in use moves to the top; the rest keep the server's order, matched by key
        apiClient.take({ status: statusOf(profile(ovpnId, "Imported OpenVPN", "openvpn_config"), "protected") })
        verify(store.vpns.keyed)
        compare(rows(store.vpns).map(function(r) { return r.id }), [ovpnId, "imported-wireguard-07042ed90fdc51b9bfaf1444b734407f", wgId])
        verify(store.vpns.get(0).inUse)
        verify(!store.vpns.get(2).inUse)
        compare(store.vpnInUse, ovpnId)
        // with the built-in VPN in use none is marked and the list is not shown
        apiClient.take({ status: warp("protected") })
        compare(store.vpnInUse, "")
        verify(!store.vpnsShown)
        // none added: not shown either
        apiClient.take({ status: wireguard("protected"), profiles: [profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp")] })
        compare(store.vpnCount, 0)
        verify(!store.vpnsShown)
    }

    function test_switching_vpn_sends_it_and_then_asks_for_the_routes() {
        var store = loadedStore({ status: wireguard("protected") })
        compare(store.vpnQuestion(ovpnId).title, "Switch to “Imported OpenVPN”?")
        verify(store.useVpn(ovpnId))
        compare(args("switchNetworkProtectionProfile"), JSON.stringify([ovpnId, true]))
        compare(apiClient.ticketOf("switchNetworkProtectionProfile"), store.switching.ticket)
        compare(store.switchingWords, "Switching to “Imported OpenVPN”. Downloads pause for a moment…")
        verify(!store.useVpn(wgId))
        compare(apiClient.calls.length, 1)
        compare(store.vpnInUse, wgId)                   // still what the server says
        apiClient.serverSays({ switchResult: applied(ovpnId), status: statusOf(profile(ovpnId, "Imported OpenVPN", "openvpn_config"), "protected") })
        verify(store.switching.done)
        compare(store.vpnInUse, ovpnId)
        // the switch rewrites the default routes, and its answer does not bring them
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 0)
        verify(apiClient.ticketOf("fetchDownloadBrokerRoutes") !== apiClient.ticketOf("switchNetworkProtectionProfile"))
        verify(!store.useVpn(""))
    }

    function test_a_switch_that_was_turned_back_says_why() {
        var store = loadedStore({ status: wireguard("protected") })
        store.useVpn(ovpnId)
        apiClient.serverSays({ switchResult: blocked("profile_switch_post_apply_verification_failed", ovpnId) })
        verify(!store.switching.done)
        compare(store.switching.error, "The VPN was not changed. The VPN connected, but downloads were not hidden behind it.")
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)
        apiClient.answer()                              // the routes asked for after it
        verify(!store.switching.retry())                // "Use…" again, which asks first
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)
        verify(store.useVpn(ovpnId))
        apiClient.answer("download network profile not found")
        compare(store.switching.error, "Could not switch the VPN. The server said: \u201Cdownload network profile not found\u201D.")
        // a failed request: the status is asked again too
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
    }

    // ---- check again ----

    function test_check_again_sends_only_the_status_check() {
        var store = loadedStore()
        var opened = apiClient.beginRequestTicket()
        store.checkAgain()
        apiClient.endRequestTicket(opened)
        compare(apiClient.calls.length, 1)
        compare(apiClient.ticketOf("fetchNetworkProtectionStatus"), opened)   // under the row's own ticket
        compare(store.checkingWords, "Checking… this can take up to half a minute.")
    }

    // ---- the check-up ----

    function test_the_checks_are_in_plain_words_worst_first() {
        var store = loadedStore({ status: warp("blocked", { code: "warp_runtime_pending", title: "t", detail: "d", severity: "critical" }),
                                  diagnostics: diagnostics([], [check("warp_runtime_health", "fail"), check("warp_enrollment_present", "pass"), check("brand_new_check", "unknown")]) })
        var listed = rows(store.checks)
        compare(listed.map(function(r) { return r.code }),
                ["warp_runtime_health", "brand_new_check", "torrent_reachability_no_forwarded_port", "managed_downloaders_detected", "kill_switch", "warp_enrollment_present"])
        compare(listed[0].title, "The built-in VPN is running")
        compare(listed[0].resultWords, "Failed")
        compare(listed[0].tone, "bad")
        compare(listed[0].detail, "")
        // a check the server could not tell needs a look, and says so
        compare(listed[1].title, "Another of Elixir's checks")
        compare(listed[1].resultWords, "Needs a look")
        compare(listed[1].tone, "attention")
        compare(listed[1].detail, "The server could not tell.")
        // with the built-in VPN there is no port: a quiet line, never "Passed"
        compare(listed[2].title, "Incoming connections for torrents")
        compare(listed[2].result, "quiet")
        compare(listed[2].resultWords, "No port")
        compare(listed[2].tone, "quiet")
        compare(listed[2].detail, "The built-in VPN gives no port, so torrents may be slower. There is nothing to set.")
        compare(listed[4].title, "Downloads stop if the VPN drops")
        compare(listed[4].resultWords, "Passed")
        compare(listed[4].tone, "good")
        compare(store.checksFailed, 1)
        compare(store.checksWarned, 1)
        compare(store.checksPassed, 3)                  // the quiet line counts neither way
        compare(store.checksQuiet, 1)
        compare(store.checksWords, "1 check failed, 1 check needs a look.")
        for (var i = 0; i < listed.length; ++i) {
            verify(listed[i].title.indexOf("Server words") < 0)   // never the server's sentence
            verify(["Passed", "Needs a look", "Failed", "No port", "Not used"].indexOf(listed[i].resultWords) >= 0, "result: " + listed[i].resultWords)
        }
        // with your own VPN in use, the built-in VPN's checks are left out
        apiClient.take({ status: wireguard("protected") })
        compare(rows(store.checks).map(function(r) { return r.code }), ["managed_downloaders_detected", "wireguard_config_secret", "torrent_reachability_forwarded_port"])
        compare(store.checksWords, "All 3 checks passed.")
        apiClient.take({ status: statusOf(profile(wgId, "x", "wireguard_config"), "blocked", { checks: [check("leak_check", "warn")] }) })
        compare(store.checksWords, "1 check needs a look.")
        compare(rows(store.checks)[0].resultWords, "Needs a look")
        apiClient.take({ status: statusOf(profile(wgId, "x", "wireguard_config"), "blocked", { checks: [check("leak_check", "warn"), check("kill_switch", "warn")] }) })
        compare(store.checksWords, "2 checks need a look.")
    }

    function test_slow_torrents_need_a_look_only_when_something_can_be_done() {
        var store = loadedStore()
        var torrentCode = "torrent_reachability_no_forwarded_port"
        function torrent() { return store.checks.get(store.checks.indexOfKey(torrentCode)) }
        // the built-in VPN: the server warns that it gives no port (fixtures S04 warp.json)
        apiClient.take({ status: warp("protected") })
        compare(torrent().title, "Incoming connections for torrents")
        compare(torrent().resultWords, "No port")
        compare(torrent().tone, "quiet")
        compare(torrent().detail, "The built-in VPN gives no port, so torrents may be slower. There is nothing to set.")
        compare(store.checksWords, "All 4 checks passed. Torrents may be slower.")
        compare(store.checksWarned, 0)
        // a VPN of your own added without a port: the server could not tell (protection.rs, unknown)
        torrentCode = "torrent_reachability_unknown"
        var unknownReach = { state: "unknown", can_accept_inbound: false, listen_port: null, forwarded_port: null, detail: "This protected profile has no observed forwarded torrent port yet." }
        var ownChecks = [check("managed_downloaders_detected", "pass"), check("torrent_reachability_unknown", "unknown")]
        apiClient.take({ status: statusOf(profile(wgId, "x", "wireguard_config"), "protected", { torrent_reachability: unknownReach, checks: ownChecks }) })
        compare(torrent().resultWords, "No port")
        compare(torrent().tone, "quiet")
        compare(torrent().detail, "No port was entered when this VPN was added, so torrents may be slower.")
        compare(store.checksWarned, 0)
        compare(store.checksWords, "The check passed. Torrents may be slower.")
        // a port is known and the server still does not pass it: matching it can help
        apiClient.take({ plan: readyPlan() })
        compare(torrent().resultWords, "Needs a look")
        compare(torrent().tone, "attention")
        compare(torrent().detail, "Torrents cannot take incoming connections, so they may be slower.")
        compare(store.checksWords, "1 check needs a look.")
        apiClient.take({ plan: notApplicablePlan() })
        // your own download apps, and downloads off: the server warns "not applicable"
        torrentCode = "torrent_reachability_not_applicable"
        var notUsed = [check("managed_downloaders_detected", "pass"), check("torrent_reachability_not_applicable", "warn")]
        var stacks = [externalStack(), downloadsSkipped()]
        for (var i = 0; i < stacks.length; ++i) {
            apiClient.take({ status: Object.assign(stacks[i], { checks: notUsed }) })
            compare(torrent().resultWords, "Not used", "stack " + i)
            compare(torrent().tone, "quiet")
            compare(torrent().detail, "Elixir's torrents do not go through a VPN of yours.")
            compare(store.checksWords, "The check passed.")      // nothing about slower torrents
        }
        // with downloaders of your own registered, the server says it cannot tell
        torrentCode = "torrent_reachability_externally_managed"
        apiClient.take({ status: Object.assign(externalStack(), { checks: [check("torrent_reachability_externally_managed", "unknown")] }) })
        compare(torrent().resultWords, "Not used")
        compare(store.checksWords, "")                  // a quiet line alone is not counted
        // no VPN at all: the server could not tell, and the line says only that
        torrentCode = "torrent_reachability_unknown"
        apiClient.take({ status: statusOf(profile("legacy-direct", "Legacy Direct", "direct", "direct"), "direct",
                                          { torrent_reachability: unknownReach, checks: [check("torrent_reachability_unknown", "unknown")] }) })
        compare(torrent().resultWords, "Needs a look")
        compare(torrent().tone, "attention")
        compare(torrent().detail, "The server could not tell.")
        // a forwarded port the server checked passes
        torrentCode = "torrent_reachability_forwarded_port"
        apiClient.take({ status: wireguard("protected") })
        compare(torrent().resultWords, "Passed")
        compare(torrent().tone, "good")
    }

    function test_check_names_say_what_was_checked() {
        var store = loadedStore()
        compare(store.checkTitle("active_profile_source"), "Downloads use the protection you chose")
        compare(store.checkTitle("warp_disclosure_accepted"), "You accepted the built-in VPN's terms")
        compare(store.checkTitle("warp_identity_scoped"), "The built-in VPN's sign-in is stored safely")
    }

    function test_the_recent_changes_are_the_last_six_in_plain_words() {
        var events = [
            event("e1", "switch", "applied", { targetProfileId: wgId }, "2026-11-18T20:40:00Z"),
            event("e2", "warp_profile_prepare", "blocked", { blocker: { code: "warp_runtime_pending" } }),
            event("e3", "first_run_setup", "blocked"),
            event("e4", "wireguard_profile_import", "ready"),
            event("e5", "warp_profile_reset", "reset"),
            event("e6", "switch_preflight", "preflight_passed"),
            event("e7", "default_protection", "enabled")
        ]
        var store = loadedStore({ diagnostics: diagnostics(events) })
        compare(store.changeCount, 6)
        var listed = rows(store.changes)
        compare(listed.map(function(r) { return r.id }), ["e1", "e2", "e3", "e4", "e5", "e6"])
        compare(listed[0].words, "Switched to “My own VPN file”")
        compare(listed[0].resultWords, "Worked")
        compare(listed[0].tone, "good")
        compare(listed[0].when, Qt.formatDateTime(new Date("2026-11-18T20:40:00Z"), "d MMM, HH:mm"))
        compare(listed[1].words, "Set up the built-in VPN")
        compare(listed[1].resultWords, "Ready to start")     // normal for a new one, not a failure
        compare(listed[2].words, "Changed how downloads are protected")
        compare(listed[2].resultWords, "Did not work")
        compare(listed[2].tone, "bad")
        compare(listed[3].words, "Added a VPN")
        compare(listed[4].words, "Reset the built-in VPN")
        compare(listed[5].words, "Checked a VPN before using it")
        compare(listed[5].resultWords, "Passed")
        compare(store.changes.count, 6)
        compare(store.changeWords(event("x", "something_else", "odd")), "Changed the VPN setup")
        // a switch to one of the ways is said with the way's name, not the server's for its setup
        compare(store.changeWords(event("x", "switch", "applied", { targetProfileId: "external-only" })), "Switched to your own download apps")
        compare(store.changeWords(event("x", "switch", "applied", { target_profile_id: "downloads-skipped" })), "Turned downloads off")
        compare(store.changeWords(event("x", "switch", "applied", { targetProfileId: "legacy-direct" })), "Switched to an older setup")
        compare(store.changeWords(event("x", "switch", "applied", { targetProfileId: "cloudflare-warp" })), "Switched to the built-in VPN")
        compare(store.changeResult(event("x", "something_else", "odd")).words, "")
    }

    // ---- repairing the built-in VPN ----

    function test_the_repair_resets_switches_back_and_says_it_came_back() {
        var store = loadedStore()
        verify(store.repairShown)
        compare(store.repairQuestion.confirm, "Repair")
        verify(store.repair())
        compare(args("resetCloudflareWarpProfile"), JSON.stringify([true]))
        compare(store.repairStep, "reset")
        compare(store.repairingWords, "Resetting the built-in VPN…")
        verify(store.repairing.busy)
        verify(!store.repair())
        compare(apiClient.calls.length, 1)
        var resetTicket = apiClient.ticketOf("resetCloudflareWarpProfile")
        // the reset leaves it off: the server now shows an older stand-in
        apiClient.serverSays({ status: legacyDirect() })
        verify(store.repairShown)                       // still shown mid-repair
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)
        compare(args("switchNetworkProtectionProfile"), JSON.stringify(["cloudflare-warp", true]))
        verify(apiClient.ticketOf("switchNetworkProtectionProfile") !== resetTicket)
        compare(apiClient.ticketOf("switchNetworkProtectionProfile"), store.repairing.ticket)
        verify(store.repairing.busy)
        verify(!store.repairing.done)
        compare(store.repairStep, "switch")
        compare(store.repairingWords, "Starting the built-in VPN again. This can take a minute…")
        apiClient.serverSays({ switchResult: applied("cloudflare-warp"), status: warp("protected") })
        verify(store.repairing.done)
        compare(store.repairing.error, "")
        compare(store.repairedWords, "The built-in VPN is back.")
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)   // the switch rewrote the routes
    }

    function test_a_repair_that_did_not_bring_it_back_stays_and_can_switch_again() {
        var store = loadedStore()
        store.repair()
        apiClient.serverSays({ status: legacyDirect() })
        apiClient.serverSays({ switchResult: blocked("warp_runtime_unavailable", "cloudflare-warp") })
        verify(!store.repairing.done)
        compare(store.repairing.error, "The built-in VPN was reset but has not come back. The built-in VPN could not start.")
        verify(store.repairShown)                       // still shown: the built-in VPN is not in use
        verify(!store.builtInInUse)
        // the built-in VPN's checks stay in the check-up meanwhile
        verify(store.checks.indexOfKey("warp_enrollment_present") >= 0)
        apiClient.answer()                              // the routes asked for after it
        // no "Try again": "Repair…" again asks first
        verify(!store.repairing.offersRetry)
        verify(!store.repairing.retry())
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)
        verify(store.repair())                          // a whole new repair can start
        compare(apiClient.sent("resetCloudflareWarpProfile"), 2)
        apiClient.answer(undefined, store.repairing.ticket)
        apiClient.answer("probe failed", store.repairing.ticket)
        compare(apiClient.sent("switchNetworkProtectionProfile"), 2)
        compare(store.repairing.error, "The built-in VPN was reset but has not come back. The server said: \u201Cprobe failed\u201D.")
        // choosing another way ends it
        apiClient.take({ status: externalStack() })
        verify(!store.repairShown)
    }

    function test_a_failed_reset_does_not_switch_and_asks_what_it_left() {
        var store = loadedStore()
        store.repair()
        apiClient.answer("upserting the profile")
        compare(store.repairing.error, "Could not repair the built-in VPN. The server said: \u201Cupserting the profile\u201D.")
        compare(apiClient.sent("switchNetworkProtectionProfile"), 0)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
        verify(store.repairShown)
        // "Try again" would reset it again without the question: there is none
        verify(!store.repairing.retry())
        compare(apiClient.sent("resetCloudflareWarpProfile"), 1)
    }

    function test_a_reset_whose_lists_after_it_failed_still_switches_back() {
        var store = loadedStore()
        store.repair()
        apiClient.answerFollowUpFailure("diagnostics failed")
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)
        verify(store.repairing.busy)
    }

    function test_the_repair_is_offered_only_for_the_servers_own_built_in_vpn() {
        var store = loadedStore({ status: wireguard("protected") })
        verify(!store.repairShown)
        verify(!store.repair())
        apiClient.take({ status: statusOf(profile("another-warp", "Other", "cloudflare_warp"), "protected") })
        compare(store.way, "builtin")
        verify(!store.repairShown)                      // the reset would act on another one
        compare(apiClient.calls.length, 0)
    }

    // ---- the port ----

    function test_the_port_is_the_one_typed_and_match_now_sets_it() {
        var store = loadedStore({ status: wireguard("protected"), plan: readyPlan() })
        compare(store.port, 47213)
        verify(store.portKnown)
        compare(store.portWords, "Port 47213, as you entered it when you added your VPN. Elixir cannot test whether it is open.")
        verify(store.portMatchShown)
        verify(store.portMatchReady)
        verify(store.matchPort())
        compare(apiClient.calls.length, 1)
        compare(args("applyNetworkProtectionListenPortSync"), JSON.stringify([]))
        compare(apiClient.ticketOf("applyNetworkProtectionListenPortSync"), store.matching.ticket)
        verify(!store.matchPort())
        apiClient.serverSays({ plan: readyPlan() })     // the server stays ready after a match
        verify(store.matching.done)
        compare(store.matchedWords, "Matched")
        verify(store.portMatchShown)
        // not matched: the plan said there was nothing to match
        store.matchPort()
        apiClient.serverSays({ plan: notApplicablePlan() })
        verify(!store.matching.done)
        compare(store.matching.error, "Not matched. There is no port to match.")
        verify(store.portMatchShown)                    // the port typed is still known: the row stays
        verify(!store.portMatchReady)
        verify(!store.matchPort())
        compare(store.port, 47213)
        apiClient.take({ plan: readyPlan() })
        store.matchPort()
        apiClient.answer("probe tcp failed")
        compare(store.matching.error, "Could not match Elixir's downloader to the port. The server said: \u201Cprobe tcp failed\u201D.")
        verify(store.matching.offersRetry)              // the match may be sent again as it is
    }

    function test_a_known_port_the_server_cannot_set_yet_is_shown_with_why() {
        var store = loadedStore({ status: wireguard("protected"), plan: { status: "no_managed_qbittorrent", targetPort: 47213 } })
        verify(store.portMatchShown)
        verify(!store.portMatchReady)
        compare(store.planWords(store.plan), "Elixir's downloader is not installed.")
        verify(!store.matchPort())
        compare(apiClient.calls.length, 0)
    }

    function test_without_a_port_there_is_nothing_to_match() {
        var store = loadedStore()
        compare(store.port, 0)
        verify(!store.portKnown)
        compare(store.portWords, "The built-in VPN gives no port, so torrents may be slower.")
        verify(!store.portMatchShown)
        verify(!store.matchPort())
        apiClient.take({ status: statusOf(profile(wgId, "x", "wireguard_config"), "protected") })
        compare(store.portWords, "No port was entered when this VPN was added.")
        apiClient.take({ status: externalStack() })
        compare(store.portWords, "Not used: Elixir's torrents do not go through a VPN of yours.")
        compare(apiClient.calls.length, 0)
    }

    // ---- one change of the VPN at a time ----

    function test_no_change_of_the_vpn_starts_while_another_is_under_way() {
        var store = loadedStore()
        var partner = createTemporaryObject(partnerComponent, host)
        store.partner = partner
        // the store that adds a VPN is switching
        partner.changing = true
        verify(store.vpnBusy)
        verify(!store.changing)
        verify(!store.choose("none"))
        verify(!store.useVpn(wgId))
        verify(!store.repair())
        compare(apiClient.calls.length, 0)
        partner.changing = false
        verify(!store.vpnBusy)
        // a switch of this store's own: neither another switch, nor a way, nor a repair
        verify(store.useVpn(wgId))
        verify(store.changing)
        verify(store.vpnBusy)
        verify(!store.choose("none"))
        verify(!store.repair())
        compare(apiClient.calls.length, 1)
        apiClient.serverSays({ switchResult: applied(wgId), status: wireguard("protected") })
        verify(!store.changing)
        // a repair is one too, both its steps
        apiClient.forget()
        apiClient.take({ status: warp("protected") })
        verify(store.repair())
        verify(!store.useVpn(ovpnId))
        apiClient.serverSays({ status: legacyDirect() })
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)        // the switch back
        verify(store.changing)
        verify(!store.choose("own-apps"))
        compare(apiClient.sent("applyFirstRunDownloadSetup"), 0)
    }

    function test_match_now_and_a_change_of_the_vpn_never_run_together() {
        var store = loadedStore({ status: wireguard("protected"), plan: readyPlan() })
        var partner = createTemporaryObject(partnerComponent, host)
        store.partner = partner
        // a switch is out: no match
        verify(store.useVpn(ovpnId))
        verify(!store.matchPort())
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 0)
        apiClient.serverSays({ switchResult: applied(ovpnId), status: wireguard("protected") })
        apiClient.forget()
        // the store that adds a VPN is switching: no match either
        partner.changing = true
        verify(!store.matchPort())
        partner.changing = false
        // a match is out: no switch, no way, no repair, and the store that adds a VPN waits too
        verify(store.matchPort())
        verify(store.changing)
        verify(!store.useVpn(ovpnId))
        verify(!store.choose("none"))
        verify(!store.repair())
        compare(apiClient.calls.length, 1)
        apiClient.serverSays({ plan: readyPlan() })
        verify(!store.changing)
    }

    readonly property string otherId: "imported-wireguard-07042ed90fdc51b9bfaf1444b734407f"
    function ovpnInUse() { return statusOf(profile(ovpnId, "Imported OpenVPN", "openvpn_config"), "protected") }
    readonly property string warning: "An earlier change got no answer and may still be going on. Starting another now can leave downloads unprotected for a while."

    function test_a_change_given_up_on_is_said_until_its_own_reply_comes() {
        // Nothing is held back. The fact is kept and said, every change asks first with one
        // more sentence, and only that change's own reply ends it.
        var store = loadedStore({ status: wireguard("protected") })
        store.switching.limit = 40
        verify(!store.unsettled)
        var plain = store.confirmation(store.vpnQuestion(wgId), false)
        compare(plain.message, store.vpnQuestion(wgId).body)
        verify(!plain.destructive)
        verify(store.useVpn(ovpnId))
        var sent = apiClient.ticketOf("switchNetworkProtectionProfile")
        tryCompare(store, "unsettled", true)
        verify(!store.switching.busy)
        compare(store.switching.error, store.switching.gaveUpWords)
        compare(store.unsettledWords, "An earlier change got no answer and may still be going on.")
        // nothing is shut because of it
        verify(!store.changing)
        verify(!store.vpnBusy)
        // the next change's question carries the sentence, and its button is marked as harmful
        var asked = store.confirmation(store.vpnQuestion(wgId), false)
        compare(asked.title, "Switch to “My own VPN file”?")
        compare(asked.message, warning + " " + store.vpnQuestion(wgId).body)
        compare(asked.confirmText, "Switch")
        verify(asked.destructive)
        compare(store.confirmation(store.wayQuestion("none"), true).message, warning + " " + store.wayQuestion("none").body)
        compare(store.confirmation(store.repairQuestion, true).confirmText, "Repair")
        compare(store.confirmation(store.matchQuestion, true).message, warning)
        compare(store.confirmation(store.matchQuestion, true).title, "Match the port now?")
        // the status is asked for again in the background; one that does not show the target ends nothing
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
        var follow = apiClient.ticketOf("fetchNetworkProtectionStatus")
        verify(follow !== sent)
        apiClient.serverSays({ status: wireguard("protected") }, follow)
        verify(store.unsettled)
        // a status that shows the VPN it switched to in use ends nothing either: the server
        // marks it in use before it has finished switching to it
        apiClient.take({ status: ovpnInUse() })
        verify(store.unsettled)
        compare(store.vpnInUse, ovpnId)
        compare(store.switching.error, store.switching.gaveUpWords)
        // the switch's own reply comes after all: it ends the fact and says how it went
        apiClient.serverSays({ switchResult: applied(ovpnId) }, sent)
        verify(!store.unsettled)
        verify(store.switching.done)
        compare(store.switching.error, "")
    }

    function test_a_late_answer_ends_it_and_says_how_it_went() {
        var store = loadedStore()
        store.choosing.limit = 40
        verify(store.choose("none"))
        var sent = apiClient.ticketOf("applyFirstRunDownloadSetup")
        tryCompare(store, "unsettled", true)
        // the status asked for again failed: still unsettled, and nothing is shut
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchNetworkProtectionStatus"))
        verify(store.unsettled)
        verify(!store.vpnBusy)
        // the change's own answer arrives late, and it was refused
        apiClient.serverSays({ switchResult: blocked("active_profile_changed", "downloads-skipped") }, sent)
        verify(!store.unsettled)
        compare(store.choosing.error, "The change did not finish. The VPN was changed from somewhere else in the meantime. The default app for torrents and Usenet was changed anyway.")
    }

    function test_a_later_change_that_was_answered_ends_nothing_and_the_first_reply_settles_nothing_of_it() {
        var store = loadedStore({ status: wireguard("protected") })
        store.switching.limit = 40
        verify(store.useVpn(ovpnId))
        var first = apiClient.ticketOf("switchNetworkProtectionProfile")
        tryCompare(store, "unsettled", true)
        store.switching.limit = 600000
        // the person said yes to the question: another switch is sent, one at a time as before
        verify(store.useVpn(otherId))
        var second = store.switching.ticket
        verify(store.vpnBusy)
        verify(!store.choose("none"))
        verify(store.unsettled)                         // not ended by starting another
        // the second's own answer says nothing about the first
        apiClient.serverSays({ switchResult: applied(otherId), status: statusOf(profile(otherId, "Imported WireGuard", "wireguard_config"), "protected") }, second)
        verify(store.switching.done)
        verify(store.unsettled)
        // the first switch's reply comes late: it ends its own fact, and the row keeps the
        // second's answer
        apiClient.serverSays({ switchResult: blocked("target_profile_disabled", ovpnId) }, first)
        verify(!store.unsettled)
        compare(store.switching.error, "")
    }

    function test_two_changes_given_up_on_are_each_kept_until_their_own_reply() {
        var store = loadedStore({ status: wireguard("protected") })
        store.switching.limit = 40
        verify(store.useVpn(ovpnId))
        var first = apiClient.ticketOf("switchNetworkProtectionProfile")
        tryCompare(store, "unsettled", true)
        verify(store.useVpn(otherId))
        var second = store.switching.ticket
        tryVerify(function() { return !store.switching.busy })
        compare(store.givenUpCount, 2)
        // the second's reply comes: the first may still be going on
        apiClient.serverSays({ switchResult: applied(otherId) }, second)
        verify(store.unsettled)
        compare(store.confirmation(store.vpnQuestion(wgId), false).message, warning + " " + store.vpnQuestion(wgId).body)
        // a status showing either in use ends nothing
        apiClient.take({ status: ovpnInUse() })
        verify(store.unsettled)
        apiClient.serverSays({ switchResult: applied(ovpnId) }, first)
        verify(!store.unsettled)
    }

    function test_two_answers_about_the_same_vpn_cannot_be_told_apart() {
        var store = loadedStore({ status: wireguard("protected") })
        store.switching.limit = 40
        verify(store.useVpn(ovpnId))
        tryCompare(store, "unsettled", true)
        store.switching.limit = 600000
        apiClient.forget()
        verify(store.useVpn(ovpnId))                    // again, for the same VPN
        var second = apiClient.ticketOf("switchNetworkProtectionProfile")
        // the first one's late answer and this one's both land before this one's ticket ends
        apiClient.take({ switchResult: applied(ovpnId) })
        var refused = blocked("profile_switch_post_apply_verification_failed", ovpnId)
        apiClient.take({ switchResult: refused })
        apiClient.answer(undefined, second)
        verify(!store.switching.done)
        compare(store.switching.error, "Elixir could not tell whether the change was made.")
    }

    function test_a_status_showing_the_target_in_use_ends_nothing() {
        var store = loadedStore({ status: wireguard("protected") })
        store.switching.limit = 40
        verify(store.useVpn(ovpnId))
        var sent = apiClient.ticketOf("switchNetworkProtectionProfile")
        tryCompare(store, "unsettled", true)
        // the follow-up never answers; "Check again" (the row's own ticket) does
        var opened = apiClient.beginRequestTicket()
        store.checkAgain()
        apiClient.endRequestTicket(opened)
        apiClient.serverSays({ status: ovpnInUse() }, opened)
        store.checkedAgain()
        compare(store.vpnInUse, ovpnId)
        verify(store.unsettled)                         // in use is written before the switch is done
        verify(!store.vpnBusy)
        apiClient.answer(undefined, sent)
        verify(!store.unsettled)
    }

    function test_a_status_that_came_while_the_change_was_waited_for_ends_nothing() {
        var store = loadedStore({ status: wireguard("protected") })
        store.switching.limit = 60
        verify(store.useVpn(ovpnId))
        apiClient.take({ status: ovpnInUse() })        // written by the server before the switch is done
        tryCompare(store, "unsettled", true)
        wait(20)
        verify(store.unsettled)
    }

    function test_a_load_whose_status_came_although_another_list_failed_counts_the_status() {
        var store = makeStore()
        store.load()
        apiClient.take({ status: warp("protected") })
        apiClient.answer("diagnostics failed", store.loadTicket, "/api/v1/network/protection/warp/diagnostics")
        verify(store.failed)                            // the rows' load did fail
        compare(store.summary, "Protected by the built-in VPN")
        // one whose status itself failed claims nothing
        var other = makeStore()
        other.load()
        apiClient.answer("Connection refused", other.loadTicket, "/api/v1/network/protection/status")
        compare(other.summary, "Could not check download protection")
    }

    function test_a_repair_given_up_on_while_resetting_is_not_ended_by_the_old_status() {
        var store = loadedStore()
        store.repairing.limit = 40
        verify(store.repair())
        tryCompare(store, "unsettled", true)
        verify(!store.vpnBusy)
        // the built-in VPN still shows in use: that does not say the reset is over
        apiClient.take({ status: warp("protected") })
        verify(store.unsettled)
        verify(store.repair())                          // asked again, after the question
        compare(apiClient.sent("resetCloudflareWarpProfile"), 2)
        // signing out forgets it
        apiClient.authToken = ""
        verify(!store.unsettled)
    }

    function test_a_repair_given_up_on_while_switching_back_ends_with_its_own_reply() {
        var store = loadedStore()
        store.repairing.limit = 40
        verify(store.repair())
        apiClient.serverSays({ status: legacyDirect() })      // the reset is answered at once
        compare(store.repairStep, "switch")
        tryCompare(store, "unsettled", true)
        apiClient.take({ status: legacyDirect() })
        verify(store.unsettled)
        apiClient.take({ status: warp("protected") })         // in use, but the switch back may still run
        verify(store.unsettled)
        // the switch back's own reply ends it and says how it went
        apiClient.serverSays({ switchResult: applied("cloudflare-warp") }, apiClient.ticketOf("switchNetworkProtectionProfile"))
        verify(!store.unsettled)
        verify(store.repairing.done)
    }

    // ---- a request for the status or the lists that never answers ----

    function test_a_first_status_look_that_never_answers_says_so_and_can_be_sent_again() {
        var store = makeStore()
        store.loadLimit = 50
        store.loadStatus()
        var first = store.statusTicket
        verify(store.checking)
        tryCompare(store, "statusTicket", 0)
        verify(!store.checking)
        compare(store.summary, "Could not check download protection")
        store.loadStatus()                              // the next look is sent
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 2)
        // the first one's late answer does no harm: it is not this store's request any more
        apiClient.answer(undefined, first)
        verify(store.checking)
        apiClient.serverSays({ status: warp("protected") })
        compare(store.summary, "Protected by the built-in VPN")
    }

    function test_a_first_full_load_that_never_answers_fails_and_try_again_works() {
        var store = makeStore()
        store.loadLimit = 50
        store.load()
        verify(store.loading)
        tryCompare(store, "failed", true)
        verify(!store.loading)
        compare(store.loadTicket, 0)
        compare(store.failure, "The request timed out.")
        store.load()
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 2)
        apiClient.serverSays({ status: warp("protected"), profiles: allProfiles(), diagnostics: diagnostics(), plan: notApplicablePlan() }, store.loadTicket)
        verify(store.loaded)
        verify(!store.failed)
        // a later load that never answers changes nothing a person sees, and the next is sent
        store.load()
        tryCompare(store, "loadTicket", 0)
        verify(store.loaded)
        verify(!store.failed)
        compare(store.summary, "Protected by the built-in VPN")
        store.load()
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 4)
    }

    function test_a_follow_up_that_never_answers_lets_the_next_one_go() {
        var store = loadedStore()
        store.loadLimit = 50
        store.followUp(true, true)
        store.followUp(false, true)                     // waits for the first
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)
        var first = store.followTicket
        tryVerify(function() { return apiClient.sent("fetchDownloadBrokerRoutes") === 2 })
        verify(store.followTicket !== 0 && store.followTicket !== first)
        tryCompare(store, "followTicket", 0)
        store.followUp(true, false)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 2)
    }

    // ---- "Try again" on a failed match ----

    function test_try_again_on_a_match_goes_through_the_same_door_as_the_button() {
        var store = loadedStore({ status: wireguard("protected"), plan: readyPlan() })
        var partner = createTemporaryObject(partnerComponent, host)
        store.partner = partner
        verify(store.matchPort())
        apiClient.answer("probe tcp failed")
        verify(store.matching.offersRetry)
        // a change of the VPN is under way (here in the partner): "Try again" sends nothing
        partner.changing = true
        verify(!store.matching.retry())
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 1)
        partner.changing = false
        // an earlier change may still be going on: "Try again" asks first instead of sending
        store.holdUnsettled("i7")
        var asked = 0
        store.matchAskFirst.connect(function() { asked += 1 })
        verify(store.matching.retry())
        compare(asked, 1)
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 1)
        store.endUnsettled("i7")
        verify(!store.unsettled)
        verify(store.matching.retry())                  // nothing in the way: sent as it is
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 2)
    }

    function test_a_match_given_up_on_is_unsettled_until_its_answer() {
        var store = loadedStore({ status: wireguard("protected"), plan: readyPlan() })
        store.matching.limit = 40
        verify(store.matchPort())
        var sent = apiClient.ticketOf("applyNetworkProtectionListenPortSync")
        tryCompare(store, "unsettled", true)
        verify(!store.vpnBusy)
        apiClient.take({ status: wireguard("protected") })    // a status cannot tell for a match
        verify(store.unsettled)
        apiClient.serverSays({ plan: readyPlan() }, sent)
        verify(!store.unsettled)
        verify(store.matching.done)
    }

    function test_a_repair_does_not_switch_back_over_a_way_chosen_meanwhile() {
        var store = loadedStore()
        verify(store.repair())
        // while it reset, downloads were moved to the person's own apps from elsewhere
        apiClient.serverSays({ status: externalStack() })
        compare(apiClient.sent("switchNetworkProtectionProfile"), 0)
        verify(!store.repairing.busy)
        verify(!store.repairing.done)
        compare(store.repairing.error, "Another way of protecting downloads was chosen in the meantime, so Elixir did not switch back to the built-in VPN.")
        compare(store.way, "own-apps")
    }

    function test_a_switch_reads_only_the_answer_about_its_own_vpn() {
        var store = loadedStore({ status: wireguard("protected") })
        verify(store.useVpn(ovpnId))
        // another switch's answer (the classic screen's, say) lands meanwhile
        apiClient.serverSays({ switchResult: applied("cloudflare-warp") })
        verify(!store.switching.done)
        compare(store.switching.error, "The VPN was not changed.")
        apiClient.answer()                              // the routes asked for after it
        // an answer about the same VPN left from before this press is not this press's either
        apiClient.take({ switchResult: applied(ovpnId) })
        verify(store.useVpn(ovpnId))
        apiClient.answer()
        verify(!store.switching.done)
        compare(store.switching.error, "The VPN was not changed.")
        apiClient.answer()
        // with no answer of its own, what the server says is in use decides
        verify(store.useVpn(ovpnId))
        apiClient.serverSays({ status: statusOf(profile(ovpnId, "Imported OpenVPN", "openvpn_config"), "protected") })
        verify(store.switching.done)
        compare(store.switching.error, "")
    }

    function test_a_switch_that_worked_while_a_list_after_it_failed_is_done() {
        var store = loadedStore({ status: wireguard("protected") })
        verify(store.useVpn(ovpnId))
        apiClient.take({ switchResult: applied(ovpnId), status: statusOf(profile(ovpnId, "Imported OpenVPN", "openvpn_config"), "protected") })
        apiClient.answerFollowUpFailure("diagnostics failed")
        verify(store.switching.done)
        verify(store.switching.stale)
        compare(store.switching.error, "")
        verify(!store.switching.retry())
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)        // never sent a second time
    }

    // ---- what is left from before ----

    function test_a_status_left_from_before_is_not_shown_as_current() {
        apiClient.networkProtectionStatus = warp("protected")             // from an earlier sign-in, or another server
        var store = makeStore()
        compare(store.summary, "")
        compare(store.statusWord, "")
        verify(!store.hasStatus)
        store.loadStatus()
        compare(store.statusWord, "Checking")
        apiClient.answer("Connection refused")
        compare(store.summary, "Could not check download protection")      // the failure is said, not the old words
        compare(store.statusWord, "")
        // once asked for, it counts; signing out forgets that again
        store.loadStatus()
        apiClient.serverSays({ status: warp("protected") })
        compare(store.summary, "Protected by the built-in VPN")
        apiClient.authToken = ""
        compare(store.summary, "")
        compare(store.statusWord, "")
        verify(!store.loaded)
    }

    function test_no_word_a_person_sees_is_a_server_code() {
        var store = loadedStore({ status: warp("blocked", { code: "warp_runtime_pending", title: "t", detail: "d", severity: "critical" }),
                                  diagnostics: diagnostics([event("e1", "warp_profile_reset", "reset")]) })
        var seen = [store.summary, store.statusWord, store.statusWords, store.statusReason, store.coverWords, store.portWords,
                    store.checksWords, store.loadingWords, store.failedWords, store.choosingWords, store.repairQuestion.body,
                    store.wayQuestion("builtin").body, store.wayQuestion("own-apps").body, store.vpnQuestion(wgId).body]
        store.wayOptions.forEach(function(o) { seen.push(o.label, o.help) })
        rows(store.checks).forEach(function(r) { seen.push(r.title, r.resultWords) })
        rows(store.changes).forEach(function(r) { seen.push(r.words, r.resultWords) })
        for (var i = 0; i < seen.length; ++i) {
            verify(!/WARP|egress|binding|route|provider|blocker|registry|_/.test(seen[i]), "jargon in: " + seen[i])
        }
    }
}
