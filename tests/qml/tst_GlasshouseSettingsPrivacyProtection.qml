import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The Protection section of Downloads & privacy, alone in its group, with the real stores on a
// stand-in client. What it asks for and when, the words of each state, that every change asks
// first and sends once, that a control waits for the server before it moves, and the steps of
// adding a VPN of your own.
TestCase {
    id: testCase
    name: "GlasshouseSettingsPrivacyProtection"
    when: windowShown

    Support.SettingsClient { id: apiClient }
    Support.SettingsSession { id: sessionManager }
    Support.SettingsDiscovery { id: serverDiscovery }
    Support.SettingsOnline { id: controlPlaneClient }

    Window {
        id: testWindow
        width: 1280; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: myGroup; Settings.SettingsPane { groupId: "privacy"; Settings.PrivacyProtectionPart { objectName: "protectionPart"; checkPatience: 60 } } }
    Component { id: emptyGroup; Settings.SettingsPane {} }
    Component {
        id: pageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            open: "privacy"
            groupSources: ({
                "library": emptyGroup, "playback": emptyGroup, "privacy": myGroup, "sources": emptyGroup,
                "people": emptyGroup, "server": emptyGroup, "advanced": emptyGroup
            })
        }
    }

    // ---- the server's answers, in the shapes of standin/fixtures/S04 (trimmed) ----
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
            torrent_reachability: { state: "not_applicable", can_accept_inbound: false, listen_port: null, forwarded_port: null, detail: "" },
            managed_downloaders: { qbittorrent: true, nzbget: true, external_count: 0 },
            active_profile: active, checks: [check("managed_downloaders_detected", "pass")], blocker: null
        }
        return Object.assign(out, extra || ({}))
    }
    function warp(state, blocker) {
        return statusOf(profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp", state === "protected" ? "protected" : "blocked"), state, {
            protected_apps: state === "protected" ? ["qbittorrent", "nzbget"] : [],
            checks: [check("managed_downloaders_detected", "pass"), check("warp_runtime_health", state === "protected" ? "pass" : "fail")],
            blocker: blocker || null
        })
    }
    function wireguard(state) {
        return statusOf(profile(wgId, "My own VPN file", "wireguard_config", state), state, { protected_apps: ["qbittorrent"] })
    }
    function externalStack() { return statusOf(profile("external-only", "Existing Download Stack", "external_only"), "unknown") }
    function legacyDirect() { return statusOf(profile("legacy-direct", "Legacy Direct", "direct", "direct"), "direct") }
    function vpnProfiles() {
        return [profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp", "protected"),
                profile(ovpnId, "Office VPN", "openvpn_config", "blocked"),
                profile(wgId, "My own VPN file", "wireguard_config"),
                profile("external-only", "Existing Download Stack", "external_only")]
    }
    function onlyBuiltIn() { return [profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp", "protected")] }
    function plan() { return { status: "not_applicable", targetPort: null, detail: "" } }
    function diagnostics() { return { checks: [check("warp_runtime_health", "pass")], blocker: null, recentEvents: [] } }
    function applied(target) {
        return { operationId: "b06489ea", status: "applied", applyRequested: true, readyToApply: true, applied: true,
                 previousProfile: profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp"), targetProfile: profile(target, "", "wireguard_config"),
                 checks: [], phases: [], blocker: null }
    }
    function blocked(code, target) {
        return { operationId: "c1", status: "blocked", applyRequested: true, readyToApply: false, applied: false,
                 previousProfile: profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp"), targetProfile: profile(target || "x", "", "wireguard_config"),
                 checks: [], phases: [], blocker: { code: code, title: "Server title", detail: "Server detail.", severity: "critical" } }
    }
    function preset(id, name, provider, methods, forwarding) {
        return { id: id, name: name, provider: provider, profileKinds: [], gatewayRuntimes: [], importMethods: methods, portForwarding: forwarding, notes: ["A note."] }
    }
    function presets() {
        return { presets: [
            preset("cloudflare-warp", "Cloudflare WARP", "cloudflare", ["one_click_enrollment"], "unsupported"),
            preset("custom-wireguard", "Custom WireGuard", "custom", ["paste_conf"], "manual"),
            preset("custom-openvpn", "Custom OpenVPN", "custom", ["upload_ovpn", "username_password"], "manual"),
            preset("tidewall", "Tidewall Access", "tidewall", ["provider_preset", "openvpn_conf"], "provider_api"),
            preset("harbourvpn", "Harbour VPN", "harbourvpn", ["provider_preset", "wireguard_conf", "openvpn_conf"], "provider_api")
        ] }
    }
    function importCheck(code, status) { return { code: code, status: status, severity: "info", detail: "Server words." } }
    function wireGuardAdded() {
        return { profile: { id: wgId, name: "Home VPN", kind: "wireguard_config", status: "unknown" },
                 checks: [importCheck("wireguard_private_key", "pass"), importCheck("wireguard_dns", "warn")], blocker: null }
    }
    function openVpnMissingLogin() {
        return { profile: { id: ovpnId, name: "Office VPN", kind: "openvpn_config", status: "blocked" },
                 checks: [importCheck("openvpn_remote", "pass"), importCheck("openvpn_auth_credentials", "fail")],
                 blocker: { code: "openvpn_auth_credentials_failed", title: "t", detail: "d", severity: "critical" } }
    }
    readonly property string wireGuardText: "[Interface]\nPrivateKey = abc\nAddress = 10.2.0.2/32\n[Peer]\nPublicKey = def\nEndpoint = 203.0.113.5:51820\n"
    readonly property string openVpnText: "client\ndev tun\nremote vpn.example.net 1194\nauth-user-pass\n"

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
        apiClient.networkProtectionProviderPresets = ({})
        apiClient.networkProtectionImportResult = ({})
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    // The page with the group open. Unless `waiting`, the part's two loads are answered with
    // `said` (status and profiles), and the note of calls starts afresh.
    function makePage(said, waiting) {
        var page = createTemporaryObject(pageComponent, host)
        verify(page !== null)
        var sources = apiClient.ticketOf("fetchManagerPreferences")
        if (sources !== 0) apiClient.answer(undefined, sources)          // the page's own list
        verify(page.protection.loadTicket !== 0, "the part asks when it comes into sight")
        verify(page.vpnImport.loadTicket !== 0)
        if (waiting !== true) {
            answerLoads(page, said)
            apiClient.forget()
        }
        waitForRendering(page, 1000)
        return page
    }
    function answerLoads(page, said) {
        var s = said || ({})
        apiClient.says({
            networkProtectionStatus: s.status || warp("protected"),
            networkProtectionProfiles: { profiles: s.profiles || vpnProfiles() },
            networkProtectionWarpDiagnostics: diagnostics(),
            networkProtectionListenPortSyncPlan: plan(),
            networkProtectionProviderPresets: presets()
        })
        // the page's own check of the status, and the part's two loads
        while (apiClient.answer() !== 0) {}
        verify(page.protection.loaded)
        verify(page.vpnImport.loaded)
    }
    function child(item, name) {
        var found = findChild(item, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function group(page) { return findChild(page, "settingsLoader:privacy").item }
    function row(page, name) { return child(group(page), "setting:" + name) }
    function args(name) { return JSON.stringify(apiClient.last(name).args) }
    function bring(page, name) {
        verify(group(page).reveal(name), name + " is shown")
        waitForRendering(page, 1000)
    }
    // The question asked first: its words, then the person's answer.
    function question(page) {
        tryVerify(function() { return page.sheet.opened })
        return { title: child(page.sheet.contentItem, "confirmTitle").text, message: child(page.sheet.contentItem, "confirmMessage").text,
                 confirm: child(page.sheet.contentItem, "confirmAccept").text }
    }
    function answerQuestion(page, yes) {
        var button = child(page.sheet.contentItem, yes ? "confirmAccept" : "confirmCancel")
        waitForRendering(button, 1000)
        mouseClick(button)
        tryVerify(function() { return !page.sheet.visible })
    }
    function sheet(page) { return child(group(page), "addVpnSheet") }
    function inSheet(page, name) { return child(sheet(page).contentItem, name) }
    // A click in the middle of a field's box, below its label, as a person would aim it.
    function clickField(field) {
        waitForRendering(field, 1000)
        mouseClick(field, field.width / 2, field.height - field.fieldH / 2 - (field.error !== "" ? 22 : 0))
        tryVerify(function() { return field.focused })
    }
    // Presses a button on the sheet once the sheet has settled after the last change.
    function press(page, name) {
        var button = inSheet(page, name)
        verify(button.visible, name + " is shown")
        waitForRendering(button, 1000)
        mouseClick(button)
    }
    function pick(select, value) {
        select.openMenu()
        tryVerify(function() { return select.open })
        var panel = findChild(select.Overlay.overlay, "selectPanel")
        verify(panel !== null)
        panel.picked(select.indexOfValue(value))
        tryVerify(function() { return !select.menuShowing })
        tryVerify(function() { return !panel.visible })                 // gone, so a click lands on what is under it
    }

    // ---- asking ----

    function test_the_part_asks_when_shown_and_shows_nothing_made_up_meanwhile() {
        var page = makePage(undefined, true)
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 1)
        compare(apiClient.sent("fetchNetworkProtectionWarpDiagnostics"), 1)
        compare(apiClient.sent("fetchNetworkProtectionListenPortSyncPlan"), 1)
        compare(apiClient.sent("fetchNetworkProtectionProviderPresets"), 1)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)      // once: the page's own check waits on the part's
        compare(apiClient.outsideTickets, 0)
        verify(!child(group(page), "section:protection").visible)
        verify(!row(page, "privacy.status").visible)
        var notice = child(group(page), "loadNotice")
        tryVerify(function() { return child(notice, "loadNoticeLoading").visible })
        compare(child(notice, "loadNoticeLoading").text, "Checking how downloads are protected…")
        answerLoads(page)
        verify(!notice.visible)
        verify(row(page, "privacy.status").visible)
        verify(row(page, "privacy.way").visible)
    }

    // A load the server refused says the refusal itself, once, in place of the "Could not"
    // line; "Try again" stays. Any other failure keeps its "Could not" line.
    function test_a_refused_first_load_says_the_refusal_instead_data() {
        return [
            { tag: "not the one who runs it", said: "Only the person who runs this server can do that.",
              shown: "Only the person who runs this server can do that." },
            { tag: "needs setting up", said: "This server needs setting up on its own computer before this can be changed. Ask the person who runs it.",
              shown: "This server needs setting up on its own computer before this can be changed. Ask the person who runs it." },
            { tag: "any other failure", said: "Connection refused",
              shown: "Could not check how downloads are protected. The server did not answer." }
        ]
    }
    function test_a_refused_first_load_says_the_refusal_instead(data) {
        var page = makePage(undefined, true)
        apiClient.answer(data.said, page.protection.loadTicket)
        var notice = child(group(page), "loadNotice")
        verify(notice.failed)
        compare(child(notice, "loadNoticeFailed").text, data.shown)
        verify(child(notice, "loadNoticeAgain").visible)
        verify(!row(page, "privacy.status").visible)
    }

    function test_a_first_load_that_fails_says_so_and_can_be_tried_again() {
        var page = makePage(undefined, true)
        apiClient.answer("Connection refused", page.protection.loadTicket)
        var notice = child(group(page), "loadNotice")
        verify(notice.failed)
        compare(child(notice, "loadNoticeFailed").text, "Could not check how downloads are protected. The server did not answer.")
        verify(!row(page, "privacy.status").visible)
        waitForRendering(page, 1000)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 2)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 2)       // busy: asked once
        answerLoads(page)
        verify(!notice.visible)
        verify(row(page, "privacy.status").visible)
    }

    function test_a_hidden_part_asks_for_nothing_and_asks_again_when_shown() {
        var page = makePage()
        page.visible = false
        compare(apiClient.calls.length, 0)
        page.visible = true
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 1)
        compare(apiClient.sent("fetchNetworkProtectionProviderPresets"), 1)
        verify(row(page, "privacy.status").visible)                      // shown meanwhile
        apiClient.answer("No", page.protection.loadTicket)
        verify(row(page, "privacy.status").visible)                      // a later failure takes nothing away
        verify(!child(group(page), "loadNotice").visible)
        page.openGroup("people")
        page.openGroup("privacy")
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 2)
    }

    // ---- privacy.status ----

    function test_the_status_says_how_downloads_stand_in_plain_words() {
        var page = makePage()
        var status = row(page, "privacy.status")
        compare(child(status, "protectionStatus").text, "On")
        compare(child(status, "protectionStatus").tone, "good")
        compare(child(status, "rowDetail").text, "Downloads are going through the built-in VPN. It covers torrents and Usenet.")
        apiClient.says({ networkProtectionStatus: warp("blocked", { code: "warp_runtime_pending", title: "t", detail: "egress pending", severity: "critical" }) })
        compare(child(status, "protectionStatus").text, "Needs you")
        compare(child(status, "protectionStatus").tone, "attention")
        compare(status.detailTone, "attention")
        compare(child(status, "rowDetail").text, "Downloads are waiting until the VPN is connected. The built-in VPN is still starting. This can take a minute the first time.")
        verify(child(status, "rowDetail").text.indexOf("egress") < 0)        // never the server's own words
        apiClient.says({ networkProtectionStatus: externalStack() })
        compare(child(status, "protectionStatus").text, "Your setup")
        compare(child(status, "rowDetail").text, "Elixir does not put downloads through a VPN. Protecting them is up to your own download apps.")
        apiClient.says({ networkProtectionStatus: legacyDirect() })
        compare(child(status, "protectionStatus").text, "Needs you")
        compare(child(status, "rowDetail").text, "Downloads are not protected: they go out without a VPN.")
    }

    function test_check_again_asks_once_waits_and_says_done() {
        var page = makePage()
        var status = row(page, "privacy.status")
        var button = child(status, "checkAgain")
        bring(page, "privacy.status")
        var width = button.width
        var words = child(status, "rowDetail").width
        mouseClick(button)
        compare(apiClient.calls.length, 1)
        compare(args("fetchNetworkProtectionStatus"), JSON.stringify([]))
        compare(button.width, width)                                      // "Checking…" and its spinner fit the same room
        compare(child(status, "rowDetail").width, words)                  // so the words beside it do not move
        compare(apiClient.outsideTickets, 0)
        verify(button.busy)
        compare(button.text, "Checking…")
        mouseClick(button)
        compare(apiClient.calls.length, 1)                                // a second press sends nothing
        // the check is slow: the row says so and stays busy
        tryVerify(function() { return child(status, "rowWaiting").visible }, 4000)
        compare(child(status, "rowWaiting").text, "Checking… this can take up to half a minute.")
        verify(button.busy)
        apiClient.says({ networkProtectionStatus: legacyDirect() })
        apiClient.answer()
        verify(!button.busy)
        verify(button.done)
        verify(!child(status, "rowWaiting").visible)
        compare(child(status, "protectionStatus").text, "Needs you")
    }

    function test_a_check_that_failed_says_why_and_can_be_tried_again() {
        var page = makePage()
        var status = row(page, "privacy.status")
        bring(page, "privacy.status")
        mouseClick(child(status, "checkAgain"))
        apiClient.answer("The server is busy")
        compare(child(status, "rowProblemText").text, "Could not check. The server said: \u201CThe server is busy\u201D.")
        compare(child(status, "protectionStatus").text, "On")             // the last thing the server said stays
        waitForRendering(page, 1000)
        mouseClick(child(status, "rowTryAgain"))
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 2)
    }

    // ---- privacy.way ----

    function test_the_way_in_use_is_marked_and_another_setup_marks_none() {
        var page = makePage()
        var way = row(page, "privacy.way")
        verify(child(way, "way:builtin").checked)
        verify(!child(way, "way:own-vpn").checked)
        compare(child(way, "way:builtin").text, "Free built-in VPN (recommended)")
        compare(child(way, "way:none").text, "No downloads")
        verify(!child(way, "rowDetail").visible)
        apiClient.says({ networkProtectionStatus: legacyDirect() })
        var ways = ["builtin", "own-vpn", "own-apps", "none"]
        for (var i = 0; i < ways.length; ++i) {
            verify(!child(way, "way:" + ways[i]).checked, ways[i])
        }
        compare(child(way, "rowDetail").text, "Downloads are set up to go out without a VPN. Pick one of these to change it.")
        compare(way.detailTone, "attention")
        apiClient.says({ networkProtectionStatus: wireguard("protected") })
        verify(child(way, "way:own-vpn").checked)
    }

    function test_changing_the_way_asks_first_and_refusing_sends_nothing() {
        var page = makePage()
        var way = row(page, "privacy.way")
        bring(page, "privacy.way")
        mouseClick(child(way, "way:none"))
        var q = question(page)
        compare(q.title, "Turn downloads off?")
        compare(q.message, "Nothing new will be downloaded. Streaming still works. It also sets the default app for torrents and Usenet.")
        compare(q.confirm, "Turn downloads off")
        verify(page.sheet.destructive)
        answerQuestion(page, false)
        compare(apiClient.calls.length, 0)
        verify(child(way, "way:builtin").checked)
    }

    function test_a_way_is_sent_once_and_marked_only_when_the_server_made_it() {
        var page = makePage()
        var way = row(page, "privacy.way")
        bring(page, "privacy.way")
        var apps = child(way, "way:own-apps")
        mouseClick(apps)
        compare(question(page).title, "Use your own download apps?")
        answerQuestion(page, true)
        compare(apiClient.calls.length, 1)
        compare(args("applyFirstRunDownloadSetup"), JSON.stringify(["existing_stack"]))
        compare(apiClient.outsideTickets, 0)
        verify(apps.busy)
        verify(!apps.checked)                                            // not until the server says so
        verify(child(way, "way:builtin").checked)
        tryVerify(function() { return child(way, "rowDetail").visible })
        compare(child(way, "rowDetail").text, "Changing how downloads are protected…")
        mouseClick(child(way, "way:none"))                               // busy: no second question
        wait(50)
        verify(!page.sheet.visible)
        compare(apiClient.calls.length, 1)
        apiClient.says({ networkProtectionSwitchResult: applied("external-only"), networkProtectionStatus: externalStack() })
        apiClient.answer()
        verify(apps.checked)
        verify(!child(way, "way:builtin").checked)
        verify(child(way, "rowSaved").visible)
        verify(!child(row(page, "privacy.status"), "rowSaved").visible)
    }

    function test_the_built_in_vpn_says_it_can_take_a_minute_and_a_blocked_change_says_why() {
        var page = makePage({ status: externalStack() })
        var way = row(page, "privacy.way")
        bring(page, "privacy.way")
        mouseClick(child(way, "way:builtin"))
        var q = question(page)
        compare(q.title, "Use the free built-in VPN?")
        compare(q.confirm, "Use the built-in VPN")
        verify(!page.sheet.destructive)
        answerQuestion(page, true)
        compare(args("applyFirstRunDownloadSetup"), JSON.stringify(["protected_downloads"]))
        tryCompare(child(way, "rowDetail"), "text", "Setting up the built-in VPN. This can take a minute the first time.")
        apiClient.says({ networkProtectionSwitchResult: blocked("warp_runtime_pending", "cloudflare-warp"),
                         networkProtectionStatus: warp("blocked", { code: "warp_runtime_pending", title: "t", detail: "d", severity: "critical" }) })
        apiClient.answer()
        verify(!child(way, "rowSaved").visible)
        compare(child(way, "rowProblemText").text, "The change did not finish. The built-in VPN is still starting. This can take a minute the first time. The default app for torrents and Usenet was changed anyway.")
        verify(child(way, "way:builtin").checked)                        // the server has it in use, waiting
    }

    function test_my_own_vpn_sends_nothing_and_opens_the_next_rows() {
        var page = makePage()
        var way = row(page, "privacy.way")
        verify(!row(page, "privacy.vpns").visible)
        verify(!row(page, "privacy.add-vpn").visible)
        bring(page, "privacy.way")
        mouseClick(child(way, "way:own-vpn"))
        wait(30)
        verify(!page.sheet.visible)                                      // nothing to ask: nothing is sent
        compare(apiClient.calls.length, 0)
        verify(!child(way, "way:own-vpn").checked)                       // not in use until a VPN is picked
        verify(row(page, "privacy.vpns").visible)
        verify(row(page, "privacy.add-vpn").visible)
        compare(child(way, "rowDetail").text, "Pick one of your VPNs below to start using it.")
        // picking another way afterwards closes them again
        mouseClick(child(way, "way:own-apps"))
        answerQuestion(page, true)
        verify(!row(page, "privacy.vpns").visible)
        verify(!row(page, "privacy.add-vpn").visible)
    }

    function test_my_own_vpn_with_none_added_opens_only_adding_one() {
        var page = makePage({ profiles: onlyBuiltIn() })
        bring(page, "privacy.way")
        mouseClick(child(row(page, "privacy.way"), "way:own-vpn"))
        verify(!row(page, "privacy.vpns").visible)
        verify(row(page, "privacy.add-vpn").visible)
        compare(child(row(page, "privacy.way"), "rowDetail").text, "Add your VPN below to start using it.")
        tryVerify(function() { return row(page, "privacy.add-vpn").flashing })   // brought into sight
    }

    // ---- privacy.vpns ----

    function test_your_vpns_mark_the_one_in_use() {
        var page = makePage({ status: wireguard("protected") })
        var vpns = row(page, "privacy.vpns")
        verify(vpns.visible)
        verify(row(page, "privacy.add-vpn").visible)
        var inUse = child(vpns, "vpn:" + wgId), other = child(vpns, "vpn:" + ovpnId)
        compare(inUse.title, "My own VPN file")
        compare(inUse.detail, "WireGuard")
        verify(child(inUse, "vpnInUse").visible)
        verify(!child(inUse, "vpnUse").visible)
        compare(other.title, "Office VPN")
        compare(other.problem, "These settings could not be used. Correct them, or add the VPN again.")
        verify(child(other, "vpnUse").visible)
        verify(findChild(vpns, "vpn:cloudflare-warp") === null)          // the built-in VPN is picked above
        verify(findChild(vpns, "vpn:external-only") === null)
    }

    function test_using_another_vpn_asks_first_and_only_its_line_is_busy() {
        var page = makePage({ status: wireguard("protected"), profiles: vpnProfiles().concat([profile("imported-wireguard-2", "Travel VPN", "wireguard_config")]) })
        var vpns = row(page, "privacy.vpns")
        bring(page, "privacy.vpns")
        var use = child(child(vpns, "vpn:" + ovpnId), "vpnUse")
        var travel = child(child(vpns, "vpn:imported-wireguard-2"), "vpnUse")
        mouseClick(use)
        var q = question(page)
        compare(q.title, "Switch to “Office VPN”?")
        compare(q.message, "Downloads pause for a moment while it changes. If it does not work, Elixir goes back to what was in use.")
        compare(q.confirm, "Switch")
        answerQuestion(page, false)
        compare(apiClient.calls.length, 0)
        mouseClick(use)
        question(page)
        answerQuestion(page, true)
        compare(args("switchNetworkProtectionProfile"), JSON.stringify([ovpnId, true]))
        verify(use.busy)
        verify(!travel.busy)
        verify(!travel.enabled)                                          // one switch at a time
        verify(child(child(vpns, "vpn:" + wgId), "vpnInUse").visible)    // still what the server says
        tryCompare(child(vpns, "rowDetail"), "text", "Switching to “Office VPN”. Downloads pause for a moment…")
        mouseClick(travel)
        wait(30)
        verify(!page.sheet.visible)
        apiClient.says({ networkProtectionSwitchResult: applied(ovpnId), networkProtectionStatus: statusOf(profile(ovpnId, "Office VPN", "openvpn_config"), "protected") })
        apiClient.answer()
        verify(child(child(vpns, "vpn:" + ovpnId), "vpnInUse").visible)
        verify(child(vpns, "rowSaved").visible)
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)
    }

    function test_a_switch_that_was_turned_back_says_why() {
        var page = makePage({ status: wireguard("protected") })
        var vpns = row(page, "privacy.vpns")
        bring(page, "privacy.vpns")
        mouseClick(child(child(vpns, "vpn:" + ovpnId), "vpnUse"))
        question(page)
        answerQuestion(page, true)
        apiClient.says({ networkProtectionSwitchResult: blocked("profile_switch_post_apply_verification_failed", ovpnId) })
        apiClient.answer()
        compare(child(vpns, "rowProblemText").text, "The VPN was not changed. The VPN connected, but downloads were not hidden behind it.")
        verify(!child(vpns, "rowTryAgain").visible)                      // "Use…" again, which asks first
        verify(!child(vpns, "rowSaved").visible)
        verify(child(child(vpns, "vpn:" + wgId), "vpnInUse").visible)
    }

    // ---- privacy.add-vpn ----

    function test_adding_a_wireguard_vpn_step_by_step() {
        var page = makePage({ status: wireguard("protected") })
        bring(page, "privacy.add-vpn")
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        compare(sheet(page).subtitle, "Step 1 of 3: your VPN company")
        var company = inSheet(page, "vpnCompany")
        compare(JSON.stringify(company.options.map(function(o) { return o.label })),
                JSON.stringify(["Harbour VPN", "Tidewall Access", "Another company (WireGuard settings)", "Another company (OpenVPN settings)"]))
        press(page, "vpnNext")
        compare(inSheet(page, "vpnCompanyProblem").text, "Choose your VPN company.")
        compare(sheet(page).step, 1)
        pick(company, "harbourvpn")
        compare(inSheet(page, "vpnCompanyHelp").text, "Paste its WireGuard or OpenVPN settings. With OpenVPN, add your VPN user name and password if it gave you one. This company can give you a port for faster torrents. Add its number under More options.")
        press(page, "vpnNext")
        compare(sheet(page).subtitle, "Step 2 of 3: its settings")
        verify(inSheet(page, "vpnKind").visible)                          // this company gives both kinds
        // nothing pasted: "Add" sends nothing and the box says what it needs
        press(page, "vpnAdd")
        compare(apiClient.calls.length, 0)
        compare(inSheet(page, "vpnText").error, "Paste the settings text from your VPN company.")
        // pasted and named, with a port under More options
        var box = inSheet(page, "vpnText")
        mouseClick(box)
        keySequence(StandardKey.SelectAll)
        page.vpnImport.setText(wireGuardText)                           // as a paste would
        compare(child(box, "textBoxInput").text, wireGuardText)
        compare(box.error, "")
        var name = inSheet(page, "vpnName")
        clickField(name)
        keyClick(Qt.Key_H); keyClick(Qt.Key_O)
        compare(page.vpnImport.draftName, "ho")
        verify(!inSheet(page, "vpnUser").visible)                        // WireGuard has no user name
        verify(!inSheet(page, "vpnPortOptions").visible)
        press(page, "vpnMoreOptions")
        verify(inSheet(page, "vpnPortOptions").visible)
        clickField(inSheet(page, "vpnPort"))
        keyClick(Qt.Key_7); keyClick(Qt.Key_0)
        compare(page.vpnImport.draftPort, "70")
        press(page, "vpnAdd")
        compare(apiClient.calls.length, 1)
        compare(args("importWireGuardProfileWithOptions"), JSON.stringify(["ho", wireGuardText, "harbourvpn", 70, "tcp", "provider_api"]))
        verify(inSheet(page, "vpnAdd").busy)
        verify(sheet(page).busy)                                          // the answer is not lost to a close
        press(page, "vpnAdd")
        compare(apiClient.calls.length, 1)
        apiClient.says({ networkProtectionImportResult: wireGuardAdded() })
        apiClient.answer()
        compare(sheet(page).subtitle, "Step 3 of 3: what Elixir found")
        compare(inSheet(page, "vpnResult").text, "Home VPN is added. Elixir checks it again before using it.")
        compare(child(sheet(page).contentItem, "vpnCheck:wireguard_dns").title, "Does not say how to look up web addresses, so Elixir uses its own way.")
        compare(child(child(sheet(page).contentItem, "vpnCheck:wireguard_private_key"), "statusWord").text, "Passed")
        compare(child(child(sheet(page).contentItem, "vpnCheck:wireguard_dns"), "statusWord").text, "Needs a look")
        compare(child(box, "textBoxInput").text, "")                     // the private key is not kept
        // using it now asks first
        var useNow = inSheet(page, "vpnUseNow")
        verify(useNow.visible)
        waitForRendering(sheet(page).contentItem)
        mouseClick(useNow)
        var q = question(page)
        compare(q.title, "Use Home VPN for downloads now?")
        compare(q.confirm, "Use Home VPN")
        answerQuestion(page, false)
        compare(apiClient.sent("switchNetworkProtectionProfile"), 0)
        mouseClick(useNow)
        question(page)
        answerQuestion(page, true)
        compare(args("switchNetworkProtectionProfile"), JSON.stringify([wgId, true]))
        verify(useNow.busy)
        apiClient.says({ networkProtectionSwitchResult: applied(wgId) })
        apiClient.answer()
        compare(inSheet(page, "vpnUseWords").text, "Downloads now go through Home VPN.")
        verify(!useNow.visible)
        press(page, "vpnDone")
        tryVerify(function() { return !sheet(page).visible })
        compare(page.vpnImport.draftCompany, "")                          // closing forgets the draft
        compare(page.vpnImport.result, null)
    }

    function test_an_openvpn_password_is_cleared_as_it_is_sent_and_a_vpn_that_cannot_be_used_says_why() {
        var page = makePage({ status: wireguard("protected") })
        bring(page, "privacy.add-vpn")
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        pick(inSheet(page, "vpnCompany"), "tidewall")
        press(page, "vpnNext")
        verify(!inSheet(page, "vpnKind").visible)                        // OpenVPN only
        page.vpnImport.setText(openVpnText)
        verify(inSheet(page, "vpnUser").visible)
        compare(inSheet(page, "vpnUser").error, "")                      // nothing typed yet, nothing tried
        press(page, "vpnAdd")
        compare(apiClient.calls.length, 0)
        compare(inSheet(page, "vpnUser").error, "These settings need your VPN user name.")
        compare(inSheet(page, "vpnPassword").error, "These settings need your VPN password.")
        var password = inSheet(page, "vpnPassword")
        verify(password.echoMode === TextInput.Password)
        clickField(inSheet(page, "vpnUser"))
        keyClick(Qt.Key_S)
        clickField(password)
        keyClick(Qt.Key_P); keyClick(Qt.Key_W)
        compare(page.vpnImport.draftPassword, "pw")
        press(page, "vpnAdd")
        compare(args("importOpenVpnProfileWithOptions"), JSON.stringify(["Tidewall Access", openVpnText, "s", "pw", "tidewall", 0, "", ""]))
        compare(password.text, "")                                       // gone the moment it was sent
        apiClient.says({ networkProtectionImportResult: openVpnMissingLogin() })
        apiClient.answer()
        compare(sheet(page).step, 3)
        compare(inSheet(page, "vpnResult").text, "Office VPN was saved, but Elixir cannot use it yet. These settings need your VPN user name and password. Add them and try again.")
        verify(!inSheet(page, "vpnUseNow").visible)
        // it is corrected in place: no second VPN is made, and nothing says one is
        compare(inSheet(page, "vpnChange").text, "Correct…")
        compare(inSheet(page, "vpnChangeNote").text, "These settings could not be used. Correct them, or add the VPN again.")
        press(page, "vpnChange")
        compare(sheet(page).step, 2)
        compare(sheet(page).title, "Correct Office VPN")
        compare(inSheet(page, "vpnAdd").text, "Save")
        verify(findChild(sheet(page).contentItem, "vpnEditingNote") === null)
        compare(inSheet(page, "vpnPassword").error, "Type your VPN password again.")
        compare(child(inSheet(page, "vpnText"), "textBoxInput").text, openVpnText)   // kept to fix
        // closing with the x asks first, then forgets everything
        mouseClick(child(sheet(page).contentItem, "sheetClose"))
        compare(question(page).title, "Discard what you entered?")
        answerQuestion(page, true)
        tryVerify(function() { return !sheet(page).visible })
        compare(page.vpnImport.draftText, "")
        compare(inSheet(page, "vpnUser").text, "")
        compare(sheet(page).step, 1)
    }

    function test_saving_a_correction_right_after_an_add_stays_on_the_settings_step_until_it_is_answered() {
        var page = makePage({ status: wireguard("protected") })
        bring(page, "privacy.add-vpn")
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        pick(inSheet(page, "vpnCompany"), "tidewall")
        press(page, "vpnNext")
        page.vpnImport.setText(openVpnText)
        page.vpnImport.draftUser = "s"
        page.vpnImport.setPassword("pw")
        press(page, "vpnAdd")
        apiClient.says({ networkProtectionImportResult: openVpnMissingLogin() })
        apiClient.answer()
        compare(sheet(page).step, 3)
        press(page, "vpnChange")
        compare(sheet(page).step, 2)
        verify(inSheet(page, "vpnPortAgain").visible)
        page.vpnImport.setPassword("pw2")
        page.vpnImport.importing.limit = 40
        press(page, "vpnAdd")
        compare(args("replaceOpenVpnProfile"), JSON.stringify([ovpnId, "Office VPN", openVpnText, "s", "pw2", "tidewall", 0, "", ""]))
        // the earlier answer is not shown as this one's, and the press shows it is under way
        compare(sheet(page).step, 2)
        compare(inSheet(page, "vpnAdd").text, "Saving…")
        verify(inSheet(page, "vpnAdd").busy)
        verify(!inSheet(page, "vpnChange").visible)
        // no answer comes: the sheet says so where the press was
        tryCompare(page.vpnImport.importing, "gaveUp", true)
        compare(sheet(page).step, 2)
        verify(inSheet(page, "vpnAddProblem").visible)
        compare(inSheet(page, "vpnAddProblem").text, "No answer came. Check whether it happened before you try again.")
        compare(inSheet(page, "vpnAdd").text, "Save")
        verify(!inSheet(page, "vpnResult").visible)
    }

    function test_an_add_the_server_refused_says_so_on_the_settings_step() {
        var page = makePage({ status: wireguard("protected") })
        bring(page, "privacy.add-vpn")
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        pick(inSheet(page, "vpnCompany"), "custom-wireguard")
        press(page, "vpnNext")
        verify(inSheet(page, "vpnMoreOptions").visible)                 // a port can be added by hand too
        page.vpnImport.setText(wireGuardText)
        press(page, "vpnAdd")
        compare(args("importWireGuardProfileWithOptions"), JSON.stringify(["My WireGuard VPN", wireGuardText, "custom", 0, "", ""]))
        apiClient.answer("import body was empty")
        compare(sheet(page).step, 2)
        compare(inSheet(page, "vpnAddProblem").text, "Could not add this VPN. The server said: \u201Cimport body was empty\u201D.")
    }

    function test_escape_does_not_throw_away_what_was_entered() {
        var page = makePage({ status: wireguard("protected") })
        bring(page, "privacy.add-vpn")
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        // nothing entered yet: Escape just closes
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sheet(page).visible })
        wait(30)
        verify(!page.sheet.visible)
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        pick(inSheet(page, "vpnCompany"), "custom-wireguard")
        press(page, "vpnNext")
        page.vpnImport.setText(wireGuardText)
        var name = inSheet(page, "vpnName")
        clickField(name)
        keyClick(Qt.Key_H)
        // Escape to undo a slip in a box asks before anything is thrown away
        keyClick(Qt.Key_Escape)
        var q = question(page)
        compare(q.title, "Discard what you entered?")
        compare(q.message, "The settings you pasted and typed for this VPN are forgotten.")
        compare(q.confirm, "Discard")
        compare(child(page.sheet.contentItem, "confirmCancel").text, "Keep editing")
        answerQuestion(page, false)
        tryVerify(function() { return sheet(page).opened })
        compare(sheet(page).step, 2)                                     // back as it was
        compare(page.vpnImport.draftText, wireGuardText)
        compare(page.vpnImport.draftName, "h")
        compare(page.vpnImport.draftCompany, "custom-wireguard")
        compare(apiClient.calls.length, 0)
        // asked again and answered yes: all of it goes
        keyClick(Qt.Key_Escape)
        question(page)
        answerQuestion(page, true)
        verify(!sheet(page).visible)
        compare(page.vpnImport.draftText, "")
        compare(page.vpnImport.draftCompany, "")
        compare(sheet(page).step, 1)
    }

    // ---- one change of the VPN at a time ----

    function test_while_one_vpn_change_runs_no_other_can_start() {
        var page = makePage({ status: wireguard("protected") })
        var way = row(page, "privacy.way")
        var vpns = row(page, "privacy.vpns")
        bring(page, "privacy.vpns")
        mouseClick(child(child(vpns, "vpn:" + ovpnId), "vpnUse"))
        question(page)
        answerQuestion(page, true)
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)
        // the ways rest while the switch runs; picking one asks nothing
        verify(!child(way, "way:builtin").enabled)
        verify(!child(way, "way:none").enabled)
        bring(page, "privacy.way")
        mouseClick(child(way, "way:none"))
        wait(30)
        verify(!page.sheet.visible)
        compare(apiClient.sent("applyFirstRunDownloadSetup"), 0)
        // a VPN can still be added, but not put to use until the switch is done
        page.vpnImport.chooseCompany("custom-wireguard")
        page.vpnImport.setText(wireGuardText)
        verify(page.vpnImport.add())
        apiClient.says({ networkProtectionImportResult: wireGuardAdded() })
        apiClient.answer(undefined, apiClient.ticketOf("importWireGuardProfileWithOptions"))
        bring(page, "privacy.add-vpn")
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        compare(sheet(page).step, 3)
        verify(!inSheet(page, "vpnUseNow").enabled)
        verify(inSheet(page, "vpnUseLater").visible)
        compare(inSheet(page, "vpnUseLater").text, "Another change to the VPN is under way. You can start using this one when it is done.")
        verify(!page.vpnImport.useAdded())
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)
        // the switch ends: all of it can be used again
        apiClient.says({ networkProtectionSwitchResult: applied(ovpnId), networkProtectionStatus: statusOf(profile(ovpnId, "Office VPN", "openvpn_config"), "protected") })
        apiClient.answer(undefined, apiClient.ticketOf("switchNetworkProtectionProfile"))
        verify(inSheet(page, "vpnUseNow").enabled)
        verify(!inSheet(page, "vpnUseLater").visible)
        verify(child(way, "way:none").enabled)
    }

    function test_a_long_switch_from_the_sheet_stays_busy_and_the_sheet_can_be_left() {
        var page = makePage({ status: wireguard("protected") })
        page.vpnImport.switching.patience = 600
        page.vpnImport.chooseCompany("custom-wireguard")
        page.vpnImport.setText(wireGuardText)
        verify(page.vpnImport.add())
        apiClient.says({ networkProtectionImportResult: wireGuardAdded() })
        apiClient.answer()
        bring(page, "privacy.add-vpn")
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        var useNow = inSheet(page, "vpnUseNow")
        compare(useNow.text, "Use this VPN now…")
        waitForRendering(sheet(page).contentItem)
        mouseClick(useNow)
        question(page)
        answerQuestion(page, true)
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)
        verify(sheet(page).busy)                                         // not yet: the answer would be lost to a close
        verify(!inSheet(page, "vpnDone").enabled)
        tryVerify(function() { return page.vpnImport.switching.waiting })
        // still busy, said quietly, and nothing can send it again
        verify(useNow.busy)
        compare(useNow.text, "Switching…")
        compare(inSheet(page, "vpnUseWords").text, "Still switching. This can take a few minutes. You can close this while it goes on.")
        compare(String(inSheet(page, "vpnUseWords").color), String(Glasshouse.Tokens.text2))   // quiet, never red
        mouseClick(useNow)
        wait(30)
        verify(!page.sheet.visible)
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)
        // the sheet can be left while it goes on
        verify(!sheet(page).busy)
        verify(inSheet(page, "vpnDone").enabled)
        press(page, "vpnDone")
        tryVerify(function() { return !sheet(page).visible })
        wait(30)
        verify(!page.sheet.visible)                                      // nothing to ask: the VPN was added
        verify(page.vpnImport.switching.busy)
        verify(page.protection.vpnBusy)
        // Your VPNs says it is under way, and then how it went
        var vpns = row(page, "privacy.vpns")
        compare(child(vpns, "rowDetail").text, "Switching to Home VPN. This can take a few minutes…")
        apiClient.says({ networkProtectionSwitchResult: applied(wgId) })
        compare(child(vpns, "rowDetail").text, "Downloads now go through Home VPN.")
        compare(vpns.detailTone, "good")
        // opening the sheet again: the sheet says how its own switch goes, the row no more
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        compare(child(vpns, "rowDetail").text, "")
    }

    function test_a_switch_refused_after_the_sheet_closed_is_said_under_your_vpns() {
        var page = makePage({ status: wireguard("protected") })
        page.vpnImport.switching.patience = 40
        page.vpnImport.chooseCompany("custom-wireguard")
        page.vpnImport.setText(wireGuardText)
        verify(page.vpnImport.add())
        apiClient.says({ networkProtectionImportResult: wireGuardAdded() })
        apiClient.answer()
        bring(page, "privacy.add-vpn")
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        verify(page.vpnImport.useAdded())
        tryVerify(function() { return page.vpnImport.switching.waiting })
        press(page, "vpnDone")
        tryVerify(function() { return !sheet(page).visible })
        // the VPNs' own buttons rest, and the row says why
        var vpns = row(page, "privacy.vpns")
        verify(!child(child(vpns, "vpn:" + ovpnId), "vpnUse").enabled)
        compare(child(vpns, "rowDetail").text, "Switching to Home VPN. This can take a few minutes…")
        apiClient.says({ networkProtectionSwitchResult: blocked("target_profile_disabled", wgId) })
        compare(child(vpns, "rowDetail").text, "Elixir did not switch to Home VPN. This VPN is turned off. Downloads stay as they were.")
        compare(vpns.detailTone, "bad")
    }

    function test_the_next_vpn_added_never_shows_how_the_last_ones_switch_went() {
        var page = makePage({ status: wireguard("protected") })
        page.vpnImport.switching.patience = 40
        page.vpnImport.chooseCompany("custom-wireguard")
        page.vpnImport.setText(wireGuardText)
        verify(page.vpnImport.add())
        apiClient.says({ networkProtectionImportResult: wireGuardAdded() })
        apiClient.answer()
        verify(page.vpnImport.useAdded())                               // A's switch, still out
        var switchTicket = apiClient.ticketOf("switchNetworkProtectionProfile")
        tryVerify(function() { return page.vpnImport.switching.waiting })
        page.vpnImport.clearDraft()
        // B is added meanwhile
        var other = wireGuardAdded()
        other.profile = { id: "imported-wireguard-bbbb", name: "Travel VPN", kind: "wireguard_config", status: "unknown" }
        page.vpnImport.chooseCompany("custom-wireguard")
        page.vpnImport.setText(wireGuardText)
        verify(page.vpnImport.add())
        apiClient.says({ networkProtectionImportResult: other })
        apiClient.answer(undefined, apiClient.ticketOf("importWireGuardProfileWithOptions"))
        bring(page, "privacy.add-vpn")
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        compare(sheet(page).step, 3)
        var useNow = inSheet(page, "vpnUseNow")
        compare(useNow.text, "Use this VPN now…")                       // A's switch is not B's
        verify(!useNow.busy)
        verify(!useNow.enabled)
        verify(inSheet(page, "vpnUseLater").visible)
        compare(inSheet(page, "vpnUseWords").text, "")
        // A's answer lands: still nothing of it under B
        apiClient.says({ networkProtectionSwitchResult: applied(wgId) })
        apiClient.answer(undefined, switchTicket)
        verify(!sheet(page).inUse)
        verify(useNow.visible)
        verify(useNow.enabled)
        compare(inSheet(page, "vpnUseWords").text, "")
    }

    // ---- a change that got no answer ----

    readonly property string unsettledWords: "An earlier change got no answer and may still be going on."
    readonly property string warning: "An earlier change got no answer and may still be going on. Starting another now can leave downloads unprotected for a while."
    function giveUpOnSwitch(page) {
        page.protection.switching.limit = 40
        var vpns = row(page, "privacy.vpns")
        bring(page, "privacy.vpns")
        mouseClick(child(child(vpns, "vpn:" + ovpnId), "vpnUse"))
        question(page)
        answerQuestion(page, true)
        var sent = apiClient.ticketOf("switchNetworkProtectionProfile")
        tryVerify(function() { return page.protection.unsettled })
        return sent
    }

    function test_a_change_given_up_on_shuts_nothing_says_so_and_every_change_asks_first() {
        var page = makePage({ status: wireguard("protected"), profiles: vpnProfiles().concat([profile("imported-wireguard-2", "Travel VPN", "wireguard_config")]) })
        var way = row(page, "privacy.way")
        var vpns = row(page, "privacy.vpns")
        verify(!child(way, "wayUnsettled").visible)
        verify(!child(vpns, "vpnsUnsettled").visible)
        var sent = giveUpOnSwitch(page)
        compare(child(vpns, "rowProblemText").text, "No answer came. Check whether it happened before you try again.")
        // nothing is shut because of it, and the rows say so quietly
        verify(child(way, "way:none").enabled)
        verify(child(child(vpns, "vpn:imported-wireguard-2"), "vpnUse").enabled)
        verify(child(child(vpns, "vpn:" + ovpnId), "vpnUse").enabled)
        verify(child(way, "wayUnsettled").visible)
        compare(child(way, "wayUnsettled").text, unsettledWords)
        compare(String(child(way, "wayUnsettled").color), String(Glasshouse.Tokens.text2))
        verify(child(vpns, "vpnsUnsettled").visible)
        compare(child(vpns, "vpnsUnsettled").text, unsettledWords)
        // a way asks first with the sentence before its own words
        bring(page, "privacy.way")
        mouseClick(child(way, "way:none"))
        var q = question(page)
        compare(q.title, "Turn downloads off?")
        compare(q.message, warning + " " + page.protection.wayQuestion("none").body)
        compare(q.confirm, "Turn downloads off")
        verify(page.sheet.destructive)
        answerQuestion(page, false)
        // and so does "Use…", whose question was not marked before
        bring(page, "privacy.vpns")
        mouseClick(child(child(vpns, "vpn:imported-wireguard-2"), "vpnUse"))
        q = question(page)
        compare(q.message, warning + " Downloads pause for a moment while it changes. If it does not work, Elixir goes back to what was in use.")
        compare(q.confirm, "Switch")
        verify(page.sheet.destructive)
        answerQuestion(page, false)
        compare(apiClient.sent("applyFirstRunDownloadSetup"), 0)
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)
        // "Check again" brings a status that does not show the VPN it switched to: still said
        var status = row(page, "privacy.status")
        bring(page, "privacy.status")
        mouseClick(child(status, "checkAgain"))
        apiClient.says({ networkProtectionStatus: wireguard("protected") })
        apiClient.answer(undefined, apiClient.ticketOf("fetchNetworkProtectionStatus"))
        verify(child(way, "wayUnsettled").visible)
        // ...nor one that does: the server marks it in use before the switch is done
        waitForRendering(page, 1000)
        mouseClick(child(status, "checkAgain"))
        apiClient.says({ networkProtectionStatus: statusOf(profile(ovpnId, "Office VPN", "openvpn_config"), "protected") })
        apiClient.answer(undefined, apiClient.ticketOf("fetchNetworkProtectionStatus"))
        verify(page.protection.unsettled)
        verify(child(way, "wayUnsettled").visible)
        // the switch's own reply ends it
        apiClient.says({ networkProtectionSwitchResult: applied(ovpnId) })
        apiClient.answer(undefined, sent)
        verify(!page.protection.unsettled)
        verify(!child(way, "wayUnsettled").visible)
        verify(!child(vpns, "vpnsUnsettled").visible)
        bring(page, "privacy.way")
        mouseClick(child(way, "way:none"))
        q = question(page)
        compare(q.message, page.protection.wayQuestion("none").body)
        answerQuestion(page, false)
    }

    function test_the_add_sheet_says_so_and_its_switch_asks_first() {
        var page = makePage({ status: wireguard("protected") })
        var earlier = giveUpOnSwitch(page)
        page.vpnImport.chooseCompany("custom-wireguard")
        page.vpnImport.setText(wireGuardText)
        verify(page.vpnImport.add())
        apiClient.says({ networkProtectionImportResult: wireGuardAdded() })
        apiClient.answer(undefined, apiClient.ticketOf("importWireGuardProfileWithOptions"))
        bring(page, "privacy.add-vpn")
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        compare(sheet(page).step, 3)
        var useNow = inSheet(page, "vpnUseNow")
        verify(useNow.enabled)                                           // nothing is shut
        verify(!inSheet(page, "vpnUseLater").visible)
        verify(inSheet(page, "vpnUnsettled").visible)
        compare(inSheet(page, "vpnUnsettled").text, unsettledWords)
        waitForRendering(sheet(page).contentItem)
        mouseClick(useNow)
        var q = question(page)
        compare(q.title, "Use Home VPN for downloads now?")
        compare(q.message, warning + " " + page.vpnImport.switchQuestion.body)
        compare(q.confirm, "Use Home VPN")
        verify(page.sheet.destructive)
        answerQuestion(page, true)
        compare(apiClient.sent("switchNetworkProtectionProfile"), 2)
        verify(useNow.busy)
        verify(!inSheet(page, "vpnUnsettled").visible)                   // its own switch is under way
        // its answer says how it went, and nothing about the earlier change
        apiClient.says({ networkProtectionSwitchResult: applied(wgId) })
        apiClient.answer(undefined, page.vpnImport.switching.ticket)
        compare(inSheet(page, "vpnUseWords").text, "Downloads now go through Home VPN.")
        verify(page.protection.unsettled)
        // the earlier change's own reply ends it, for both stores
        apiClient.answer(undefined, earlier)
        verify(!page.protection.unsettled)
        compare(inSheet(page, "vpnUseWords").text, "Downloads now go through Home VPN.")
    }

    function test_a_switch_from_the_sheet_given_up_on_claims_nothing_until_its_own_reply() {
        var page = makePage({ status: wireguard("protected") })
        page.vpnImport.chooseCompany("custom-wireguard")
        page.vpnImport.setText(wireGuardText)
        verify(page.vpnImport.add())
        apiClient.says({ networkProtectionImportResult: wireGuardAdded() })
        bring(page, "privacy.add-vpn")
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        compare(sheet(page).step, 3)                                     // settled the moment its answer landed
        verify(!sheet(page).busy)
        page.vpnImport.switching.limit = 40
        verify(page.vpnImport.useAdded())
        var sent = page.vpnImport.switching.ticket
        tryVerify(function() { return page.vpnImport.switching.gaveUp })
        verify(page.protection.unsettled)
        compare(inSheet(page, "vpnUseWords").text, "No answer came. Check whether it happened before you try again.")
        // a status showing the VPN in use says nothing about how the switch ended
        apiClient.says({ networkProtectionStatus: statusOf(profile(wgId, "Home VPN", "wireguard_config"), "protected") })
        apiClient.answer(undefined, apiClient.ticketOf("fetchNetworkProtectionStatus"))
        verify(page.protection.unsettled)
        compare(inSheet(page, "vpnUseWords").text, "No answer came. Check whether it happened before you try again.")
        // its own reply comes: the sheet says how it went
        apiClient.says({ networkProtectionSwitchResult: applied(wgId) })
        apiClient.answer(undefined, sent)
        verify(!page.protection.unsettled)
        compare(inSheet(page, "vpnUseWords").text, "Downloads now go through Home VPN.")
        verify(!inSheet(page, "vpnUseNow").visible)
    }

    function test_the_sheet_asks_for_the_companies_when_it_opens_without_them() {
        var page = makePage({ status: wireguard("protected") }, true)
        page.vpnImport.loadLimit = 50
        var presetsTicket = page.vpnImport.loadTicket
        apiClient.says({
            networkProtectionStatus: wireguard("protected"),
            networkProtectionProfiles: { profiles: vpnProfiles() },
            networkProtectionWarpDiagnostics: diagnostics(),
            networkProtectionListenPortSyncPlan: plan()
        })
        apiClient.waiting.slice().forEach(function(one) { if (one !== presetsTicket) apiClient.answer(undefined, one) })
        verify(page.protection.loaded)
        tryVerify(function() { return page.vpnImport.failed })
        compare(apiClient.sent("fetchNetworkProtectionProviderPresets"), 1)
        waitForRendering(page, 1000)
        bring(page, "privacy.add-vpn")
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        compare(apiClient.sent("fetchNetworkProtectionProviderPresets"), 2)
        verify(inSheet(page, "vpnCompaniesNotLoaded").visible)
        apiClient.says({ networkProtectionProviderPresets: presets() })
        apiClient.answer(undefined, page.vpnImport.loadTicket)
        verify(page.vpnImport.loaded)
        verify(!inSheet(page, "vpnCompaniesNotLoaded").visible)
        compare(inSheet(page, "vpnCompany").options.length, 4)
    }

    function test_a_check_that_never_answers_lets_go() {
        var page = makePage()
        child(page, "protectionPart").checkLimit = 50
        var status = row(page, "privacy.status")
        var button = child(status, "checkAgain")
        bring(page, "privacy.status")
        mouseClick(button)
        verify(button.busy)
        tryVerify(function() { return !button.busy })
        compare(child(status, "rowProblemText").text, "Could not check. The server did not answer.")
        compare(child(status, "protectionStatus").text, "On")            // what the server said last stays
        waitForRendering(page, 1000)
        mouseClick(button)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 2)
    }

    function test_cancel_asks_before_throwing_away_what_was_entered() {
        var page = makePage({ status: wireguard("protected") })
        bring(page, "privacy.add-vpn")
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        // nothing entered: Cancel just closes
        press(page, "vpnCancel")
        tryVerify(function() { return !sheet(page).visible })
        wait(30)
        verify(!page.sheet.visible)
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        pick(inSheet(page, "vpnCompany"), "custom-wireguard")
        press(page, "vpnNext")
        page.vpnImport.setText(wireGuardText)
        press(page, "vpnBack")
        press(page, "vpnCancel")
        compare(question(page).title, "Discard what you entered?")
        answerQuestion(page, false)
        tryVerify(function() { return sheet(page).opened })
        compare(page.vpnImport.draftText, wireGuardText)
        press(page, "vpnCancel")
        question(page)
        answerQuestion(page, true)
        verify(!sheet(page).visible)
        compare(page.vpnImport.draftText, "")
    }

    // ---- who sees the rows, and their words ----

    function test_an_admin_who_is_not_the_owner_sees_the_rows_and_a_viewer_does_not() {
        apiClient.homeRole = "admin"
        var page = makePage({ status: wireguard("protected") })
        verify(row(page, "privacy.status").visible)
        verify(row(page, "privacy.way").visible)
        verify(row(page, "privacy.vpns").visible)
        verify(row(page, "privacy.add-vpn").visible)
        // the permission taken away while open: every row goes
        apiClient.capabilities = ["settings_view"]
        verify(!row(page, "privacy.status").visible)
        verify(!row(page, "privacy.add-vpn").visible)
    }

    function test_a_viewer_does_not_get_the_group_and_nothing_is_asked() {
        apiClient.homeRole = "member"
        apiClient.capabilities = ["settings_view"]
        var page = createTemporaryObject(pageComponent, host)
        verify(page !== null)
        verify(!page.isShown("privacy"))
        verify(findChild(page, "setting:privacy.status") === null)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 0)
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 0)
        compare(apiClient.sent("fetchNetworkProtectionProviderPresets"), 0)
    }

    function test_the_rows_carry_the_words_of_the_index() {
        var page = makePage({ status: wireguard("protected") })
        var names = ["privacy.status", "privacy.way", "privacy.vpns", "privacy.add-vpn"]
        var sections = page.index.group("privacy").sections
        compare(sections[0].id, "protection")
        compare(sections[0].rows, names)
        for (var i = 0; i < names.length; ++i) {
            var one = row(page, names[i])
            verify(one.visible, names[i] + " is shown")
            compare(one.title, page.index.row(names[i]).title)
            compare(one.help, page.index.row(names[i]).help)
        }
        compare(child(group(page), "section:protection").entry.title, "Protection")
    }

    // ---- correcting a saved VPN ----

    readonly property string travelId: "imported-wireguard-2"
    function savedVpns() {
        return [profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp", "protected"),
                profile(ovpnId, "Office VPN", "openvpn_config", "blocked"),
                profile(wgId, "My own VPN file", "wireguard_config", "blocked"),
                profile(travelId, "Travel VPN", "wireguard_config", "blocked"),
                profile("imported-wireguard-3", "Spare VPN", "wireguard_config", "unknown")]
    }
    function openCorrecting(page, id) {
        bring(page, "privacy.vpns")
        var button = child(child(row(page, "privacy.vpns"), "vpn:" + id), "vpnCorrect")
        verify(button.visible)
        waitForRendering(button, 1000)
        mouseClick(button)
        tryVerify(function() { return sheet(page).opened })
        waitForRendering(sheet(page).contentItem, 1000)
    }
    function sentChanges() {
        return ["importWireGuardProfileWithOptions", "importOpenVpnProfileWithOptions", "replaceWireGuardProfile", "replaceOpenVpnProfile", "switchNetworkProtectionProfile"]
               .reduce(function(sum, name) { return sum + apiClient.sent(name) }, 0)
    }

    function test_correct_is_offered_only_for_a_vpn_that_cannot_be_used_and_is_not_in_use() {
        var page = makePage({ status: wireguard("protected"), profiles: savedVpns() })
        var vpns = row(page, "privacy.vpns")
        verify(child(child(vpns, "vpn:" + ovpnId), "vpnCorrect").visible)
        verify(child(child(vpns, "vpn:" + travelId), "vpnCorrect").visible)
        compare(child(child(vpns, "vpn:" + travelId), "vpnCorrect").text, "Correct…")
        compare(child(vpns, "vpn:" + travelId).problem, "These settings could not be used. Correct them, or add the VPN again.")
        verify(child(child(vpns, "vpn:" + travelId), "vpnUse").visible)  // beside its "Use…"
        // the one in use, though its last check failed, and one that can be used
        verify(!child(child(vpns, "vpn:" + wgId), "vpnCorrect").visible)
        verify(!child(child(vpns, "vpn:imported-wireguard-3"), "vpnCorrect").visible)
        compare(child(vpns, "vpn:imported-wireguard-3").problem, "")
        compare(sentChanges(), 0)
    }

    function test_correcting_a_wireguard_vpn_saves_it_in_place_once() {
        var page = makePage({ status: wireguard("protected"), profiles: savedVpns() })
        openCorrecting(page, travelId)
        compare(sheet(page).title, "Correct Travel VPN")
        compare(sheet(page).subtitle, "Step 1 of 2: its settings")        // no company step
        compare(sheet(page).step, 2)
        compare(inSheet(page, "vpnName").text, "Travel VPN")
        compare(child(inSheet(page, "vpnText"), "textBoxInput").text, "")  // the saved settings are never shown
        compare(inSheet(page, "vpnCorrectKind").text, "Paste this VPN's WireGuard settings again, corrected.")
        // a port saved before cannot be shown, and the correction takes its place: the person is told
        verify(inSheet(page, "vpnPortAgain").visible)
        compare(inSheet(page, "vpnPortAgain").text, "If this VPN has a port for faster torrents, enter it again under More options. Elixir cannot show the one saved before.")
        verify(!inSheet(page, "vpnKind").visible)
        verify(!inSheet(page, "vpnBack").visible)
        verify(inSheet(page, "vpnCancel").visible)
        compare(inSheet(page, "vpnAdd").text, "Save")
        // the other kind is refused beside the box, and nothing is sent
        page.vpnImport.setText(openVpnText)
        compare(inSheet(page, "vpnText").error, "This VPN was added with WireGuard settings. Paste WireGuard settings, or add a new VPN for OpenVPN ones.")
        verify(!inSheet(page, "vpnUser").visible)
        press(page, "vpnAdd")
        compare(sentChanges(), 0)
        page.vpnImport.setText(wireGuardText)
        compare(inSheet(page, "vpnText").error, "")
        press(page, "vpnAdd")
        compare(args("replaceWireGuardProfile"), JSON.stringify([travelId, "Travel VPN", wireGuardText, "", 0, "", ""]))
        compare(inSheet(page, "vpnAdd").text, "Saving…")
        verify(sheet(page).busy)
        press(page, "vpnAdd")
        compare(apiClient.sent("replaceWireGuardProfile"), 1)
        compare(sentChanges(), 1)
        // the answer is taken as an add's is
        apiClient.says({ networkProtectionImportResult: { profile: { id: travelId, name: "Travel VPN", kind: "wireguard_config", status: "unknown" },
                                                          checks: [importCheck("wireguard_private_key", "pass")], blocker: null } })
        apiClient.answer()
        compare(sheet(page).subtitle, "Step 2 of 2: what Elixir found")
        compare(inSheet(page, "vpnResult").text, "Travel VPN is saved.")
        verify(inSheet(page, "vpnUseNow").visible)
        compare(child(inSheet(page, "vpnText"), "textBoxInput").text, "")
        press(page, "vpnDone")
        tryVerify(function() { return !sheet(page).visible })
        verify(!page.vpnImport.correcting)
        compare(sheet(page).title, "Add your own VPN")
    }

    function test_correcting_an_openvpn_vpn_sends_the_password_as_typed_and_clears_it() {
        var page = makePage({ status: wireguard("protected"), profiles: savedVpns() })
        openCorrecting(page, ovpnId)
        compare(sheet(page).title, "Correct Office VPN")
        compare(inSheet(page, "vpnCorrectKind").text, "Paste this VPN's OpenVPN settings again, corrected.")
        page.vpnImport.setText(wireGuardText)
        compare(inSheet(page, "vpnText").error, "This VPN was added with OpenVPN settings. Paste OpenVPN settings, or add a new VPN for WireGuard ones.")
        press(page, "vpnAdd")
        compare(sentChanges(), 0)
        page.vpnImport.setText(openVpnText)
        verify(inSheet(page, "vpnUser").visible)
        clickField(inSheet(page, "vpnUser"))
        keyClick(Qt.Key_S)
        var password = inSheet(page, "vpnPassword")
        clickField(password)
        keyClick(Qt.Key_Space); keyClick(Qt.Key_P)
        press(page, "vpnAdd")
        compare(args("replaceOpenVpnProfile"), JSON.stringify([ovpnId, "Office VPN", openVpnText, "s", " p", "", 0, "", ""]))
        compare(password.text, "")                                       // gone the moment it was sent
        compare(sentChanges(), 1)
        // still not usable: it can be corrected again, never added a second time
        apiClient.says({ networkProtectionImportResult: openVpnMissingLogin() })
        apiClient.answer()
        compare(sheet(page).step, 3)
        compare(inSheet(page, "vpnChangeNote").text, "These settings could not be used. Correct them, or add the VPN again.")
        verify(!inSheet(page, "vpnUseNow").visible)
        press(page, "vpnChange")
        compare(sheet(page).step, 2)
        compare(page.vpnImport.correctTarget, ovpnId)
    }

    function test_closing_a_correction_with_nothing_typed_asks_nothing() {
        var page = makePage({ status: wireguard("protected"), profiles: savedVpns() })
        openCorrecting(page, travelId)
        press(page, "vpnCancel")
        tryVerify(function() { return !sheet(page).visible })
        wait(30)
        verify(!page.sheet.visible)                                      // the name filled in is not something typed
        verify(!page.vpnImport.correcting)
        // adding still adds
        bring(page, "privacy.add-vpn")
        mouseClick(child(row(page, "privacy.add-vpn"), "addVpn"))
        tryVerify(function() { return sheet(page).opened })
        compare(sheet(page).title, "Add your own VPN")
        compare(sheet(page).step, 1)
        pick(inSheet(page, "vpnCompany"), "custom-wireguard")
        press(page, "vpnNext")
        page.vpnImport.setText(wireGuardText)
        compare(inSheet(page, "vpnAdd").text, "Add")
        press(page, "vpnAdd")
        compare(args("importWireGuardProfileWithOptions"), JSON.stringify(["My WireGuard VPN", wireGuardText, "custom", 0, "", ""]))
        compare(apiClient.sent("replaceWireGuardProfile"), 0)
    }
}
