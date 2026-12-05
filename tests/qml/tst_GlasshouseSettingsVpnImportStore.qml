import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The store behind "Add your own VPN…", alone, on a stand-in client. What it asks for and when,
// the companies and the words it gives each one, what the draft still needs in every field, that
// adding sends exactly the draft and forgets the password as it sends, every answer the server
// can give to an add and to a switch, and that the answer counts the moment it lands although
// the ticket goes on while the app asks for the lists that follow.
TestCase {
    id: testCase
    name: "GlasshouseSettingsVpnImportStore"
    when: windowShown

    Support.TicketClient {
        id: apiClient
        property var networkProtectionProviderPresets: ({})
        property var networkProtectionImportResult: ({})
        property var networkProtectionSwitchResult: ({})
        signal networkProtectionChanged()
        function fetchNetworkProtectionProviderPresets() { note("fetchNetworkProtectionProviderPresets", []) }
        function importWireGuardProfileWithOptions(name, config, provider, port, protocol, source) {
            note("importWireGuardProfileWithOptions", [name, config, provider, port, protocol, source])
        }
        function importOpenVpnProfileWithOptions(name, config, username, password, provider, port, protocol, source) {
            note("importOpenVpnProfileWithOptions", [name, config, username, password, provider, port, protocol, source])
        }
        function replaceWireGuardProfile(profileId, name, config, provider, port, protocol, source) {
            note("replaceWireGuardProfile", [profileId, name, config, provider, port, protocol, source])
        }
        function replaceOpenVpnProfile(profileId, name, config, username, password, provider, port, protocol, source) {
            note("replaceOpenVpnProfile", [profileId, name, config, username, password, provider, port, protocol, source])
        }
        function switchNetworkProtectionProfile(targetProfileId, apply) { note("switchNetworkProtectionProfile", [targetProfileId, apply]) }
        // The server's answer lands in one of the app's properties, as the real client does it.
        function lands(property, value) {
            this[property] = value
            networkProtectionChanged()
        }
        // Answers the oldest ticket with these failures (some of them the lists asked for after).
        function finishWith(failures) {
            var which = waiting[0]
            waiting = waiting.filter(function(one) { return one !== which })
            requestFinished(which, failures.length === 0, {
                ticket: which, ok: failures.length === 0, requests: 4, failed: failures.length, cancelled: false, notSent: false, failures: failures
            })
            return which
        }
        function cancel() {
            var which = waiting[0]
            waiting = waiting.filter(function(one) { return one !== which })
            requestFinished(which, false, { ticket: which, ok: false, requests: 1, failed: 0, failures: [], cancelled: true, notSent: false })
        }
    }

    Window {
        id: testWindow
        width: 320; height: 240
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: storeComponent; Settings.VpnImportStore {} }
    // The store of download protection, as far as this store looks at it.
    Component { id: partnerComponent; Item { property bool changing: false } }
    // The same, with what it offers for a change the app stopped waiting for: it keeps the
    // changes given up on for both stores, each under its own key.
    Component {
        id: protectionComponent
        Item {
            property bool changing: false
            property var keys: []
            readonly property bool unsettled: keys.length > 0
            property string activeId: "cloudflare-warp"
            property var followed: []
            property var held: []
            property var ended: []
            function followUp(withStatus, withRoutes, withVpns) { followed = followed.concat([[withStatus, withRoutes, withVpns === true]]) }
            function holdUnsettled(key) { held = held.concat([key]); keys = keys.concat([key]) }
            function endUnsettled(key) { ended = ended.concat([key]); keys = keys.filter(function(one) { return one !== key }) }
            function confirmation(question, destructive) {
                return { title: question.title, message: (unsettled ? "Warned. " : "") + question.body, confirmText: question.confirm, destructive: unsettled || destructive === true }
            }
        }
    }

    // The same, with the saved VPNs as the server last listed them, for correcting one.
    Component {
        id: listPartnerComponent
        Item {
            property bool changing: false
            property bool unsettled: false
            property string activeId: "wg-use"
            property string vpnInUse: "wg-use"
            property var profiles: []
            property var followed: []
            function followUp(withStatus, withRoutes, withVpns) { followed = followed.concat([[withStatus, withRoutes, withVpns === true]]) }
        }
    }

    // The server's own shapes: its provider presets, and its answers to an import and to a switch.
    function preset(id, name, provider, methods, forwarding) {
        return { id: id, name: name, provider: provider, profileKinds: [], gatewayRuntimes: [], importMethods: methods, portForwarding: forwarding, notes: ["A server note."] }
    }
    function presets() {
        return { presets: [
            preset("cloudflare-warp", "Cloudflare WARP", "cloudflare", ["one_click_enrollment"], "unsupported"),
            preset("custom-wireguard", "Custom WireGuard", "custom", ["paste_conf", "upload_conf"], "manual"),
            preset("custom-openvpn", "Custom OpenVPN", "custom", ["upload_ovpn", "username_password"], "manual"),
            preset("tidewall", "Tidewall Access", "tidewall", ["provider_preset", "openvpn_conf"], "provider_api"),
            preset("harbourvpn", "Harbour VPN", "harbourvpn", ["provider_preset", "wireguard_conf", "openvpn_conf"], "provider_api"),
            preset("kestrel", "Kestrel", "kestrel", ["provider_preset", "wireguard_conf", "openvpn_conf"], "unsupported")
        ] }
    }
    function check(code, status, detail) {
        return { code: code, status: status, severity: status === "fail" ? "critical" : (status === "warn" ? "warning" : "info"), detail: detail || ("Server words about " + code + ".") }
    }
    function profile(id, name, kind, status) {
        return { id: id, name: name, kind: kind, enabled: true, strict: true, scope: "managed_downloaders", provider: "harbourvpn", gateway_runtime: kind === "openvpn_config" ? "gluetun_openvpn" : "gluetun_wireguard", status: status }
    }
    readonly property string wgId: "imported-wireguard-07042ed90fdc51b9bfaf1444b734407f"
    readonly property string ovId: "imported-openvpn-4351b6a5fecb5b8a9fbf961030442200"
    function wireGuardAdded(name) {
        return {
            profile: profile(wgId, name || "Home VPN", "wireguard_config", "unknown"),
            checks: ["wireguard_interface_section", "wireguard_private_key", "wireguard_address", "wireguard_peer_section",
                     "wireguard_public_key", "wireguard_endpoint", "wireguard_default_route", "wireguard_dns", "wireguard_hooks"]
                    .map(function(code) { return check(code, "pass") }),
            blocker: null
        }
    }
    function openVpnMissingLogin() {
        return {
            profile: profile(ovId, "Office VPN", "openvpn_config", "blocked"),
            checks: [check("openvpn_client_mode", "pass"), check("openvpn_remote", "pass"), check("openvpn_device", "pass"),
                     check("openvpn_auth_credentials", "fail", "OpenVPN config uses auth-user-pass; provide username and password before import.")],
            blocker: { code: "openvpn_auth_credentials_failed", title: "Imported VPN config is invalid",
                       detail: "OpenVPN config uses auth-user-pass; provide username and password before import.", severity: "critical" }
        }
    }
    function openVpnAdded() {
        return {
            profile: profile(ovId, "Office VPN", "openvpn_config", "unknown"),
            checks: [check("openvpn_client_mode", "pass"), check("openvpn_remote", "pass"), check("openvpn_device", "pass"),
                     check("openvpn_auth_credentials", "pass"), check("openvpn_auth_credentials", "pass")],
            blocker: null
        }
    }
    function switched(id, name, applied, blocker) {
        return {
            operationId: "6acff69d-a1f0-5e45-bc9f-ca0b3eb2043e", status: applied ? "applied" : "blocked", applyRequested: true,
            readyToApply: applied, applied: applied,
            previousProfile: { id: "cloudflare-warp", name: "Cloudflare WARP", kind: "cloudflare_warp", status: "protected" },
            targetProfile: { id: id, name: name, kind: "wireguard_config", status: "unknown" },
            checks: [], phases: [], blocker: blocker || null
        }
    }
    readonly property string wireGuardText: "[Interface]\nPrivateKey = abc\nAddress = 10.2.0.2/32\nDNS = 10.2.0.1\n[Peer]\nPublicKey = def\nAllowedIPs = 0.0.0.0/0\nEndpoint = 203.0.113.5:51820\n"
    readonly property string openVpnText: "client\ndev tun\nproto udp\nremote vpn.example.net 1194\nauth-user-pass\n"
    readonly property string openVpnNoLogin: "client\ndev tun\nremote vpn.example.net 1194\n"

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.networkProtectionProviderPresets = ({})
        apiClient.networkProtectionImportResult = ({})
        apiClient.networkProtectionSwitchResult = ({})
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }
    function makeStore(waiting) {
        var store = createTemporaryObject(storeComponent, host)
        verify(store !== null)
        if (waiting !== true) {
            store.load()
            apiClient.lands("networkProtectionProviderPresets", presets())
            apiClient.answer()
            verify(store.loaded)
        }
        return store
    }
    function labels(store) { return store.companyOptions.map(function(one) { return one.label }) }
    function args(name) { return JSON.stringify(apiClient.last(name).args) }
    // A draft ready to add: a WireGuard file from Harbour VPN.
    function wireGuardDraft(store) {
        verify(store.chooseCompany("harbourvpn"))
        store.setText(wireGuardText)
        store.draftName = "Home VPN"
        verify(store.ready, store.problemList.join(" "))
    }
    function openVpnDraft(store) {
        verify(store.chooseCompany("tidewall"))
        store.setText(openVpnText)
        store.draftName = "Office VPN"
        store.draftUser = "sam"
        store.setPassword("hunter2")
        verify(store.ready, store.problemList.join(" "))
    }

    // ---- the list of companies ----
    function test_nothing_is_asked_until_load_and_nothing_when_signed_out() {
        var store = makeStore(true)
        compare(apiClient.calls.length, 0)
        verify(!store.loading)
        apiClient.authToken = ""
        store.load()
        compare(apiClient.calls.length, 0)
        apiClient.authToken = "token"
        store.load()
        compare(apiClient.sent("fetchNetworkProtectionProviderPresets"), 1)
        compare(apiClient.outsideTickets, 0)                 // inside the store's own ticket
        verify(store.loading)
        store.load()                                         // one at a time
        compare(apiClient.sent("fetchNetworkProtectionProviderPresets"), 1)
        apiClient.lands("networkProtectionProviderPresets", presets())
        apiClient.answer()
        verify(store.loaded)
        verify(!store.loading)
        store.load()                                         // asked again when told, once the first is in
        compare(apiClient.sent("fetchNetworkProtectionProviderPresets"), 2)
        compare(apiClient.sent("importWireGuardProfileWithOptions") + apiClient.sent("importOpenVpnProfileWithOptions") + apiClient.sent("switchNetworkProtectionProfile"), 0)
    }
    function test_the_companies_in_plain_words() {
        var store = makeStore()
        // named companies by name, then the two by-hand choices; the built-in VPN is not offered
        compare(JSON.stringify(labels(store)), JSON.stringify(["Harbour VPN", "Kestrel", "Tidewall Access",
                "Another company (WireGuard settings)", "Another company (OpenVPN settings)"]))
        compare(store.companies.count, 5)
        var byId = ({})
        store.companyOptions.forEach(function(one) { byId[one.id] = one })
        compare(JSON.stringify(byId["harbourvpn"].kinds), JSON.stringify(["wireguard", "openvpn"]))
        compare(byId["harbourvpn"].help, "Paste its WireGuard or OpenVPN settings. With OpenVPN, add your VPN user name and password if it gave you one.")
        compare(byId["harbourvpn"].portWords, "This company can give you a port for faster torrents. Add its number under More options.")
        verify(byId["harbourvpn"].offersPort)
        compare(byId["harbourvpn"].provider, "harbourvpn")
        compare(JSON.stringify(byId["tidewall"].kinds), JSON.stringify(["openvpn"]))
        compare(byId["tidewall"].help, "Paste its OpenVPN settings, and your VPN user name and password if it gave you one.")
        compare(byId["kestrel"].portWords, "This company does not offer a port for faster torrents.")
        verify(!byId["kestrel"].offersPort)
        compare(byId["custom-wireguard"].help, "Paste its WireGuard settings.")
        compare(byId["custom-wireguard"].portWords, "If this company gave you a port number for torrents, add it under More options.")
        compare(byId["custom-wireguard"].portSource, "manual")
        compare(byId["harbourvpn"].portSource, "provider_api")
        verify(byId["custom-openvpn"].custom)
        compare(byId["custom-openvpn"].value, "custom-openvpn")
        // no server note and no server code is shown as words
        store.companyOptions.forEach(function(one) {
            verify(one.help.indexOf("note") < 0 && one.portWords.indexOf("provider_api") < 0)
        })
    }
    function test_rows_on_screen_are_kept_when_the_list_comes_again() {
        var store = makeStore()
        var before = store.companyOptions
        apiClient.lands("networkProtectionProviderPresets", presets())   // the same list again
        verify(store.companyOptions === before)              // nothing worked out again
        var fewer = presets()
        fewer.presets = fewer.presets.filter(function(one) { return one.id !== "kestrel" })
        apiClient.lands("networkProtectionProviderPresets", fewer)
        compare(store.companies.count, 4)
        compare(JSON.stringify(labels(store)), JSON.stringify(["Harbour VPN", "Tidewall Access",
                "Another company (WireGuard settings)", "Another company (OpenVPN settings)"]))
    }
    function test_with_no_usable_company_the_two_by_hand_choices_are_offered() {
        var store = makeStore(true)
        compare(JSON.stringify(labels(store)), JSON.stringify(["Another company (WireGuard settings)", "Another company (OpenVPN settings)"]))
        store.load()
        apiClient.lands("networkProtectionProviderPresets", { presets: [preset("cloudflare-warp", "Cloudflare WARP", "cloudflare", ["one_click_enrollment"], "unsupported")] })
        apiClient.answer()
        compare(JSON.stringify(labels(store)), JSON.stringify(["Another company (WireGuard settings)", "Another company (OpenVPN settings)"]))
    }
    function test_a_failed_first_load_says_so_and_a_failed_refresh_does_not() {
        var store = makeStore(true)
        store.load()
        apiClient.answer("The server did not answer")
        verify(store.failed)
        verify(!store.loaded)
        verify(!store.loading)
        compare(store.failure, "The server did not answer")
        compare(store.companyOptions.length, 2)              // a VPN can still be added by hand
        store.load()
        verify(store.loading)
        apiClient.lands("networkProtectionProviderPresets", presets())
        apiClient.answer()
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
        store.load()
        apiClient.answer("Gone again")
        verify(!store.failed)                                // nothing a person sees changes
        compare(store.failure, "")
        verify(store.loaded)
        compare(store.companyOptions.length, 5)
    }
    function test_a_load_dropped_by_a_sign_out_is_not_a_failure() {
        var store = makeStore(true)
        store.load()
        apiClient.cancel()
        verify(!store.failed)
        verify(!store.loading)
    }

    // ---- the draft ----
    function test_what_each_field_still_needs() {
        var store = makeStore()
        compare(store.missingFor("company"), "Choose your VPN company.")
        compare(store.missingFor("text"), "Paste the settings text from your VPN company.")
        compare(store.missingFor("name"), "")
        verify(!store.ready)
        compare(JSON.stringify(store.problemList), JSON.stringify(["Choose your VPN company.", "Paste the settings text from your VPN company."]))
        verify(store.chooseCompany("harbourvpn"))
        compare(store.missingFor("company"), "")
        store.setText("   ")
        compare(store.missingFor("text"), "Paste the settings text from your VPN company.")
        store.setText(wireGuardText)
        verify(store.ready)
        compare(store.nameHint, "Harbour VPN")
        // a port, only where the company offers one, and only a real port number
        store.draftPort = "70000"
        compare(store.missingFor("port"), "A port number is a whole number from 1 to 65535.")
        store.draftPort = "12.5"
        compare(store.missingFor("port"), "A port number is a whole number from 1 to 65535.")
        store.draftPort = "51413"
        compare(store.missingFor("port"), "")
        verify(store.chooseCompany("kestrel"))
        compare(store.draftPort, "")                         // dropped with a company that offers none
        store.draftPort = "51413"
        compare(store.missingFor("port"), "Kestrel does not offer a port for faster torrents.")
        store.draftPort = ""
        compare(store.missingFor("port"), "")
        compare(store.missingFor("nonsense"), "")
    }
    function test_the_kind_follows_the_company_and_the_pasted_text() {
        var store = makeStore()
        compare(store.draftKind, "wireguard")
        verify(store.chooseCompany("tidewall"))              // gives OpenVPN only
        compare(store.draftKind, "openvpn")
        verify(store.loginApplies)
        verify(!store.chooseKind("wireguard"))               // refused, nothing changes
        compare(store.draftKind, "openvpn")
        verify(!store.chooseKind("ipsec"))
        store.setText(wireGuardText)                         // WireGuard text for an OpenVPN-only company
        compare(store.draftKind, "openvpn")
        compare(store.textKind, "wireguard")
        compare(store.missingFor("text"), "This looks like WireGuard settings, but Tidewall Access gives OpenVPN settings. Paste the OpenVPN settings.")
        verify(!store.ready)
        verify(store.chooseCompany("harbourvpn"))            // gives both: the kind stays, the text still says which
        compare(store.draftKind, "openvpn")
        compare(store.missingFor("text"), "This looks like WireGuard settings. Choose WireGuard, or paste the OpenVPN settings.")
        verify(store.chooseKind("wireguard"))
        compare(store.missingFor("text"), "")
        store.setText(openVpnText)                           // pasting OpenVPN text picks OpenVPN
        compare(store.draftKind, "openvpn")
        verify(store.chooseCompany("custom-wireguard"))      // a company that gives the other kind takes its own
        compare(store.draftKind, "wireguard")
        compare(store.missingFor("text"), "This looks like OpenVPN settings, but this choice gives WireGuard settings. Paste the WireGuard settings.")
        compare(store.nameHint, "My WireGuard VPN")       // not "My own VPN", the name of the choice above
        compare(store.draftPortSource, "manual")
        verify(store.chooseCompany("harbourvpn"))
        compare(store.draftPortSource, "provider_api")       // the port options follow the company
        verify(!store.chooseCompany("nobody"))
        compare(store.missingFor("company"), "Choose your VPN company.")
    }
    function test_the_user_name_and_password_belong_with_openvpn_only() {
        var store = makeStore()
        verify(store.chooseCompany("harbourvpn"))
        store.setText(wireGuardText)
        store.draftUser = "sam"
        verify(!store.loginApplies)
        compare(store.missingFor("user"), "")
        verify(store.ready)
        store.draftUser = ""
        store.setText(openVpnText)                           // it asks for a user name and password
        verify(store.loginNeeded)
        compare(store.missingFor("user"), "These settings need your VPN user name.")
        compare(store.missingFor("password"), "These settings need your VPN password.")
        store.setText(openVpnNoLogin)                        // it does not: both optional, but never one alone
        verify(!store.loginNeeded)
        verify(store.ready)
        store.draftUser = "sam"
        compare(store.missingFor("password"), "Add the password too: the user name is saved only with a password.")
        store.draftUser = ""
        store.setPassword("hunter2")
        compare(store.missingFor("user"), "Add the user name too: the password is saved only with a user name.")
        store.draftUser = "sam"
        verify(store.ready)
    }
    function test_closing_the_sheet_forgets_the_draft() {
        var store = makeStore()
        openVpnDraft(store)
        store.draftPort = "51413"
        store.draftPortProtocol = "udp"
        store.clearDraft()
        compare(store.draftCompany, ""); compare(store.draftText, ""); compare(store.draftUser, "")
        compare(store.draftPassword, ""); compare(store.draftName, ""); compare(store.draftPort, "")
        compare(store.draftPortProtocol, "tcp"); compare(store.draftKind, "wireguard")
        verify(store.result === null)
    }
    function test_signing_out_forgets_the_draft_and_adds_nothing() {
        var store = makeStore()
        openVpnDraft(store)
        apiClient.authToken = ""
        compare(store.draftText, "")
        compare(store.draftPassword, "")
        openVpnDraft(store)
        verify(!store.add())
        compare(apiClient.sent("importOpenVpnProfileWithOptions"), 0)
        verify(store.switchQuestion === null)
        verify(!store.useAdded())
    }

    // ---- adding ----
    function test_adding_wireguard_sends_the_draft_and_nothing_else() {
        var store = makeStore()
        wireGuardDraft(store)
        verify(store.add())
        compare(apiClient.outsideTickets, 0)
        compare(args("importWireGuardProfileWithOptions"), JSON.stringify(["Home VPN", wireGuardText, "harbourvpn", 0, "", ""]))
        verify(store.importing.busy)
        verify(!store.add())                                 // one at a time
        compare(apiClient.sent("importWireGuardProfileWithOptions"), 1)
        tryCompare(store.importing, "slow", true)
    }
    function test_a_blank_name_and_a_port_are_sent_as_the_steps_show_them() {
        var store = makeStore()
        verify(store.chooseCompany("custom-wireguard"))
        store.setText(wireGuardText)
        store.draftPort = " 51413 "
        store.draftPortProtocol = "udp"
        verify(store.add())
        compare(args("importWireGuardProfileWithOptions"), JSON.stringify(["My WireGuard VPN", wireGuardText, "custom", 51413, "udp", "manual"]))
    }
    function test_a_vpn_left_unnamed_is_not_called_after_the_choice_it_sits_under() {
        var store = makeStore()
        compare(store.nameHint, "My VPN")                    // no company chosen yet
        verify(store.chooseCompany("custom-openvpn"))
        compare(store.nameHint, "My OpenVPN VPN")
        verify(store.chooseCompany("tidewall"))
        compare(store.nameHint, "Tidewall Access")
    }
    function test_adding_openvpn_sends_the_login_and_forgets_the_password_at_once() {
        var store = makeStore()
        openVpnDraft(store)
        store.draftPort = "6881"
        verify(store.add())
        compare(args("importOpenVpnProfileWithOptions"), JSON.stringify(["Office VPN", openVpnText, "sam", "hunter2", "tidewall", 6881, "tcp", "provider_api"]))
        compare(store.draftPassword, "")                     // before any answer
        compare(store.missingFor("password"), "Type your VPN password again.")
        verify(JSON.stringify(store.importing.outcome).indexOf("hunter2") < 0)
    }
    function test_an_add_settles_the_moment_its_answer_lands() {
        var store = makeStore()
        wireGuardDraft(store)
        store.importing.limit = 60
        verify(store.add())
        var ticket = apiClient.ticketOf("importWireGuardProfileWithOptions")
        apiClient.networkProtectionChanged()                 // some other list changing says nothing yet
        verify(store.importing.busy)
        verify(store.result === null)
        // the answer lands while the lists the app asks for after it are still out
        apiClient.lands("networkProtectionImportResult", wireGuardAdded())
        verify(!store.importing.busy)
        verify(store.importing.done)
        compare(store.result.state, "added")
        verify(apiClient.waiting.indexOf(ticket) >= 0)
        // those lists never end: the add is not given up on for it
        wait(120)
        verify(!store.importing.gaveUp)
        compare(store.importing.error, "")
        compare(store.result.state, "added")
        // the slow protection check that followed failed in the end: the add still worked
        apiClient.finishWith([{ endpoint: "/api/v1/network/protection/status", message: "Timed out", followUp: true }])
        verify(!store.importing.busy)
        verify(store.importing.done)
        compare(store.importing.error, "")
        compare(store.result.state, "added")
        compare(store.result.id, wgId)
        compare(store.result.name, "Home VPN")
        compare(store.result.words, "Home VPN is added.")
        verify(store.result.canUse)
        compare(store.result.checks.length, 9)
        compare(store.result.checks[0].words, "Has your own connection details.")
        compare(store.result.checks[0].status, "pass")
        compare(store.draftText, "")                         // the private key is not kept
        verify(store.add() === false)                        // the draft is empty again
    }
    function test_an_answer_the_same_as_the_last_one_is_read_when_the_ticket_ends() {
        apiClient.networkProtectionImportResult = wireGuardAdded()
        var store = makeStore()
        wireGuardDraft(store)
        verify(store.add())
        apiClient.lands("networkProtectionImportResult", wireGuardAdded())   // no change to see
        verify(store.importing.busy)
        apiClient.answer()
        verify(!store.importing.busy)
        compare(store.result.state, "added")
    }
    function test_a_warning_is_said_and_the_vpn_can_still_be_used() {
        var store = makeStore()
        wireGuardDraft(store)
        store.add()
        var answer = wireGuardAdded()
        answer.checks[6] = check("wireguard_default_route", "warn")
        answer.checks[7] = check("wireguard_dns", "warn")
        apiClient.lands("networkProtectionImportResult", answer)
        apiClient.answer()
        compare(store.result.words, "Home VPN is added. Elixir checks it again before using it.")
        verify(store.result.canUse)
        compare(store.result.checks[0].words, "May not send all download traffic through the VPN. Elixir checks this again before using it.")
        compare(store.result.checks[0].status, "warn")
        compare(store.result.checks[1].words, "Does not say how to look up web addresses, so Elixir uses its own way.")
        compare(store.result.checks[0].detail, "Server words about wireguard_default_route.")
    }
    function test_saved_but_not_usable_says_what_to_fix() {
        var store = makeStore()
        verify(store.chooseCompany("tidewall"))
        store.setText(openVpnNoLogin)                        // the steps cannot see the need, the server can
        store.draftName = "Office VPN"
        store.add()
        apiClient.lands("networkProtectionImportResult", openVpnMissingLogin())
        apiClient.answer()
        compare(store.result.state, "not-usable")
        verify(!store.result.canUse)
        compare(store.result.id, ovId)
        compare(store.result.words, "Office VPN was saved, but Elixir cannot use it yet. These settings need your VPN user name and password. Add them and try again.")
        compare(store.result.detail, "OpenVPN config uses auth-user-pass; provide username and password before import.")
        compare(store.result.checks[0].status, "fail")       // worst first
        compare(store.result.checks.length, 4)
        compare(store.draftText, openVpnNoLogin)             // kept, to be fixed
        verify(store.switchQuestion === null)                // nothing to switch to
        verify(!store.useAdded())
        compare(apiClient.sent("switchNetworkProtectionProfile"), 0)
    }
    function test_a_blocked_answer_with_an_unknown_check_has_neutral_words() {
        var store = makeStore()
        wireGuardDraft(store)
        store.add()
        apiClient.lands("networkProtectionImportResult", {
            profile: profile(wgId, "", "wireguard_config", "blocked"),
            checks: [check("wireguard_new_rule", "fail"), check("wireguard_other", "unknown"), check("wireguard_more", "warn"), check("wireguard_fine", "pass")],
            blocker: { code: "wireguard_new_rule_failed", title: "Imported VPN config is invalid", detail: "New rule.", severity: "critical" }
        })
        apiClient.answer()
        compare(store.result.words, "Your VPN was saved, but Elixir cannot use it yet. Failed a check.")
        compare(JSON.stringify(store.result.checks.map(function(one) { return one.words })),
                JSON.stringify(["Failed a check.", "Something to look at.", "Could not be checked.", "Passed a check."]))
    }
    function test_every_check_has_plain_words_both_ways() {
        var store = makeStore()
        var codes = ["wireguard_interface_section", "wireguard_private_key", "wireguard_address", "wireguard_peer_section", "wireguard_public_key",
                     "wireguard_endpoint", "wireguard_default_route", "wireguard_dns", "wireguard_hooks",
                     "openvpn_client_mode", "openvpn_remote", "openvpn_device", "openvpn_auth_credentials"]
        for (var i = 0; i < codes.length; ++i) {
            var passed = store.checkLine(check(codes[i], "pass")).words
            var failed = store.checkLine(check(codes[i], "fail")).words
            verify(passed !== "" && failed !== "" && passed !== failed, codes[i])
            verify(failed !== store.checkLine(check("unknown_code", "fail")).words, codes[i])
            verify(!/_/.test(passed + failed), codes[i])     // no server code in the words
        }
        compare(store.checkLine(check("wireguard_hooks", "fail")).words, "Has commands to run when it connects (PreUp or PostUp lines). Elixir does not take those: remove them and try again.")
        compare(store.checkLine(check("wireguard_dns", "unknown")).words, "Could not be checked.")
        compare(store.checkLine({ code: "openvpn_remote", status: "weird" }).status, "unknown")
    }
    function test_a_login_that_was_sent_is_said_to_be_kept() {
        var store = makeStore()
        openVpnDraft(store)
        store.add()
        apiClient.lands("networkProtectionImportResult", openVpnAdded())
        apiClient.answer()
        compare(store.result.state, "added")
        compare(store.result.checks.length, 4)               // the server reports this check twice
        compare(store.result.checks[3].words, "Your VPN user name and password are kept safely.")
        compare(store.draftUser, "")
        compare(store.missingFor("password"), "")
    }
    function test_a_refused_add_says_why_and_can_be_sent_again_with_the_password() {
        var store = makeStore()
        openVpnDraft(store)
        store.add()
        apiClient.answer("imported VPN config must not be empty", undefined, "/api/v1/network/protection/import/openvpn")
        verify(!store.importing.busy)
        verify(!store.importing.done)
        compare(store.importing.error, "Could not add this VPN. The server said: \u201Cimported VPN config must not be empty\u201D.")
        compare(store.importing.detail, "imported VPN config must not be empty")
        compare(store.result.state, "refused")
        compare(store.result.words, "Could not add this VPN.")
        compare(store.result.detail, "imported VPN config must not be empty")
        verify(!store.result.canUse)
        compare(store.draftText, openVpnText)                // the draft is kept
        verify(!store.importing.retry())                     // the password went with the first try
        compare(apiClient.sent("importOpenVpnProfileWithOptions"), 1)
        compare(store.missingFor("password"), "Type your VPN password again.")
        store.setPassword("hunter2")
        verify(store.importing.retry())
        compare(apiClient.sent("importOpenVpnProfileWithOptions"), 2)
        compare(store.importing.error, "")
        compare(args("importOpenVpnProfileWithOptions"), JSON.stringify(["Office VPN", openVpnText, "sam", "hunter2", "tidewall", 0, "", ""]))
    }
    function test_an_add_that_failed_with_no_words_still_says_so() {
        var store = makeStore()
        wireGuardDraft(store)
        store.add()
        apiClient.finishWith([{ endpoint: "/api/v1/network/protection/import/wireguard", message: "", followUp: false }])
        compare(store.importing.error, "Could not add this VPN.")
        compare(store.result.state, "refused")
        compare(store.result.detail, "")
    }
    function test_an_add_dropped_by_a_sign_out_says_nothing() {
        var store = makeStore()
        wireGuardDraft(store)
        store.add()
        apiClient.cancel()
        verify(!store.importing.busy)
        compare(store.importing.error, "")
        verify(store.result === null)
    }

    // ---- switching to it ----
    function addWireGuard(store) {
        wireGuardDraft(store)
        verify(store.add())
        apiClient.lands("networkProtectionImportResult", wireGuardAdded())
        apiClient.answer()
        compare(store.result.state, "added")
    }
    function test_switching_is_asked_about_then_sent() {
        var store = makeStore()
        verify(store.switchQuestion === null)
        addWireGuard(store)
        compare(store.switchQuestion.title, "Use Home VPN for downloads now?")
        compare(store.switchQuestion.body, "Downloads pause while Elixir moves them onto this VPN. This can take a few minutes. If it does not work, Elixir goes back to what was in use.")
        compare(store.switchQuestion.confirm, "Use Home VPN")
        compare(apiClient.sent("switchNetworkProtectionProfile"), 0)     // adding never switches
        verify(store.useAdded())
        compare(apiClient.outsideTickets, 0)
        compare(args("switchNetworkProtectionProfile"), JSON.stringify([wgId, true]))
        verify(store.switching.busy)
        verify(!store.useAdded())
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)
        // another switch's answer is not this one's
        apiClient.lands("networkProtectionSwitchResult", switched("cloudflare-warp", "Cloudflare WARP", true))
        verify(store.switching.busy)
        apiClient.lands("networkProtectionSwitchResult", switched(wgId, "Home VPN", true))
        verify(!store.switching.busy)
        verify(store.switching.done)
        compare(store.useResult.state, "in-use")
        compare(store.useResult.words, "Downloads now go through Home VPN.")
        apiClient.answer()
        compare(store.useResult.state, "in-use")
    }
    function test_a_switch_that_did_not_happen_says_why_in_plain_words() {
        var store = makeStore()
        addWireGuard(store)
        // only that nothing changed is known, never that downloads were protected
        var cases = {
            "target_profile_disabled": "Elixir did not switch to Home VPN. This VPN is turned off. Downloads stay as they were.",
            "active_profile_changed": "Elixir did not switch to Home VPN. The VPN in use changed just now. Look again, then try again.",
            "download_network_profile_invalid": "Elixir did not switch to Home VPN. Elixir cannot use these VPN settings. Downloads stay as they were.",
            "protected_downloaders_missing": "Elixir did not switch to Home VPN. Elixir's downloader is not installed yet, so there is nothing for the VPN to protect. Downloads stay as they were.",
            "gateway_runtime_unsupported": "Elixir did not switch to Home VPN. Elixir cannot run this kind of VPN on this server. Downloads stay as they were.",
            "openvpn_auth_incomplete": "Elixir did not switch to Home VPN. This VPN needs its user name and password. Add it again with them. Downloads stay as they were.",
            "wireguard_config_secret_unreadable": "Elixir did not switch to Home VPN. Elixir could not read the saved settings for this VPN. Add it again. Downloads stay as they were.",
            "profile_switch_orchestrator_apply_failed": "Elixir did not switch to Home VPN. Elixir's downloader could not be moved onto the VPN. Downloads stay as they were.",
            "profile_switch_post_apply_verification_failed": "Elixir did not switch to Home VPN. The VPN connected, but downloads were not hidden behind it. Downloads stay as they were.",
            "profile_switch_rollback_failed": "Elixir did not switch to Home VPN. It did not work, and going back to how downloads were before did not work either. Downloads may not be protected.",
            "something_new": "Elixir did not switch to Home VPN. Downloads stay as they were."
        }
        var n = 0
        for (var code in cases) {
            n += 1
            verify(store.useAdded())
            var answer = switched(wgId, "Home VPN", false, { code: code, title: "T", detail: "Server detail " + n, severity: "critical" })
            answer.operationId = "op-" + n                   // each answer differs, as the real ones do
            apiClient.lands("networkProtectionSwitchResult", answer)
            apiClient.answer()
            compare(store.useResult.state, "not-switched")
            compare(store.useResult.words, cases[code], code)
            compare(store.useResult.detail, "Server detail " + n)
            compare(store.switching.error, "")
        }
    }
    function test_a_switch_request_that_failed_can_be_tried_again() {
        var store = makeStore()
        addWireGuard(store)
        store.useAdded()
        apiClient.answer("Profile not found", undefined, "/api/v1/network/protection/switch")
        compare(store.switching.error, "Could not switch to this VPN. The server said: \u201CProfile not found\u201D.")
        compare(store.useResult.state, "not-switched")
        compare(store.useResult.words, "Could not switch to this VPN.")
        verify(store.switching.retry())
        compare(apiClient.sent("switchNetworkProtectionProfile"), 2)
        compare(args("switchNetworkProtectionProfile"), JSON.stringify([wgId, true]))
        compare(store.switching.error, "")
    }
    function test_a_long_switch_says_so_stays_busy_and_still_shows_the_answer() {
        var store = makeStore()
        addWireGuard(store)
        store.switching.patience = 60
        store.useAdded()
        tryCompare(store.switching, "waiting", true)
        verify(store.switching.busy)                         // still under way: a second press would start it twice
        verify(store.changing)
        compare(store.switching.error, "")                   // taking long is not a failure
        compare(store.switching.stillGoing, "Still switching. This can take a few minutes. You can close this while it goes on.")
        verify(!store.useAdded())
        compare(apiClient.sent("switchNetworkProtectionProfile"), 1)
        store.clearDraft()                                   // the sheet closed meanwhile: the switch is left to finish
        verify(store.switching.busy)
        verify(store.switching.waiting)
        apiClient.lands("networkProtectionSwitchResult", switched(wgId, "Home VPN", true))
        compare(store.switching.error, "")
        verify(!store.switching.waiting)
        compare(store.useResult.words, "Downloads now go through Home VPN.")
    }
    function test_no_switch_starts_while_another_change_of_the_vpn_is_under_way() {
        var store = makeStore()
        var partner = createTemporaryObject(partnerComponent, host)
        store.partner = partner
        addWireGuard(store)
        verify(!store.changing)
        partner.changing = true                              // a way being chosen, a switch or a repair
        verify(store.vpnBusy)
        verify(!store.useAdded())
        compare(apiClient.sent("switchNetworkProtectionProfile"), 0)
        partner.changing = false
        verify(store.useAdded())
        verify(store.changing)
        // adding another VPN meanwhile is not a change of the VPN in use
        verify(store.chooseCompany("harbourvpn"))
        store.setText(wireGuardText)
        verify(store.add())
    }
    function test_closing_the_sheet_after_adding_forgets_the_result() {
        var store = makeStore()
        addWireGuard(store)
        store.clearDraft()
        verify(store.result === null)
        verify(store.switchQuestion === null)
        verify(!store.importing.done)
    }

    function test_the_password_is_sent_as_typed() {
        var store = makeStore()
        openVpnDraft(store)
        store.setPassword("  hunter 2 ")
        verify(store.add())
        compare(args("importOpenVpnProfileWithOptions"), JSON.stringify(["Office VPN", openVpnText, "sam", "  hunter 2 ", "tidewall", 0, "", ""]))
        compare(store.draftPassword, "")
        // one made only of spaces is none
        apiClient.answer()
        store.setPassword("   ")
        compare(store.missingFor("password"), "These settings need your VPN password.")
        verify(!store.ready)
    }
    function test_a_switch_given_up_on_holds_the_others_back_until_the_server_says_how_things_stand() {
        // The rule now: nothing is held back. The protection store is told, keeps the one fact
        // for both stores, and is asked how downloads stand.
        var store = makeStore()
        var partner = createTemporaryObject(protectionComponent, host)
        store.partner = partner
        addWireGuard(store)
        verify(!store.unsettled)
        compare(store.confirmation(store.switchQuestion).message, store.switchQuestion.body)
        store.switching.limit = 40
        verify(store.useAdded())
        var sent = apiClient.ticketOf("switchNetworkProtectionProfile")
        tryCompare(store.switching, "gaveUp", true)
        verify(!store.switching.busy)
        compare(store.switching.error, "No answer came. Check whether it happened before you try again.")
        compare(store.useResult.state, "unknown")
        compare(store.useResult.words, store.switching.error)
        compare(JSON.stringify(partner.held), JSON.stringify(["i" + sent]))
        compare(JSON.stringify(partner.followed), JSON.stringify([[true, true, false]]))
        // nothing is shut because of it; the fact is the partner's, and the next question says so
        verify(!store.changing)
        verify(!store.vpnBusy)
        verify(store.unsettled)
        compare(store.unsettledWords, "An earlier change got no answer and may still be going on.")
        var asked = store.confirmation(store.switchQuestion)
        compare(asked.message, "Warned. " + store.switchQuestion.body)
        verify(asked.destructive)
        // an answer landing is not yet its reply: nothing is claimed from it
        apiClient.lands("networkProtectionSwitchResult", switched(wgId, "Home VPN", true))
        compare(store.useResult.state, "unknown")
        verify(store.unsettled)
        // the switch's own reply comes, says how it went, and ends the fact
        apiClient.answer(undefined, sent)
        compare(store.useResult.state, "in-use")
        compare(store.switching.error, "")
        compare(JSON.stringify(partner.ended), JSON.stringify(["i" + sent]))
        verify(!store.unsettled)
    }
    function test_a_switch_given_up_on_lets_go_when_its_request_ends() {
        var store = makeStore()
        var partner = createTemporaryObject(protectionComponent, host)
        store.partner = partner
        addWireGuard(store)
        store.switching.limit = 40
        verify(store.useAdded())
        var sent = apiClient.ticketOf("switchNetworkProtectionProfile")
        tryCompare(store.switching, "gaveUp", true)
        verify(!store.changing)
        apiClient.answer("Profile not found", sent, "/api/v1/network/protection/switch")
        verify(!store.unsettled)
        compare(JSON.stringify(partner.ended), JSON.stringify(["i" + sent]))
        compare(store.useResult.state, "not-switched")
        compare(store.switching.error, "Could not switch to this VPN. The server said: \u201CProfile not found\u201D.")
    }
    function test_a_switch_after_one_given_up_on_is_read_only_when_its_own_request_ends() {
        var store = makeStore()
        var partner = createTemporaryObject(protectionComponent, host)
        store.partner = partner
        addWireGuard(store)
        store.switching.limit = 40
        verify(store.useAdded())
        var first = store.switching.ticket
        tryCompare(store.switching, "gaveUp", true)
        store.switching.limit = 600000
        verify(store.useAdded())                             // asked again, after the question
        var second = store.switching.ticket
        // the first switch's late answer lands: it settles nothing of this press
        apiClient.lands("networkProtectionSwitchResult", switched(wgId, "Home VPN", true))
        verify(store.switching.busy)
        verify(store.useResult === null || store.useResult.state !== "in-use")
        // this press's own answer lands too: the two cannot be told apart
        var refused = switched(wgId, "Home VPN", false, { code: "target_profile_disabled", title: "T", detail: "D", severity: "critical" })
        refused.operationId = "another"
        apiClient.lands("networkProtectionSwitchResult", refused)
        verify(store.switching.busy)
        apiClient.answer(undefined, second)
        verify(!store.switching.busy)
        verify(!store.switching.done)
        compare(store.switching.error, "Elixir could not tell whether downloads were switched to this VPN.")
        compare(store.useResult.state, "unknown")
        verify(store.unsettled)                              // the first one's reply has not come
        // a third press while the first is still out is read when its own request ends
        verify(store.useAdded())
        var third = store.switching.ticket
        var applied = switched(wgId, "Home VPN", true)
        applied.operationId = "third"
        apiClient.lands("networkProtectionSwitchResult", applied)
        verify(store.switching.busy)
        apiClient.answer(undefined, third)
        compare(store.useResult.state, "in-use")
        verify(store.unsettled)                              // a later change answered says nothing of the first
        // the first one's own reply ends it, though a newer press was sent since
        apiClient.answer(undefined, first)
        compare(JSON.stringify(partner.ended), JSON.stringify(["i" + first]))
        verify(!store.unsettled)
        compare(store.useResult.state, "in-use")             // the newer press's answer stays
        // with nothing left out, a press settles the moment its answer lands
        verify(store.useAdded())
        var fourth = switched(wgId, "Home VPN", true)
        fourth.operationId = "fourth"
        apiClient.lands("networkProtectionSwitchResult", fourth)
        verify(!store.switching.busy)
        compare(store.useResult.state, "in-use")
    }
    function test_a_switch_settles_the_moment_its_answer_lands_while_the_lists_after_it_never_end() {
        var store = makeStore()
        var partner = createTemporaryObject(protectionComponent, host)
        store.partner = partner
        addWireGuard(store)
        store.switching.limit = 60
        verify(store.useAdded())
        var sent = store.switching.ticket
        apiClient.lands("networkProtectionSwitchResult", switched(wgId, "Home VPN", true))
        verify(!store.switching.busy)
        verify(!store.changing)
        compare(store.useResult.state, "in-use")
        wait(120)
        verify(!store.switching.gaveUp)
        compare(partner.held.length, 0)
        verify(apiClient.waiting.indexOf(sent) >= 0)
    }
    function test_an_add_given_up_on_asks_for_the_vpns_again_and_its_late_answer_settles_nothing() {
        var store = makeStore()
        var partner = createTemporaryObject(protectionComponent, host)
        store.partner = partner
        wireGuardDraft(store)
        store.importing.limit = 40
        verify(store.add())
        tryCompare(store.importing, "gaveUp", true)
        verify(!store.importing.busy)
        compare(store.importing.error, "No answer came. Check whether it happened before you try again.")
        verify(store.result === null)
        compare(JSON.stringify(partner.followed), JSON.stringify([[false, false, true]]))
        verify(partner.held.length === 0)                    // adding is not a change of the VPN in use
        // its late answer lands and its request ends: the panel's words stay
        apiClient.lands("networkProtectionImportResult", wireGuardAdded())
        apiClient.answer()
        verify(store.result === null)
        compare(store.importing.error, "No answer came. Check whether it happened before you try again.")
    }
    function test_an_add_after_one_given_up_on_is_not_settled_by_the_first_ones_answer() {
        var store = makeStore()
        var partner = createTemporaryObject(protectionComponent, host)
        store.partner = partner
        wireGuardDraft(store)
        store.importing.limit = 40
        verify(store.add())
        var first = apiClient.ticketOf("importWireGuardProfileWithOptions")
        tryCompare(store.importing, "gaveUp", true)
        store.importing.limit = 600000
        verify(store.add())                                  // the draft is still there
        var second = store.importing.ticket
        // both adds answer while the second's request is out
        apiClient.lands("networkProtectionImportResult", wireGuardAdded("Home VPN"))
        var other = wireGuardAdded("Home VPN")
        other.profile.id = "imported-wireguard-ffff"
        apiClient.lands("networkProtectionImportResult", other)
        apiClient.answer(undefined, first)                   // the first's request ends: nothing
        verify(store.importing.busy)
        apiClient.answer(undefined, second)
        verify(!store.importing.busy)
        verify(store.result === null)
        compare(store.importing.error, "Elixir could not tell whether this VPN was added. Look in Your VPNs before you try again.")
        compare(JSON.stringify(partner.followed[partner.followed.length - 1]), JSON.stringify([false, false, true]))
        compare(store.draftText, wireGuardText)              // kept: it is not known to be saved
    }
    function test_a_list_of_companies_that_never_comes_says_so_and_can_be_asked_again() {
        var store = makeStore(true)
        store.loadLimit = 50
        store.load()
        var first = store.loadTicket
        verify(store.loading)
        tryCompare(store, "failed", true)
        verify(!store.loading)
        compare(store.loadTicket, 0)
        compare(store.failure, "The request timed out.")
        store.load()
        compare(apiClient.sent("fetchNetworkProtectionProviderPresets"), 2)
        // the first one's late answer is not this store's request any more
        apiClient.answer(undefined, first)
        verify(!store.loaded)
        verify(store.loading)
        apiClient.lands("networkProtectionProviderPresets", presets())
        apiClient.answer()
        verify(store.loaded)
        verify(!store.failed)
        // a later look that never answers changes nothing, and the next one is sent
        store.load()
        tryCompare(store, "loadTicket", 0)
        verify(store.loaded)
        verify(!store.failed)
        store.load()
        compare(apiClient.sent("fetchNetworkProtectionProviderPresets"), 4)
    }
    function test_a_list_of_companies_that_comes_after_it_was_let_go_of_counts() {
        var store = makeStore(true)
        store.loadLimit = 50
        store.load()
        var first = store.loadTicket
        tryCompare(store, "failed", true)
        compare(store.failure, "The request timed out.")
        // the list comes after all, with no new look sent
        apiClient.lands("networkProtectionProviderPresets", presets())
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
        compare(store.companyOptions.length, 5)
        apiClient.answer(undefined, first)                   // its request ends: no harm
        verify(store.loaded)
        verify(!store.failed)
    }
    function test_a_new_add_forgets_how_a_switch_to_another_vpn_went() {
        var store = makeStore()
        addWireGuard(store)
        verify(store.useAdded())
        apiClient.lands("networkProtectionSwitchResult", switched(wgId, "Home VPN", true))
        apiClient.answer()
        compare(store.useResult.state, "in-use")
        wireGuardDraft(store)
        verify(store.add())
        verify(store.useResult === null)
        compare(store.switching.error, "")
    }

    // ---- correcting a saved VPN ----
    function savedVpns() {
        return [profile("cloudflare-warp", "Cloudflare WARP", "cloudflare_warp", "protected"),
                Object.assign(profile("wg-bad", "Home VPN", "wireguard_config", "blocked"), { provider: null }),
                Object.assign(profile("ov-bad", "Office VPN", "openvpn_config", "blocked"), { provider: "tidewall" }),
                profile("wg-ok", "Travel VPN", "wireguard_config", "unknown"),
                profile("wg-use", "Main VPN", "wireguard_config", "blocked"),
                profile("pp-bad", "Preset VPN", "provider_preset", "blocked")]
    }
    function sentChanges() {
        return ["importWireGuardProfileWithOptions", "importOpenVpnProfileWithOptions", "replaceWireGuardProfile", "replaceOpenVpnProfile", "switchNetworkProtectionProfile"]
               .reduce(function(sum, name) { return sum + apiClient.sent(name) }, 0)
    }
    function correctingStore() {
        var store = makeStore()
        var partner = createTemporaryObject(listPartnerComponent, host, { profiles: savedVpns() })
        store.partner = partner
        return store
    }
    function corrected(id, name, kind, status) {
        return { profile: profile(id, name, kind, status || "unknown"), checks: [check(kind === "openvpn_config" ? "openvpn_remote" : "wireguard_endpoint", "pass")], blocker: null }
    }
    function test_only_a_vpn_that_cannot_be_used_and_is_not_in_use_can_be_corrected() {
        var store = correctingStore()
        verify(store.canCorrect("wg-bad"))
        verify(store.canCorrect("ov-bad"))
        verify(!store.canCorrect("wg-ok"))                   // it can be used
        verify(!store.canCorrect("wg-use"))                  // the one in use
        verify(!store.canCorrect("pp-bad"))                  // no settings text to paste
        verify(!store.canCorrect("cloudflare-warp"))
        verify(!store.canCorrect("missing"))
        verify(!store.startCorrecting("wg-ok"))
        verify(!store.correcting)
        compare(sentChanges(), 0)
    }
    function test_correcting_starts_with_the_name_and_an_empty_box() {
        var store = correctingStore()
        wireGuardDraft(store)                                // an earlier draft is forgotten
        verify(store.startCorrecting("ov-bad"))
        verify(store.correcting)
        compare(store.correctTarget, "ov-bad")
        compare(store.correctName, "Office VPN")
        compare(store.draftName, "Office VPN")
        compare(store.nameHint, "Office VPN")
        compare(store.draftText, "")                         // the saved settings are never shown
        compare(store.draftKind, "openvpn")
        compare(store.draftCompany, "tidewall")              // the company it was added with
        verify(!store.chooseKind("wireguard"))
        compare(store.draftKind, "openvpn")
        compare(store.missingFor("company"), "")
        verify(store.startCorrecting("wg-bad"))
        compare(store.draftCompany, "custom-wireguard")      // no company: the by-hand choice of its kind
        compare(store.draftKind, "wireguard")
        compare(store.draftName, "Home VPN")
        store.clearDraft()
        verify(!store.correcting)
        compare(store.nameHint, "My VPN")
    }
    function test_settings_of_the_other_kind_are_refused_and_nothing_is_sent() {
        var store = correctingStore()
        verify(store.startCorrecting("wg-bad"))
        store.setText(openVpnText)
        compare(store.draftKind, "wireguard")                // the kind is the saved VPN's
        compare(store.missingFor("text"), "This VPN was added with WireGuard settings. Paste WireGuard settings, or add a new VPN for OpenVPN ones.")
        verify(!store.ready)
        verify(!store.add())
        verify(store.startCorrecting("ov-bad"))
        store.setText(wireGuardText)
        compare(store.missingFor("text"), "This VPN was added with OpenVPN settings. Paste OpenVPN settings, or add a new VPN for WireGuard ones.")
        verify(!store.add())
        compare(sentChanges(), 0)
    }
    function test_saving_a_wireguard_correction_sends_the_replace_once_with_that_id() {
        var store = correctingStore()
        store.partner.profiles = savedVpns().map(function(one) { return one.id === "wg-bad" ? Object.assign(one, { provider: "harbourvpn" }) : one })
        verify(store.startCorrecting("wg-bad"))
        compare(store.draftCompany, "harbourvpn")
        store.setText(wireGuardText)
        store.draftPort = "51413"
        verify(store.ready, store.problemList.join(" "))
        verify(store.add())
        compare(apiClient.outsideTickets, 0)
        compare(args("replaceWireGuardProfile"), JSON.stringify(["wg-bad", "Home VPN", wireGuardText, "harbourvpn", 51413, "tcp", "provider_api"]))
        verify(!store.add())                                 // one request per press
        compare(apiClient.sent("replaceWireGuardProfile"), 1)
        compare(apiClient.sent("importWireGuardProfileWithOptions") + apiClient.sent("replaceOpenVpnProfile"), 0)
    }
    function test_saving_an_openvpn_correction_sends_the_password_as_typed_and_forgets_it() {
        var store = correctingStore()
        verify(store.startCorrecting("ov-bad"))
        store.setText(openVpnText)
        store.draftUser = " sam "
        store.setPassword(" pw ")
        verify(store.add())
        compare(args("replaceOpenVpnProfile"), JSON.stringify(["ov-bad", "Office VPN", openVpnText, "sam", " pw ", "tidewall", 0, "", ""]))
        compare(store.draftPassword, "")
        compare(store.missingFor("password"), "Type your VPN password again.")
        compare(apiClient.sent("importOpenVpnProfileWithOptions"), 0)
    }
    function test_a_correction_is_settled_by_its_own_answer_as_an_add_is() {
        var store = correctingStore()
        verify(store.startCorrecting("wg-bad"))
        store.setText(wireGuardText)
        verify(store.add())
        // an answer about another VPN is not this one's
        apiClient.lands("networkProtectionImportResult", corrected(wgId, "Other VPN", "wireguard_config"))
        verify(store.importing.busy)
        apiClient.lands("networkProtectionImportResult", corrected("wg-bad", "Home VPN", "wireguard_config"))
        verify(!store.importing.busy)
        verify(store.importing.done)
        compare(store.result.state, "added")
        compare(store.result.id, "wg-bad")
        compare(store.result.words, "Home VPN is saved.")
        verify(store.result.canUse)
        compare(store.draftText, "")                         // the private key is not kept
        compare(store.switchQuestion.title, "Use Home VPN for downloads now?")
        compare(apiClient.sent("switchNetworkProtectionProfile"), 0)
        apiClient.answer()
        compare(store.result.state, "added")
    }
    function test_a_correction_that_still_cannot_be_used_can_be_corrected_again() {
        var store = correctingStore()
        verify(store.startCorrecting("ov-bad"))
        store.setText(openVpnNoLogin)
        verify(store.add())
        var answer = openVpnMissingLogin()
        answer.profile.id = "ov-bad"
        apiClient.lands("networkProtectionImportResult", answer)
        apiClient.answer()
        compare(store.result.state, "not-usable")
        compare(store.result.kind, "openvpn")
        compare(store.result.words, "Office VPN was saved, but Elixir cannot use it yet. These settings need your VPN user name and password. Add them and try again.")
        verify(store.switchQuestion === null)
        verify(store.correctAdded())
        compare(store.correctTarget, "ov-bad")
        compare(store.draftText, openVpnNoLogin)             // kept, to be fixed
    }
    function test_a_correction_right_after_an_add_shows_nothing_of_that_add_while_out_or_after_a_give_up() {
        var store = correctingStore()
        verify(store.startCorrecting("ov-bad"))
        store.setText(openVpnNoLogin)
        verify(store.add())
        var answer = openVpnMissingLogin()
        answer.profile.id = "ov-bad"
        apiClient.lands("networkProtectionImportResult", answer)
        apiClient.answer()
        compare(store.result.state, "not-usable")
        verify(store.correctAdded())
        store.importing.limit = 40
        verify(store.add())
        verify(store.importing.busy)
        verify(store.result === null)                        // the earlier answer is not this one's
        tryCompare(store.importing, "gaveUp", true)
        verify(store.result === null)
        compare(store.importing.error, "No answer came. Check whether it happened before you try again.")
        compare(apiClient.sent("replaceOpenVpnProfile"), 2)
        compare(apiClient.sent("importOpenVpnProfileWithOptions"), 0)
    }
    function test_a_correction_offers_the_port_whatever_company_was_found() {
        var store = correctingStore()
        // companies that say they offer no port, the by-hand one among them
        apiClient.lands("networkProtectionProviderPresets", { presets: [
            preset("custom-wireguard", "Custom WireGuard", "custom", ["paste_conf"], "unsupported"),
            preset("kestrel", "Kestrel", "kestrel", ["wireguard_conf"], "unsupported")
        ] })
        verify(store.startCorrecting("wg-bad"))
        compare(store.draftCompany, "custom-wireguard")
        verify(!store.chosen.offersPort)
        verify(store.portOffered)
        store.partner.profiles = savedVpns().map(function(one) { return one.id === "wg-bad" ? Object.assign(one, { provider: "kestrel" }) : one })
        verify(store.startCorrecting("wg-bad"))
        compare(store.draftCompany, "kestrel")
        verify(store.portOffered)
        store.setText(wireGuardText)
        store.draftPort = "51413"
        compare(store.missingFor("port"), "")
        verify(store.ready, store.problemList.join(" "))
        verify(store.add())
        compare(args("replaceWireGuardProfile"), JSON.stringify(["wg-bad", "Home VPN", wireGuardText, "kestrel", 51413, "tcp", "manual"]))
        // an add from such a company still offers none
        store.clearDraft()
        verify(store.chooseCompany("kestrel"))
        verify(!store.portOffered)
    }
    function test_a_correction_begun_before_the_list_of_companies_came_offers_the_port() {
        var store = makeStore(true)
        store.partner = createTemporaryObject(listPartnerComponent, host, { profiles: savedVpns() })
        verify(!store.loaded)
        verify(store.startCorrecting("wg-bad"))
        verify(store.portOffered)
    }
    function test_a_refused_correction_says_so_in_its_own_words() {
        var store = correctingStore()
        verify(store.startCorrecting("wg-bad"))
        store.setText(wireGuardText)
        verify(store.add())
        apiClient.answer("profile not found", undefined, "/api/v1/network/protection/import/wireguard")
        compare(store.importing.error, "Could not save these settings. The server said: \u201Cprofile not found\u201D.")
        compare(store.result.state, "refused")
        compare(store.result.words, "Could not save these settings.")
        verify(store.importing.retry())                      // sent again as a correction
        compare(apiClient.sent("replaceWireGuardProfile"), 2)
        compare(apiClient.sent("importWireGuardProfileWithOptions"), 0)
    }
    function test_a_correction_given_up_on_asks_for_the_vpns_again_and_infers_nothing() {
        var store = correctingStore()
        verify(store.startCorrecting("wg-bad"))
        store.setText(wireGuardText)
        store.importing.limit = 40
        verify(store.add())
        tryCompare(store.importing, "gaveUp", true)
        compare(store.importing.error, "No answer came. Check whether it happened before you try again.")
        compare(JSON.stringify(store.partner.followed), JSON.stringify([[false, false, true]]))
        apiClient.lands("networkProtectionImportResult", corrected("wg-bad", "Home VPN", "wireguard_config"))
        apiClient.answer()
        verify(store.result === null)
        compare(store.draftText, wireGuardText)              // kept: it is not known to be saved
    }
    function test_the_vpn_in_use_and_a_change_under_way_hold_a_correction_back() {
        var store = correctingStore()
        verify(store.startCorrecting("wg-bad"))
        store.setText(wireGuardText)
        verify(store.ready)
        store.partner.activeId = "wg-bad"                    // switched to meanwhile, from elsewhere
        compare(store.missingFor("save"), "This VPN is in use now, so its settings cannot be corrected here.")
        verify(!store.add())
        store.partner.activeId = "wg-use"
        store.partner.changing = true
        compare(store.missingFor("save"), "Another change to the VPN is under way. You can save when it is done.")
        verify(!store.add())
        store.partner.changing = false
        verify(store.add())
        compare(apiClient.sent("replaceWireGuardProfile"), 1)
    }
    function test_adding_after_a_correction_still_adds() {
        var store = correctingStore()
        verify(store.startCorrecting("wg-bad"))
        store.clearDraft()                                   // the sheet closed
        wireGuardDraft(store)
        verify(store.add())
        compare(args("importWireGuardProfileWithOptions"), JSON.stringify(["Home VPN", wireGuardText, "harbourvpn", 0, "", ""]))
        compare(apiClient.sent("replaceWireGuardProfile"), 0)
        apiClient.lands("networkProtectionImportResult", wireGuardAdded())
        apiClient.answer()
        compare(store.result.words, "Home VPN is added.")
    }
}
