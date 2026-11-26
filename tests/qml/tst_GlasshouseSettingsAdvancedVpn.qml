import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The VPN check-up in Advanced, alone in its group, with its real store, on a stand-in client.
// What it asks for and when, the checks and recent changes in plain words, the repair that asks
// first and says whether the VPN came back, and the port with its "Match now".
TestCase {
    id: testCase
    name: "GlasshouseSettingsAdvancedVpn"
    when: windowShown

    Support.SettingsClient {
        id: apiClient
        // What the server now has, as the real client would hold it.
        function take(change) {
            var c = change || ({})
            var values = ({})
            if (c.status !== undefined) values.networkProtectionStatus = c.status
            if (c.profiles !== undefined) values.networkProtectionProfiles = { profiles: c.profiles }
            if (c.diagnostics !== undefined) values.networkProtectionWarpDiagnostics = c.diagnostics
            if (c.plan !== undefined) values.networkProtectionListenPortSyncPlan = c.plan
            if (c.switchResult !== undefined) values.networkProtectionSwitchResult = c.switchResult
            says(values)
        }
        // ...then the ticket's answer: the oldest, or the one named.
        function serverSays(change, ticket) {
            take(change)
            return answer(undefined, ticket)
        }
    }
    Support.SettingsSession { id: sessionManager }
    Support.SettingsDiscovery { id: serverDiscovery }
    Support.SettingsOnline { id: controlPlaneClient }

    Window {
        id: testWindow
        width: 1280; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: myGroup; Settings.SettingsPane { groupId: "advanced"; Settings.AdvancedVpnPart {} } }
    Component { id: emptyGroup; Settings.SettingsPane {} }
    Component {
        id: pageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            open: "advanced"
            groupSources: ({
                "library": emptyGroup, "playback": emptyGroup, "privacy": emptyGroup, "sources": emptyGroup,
                "people": emptyGroup, "server": emptyGroup, "advanced": myGroup
            })
        }
    }

    // ---- what the server says, in its own shapes (trimmed) ----
    function check(code, status) { return { code: code, status: status, severity: status === "pass" ? "info" : "warning", detail: "Server words about " + code + "." } }
    function profile(id, name, kind, status) {
        return { id: id, name: name, kind: kind, enabled: true, strict: kind !== "external_only" && kind !== "direct",
                 scope: "managed_downloaders", provider: null, gateway_runtime: "", status: status || "unknown" }
    }
    readonly property string wgId: "imported-wireguard-3502fc367d5d593bb063479d28684653"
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
    function legacyDirect() {
        return statusOf(profile("legacy-direct", "Legacy Direct", "direct", "direct"), "direct",
                        { checks: [check("managed_downloaders_detected", "pass"), check("legacy_profile_projection", "pass")] })
    }
    function allProfiles() {
        return [profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp", "protected"),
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
                 previousProfile: profile("legacy-direct", "Legacy Direct", "direct"), targetProfile: profile(target, "", "cloudflare_warp"),
                 checks: [], phases: [], blocker: null }
    }
    function blocked(code) {
        return { operationId: "c1", status: "blocked", applyRequested: true, readyToApply: false, applied: false,
                 previousProfile: profile("legacy-direct", "Legacy Direct", "direct"), targetProfile: profile("cloudflare-warp", "", "cloudflare_warp"),
                 checks: [], phases: [], blocker: { code: code, title: "Server title", detail: "Server detail for " + code + ".", severity: "critical" } }
    }
    function everything(said) {
        return Object.assign({ status: warp("protected"), profiles: allProfiles(), diagnostics: diagnostics(), plan: notApplicablePlan() }, said || ({}))
    }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.homeRole = "owner"
        apiClient.capabilities = ["settings_view", "settings_manage", "library_scan", "live_manage"]
        apiClient.networkProtectionStatus = ({})
        apiClient.networkProtectionProfiles = ({})
        apiClient.networkProtectionWarpDiagnostics = ({})
        apiClient.networkProtectionListenPortSyncPlan = ({})
        apiClient.networkProtectionSwitchResult = ({})
        sessionManager.reset()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    // Answers every ticket still waiting with what the server now has.
    function answerAll(said) {
        apiClient.take(said)
        while (apiClient.waiting.length > 0) {
            apiClient.answer()
        }
    }
    // The page with the Advanced group open and, unless `waiting`, the server's answers in.
    // How downloads are protected is asked once, by the page for its list or by the part, and
    // the part's rows wait for it either way; the page's question about the sources is answered
    // by its ticket.
    function makePage(said, waiting) {
        var page = createTemporaryObject(pageComponent, host)
        verify(page !== null)
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 1)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
        if (apiClient.ticketOf("fetchManagerPreferences") !== 0) {
            apiClient.answer(undefined, apiClient.ticketOf("fetchManagerPreferences"))
        }
        if (waiting !== true) {
            answerAll(everything(said))
            verify(page.protection.loaded)
        }
        waitForRendering(page)
        return page
    }
    function loadTicket() { return apiClient.ticketOf("fetchNetworkProtectionProfiles") }
    function child(item, name) {
        var found = findChild(item, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function group(page) { return findChild(page, "settingsLoader:advanced").item }
    function row(page, name) { return child(group(page), "setting:" + name) }
    function bring(page, name) {
        verify(group(page).reveal(name), name + " can be brought into sight")
        waitForRendering(page)
    }
    function sheetOpen(page) { tryVerify(function() { return page.sheet.opened }) }
    function sheetClosed(page) { tryVerify(function() { return !page.sheet.visible }) }
    function lines(list, prefix) {
        var out = []
        var kids = list.children
        for (var i = 0; i < kids.length; ++i) {
            if (String(kids[i].objectName).indexOf(prefix) === 0) {
                out.push(kids[i])
            }
        }
        out.sort(function(a, b) { return a.y - b.y })
        return out
    }

    readonly property var names: ["advanced.checks", "advanced.changes", "advanced.repair", "advanced.port", "advanced.port-match"]

    // ---- loading ----

    function test_the_part_asks_once_when_shown_and_shows_nothing_made_up_meanwhile() {
        var page = makePage(undefined, true)
        compare(apiClient.sent("fetchNetworkProtectionWarpDiagnostics"), 1)
        compare(apiClient.sent("fetchNetworkProtectionListenPortSyncPlan"), 1)
        compare(apiClient.outsideTickets, 0)
        // the part's three under its one ticket; the status is asked once, by the page or the part
        compare(apiClient.ticketOf("fetchNetworkProtectionWarpDiagnostics"), loadTicket())
        compare(apiClient.ticketOf("fetchNetworkProtectionListenPortSyncPlan"), loadTicket())
        for (var i = 0; i < names.length; ++i) {
            verify(!row(page, names[i]).visible, names[i] + " waits for the server")
        }
        verify(!child(group(page), "section:vpn-check-up").visible)
        var notice = child(group(page), "loadNotice")
        tryVerify(function() { return notice.visible })                     // after a moment, so a quick answer shows nothing
        tryVerify(function() { return child(notice, "loadNoticeLoading").visible })
        compare(child(notice, "loadNoticeLoading").text, "Checking how downloads are protected…")
        answerAll(everything())
        verify(!notice.visible)
        verify(child(group(page), "section:vpn-check-up").visible)
        verify(row(page, "advanced.checks").visible)
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 1)
        compare(apiClient.sent("resetCloudflareWarpProfile"), 0)          // showing the check-up changes nothing
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 0)
    }

    function test_a_first_load_that_fails_says_so_and_can_be_tried_again() {
        var page = makePage(undefined, true)
        apiClient.answer("Connection refused", loadTicket())
        var notice = child(group(page), "loadNotice")
        verify(notice.failed)
        compare(child(notice, "loadNoticeFailed").text, "Could not check how downloads are protected. The server did not answer.")
        verify(!row(page, "advanced.checks").visible)
        waitForRendering(page)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 2)
        verify(child(notice, "loadNoticeAgain").busy)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 2)       // busy: a second press asks nothing
        answerAll(everything())
        verify(!notice.visible)
        verify(row(page, "advanced.checks").visible)
    }

    function test_a_hidden_part_asks_for_nothing_and_asks_again_when_shown() {
        var page = makePage()
        page.visible = false
        apiClient.take({ status: externalStack() })                          // changed elsewhere
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 1)
        page.visible = true
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 2)         // back in sight: asked again
        verify(row(page, "advanced.checks").visible)                         // and still shown meanwhile
        verify(!child(group(page), "loadNotice").visible)
        apiClient.answer("The server is busy", loadTicket())                 // a failed refresh takes nothing away
        verify(row(page, "advanced.checks").visible)
        verify(!child(group(page), "loadNotice").visible)
        page.openGroup("people")
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 2)
        page.openGroup("advanced")
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 3)
        page.openGroup("advanced")
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 3)
    }

    // ---- the checks ----

    function test_the_checks_are_listed_worst_first_in_plain_words() {
        var page = makePage({ status: warp("blocked", { code: "warp_runtime_pending", title: "t", detail: "d", severity: "critical" }),
                              diagnostics: diagnostics([], [check("warp_runtime_health", "fail"), check("warp_enrollment_present", "pass"), check("brand_new_check", "unknown")]) })
        var checks = row(page, "advanced.checks")
        verify(checks.stacked)
        compare(child(checks, "rowDetail").text, "1 check failed, 1 check needs a look.")
        compare(checks.detailTone, "bad")
        var shown = lines(child(checks, "checksList"), "check:")
        compare(shown.map(function(l) { return l.objectName }),
                ["check:warp_runtime_health", "check:brand_new_check", "check:torrent_reachability_no_forwarded_port",
                 "check:managed_downloaders_detected", "check:kill_switch", "check:warp_enrollment_present"])
        compare(shown[0].title, "The built-in VPN is running")
        compare(child(shown[0], "checkResult").text, "Failed")
        compare(child(shown[0], "checkResult").tone, "bad")
        // a check the server could not tell needs a look, and its line says so
        compare(shown[1].title, "Another of Elixir's checks")
        compare(child(shown[1], "checkResult").text, "Needs a look")
        compare(child(shown[1], "checkResult").tone, "attention")
        compare(shown[1].detail, "The server could not tell.")
        // slower torrents with the built-in VPN are not a privacy problem, and nothing can be
        // done: a quiet grey word, never "Passed"
        compare(shown[2].title, "Incoming connections for torrents")
        compare(child(shown[2], "checkResult").text, "No port")
        compare(child(shown[2], "checkResult").tone, "quiet")
        compare(shown[2].detail, "The built-in VPN gives no port, so torrents may be slower. There is nothing to set.")
        compare(child(shown[4], "checkResult").text, "Passed")
        compare(child(shown[4], "checkResult").tone, "good")
        verify(shown[0].first)
        verify(!shown[1].first)
        for (var i = 0; i < shown.length; ++i) {
            verify(shown[i].detail.indexOf("Server words") < 0 && shown[i].title.indexOf("Server words") < 0)   // never the server's sentence
            verify(["Passed", "Needs a look", "Failed", "No port"].indexOf(child(shown[i], "checkResult").text) >= 0)
            compare(shown[i].width, checks.innerWidth)
        }
        verify(!child(checks, "checksNone").visible)
        // the server says things are fine now: the same list, updated in place
        apiClient.take({ status: wireguard("protected") })
        shown = lines(child(checks, "checksList"), "check:")
        compare(shown.length, 3)
        compare(child(checks, "rowDetail").text, "All 3 checks passed.")
        compare(checks.detailTone, "good")
        apiClient.take({ status: statusOf(profile(wgId, "x", "wireguard_config"), "blocked", { checks: [check("leak_check", "warn")] }) })
        compare(child(checks, "rowDetail").text, "1 check needs a look.")
        compare(child(lines(child(checks, "checksList"), "check:")[0], "checkResult").text, "Needs a look")
        compare(checks.detailTone, "attention")
        // none at all
        apiClient.take({ status: statusOf(profile(wgId, "x", "wireguard_config"), "protected", { checks: [] }) })
        compare(lines(child(checks, "checksList"), "check:").length, 0)
        verify(child(checks, "checksNone").visible)
        compare(child(checks, "checksNone").text, "No checks have been run yet.")
        verify(!child(checks, "rowDetail").visible)
    }

    // ---- the recent changes ----

    function test_the_recent_changes_are_listed_with_whether_they_worked() {
        var events = [
            event("e1", "switch", "applied", { targetProfileId: wgId }, "2026-11-18T20:40:00Z"),
            event("e2", "first_run_setup", "blocked"),
            event("e3", "something_else", "odd")
        ]
        var page = makePage({ diagnostics: diagnostics(events) })
        var changes = row(page, "advanced.changes")
        verify(changes.stacked)
        var shown = lines(child(changes, "changesList"), "change:")
        compare(shown.length, 3)
        compare(shown[0].title, "Switched to “My own VPN file”")
        compare(shown[0].detail, Qt.formatDateTime(new Date("2026-11-18T20:40:00Z"), "d MMM, HH:mm"))
        compare(child(shown[0], "changeResult").text, "Worked")
        compare(child(shown[0], "changeResult").tone, "good")
        compare(shown[1].title, "Changed how downloads are protected")
        compare(child(shown[1], "changeResult").text, "Did not work")
        compare(child(shown[1], "changeResult").tone, "bad")
        compare(shown[2].title, "Changed the VPN setup")
        verify(!child(shown[2], "changeResult").visible)                    // no word made up for an unknown result
        verify(!child(changes, "changesNone").visible)
        apiClient.take({ diagnostics: diagnostics([]) })
        compare(lines(child(changes, "changesList"), "change:").length, 0)
        verify(child(changes, "changesNone").visible)
        compare(child(changes, "changesNone").text, "No changes yet.")
    }

    // ---- the repair ----

    function test_the_repair_asks_first_and_refusing_sends_nothing() {
        var page = makePage()
        var repair = row(page, "advanced.repair")
        verify(repair.visible)
        var button = child(repair, "repairVpn")
        compare(button.text, "Repair…")
        bring(page, "advanced.repair")
        mouseClick(button)
        sheetOpen(page)
        compare(child(page.sheet.contentItem, "confirmTitle").text, "Repair the built-in VPN?")
        compare(child(page.sheet.contentItem, "confirmMessage").text,
                "Elixir resets the built-in VPN and switches back to it. Until it is back, which can take a minute, it protects nothing.")
        compare(child(page.sheet.contentItem, "confirmAccept").text, "Repair")
        verify(page.sheet.destructive)
        mouseClick(child(page.sheet.contentItem, "confirmCancel"))
        sheetClosed(page)
        compare(apiClient.sent("resetCloudflareWarpProfile"), 0)
        verify(!button.busy)
        verify(!child(repair, "rowDetail").visible)
    }

    function test_the_repair_resets_switches_back_and_says_the_vpn_is_back() {
        var page = makePage()
        page.protection.repairing.doneFor = 100                             // "Repaired" for a moment, kept short here
        var repair = row(page, "advanced.repair")
        var button = child(repair, "repairVpn")
        bring(page, "advanced.repair")
        mouseClick(button)
        sheetOpen(page)
        mouseClick(child(page.sheet.contentItem, "confirmAccept"))
        sheetClosed(page)
        compare(apiClient.sent("resetCloudflareWarpProfile"), 1)
        compare(JSON.stringify(apiClient.last("resetCloudflareWarpProfile").args), JSON.stringify([true]))
        compare(apiClient.outsideTickets, 0)
        verify(button.busy)
        compare(button.text, "Repairing…")
        compare(child(repair, "rowDetail").text, "Resetting the built-in VPN…")
        mouseClick(button)                                                  // busy: no second question, nothing sent
        wait(50)
        verify(!page.sheet.visible)
        compare(apiClient.sent("resetCloudflareWarpProfile"), 1)
        // the reset leaves it off; the store switches back by itself
        apiClient.serverSays({ status: legacyDirect() }, apiClient.ticketOf("resetCloudflareWarpProfile"))
        verify(repair.visible)                                              // still there mid-repair
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)
        compare(JSON.stringify(apiClient.last("switchNetworkProtectionProfile").args), JSON.stringify(["cloudflare-warp", true]))
        verify(button.busy)
        verify(!button.done)
        compare(child(repair, "rowDetail").text, "Starting the built-in VPN again. This can take a minute…")
        apiClient.serverSays({ switchResult: applied("cloudflare-warp"), status: warp("protected") }, apiClient.ticketOf("switchNetworkProtectionProfile"))
        verify(!button.busy)
        verify(button.done)
        compare(button.text, "Repaired")
        compare(child(repair, "rowDetail").text, "The built-in VPN is back.")
        compare(repair.detailTone, "good")
        verify(!child(repair, "rowSaved").visible)                          // the button says it; the row does not say it twice
        verify(!child(repair, "rowProblem").visible)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)             // the store asks for what the switch moved
        tryCompare(button, "text", "Repair…")
        compare(child(repair, "rowDetail").text, "The built-in VPN is back.")   // said until the next repair
    }

    function test_a_repair_that_did_not_bring_it_back_stays_with_the_reason() {
        var page = makePage()
        var repair = row(page, "advanced.repair")
        var button = child(repair, "repairVpn")
        bring(page, "advanced.repair")
        mouseClick(button)
        sheetOpen(page)
        mouseClick(child(page.sheet.contentItem, "confirmAccept"))
        sheetClosed(page)
        apiClient.serverSays({ status: legacyDirect() }, apiClient.ticketOf("resetCloudflareWarpProfile"))
        apiClient.serverSays({ switchResult: blocked("warp_runtime_unavailable") }, apiClient.ticketOf("switchNetworkProtectionProfile"))
        verify(repair.visible)                                              // the built-in VPN is not in use, and the row stays
        verify(!button.busy)
        verify(!button.done)
        compare(button.text, "Repair…")
        compare(child(repair, "rowProblemText").text, "The built-in VPN was reset but has not come back. The built-in VPN could not start.")
        verify(!child(repair, "rowDetail").visible)                         // never "is back"
        apiClient.answer(undefined, apiClient.ticketOf("fetchDownloadBrokerRoutes"))
        // no "Try again": that would repeat a drastic change without asking; "Repair…" asks
        verify(!child(repair, "rowTryAgain").visible)
        waitForRendering(page)
        mouseClick(button)
        sheetOpen(page)
        mouseClick(child(page.sheet.contentItem, "confirmAccept"))
        sheetClosed(page)
        compare(apiClient.sent("resetCloudflareWarpProfile"), 2)
        verify(button.busy)
        apiClient.serverSays({ status: legacyDirect() }, apiClient.ticketOf("resetCloudflareWarpProfile"))
        compare(apiClient.sent("switchNetworkProtectionProfile"), 2)
        apiClient.answer("probe failed", apiClient.ticketOf("switchNetworkProtectionProfile"))
        compare(child(repair, "rowProblemText").text, "The built-in VPN was reset but has not come back. The server said: \u201Cprobe failed\u201D.")
        // choosing another way ends it
        apiClient.take({ status: externalStack() })
        verify(!repair.visible)
    }

    function test_a_failed_reset_says_so_and_does_not_switch() {
        var page = makePage()
        var repair = row(page, "advanced.repair")
        bring(page, "advanced.repair")
        mouseClick(child(repair, "repairVpn"))
        sheetOpen(page)
        mouseClick(child(page.sheet.contentItem, "confirmAccept"))
        sheetClosed(page)
        apiClient.answer("upserting the profile", apiClient.ticketOf("resetCloudflareWarpProfile"))
        compare(child(repair, "rowProblemText").text, "Could not repair the built-in VPN. The server said: \u201Cupserting the profile\u201D.")
        verify(!child(repair, "rowTryAgain").visible)                       // it would reset again without asking
        compare(apiClient.sent("switchNetworkProtectionProfile"), 0)
        verify(repair.visible)
        verify(!child(repair, "rowDetail").visible)
    }

    function test_the_repair_waits_while_another_change_of_the_vpn_runs() {
        var page = makePage()
        var repair = row(page, "advanced.repair")
        var button = child(repair, "repairVpn")
        var width = button.width
        verify(button.enabled)
        // a VPN of your own is being switched to, from Downloads & privacy
        verify(page.protection.useVpn(wgId))
        verify(!button.enabled)
        bring(page, "advanced.repair")
        mouseClick(button)
        wait(30)
        verify(!page.sheet.visible)
        compare(apiClient.sent("resetCloudflareWarpProfile"), 0)
        apiClient.serverSays({ switchResult: applied("cloudflare-warp"), status: warp("protected") }, apiClient.ticketOf("switchNetworkProtectionProfile"))
        verify(button.enabled)
        // while it repairs, its button keeps one width though its words change
        mouseClick(button)
        sheetOpen(page)
        mouseClick(child(page.sheet.contentItem, "confirmAccept"))
        sheetClosed(page)
        compare(button.text, "Repairing…")
        compare(button.width, width)
    }

    function test_the_repair_is_offered_only_while_the_built_in_vpn_is_in_use() {
        var page = makePage({ status: wireguard("protected") })
        verify(!row(page, "advanced.repair").visible)
        apiClient.take({ status: warp("protected") })
        verify(row(page, "advanced.repair").visible)
        compare(apiClient.sent("resetCloudflareWarpProfile"), 0)
    }

    // ---- the port ----

    function test_the_port_is_the_one_typed_and_match_now_sets_it() {
        var page = makePage({ status: wireguard("protected"), plan: readyPlan() })
        var port = row(page, "advanced.port")
        compare(child(port, "rowDetail").text, "Port 47213, as you entered it when you added your VPN. Elixir cannot test whether it is open.")
        var match = row(page, "advanced.port-match")
        verify(match.visible)
        var button = child(match, "matchPort")
        compare(button.text, "Match now")
        bring(page, "advanced.port-match")
        mouseClick(button)
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 1)
        compare(JSON.stringify(apiClient.last("applyNetworkProtectionListenPortSync").args), JSON.stringify([]))
        compare(apiClient.outsideTickets, 0)
        verify(button.busy)
        compare(button.text, "Matching…")
        tryCompare(child(match, "rowDetail"), "text", "Matching the port. This can take up to a minute and a half…")
        verify(child(match, "rowDetail").visible)
        mouseClick(button)
        button.forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 1)   // neither a click nor the keyboard sends it twice
        apiClient.serverSays({ plan: readyPlan() }, apiClient.ticketOf("applyNetworkProtectionListenPortSync"))
        verify(!button.busy)
        verify(button.done)
        compare(button.text, "Matched")
        verify(!child(match, "rowDetail").visible)
        verify(!child(match, "rowSaved").visible)
        verify(!child(match, "rowProblem").visible)
        verify(match.visible)                                                // the server stays ready: the button stays
    }

    function test_a_match_that_did_not_happen_says_why_beside_its_row() {
        var page = makePage({ status: wireguard("protected"), plan: readyPlan() })
        var match = row(page, "advanced.port-match")
        var button = child(match, "matchPort")
        bring(page, "advanced.port-match")
        mouseClick(button)
        apiClient.answer("probe tcp failed", apiClient.ticketOf("applyNetworkProtectionListenPortSync"))
        compare(child(match, "rowProblemText").text, "Could not match Elixir's downloader to the port. The server said: \u201Cprobe tcp failed\u201D.")
        verify(!button.done)
        compare(button.text, "Match now")
        waitForRendering(page)
        mouseClick(child(match, "rowTryAgain"))
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 2)
        // the server is no longer ready: not matched, and the reason stays beside the row
        apiClient.serverSays({ plan: notApplicablePlan() }, apiClient.ticketOf("applyNetworkProtectionListenPortSync"))
        verify(match.visible)
        compare(child(match, "rowProblemText").text, "Not matched. There is no port to match.")
        verify(!button.enabled)                                              // nothing to match now
        mouseClick(button)
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 2)
        compare(child(row(page, "advanced.port"), "rowDetail").text,
                "Port 47213, as you entered it when you added your VPN. Elixir cannot test whether it is open.")
    }

    function test_match_now_rests_while_a_change_of_the_vpn_runs() {
        var page = makePage({ status: wireguard("protected"), plan: readyPlan() })
        var match = row(page, "advanced.port-match")
        var button = child(match, "matchPort")
        verify(button.enabled)
        // a switch from elsewhere is out
        verify(page.protection.useVpn("cloudflare-warp"))
        verify(!button.enabled)
        bring(page, "advanced.port-match")
        mouseClick(button)
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 0)
        apiClient.serverSays({ switchResult: applied("cloudflare-warp"), status: wireguard("protected") }, apiClient.ticketOf("switchNetworkProtectionProfile"))
        verify(button.enabled)
        // a match is out: no switch may start, and the match's own button stays busy
        mouseClick(button)
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 1)
        verify(button.enabled)
        verify(button.busy)
        verify(!page.protection.useVpn("cloudflare-warp"))
    }

    readonly property string unsettledWords: "An earlier change got no answer and may still be going on."
    readonly property string warning: "An earlier change got no answer and may still be going on. Starting another now can leave downloads unprotected for a while."

    function test_a_repair_given_up_on_says_it_may_still_be_going_on() {
        var page = makePage()
        page.protection.repairing.limit = 40
        var repair = row(page, "advanced.repair")
        var button = child(repair, "repairVpn")
        verify(page.protection.repair())
        tryVerify(function() { return page.protection.unsettled })
        compare(child(repair, "rowDetail").text, unsettledWords)
        compare(repair.detailTone, "")                                       // said quietly
        // nothing is shut: "Repair…" asks first, and its question says so first
        verify(button.enabled)
        bring(page, "advanced.repair")
        mouseClick(button)
        sheetOpen(page)
        compare(child(page.sheet.contentItem, "confirmMessage").text, warning + " " + page.protection.repairQuestion.body)
        compare(child(page.sheet.contentItem, "confirmAccept").text, "Repair")
        verify(page.sheet.destructive)
        mouseClick(child(page.sheet.contentItem, "confirmCancel"))
        sheetClosed(page)
        compare(apiClient.sent("resetCloudflareWarpProfile"), 1)
        // a status that only shows the built-in VPN as before ends nothing: the reset may still run
        apiClient.serverSays({ status: warp("protected") }, apiClient.ticketOf("fetchNetworkProtectionStatus"))
        verify(page.protection.unsettled)
        compare(child(repair, "rowDetail").text, unsettledWords)
        // the reset's late answer ends it, and says how it went
        apiClient.answer(undefined, apiClient.ticketOf("resetCloudflareWarpProfile"))
        verify(!page.protection.unsettled)
        compare(child(repair, "rowProblemText").text, "The built-in VPN was reset but has not come back.")
        verify(!child(repair, "rowDetail").visible)
    }

    function test_match_now_asks_first_while_an_earlier_change_may_still_be_going_on() {
        var page = makePage({ status: wireguard("protected"), plan: readyPlan() })
        var match = row(page, "advanced.port-match")
        var button = child(match, "matchPort")
        // a switch from Downloads & privacy got no answer
        page.protection.switching.limit = 40
        verify(page.protection.useVpn("cloudflare-warp"))
        tryVerify(function() { return page.protection.unsettled })
        verify(button.enabled)
        compare(button.text, "Match now…")
        compare(child(match, "rowDetail").text, unsettledWords)
        bring(page, "advanced.port-match")
        mouseClick(button)
        sheetOpen(page)
        compare(child(page.sheet.contentItem, "confirmTitle").text, "Match the port now?")
        compare(child(page.sheet.contentItem, "confirmMessage").text, warning)
        compare(child(page.sheet.contentItem, "confirmAccept").text, "Match now")
        verify(page.sheet.destructive)
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 0)
        mouseClick(child(page.sheet.contentItem, "confirmAccept"))
        sheetClosed(page)
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 1)
        // it fails; "Try again" goes through the same door: it asks first too
        apiClient.answer("probe tcp failed", apiClient.ticketOf("applyNetworkProtectionListenPortSync"))
        verify(page.protection.unsettled)                                   // a failed request is no answer about the switch
        waitForRendering(page)
        mouseClick(child(match, "rowTryAgain"))
        sheetOpen(page)
        compare(child(page.sheet.contentItem, "confirmMessage").text, warning)
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 1)
        mouseClick(child(page.sheet.contentItem, "confirmCancel"))
        sheetClosed(page)
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 1)
        // the switch's late answer ends it: the button is plain again
        apiClient.serverSays({ switchResult: applied("cloudflare-warp"), status: warp("protected") }, apiClient.ticketOf("switchNetworkProtectionProfile"))
        verify(!page.protection.unsettled)
        compare(button.text, "Match now")
    }

    function test_a_known_port_the_server_cannot_set_yet_shows_why() {
        var page = makePage({ status: wireguard("protected"), plan: { status: "blocked", targetPort: 47213, detail: "Server words." } })
        var match = row(page, "advanced.port-match")
        verify(match.visible)                                                // shown whenever a port is known
        var button = child(match, "matchPort")
        verify(!button.enabled)
        compare(child(match, "rowDetail").text, "Protection has a problem, or Elixir's downloader was not found.")
        bring(page, "advanced.port-match")
        mouseClick(button)
        compare(apiClient.sent("applyNetworkProtectionListenPortSync"), 0)
        apiClient.take({ plan: readyPlan() })
        verify(button.enabled)
        verify(!child(match, "rowDetail").visible)
    }

    function test_without_a_port_there_is_nothing_to_match() {
        var page = makePage()
        compare(child(row(page, "advanced.port"), "rowDetail").text, "The built-in VPN gives no port, so torrents may be slower.")
        verify(!row(page, "advanced.port-match").visible)
        apiClient.take({ status: statusOf(profile(wgId, "x", "wireguard_config"), "protected") })
        compare(child(row(page, "advanced.port"), "rowDetail").text, "No port was entered when this VPN was added.")
        apiClient.take({ status: externalStack() })
        compare(child(row(page, "advanced.port"), "rowDetail").text, "Not used: Elixir's torrents do not go through a VPN of yours.")
        verify(!row(page, "advanced.port-match").visible)
    }

    // ---- who sees it ----

    function test_an_admin_who_is_not_the_owner_has_the_check_up() {
        apiClient.homeRole = "admin"
        apiClient.capabilities = ["settings_view", "settings_manage"]
        var page = makePage({ plan: readyPlan() })
        for (var i = 0; i < names.length; ++i) {
            verify(row(page, names[i]).visible, names[i])
        }
    }

    function test_a_viewer_neither_sees_nor_asks_for_the_check_up() {
        apiClient.capabilities = ["settings_view"]
        apiClient.homeRole = "member"
        var page = createTemporaryObject(pageComponent, host)
        verify(page !== null)
        wait(50)
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 0)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 0)
        var loader = findChild(page, "settingsLoader:advanced")
        if (loader !== null && loader.item !== null) {
            for (var i = 0; i < names.length; ++i) {
                verify(!row(page, names[i]).visible, names[i])
            }
            verify(!child(loader.item, "loadNotice").visible)
            verify(!child(loader.item, "section:vpn-check-up").visible)
        }
    }

    // ---- the words ----

    function test_the_rows_carry_the_words_of_the_index() {
        var page = makePage({ plan: readyPlan() })                          // the built-in VPN in use, and a port to match
        var sections = page.index.group("advanced").sections
        var listed = []
        for (var s = 0; s < sections.length; ++s) {
            if (sections[s].id === "vpn-check-up") {
                listed = sections[s].rows
            }
        }
        compare(listed, names)
        for (var i = 0; i < names.length; ++i) {
            var one = row(page, names[i])
            verify(one.visible, names[i] + " is shown")
            compare(one.title, page.index.row(names[i]).title)
            compare(one.help, page.index.row(names[i]).help)
        }
        compare(child(child(group(page), "section:vpn-check-up"), "sectionNote").visible, false)
        verify(row(page, "advanced.port-match").last)                       // the last row leaves off the dividing line
        verify(!row(page, "advanced.port").last)
    }
}
