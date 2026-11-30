import QtQuick
import Elixir 1.0
import ".."
import "../Plain.js" as Plain

// How downloads are protected: whether they go through the VPN right now, which of the four
// ways is in use, the VPNs the person added, and the check-up in Advanced.
//
// Two loads, both in the background and one at a time:
//   loadStatus()  asks only whether downloads are protected. The page calls it when Settings
//                 opens, for the group's line in the list (`summary`, `statusWord`, `statusTone`).
//                 The server's check is slow (it can take half a minute) and does real work, so
//                 it is asked for once, never on a timer.
//   load()        asks for everything the group and the check-up show, for when a part is in
//                 sight. `loaded` turns true once all of it is in.
//
// "Check again" is a person's action with one request, so it belongs to the row's own Ask:
//     checking.run(function() { store.checkAgain() })
//
// The other four actions are owned by the store, because whether one worked can only be read
// from what the server says after it (a switch that is blocked is still a good answer), and
// some go on with a second request after the first. Each is exposed as an Ask a row binds to
// as to its own (busy, slow, done, error, retry()): `choosing`, `switching`, `repairing` and
// `matching`. `done` is true only when the server says the change was made. Each one's
// sender returns false and sends nothing when it cannot run. Asking the person first is the
// row's job; the store offers the question's words (`wayQuestion()`, `vpnQuestion()`,
// `repairQuestion`). The three that change the VPN offer no "Try again": a change that did not
// work is made again from its own control, which asks first.
//
// Only one change of the VPN runs at a time, here or in the store that adds a VPN: `changing`
// says one of this store's is out, `vpnBusy` says one of either store's is. Matching the port
// counts as one, since it works on the downloader a change of the VPN replaces.
//
// A change the app stopped waiting for may still be going on on the server, and nobody can say
// for how long. Nothing is shut because of it: the store keeps the changes given up on, each
// under its own key, and `unsettled` is true while there is one. The rows say so quietly
// (`unsettledWords`), and every change asks first with one more sentence (`confirmation()`).
// A change leaves the set only when its own late reply comes; all of them go at sign-out or a
// change of server. Nothing else ends one: the server marks a VPN as in use before it has
// finished switching to it, and an answer to a later change says nothing about an earlier one.
// The store that adds a VPN keeps no fact of its own: it tells this one (`holdUnsettled()`,
// `endUnsettled()`).
//
// Every request for a list or the status has a LoadWatch, since the app's requests have no time
// limit of their own: one that never answers is let go of, and the next look can be sent.
//
// The server's answers use snake_case keys, but a status this app made up itself after setting
// up the built-in VPN uses camelCase, so every field is read under either spelling.
Item {
    id: root
    visible: false

    // The store that adds a VPN, handed over by the page. It can switch the VPN too, and two
    // changes of the VPN must never run at once.
    property Item partner: null
    // One of this store's changes of the VPN has its request out.
    readonly property bool changing: chooseAsk.busy || switchAsk.busy || repairAsk.busy || matchAsk.busy
    // A change of the VPN is under way here or in the partner: no other may start.
    readonly property bool vpnBusy: changing || (partner !== null && partner.changing === true)

    // ---- a change that got no answer ----
    // The changes given up on, by key ("p" or "i", then the request's ticket).
    property var givenUp: ({})
    property int givenUpCount: 0
    readonly property bool unsettled: givenUpCount > 0
    readonly property string unsettledWords: "An earlier change got no answer and may still be going on."
    readonly property string unsettledWarning: unsettledWords + " Starting another now can leave downloads unprotected for a while."
    function holdUnsettled(key) {
        var all = Object.assign({}, givenUp)
        all[String(key)] = true
        givenUp = all
        givenUpCount = Object.keys(all).length
    }
    // That change's own late reply came.
    function endUnsettled(key) {
        if (givenUp[String(key)] !== true) {
            return
        }
        var all = Object.assign({}, givenUp)
        delete all[String(key)]
        givenUp = all
        givenUpCount = Object.keys(all).length
    }
    function forgetUnsettled() {
        givenUp = ({})
        givenUpCount = 0
    }
    // What a row hands to the page's question. While a change may still be going on, the
    // question says so first and its button is marked as one that can do harm.
    function confirmation(question, destructive) {
        var body = String(question.body || "")
        return {
            title: question.title,
            message: unsettled ? (body !== "" ? unsettledWarning + " " + body : unsettledWarning) : body,
            confirmText: question.confirm,
            destructive: unsettled || destructive === true
        }
    }

    // ---- loading ----
    property int loadLimit: 120000              // the server's check can take half a minute
    property bool loaded: false                 // the full load's first good answer is in
    property bool failed: false                 // the full load's first answer was a failure
    property string failure: ""                 // the server's own words about that failure
    property double loadTicket: 0
    property bool loadAskedStatus: false        // the load in flight asked for the status too
    property double statusTicket: 0             // loadStatus()'s request
    property bool restIn: false                 // the full load's answers came in good once
    property bool statusKnown: false            // a good answer about the status came in once
    property bool statusFailed: false           // the first answer about the status failed
    property string statusFailure: ""           // the message the client reported for that failure
    readonly property bool loading: !loaded && (loadTicket !== 0 || (restIn && statusTicket !== 0))
    // True while this store is asking whether downloads are protected (not a row's own check).
    readonly property bool checking: statusTicket !== 0 || (loadTicket !== 0 && loadAskedStatus)
    readonly property string loadingWords: "Checking how downloads are protected…"
    readonly property string failedWords: "Could not check how downloads are protected."
    readonly property string checkingWords: "Checking… this can take up to half a minute."

    // What the server last said, as it said it.
    property var status: ({})
    property var profiles: []
    property var diagnostics: ({})
    property var plan: ({})

    // ---- the group's line in the list of groups ----
    // Before the server has said anything: no words while nothing is asked, "Checking" with a
    // spinner while it is. A first check that failed says so and claims nothing.
    // A status the server refused says why in a few words that fit the line.
    readonly property string summary: hasStatus ? stateSummary : statusFailed ? failedSummary : ""
    readonly property string failedSummary: {
        var refused = Plain.refusal(statusFailure)
        return refused === "owner" ? ownerOnlySummary : refused === "set-up" ? setUpSummary : "Could not check download protection"
    }
    readonly property string ownerOnlySummary: "Only for the person who runs this server"
    readonly property string setUpSummary: "Needs setting up on the server's computer"
    readonly property string statusWord: hasStatus ? stateWord : checking ? "Checking" : ""
    readonly property string statusTone: hasStatus ? stateTone : checking ? "busy" : "quiet"

    // ---- what is in use (worked out in take()) ----
    property bool hasStatus: false              // the server has said how downloads stand
    property string activeId: ""                // the setup in use, as the server calls it
    property string activeName: ""              // its name in words ("the built-in VPN", or the VPN's own name)
    // The way in use: "builtin", "own-vpn", "own-apps", "none", or "" when the server was set up
    // some other way (then `wayOther` is true and `wayOtherWords` says how).
    property string way: ""
    readonly property bool wayOther: hasStatus && way === ""
    property string wayOtherWords: ""
    // "protected", "waiting" (the VPN is down; downloads wait), "own-apps", "off", "direct"
    // (no VPN at all) or "unknown".
    property string protection: ""
    property bool protectedNow: false
    property bool waitingNow: false

    // ---- privacy.status ----
    property string statusWords: ""             // the headline: are downloads protected right now
    property string statusReason: ""            // why not, in plain words; "" when nothing is wrong
    // The server's own sentence about what stops it. Never the main words: only for a detail line.
    property string statusReasonDetail: ""
    property string coverWords: ""              // "It covers torrents and Usenet." while protected
    property string stateSummary: ""
    property string stateWord: ""
    property string stateTone: "quiet"

    // ---- privacy.way ----
    // "My own VPN" sends nothing by itself: the server has nothing to switch to until a VPN is
    // picked in "Your VPNs" (or added). choose("own-vpn") therefore returns false; the row opens
    // the next rows instead.
    readonly property var wayOptions: [
        { value: "builtin", label: "Free built-in VPN (recommended)", help: "Free, and set up for you. It can take a minute the first time. Torrents may be slower with it." },
        { value: "own-vpn", label: "My own VPN", help: "Use a VPN you pay for. It takes effect once you pick it under Your VPNs." },
        { value: "own-apps", label: "My own download apps (I protect them myself)", help: "Elixir does not put downloads through a VPN. Your own download apps must protect themselves." },
        { value: "none", label: "No downloads", help: "Nothing is downloaded. Streaming still works." }
    ]
    readonly property var firstRunChoice: ({ "builtin": "protected_downloads", "own-apps": "existing_stack", "none": "skip_downloads" })
    // The words of the question a row asks before changing the way. Every change also sets the
    // default app for torrents and Usenet, so each question says so.
    function wayQuestion(wanted) {
        var also = " It also sets the default app for torrents and Usenet."
        switch (String(wanted)) {
        case "builtin":
            return { title: "Use the free built-in VPN?", body: "Downloads pause while Elixir switches to it. This can take a minute the first time." + also, confirm: "Use the built-in VPN" }
        case "own-apps":
            return { title: "Use your own download apps?", body: "Elixir will stop putting downloads through a VPN. Your own download apps must protect themselves." + also, confirm: "Use my own download apps" }
        case "none":
            return { title: "Turn downloads off?", body: "Nothing new will be downloaded. Streaming still works." + also, confirm: "Turn downloads off" }
        }
        return { title: "", body: "", confirm: "" }
    }
    // The way change, owned by the store: whether it was made is read from the server's answer.
    // Its error says why it did not finish; the server may still have changed the default app for
    // torrents and Usenet, so the download routes are asked for again either way.
    readonly property Item choosing: chooseAsk
    property string choosingWay: ""             // what is being set up, for the words while waiting; never shown as the choice
    readonly property string choosingWords: choosingWay === "builtin"
        ? "Setting up the built-in VPN. This can take a minute the first time."
        : "Changing how downloads are protected…"
    // The setup each way switches to, as the server names it: the answer about that setup is
    // this choice's answer.
    readonly property var wayTarget: ({ "builtin": "cloudflare-warp", "own-apps": "external-only", "none": "downloads-skipped" })
    function choose(wanted) {
        var code = firstRunChoice[String(wanted)]
        if (code === undefined || vpnBusy || apiClient.authToken === "") {
            return false
        }
        choosingWay = String(wanted)
        var target = wayTarget[String(wanted)]
        return track(chooseAsk, chooseAsk.run(function() {
            root.expectSwitch(target)
            apiClient.applyFirstRunDownloadSetup(code)
        }))
    }

    // ---- privacy.vpns ----
    // The VPNs the person added (the built-in VPN and the server's own setups are not listed).
    // Fields: id, name, kindWords ("WireGuard", "OpenVPN" or "VPN"), inUse, note ("In use",
    // "Did not pass its last check" or ""). The one in use comes first.
    KeyedListModel {
        id: vpnList
        keyFields: ["id"]
        fields: ["id", "name", "kindWords", "inUse", "note"]
    }
    readonly property alias vpns: vpnList
    property int vpnCount: 0
    property string vpnInUse: ""                // the id of the listed VPN in use, "" when none is
    // Shown when "My own VPN" is in use and one has been added. A row that lets the person pick
    // "My own VPN" before it is in use shows the list on that pick too.
    readonly property bool vpnsShown: way === "own-vpn" && vpnCount > 0
    function vpnQuestion(id) {
        var name = vpnName(id)
        return {
            title: "Switch to " + name + "?",
            body: "Downloads pause for a moment while it changes. If it does not work, Elixir goes back to what was in use.",
            confirm: "Switch"
        }
    }
    // The switch, owned by the store: a blocked switch is still a good answer, and the routes
    // change with it, so they are asked for again afterwards.
    readonly property Item switching: switchAsk
    property string switchingName: ""
    readonly property string switchingWords: "Switching to " + switchingName + ". Downloads pause for a moment…"
    function useVpn(id) {
        var target = String(id || "")
        if (target === "" || vpnBusy || apiClient.authToken === "") {
            return false
        }
        switchingName = vpnName(target)
        return track(switchAsk, switchAsk.run(function() {
            root.expectSwitch(target)
            apiClient.switchNetworkProtectionProfile(target, true)
        }))
    }

    // ---- privacy.status: "Check again" ----
    // The row's own Ask runs it. The check is slow: up to half a minute. The row tells the store
    // when the answer was good (`checkedAgain()`), so that it counts as the server's word on how
    // downloads stand.
    function checkAgain() {
        apiClient.fetchNetworkProtectionStatus()
    }
    function checkedAgain() {
        if (apiClient.authToken === "") {
            return
        }
        statusKnown = true
        statusFailed = false
        take()
        checkLoaded()
    }

    // ---- advanced.checks ----
    // Fields: code (the key), title (what is checked, in words), result ("passed", "warning",
    // "unknown", "failed" or "quiet"), resultWords ("Passed", "Needs a look", "Failed", or for
    // the torrent check only "No port" or "Not used"), tone ("good", "attention", "bad",
    // "quiet"), detail (a line under it, or ""). A check the server warns about or could not
    // tell is never shown as passed. The torrent check is read from the code the server sends:
    // when no port can be had, or Elixir's torrents do not go through a VPN of the person's, it
    // is a quiet line that counts as neither passed nor needing a look. Failed first, then those
    // that need a look, then the quiet ones, then those that passed, each in the order the
    // server ran them. The built-in VPN's own checks are added while it is in use or being
    // repaired.
    KeyedListModel {
        id: checkList
        keyFields: ["code"]
        fields: ["code", "title", "result", "resultWords", "tone", "detail"]
    }
    readonly property alias checks: checkList
    property int checksFailed: 0
    property int checksWarned: 0
    property int checksPassed: 0
    property int checksQuiet: 0
    property string checksWords: ""             // "All 12 checks passed." / "1 check failed, 2 checks need a look."

    // ---- advanced.changes ----
    // The last six changes, newest first. Fields: id, words ("Switched to My VPN"), resultWords
    // ("Worked", "Did not work", ...), tone, when ("26 Nov, 14:05" in this computer's time).
    KeyedListModel {
        id: changeList
        keyFields: ["id"]
        fields: ["id", "words", "resultWords", "tone", "when"]
    }
    readonly property alias changes: changeList
    property int changeCount: 0
    readonly property int changesShown: 6

    // ---- advanced.repair ----
    // The reset works on the server's own built-in VPN (it has a fixed name there), and leaves it
    // switched off; so the repair resets it, then switches back to it, and the switch's answer
    // says whether it came back. Shown while that built-in VPN is in use, and still shown after a
    // repair that did not bring it back, until another way is chosen.
    readonly property string builtInId: "cloudflare-warp"
    property bool builtInInUse: false
    property bool repairTried: false
    readonly property bool repairShown: builtInInUse || repairTried
    readonly property var repairQuestion: ({
        title: "Repair the built-in VPN?",
        body: "Elixir resets the built-in VPN and switches back to it. Until it is back, which can take a minute, it protects nothing.",
        confirm: "Repair"
    })
    readonly property string repairingWords: repairStep === "switch"
        ? "Starting the built-in VPN again. This can take a minute…"
        : "Resetting the built-in VPN…"
    readonly property string repairedWords: "The built-in VPN is back."
    readonly property Item repairing: repairAsk
    property string repairStep: ""              // "reset" or "switch": the step sent last
    function repair() {
        if (vpnBusy || apiClient.authToken === "" || !repairShown) {
            return false
        }
        repairTried = true
        return track(repairAsk, repairAsk.run(sendReset))
    }
    // The two steps. Each says which it is, so retry() after a failed switch sends only the switch.
    function sendReset() {
        root.repairStep = "reset"
        repairAsk.failWords = "Could not repair the built-in VPN."
        apiClient.resetCloudflareWarpProfile(true)
    }
    function sendSwitchBack() {
        root.repairStep = "switch"
        repairAsk.failWords = "The built-in VPN was reset but has not come back."
        root.expectSwitch(root.builtInId)
        apiClient.switchNetworkProtectionProfile(root.builtInId, true)
    }

    // ---- advanced.port and advanced.port-match ----
    // "Match now" waits while a change of the VPN is under way, and none starts while it runs.
    // The server only knows the port the person typed when they added their VPN. It cannot test
    // whether the port is open.
    property int port: 0                        // 0 when none is known
    readonly property bool portKnown: port > 0
    property string portWords: ""
    // The row is shown whenever a port is known. "Match now" works when the server is also ready
    // to set it (`portMatchReady`); otherwise the row says why not (`planWords(plan)`). The
    // server stays ready after a match (it does not compare with the port in use), so the
    // button stays.
    property bool portMatchShown: false
    property bool portMatchReady: false
    readonly property string matchingWords: "Matching the port. This can take up to a minute and a half…"
    readonly property string matchedWords: "Matched"
    // The match, owned by the store: whether it was made is read from the plan the server gives
    // afterwards.
    readonly property Item matching: matchAsk
    // Asked only while an earlier change may still be going on; otherwise "Match now" sends at once.
    readonly property var matchQuestion: ({ title: "Match the port now?", body: "", confirm: "Match now" })
    // "Try again" after a failed match goes through the same door as the button: while an
    // earlier change may still be going on, the row asks first (it listens for this).
    signal matchAskFirst()
    function matchPort() {
        if (vpnBusy || apiClient.authToken === "" || !portMatchReady) {
            return false
        }
        return track(matchAsk, matchAsk.run(function() { apiClient.applyNetworkProtectionListenPortSync() }))
    }
    function retryMatch() {
        if (vpnBusy || apiClient.authToken === "" || !portMatchReady) {
            return false
        }
        if (unsettled) {
            matchAskFirst()
            return true
        }
        return matchPort()
    }

    // ---- reading the server's answers ----
    function text(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function field(object, snake, camel) {
        if (!object) {
            return undefined
        }
        var found = object[snake]
        return found === undefined || found === null ? object[camel] : found
    }
    function listOf(value) {
        return value && value.length !== undefined ? value : []
    }
    function vpnKind(kind) {
        return kind === "wireguard_config" || kind === "openvpn_config" || kind === "provider_preset"
    }
    // The server's older setups are shown to this app as stand-ins whose ids start "legacy-";
    // they are none of the four ways, whatever their kind.
    function wayOf(id, kind) {
        if (id.indexOf("legacy-") === 0) {
            return ""
        }
        if (id === "external-only") {
            return "own-apps"
        }
        if (id === "downloads-skipped") {
            return "none"
        }
        if (kind === "cloudflare_warp") {
            return "builtin"
        }
        return vpnKind(kind) ? "own-vpn" : ""
    }
    // What a past switch went to, in the words of the ways.
    function setupName(id) {
        if (id === "external-only" || id === "legacy-external-only") {
            return "your own download apps"
        }
        if (id.indexOf("legacy-") === 0) {
            return "an older setup"
        }
        return vpnName(id)
    }
    function vpnName(id) {
        if (id === builtInId) {
            return "the built-in VPN"
        }
        for (var i = 0; i < profiles.length; ++i) {
            if (text(profiles[i].id) === id) {
                var name = text(profiles[i].name).trim()
                return name !== "" ? "“" + name + "”" : "your VPN"
            }
        }
        return "your VPN"
    }

    // Why the VPN is not working, by the server's code. A code this app does not know gets a
    // neutral sentence; the server's own words are kept apart (statusReasonDetail).
    function reasonWords(code) {
        var c = text(code)
        if (c === "warp_runtime_pending") return "The built-in VPN is still starting. This can take a minute the first time."
        if (c === "warp_runtime_unavailable") return "The built-in VPN could not start."
        if (c === "warp_enrollment_missing" || c === "warp_identity_secret_invalid" || c === "warp_profile_missing")
            return "The built-in VPN needs setting up again. Repair it under Advanced."
        if (c.indexOf("wireguard_config_secret") === 0 || c.indexOf("openvpn_config_secret") === 0)
            return "The settings of your VPN are missing or damaged. Add the VPN again."
        if (c === "openvpn_auth_incomplete" || c === "openvpn_auth_credentials_failed")
            return "Your VPN needs its user name and password. Add it again with them."
        if (c === "protected_downloaders_missing") return "Elixir's downloader is not installed, so there is nothing to protect."
        if (c === "active_profile_disabled" || c === "target_profile_disabled") return "That VPN is turned off."
        if (c === "download_network_profile_invalid") return "The settings of that VPN cannot be used."
        if (c === "gateway_runtime_unsupported" || c === "wireguard_gateway_image_missing") return "This server cannot run that kind of VPN."
        if (c === "gateway_public_ip_unavailable" || c === "gateway_dns_failed") return "The VPN is not reaching the internet."
        if (c === "downloader_public_ip_unavailable" || c === "downloader_dns_failed")
            return "Elixir's downloader is not reaching the internet through the VPN."
        if (c === "download_network_kill_switch_failed") return "Elixir could not make sure downloads stop if the VPN drops."
        if (c === "download_network_leak_detected") return "Downloads could get out without the VPN, so they are held back."
        if (c === "download_network_leak_check_missing") return "Elixir could not check that downloads go through the VPN."
        if (c === "active_profile_changed") return "The VPN was changed from somewhere else in the meantime."
        if (c === "profile_switch_orchestrator_apply_failed" || c === "profile_switch_orchestrator_apply_not_enabled")
            return "Elixir could not restart its downloader on that VPN."
        if (c === "profile_switch_post_apply_verification_failed") return "The VPN connected, but downloads were not hidden behind it."
        if (c === "profile_switch_rollback_failed") return "The VPN did not work, and going back to what was in use before failed too."
        return "Something on the server is in the way."
    }

    // What each check looks at, by the server's code.
    function checkTitle(code) {
        var c = text(code)
        var titles = {
            managed_downloaders_detected: "Elixir's downloader is installed",
            active_profile_source: "Downloads use the protection you chose",
            active_profile_valid: "The settings in use can be used",
            target_profile_valid: "The settings in use can be used",
            active_profile_enabled: "The setup in use is turned on",
            target_profile_enabled: "The setup in use is turned on",
            legacy_profile_projection: "Downloads still use an older setup",
            legacy_vpn_enabled_without_protected_apps: "Downloads still use an older setup",
            protected_apps_selected: "Elixir's downloader is put behind the VPN",
            warp_enrollment_present: "The built-in VPN is set up for this server",
            warp_disclosure_accepted: "You accepted the built-in VPN's terms",
            warp_identity_scoped: "The built-in VPN's sign-in is stored safely",
            warp_state_volume_configured: "The built-in VPN keeps its state between restarts",
            warp_runtime_health: "The built-in VPN is running",
            warp_runtime_preparable: "The built-in VPN can be started",
            warp_profile_present: "The built-in VPN is there",
            warp_enrollment_reset: "The built-in VPN was reset",
            gateway_runtime_supported: "This server can run this VPN",
            wireguard_config_secret: "The VPN's settings are stored",
            openvpn_config_secret: "The VPN's settings are stored",
            openvpn_auth_credentials: "The VPN's user name and password are there",
            server_public_ip: "This server's internet address was found",
            gateway_public_ip: "The VPN's internet address was found",
            downloader_public_ip: "The internet address of Elixir's downloader was found",
            gateway_dns: "The VPN can look up websites",
            downloader_dns: "Elixir's downloader can look up websites",
            kill_switch: "Downloads stop if the VPN drops",
            downloader_ip_differs_from_server: "Downloads use a different address from this server",
            leak_check: "Nothing gets past the VPN",
            custom_vpn_profile_required: "A VPN of your own has been added"
        }
        if (titles[c] !== undefined) {
            return titles[c]
        }
        if (c.indexOf("torrent_reachability") === 0) {
            return "Incoming connections for torrents"
        }
        if (c.indexOf("wireguard_") === 0 || c.indexOf("openvpn_") === 0) {
            return "The VPN's settings are complete"
        }
        return "Another of Elixir's checks"
    }

    // What one past change was, by the server's name for it.
    function changeWords(event) {
        var op = text(event.operation)
        var evidence = event.evidence || ({})
        switch (op) {
        case "first_run_setup": return "Changed how downloads are protected"
        case "switch":
            var target = text(field(evidence, "target_profile_id", "targetProfileId") || event.profileId)
            if (target === "downloads-skipped") {
                return "Turned downloads off"
            }
            return target !== "" ? "Switched to " + setupName(target) : "Switched VPN"
        case "switch_preflight": return "Checked a VPN before using it"
        case "wireguard_profile_import":
        case "openvpn_profile_import":
        case "download_profile_import": return "Added a VPN"
        case "warp_profile_prepare": return "Set up the built-in VPN"
        case "warp_profile_reset": return "Reset the built-in VPN"
        case "default_protection": return "Turned on the built-in VPN when the server started"
        }
        return "Changed the VPN setup"
    }
    function changeResult(event) {
        var said = text(event.status)
        var evidence = event.evidence || ({})
        var blocker = evidence.blocker || null
        if (said === "blocked") {
            // Setting up the built-in VPN always ends "blocked: not started yet"; the switch that
            // follows starts it. That is not a failure.
            if (text(event.operation) === "warp_profile_prepare" && blocker && text(blocker.code) === "warp_runtime_pending") {
                return { words: "Ready to start", tone: "quiet" }
            }
            return { words: "Did not work", tone: "bad" }
        }
        if (said === "preflight_passed") {
            return { words: "Passed", tone: "good" }
        }
        if (said === "prepared") {
            return { words: "Checked, not changed", tone: "quiet" }
        }
        if (["completed", "applied", "ready", "reset", "enabled"].indexOf(said) >= 0) {
            return { words: "Worked", tone: "good" }
        }
        return { words: "", tone: "quiet" }
    }
    function whenWords(iso) {
        var when = new Date(text(iso))
        return isNaN(when.getTime()) ? "" : Qt.formatDateTime(when, "d MMM, HH:mm")
    }

    // What the plan for the port says, when it is not ready.
    function planWords(plan) {
        switch (text(plan.status)) {
        case "ready": return ""
        case "no_managed_qbittorrent": return "Elixir's downloader is not installed."
        case "blocked": return "Protection has a problem, or Elixir's downloader was not found."
        case "not_applicable": return "There is no port to match."
        }
        return "There is nothing to match right now."
    }

    // Works everything out again from what the server last said. Called on every change.
    function take() {
        status = apiClient.networkProtectionStatus || ({})
        var listed = apiClient.networkProtectionProfiles || ({})
        profiles = listOf(listed.profiles)
        diagnostics = apiClient.networkProtectionWarpDiagnostics || ({})
        plan = apiClient.networkProtectionListenPortSyncPlan || ({})

        var said = text(status.state)
        // What the app holds may be left from before a sign-out or from another server: only a
        // status asked for by this store since then counts.
        hasStatus = statusKnown && said !== ""
        var active = field(status, "active_profile", "activeProfile") || ({})
        activeId = text(active.id)
        var kind = text(active.kind)
        way = hasStatus ? wayOf(activeId, kind) : ""
        builtInInUse = hasStatus && activeId === builtInId && kind === "cloudflare_warp"
        // Another way was chosen: no repair left to finish. A reset leaves one of the older
        // stand-ins in use until the switch back, which is not a choice.
        if (way !== "" && way !== "builtin" && !repairAsk.busy) {
            repairTried = false
        }
        var ownName = text(active.name).trim()
        activeName = way === "builtin" ? "the built-in VPN" : ownName !== "" ? "“" + ownName + "”" : "your VPN"

        var blocker = status.blocker || null
        protectedNow = said === "protected"
        waitingNow = said === "blocked" || blocker !== null
        statusReason = waitingNow ? reasonWords(blocker ? blocker.code : "") : ""
        statusReasonDetail = waitingNow && blocker ? text(blocker.detail || blocker.title) : ""
        workOutState(said, kind)
        workOutCover()
        workOutVpns()
        workOutPort()
        workOutChecks()
        workOutChanges()
    }

    function workOutState(said, kind) {
        if (!hasStatus) {
            protection = ""; statusWords = ""; stateSummary = ""; stateWord = ""; stateTone = "quiet"; wayOtherWords = ""
            return
        }
        wayOtherWords = way !== "" ? ""
            : kind === "external_only" ? "Downloads are set up to use your own download apps. Pick one of these to change it."
            : kind === "direct" ? "Downloads are set up to go out without a VPN. Pick one of these to change it."
            : kind === "debrid_only" ? "Downloads are set up to use a debrid service only. Pick one of these to change it."
            : "Downloads were set up some other way. Pick one of these to change it."
        if (protectedNow) {
            protection = "protected"
            statusWords = way === "builtin" ? "Downloads are going through the built-in VPN."
                        : way === "own-vpn" ? "Downloads are going through your VPN " + activeName + "."
                        : "Downloads are going through a VPN."
            stateSummary = way === "builtin" ? "Protected by the built-in VPN" : way === "own-vpn" ? "Protected by your own VPN" : "Protected by a VPN"
            stateWord = "On"; stateTone = "good"
        } else if (waitingNow) {
            protection = "waiting"
            statusWords = way === "none" ? "Downloads are off, and the server reports a problem."
                        : way === "own-apps" ? "Downloads are waiting: the server reports a problem."
                        : "Downloads are waiting until the VPN is connected."
            stateSummary = way === "builtin" ? "The built-in VPN is not connected"
                         : way === "own-vpn" ? "Your VPN is not connected"
                         : way === "own-apps" ? "Your own download apps"
                         : way === "none" ? "Downloads are off" : "Downloads are waiting"
            stateWord = "Needs you"; stateTone = "attention"
        } else if (way === "own-apps") {
            protection = "own-apps"
            statusWords = "Elixir does not put downloads through a VPN. Protecting them is up to your own download apps."
            stateSummary = "Your own download apps"
            stateWord = "Your setup"; stateTone = "quiet"
        } else if (way === "none") {
            protection = "off"
            statusWords = "Downloads are off. Streaming still works."
            stateSummary = "Downloads are off"
            stateWord = "Off"; stateTone = "quiet"
        } else if (kind === "external_only" || said === "externally_managed") {
            // An older setup that leaves downloads to the person's own apps, as they chose.
            protection = "own-apps"
            statusWords = "Elixir does not put downloads through a VPN. Protecting them is up to your own download apps."
            stateSummary = "Your own download apps"
            stateWord = "Your setup"; stateTone = "quiet"
        } else if (said === "direct" || kind === "direct") {
            protection = "direct"
            statusWords = "Downloads are not protected: they go out without a VPN."
            stateSummary = "Not protected"
            stateWord = "Needs you"; stateTone = "attention"
        } else {
            protection = "unknown"
            statusWords = "Elixir cannot tell right now whether downloads are protected."
            stateSummary = "Protection not confirmed"
            stateWord = "Needs you"; stateTone = "attention"
        }
    }

    function workOutCover() {
        var apps = listOf(field(status, "protected_apps", "protectedApps"))
        var torrents = apps.indexOf("qbittorrent") >= 0, usenet = apps.indexOf("nzbget") >= 0
        coverWords = !protectedNow ? ""
                   : torrents && usenet ? "It covers torrents and Usenet."
                   : torrents ? "It covers torrents."
                   : usenet ? "It covers Usenet." : ""
    }

    function workOutVpns() {
        var first = [], rest = []
        var inUse = ""
        for (var i = 0; i < profiles.length; ++i) {
            var one = profiles[i]
            var kind = text(one.kind)
            if (!vpnKind(kind) || text(one.scope).indexOf("marketplace") === 0) {
                continue
            }
            var id = text(one.id)
            var using = hasStatus && id === activeId
            var name = text(one.name).trim()
            var row = {
                id: id,
                name: name !== "" ? name : "Unnamed VPN",
                kindWords: kind === "wireguard_config" ? "WireGuard" : kind === "openvpn_config" ? "OpenVPN" : "VPN",
                inUse: using,
                note: using ? "In use" : text(one.status) === "blocked" ? "Did not pass its last check" : ""
            }
            if (using) {
                inUse = id
                first.push(row)
            } else {
                rest.push(row)
            }
        }
        vpnList.setItems(first.concat(rest))
        vpnCount = first.length + rest.length
        vpnInUse = inUse
    }

    function workOutChecks() {
        var seen = ({})
        var all = []
        function add(list) {
            for (var i = 0; i < list.length; ++i) {
                var code = text(list[i].code)
                if (code === "" || seen[code]) {
                    continue
                }
                seen[code] = true
                all.push(list[i])
            }
        }
        add(listOf(status.checks))
        if (way === "builtin" || repairTried) {
            add(listOf(diagnostics.checks))     // the built-in VPN's own checks
        }
        var groups = { failed: [], warning: [], unknown: [], quiet: [], passed: [] }
        var noPort = false
        for (var j = 0; j < all.length; ++j) {
            var said = text(all[j].status)
            var code = text(all[j].code)
            var result = said === "pass" ? "passed" : said === "warn" ? "warning" : said === "fail" ? "failed" : "unknown"
            var words = result === "passed" ? "Passed" : result === "failed" ? "Failed" : "Needs a look"
            var tone = result === "passed" ? "good" : result === "failed" ? "bad" : "attention"
            var detail = result === "unknown" ? "The server could not tell." : ""
            if (code.indexOf("torrent_reachability") === 0 && result !== "passed" && result !== "failed") {
                var torrent = torrentCheck(code)
                if (torrent !== null) {
                    result = torrent.quiet ? "quiet" : result
                    words = torrent.words
                    tone = torrent.quiet ? "quiet" : "attention"
                    detail = torrent.detail
                    noPort = noPort || torrent.words === "No port"
                }
            }
            groups[result].push({ code: code, title: checkTitle(code), result: result, resultWords: words, tone: tone, detail: detail })
        }
        checkList.setItems(groups.failed.concat(groups.warning, groups.unknown, groups.quiet, groups.passed))
        checksFailed = groups.failed.length
        checksWarned = groups.warning.length + groups.unknown.length
        checksPassed = groups.passed.length
        checksQuiet = groups.quiet.length
        // The quiet lines are counted neither way.
        var total = checksFailed + checksWarned + checksPassed
        if (total === 0) {
            checksWords = noPort ? "Torrents may be slower." : ""
        } else if (checksFailed === 0 && checksWarned === 0) {
            var passedWords = checksPassed === 1 ? "The check passed." : "All " + checksPassed + " checks passed."
            checksWords = noPort ? passedWords + " Torrents may be slower." : passedWords
        } else {
            var parts = []
            if (checksFailed > 0) {
                parts.push(checksFailed + (checksFailed === 1 ? " check failed" : " checks failed"))
            }
            if (checksWarned > 0) {
                parts.push(checksWarned + (checksWarned === 1 ? " check needs a look" : " checks need a look"))
            }
            if (parts.length === 0) {
                parts.push(checksPassed + " of " + total + " checks passed")
            }
            checksWords = parts.join(", ") + "."
        }
    }

    // The torrent check the server warns about or could not tell, by its code: what it means
    // for this setup, or null for the usual words. Slower torrents are not less private.
    function torrentCheck(code) {
        if (code === "torrent_reachability_not_applicable" || code === "torrent_reachability_externally_managed") {
            return { quiet: true, words: "Not used", detail: "Elixir's torrents do not go through a VPN of yours." }
        }
        if (portKnown) {
            return { quiet: false, words: "Needs a look", detail: "Torrents cannot take incoming connections, so they may be slower." }
        }
        if (code === "torrent_reachability_no_forwarded_port") {
            return { quiet: true, words: "No port", detail: "The built-in VPN gives no port, so torrents may be slower. There is nothing to set." }
        }
        if (code === "torrent_reachability_unknown" && way === "own-vpn") {
            return { quiet: true, words: "No port", detail: "No port was entered when this VPN was added, so torrents may be slower." }
        }
        return null
    }

    function workOutChanges() {
        var events = listOf(field(diagnostics, "recent_events", "recentEvents"))
        var rows = []
        for (var i = 0; i < events.length && rows.length < changesShown; ++i) {
            var id = text(events[i].id)
            if (id === "") {
                continue
            }
            var result = changeResult(events[i])
            rows.push({
                id: id,
                words: changeWords(events[i]),
                resultWords: result.words,
                tone: result.tone,
                when: whenWords(field(events[i], "started_at", "startedAt"))
            })
        }
        changeList.setItems(rows)
        changeCount = rows.length
    }

    function workOutPort() {
        var reach = field(status, "torrent_reachability", "torrentReachability") || ({})
        var forwarded = field(reach, "forwarded_port", "forwardedPort")
        var typed = forwarded ? parseInt(forwarded.port) : NaN
        var target = parseInt(field(plan, "target_port", "targetPort"))
        var known = typed >= 1 && typed <= 65535 ? typed : target >= 1 && target <= 65535 ? target : 0
        port = known
        portMatchShown = known > 0
        portMatchReady = known > 0 && text(plan.status) === "ready" && target >= 1 && target <= 65535
        if (known > 0) {
            portWords = "Port " + known + ", as you entered it when you added your VPN. Elixir cannot test whether it is open."
        } else if (way === "builtin") {
            portWords = "The built-in VPN gives no port, so torrents may be slower."
        } else if (way === "own-vpn") {
            portWords = "No port was entered when this VPN was added."
        } else {
            portWords = "Not used: Elixir's torrents do not go through a VPN of yours."
        }
    }

    // ---- asking ----
    // Asks only whether downloads are protected, for the group's line.
    function loadStatus() {
        if (statusTicket !== 0 || (loadTicket !== 0 && loadAskedStatus) || apiClient.authToken === "") {
            return
        }
        var opened = apiClient.beginRequestTicket()
        statusTicket = opened
        apiClient.fetchNetworkProtectionStatus()
        apiClient.endRequestTicket(opened)
    }
    // Asks for everything the group and the check-up show. The status is left out while
    // loadStatus() is already asking for it.
    function load() {
        if (loadTicket !== 0 || apiClient.authToken === "") {
            return
        }
        var opened = apiClient.beginRequestTicket()
        loadTicket = opened
        loadAskedStatus = statusTicket === 0
        if (loadAskedStatus) {
            apiClient.fetchNetworkProtectionStatus()
        }
        apiClient.fetchNetworkProtectionProfiles()
        apiClient.fetchNetworkProtectionWarpDiagnostics()
        apiClient.fetchNetworkProtectionListenPortSyncPlan()
        apiClient.endRequestTicket(opened)
    }
    function firstFailure(result) {
        var failures = result && result.failures ? result.failures : []
        return failures.length > 0 ? String(failures[0].message || "") : ""
    }
    // The status's own failure in a ticket's answer (one that does not say which request it was
    // counts as the status's), else the first.
    function statusFailureOf(result) {
        var failures = result && result.failures ? result.failures : []
        for (var i = 0; i < failures.length; ++i) {
            var endpoint = String(failures[i].endpoint || "")
            if (endpoint === "" || /\/network\/protection\/status/.test(endpoint)) {
                return String(failures[i].message || "")
            }
        }
        return firstFailure(result)
    }
    // A load that failed may still have brought the status: true when no failure is the
    // status's own (one that does not say which request it was counts as the status's).
    function statusCameIn(result) {
        var failures = result && result.failures ? result.failures : []
        if (result && result.notSent === true) {
            return false
        }
        for (var i = 0; i < failures.length; ++i) {
            var endpoint = String(failures[i].endpoint || "")
            if (endpoint === "" || /\/network\/protection\/status/.test(endpoint)) {
                return false
            }
        }
        return true
    }

    // The requests for the status and the lists that never answer are let go of. A first look
    // says it failed; a later one changes nothing a person sees. An answer that still comes is
    // taken from the client's change signal like any other news, and its ticket counts for
    // nothing here.
    LoadWatch {
        id: statusWatch
        ticket: root.statusTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.statusTicket) {
                return
            }
            root.statusTicket = 0
            if (!root.statusKnown) {
                root.statusFailed = true
                root.statusFailure = statusWatch.said
                if (!root.loaded && root.restIn) {
                    root.failure = statusWatch.said
                }
            }
            root.checkLoaded()
        }
    }
    LoadWatch {
        id: loadWatch
        ticket: root.loadTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.loadTicket) {
                return
            }
            var askedStatus = root.loadAskedStatus
            root.loadTicket = 0
            root.loadAskedStatus = false
            if (askedStatus && !root.statusKnown) {
                root.statusFailed = true
                root.statusFailure = loadWatch.said
            }
            if (!root.loaded) {
                root.failed = true
                root.failure = loadWatch.said
            }
        }
    }
    LoadWatch {
        ticket: root.followTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.followTicket) {
                return
            }
            root.followTicket = 0
            root.followAskedStatus = false
            root.followNext()
        }
    }
    function checkLoaded() {
        if (loaded || !restIn) {
            return
        }
        if (statusKnown) {
            loaded = true
            failed = false
            failure = ""
        } else if (statusTicket === 0) {
            failed = true                       // the status this load waited for did not come
        }
    }

    // After an action whose answer did not say what is now true, asks again in the background:
    // the status when the action's own request failed, the download routes when the change
    // may have moved them, and the VPNs the person added when an add got no answer. One such
    // request at a time; a second wish waits for the first.
    property double followTicket: 0
    property bool followAskedStatus: false
    property var followWanted: null
    function followUp(withStatus, withRoutes, withVpns) {
        var vpnsToo = withVpns === true
        if (!withStatus && !withRoutes && !vpnsToo) {
            return
        }
        if (followTicket !== 0) {
            var wanted = followWanted || { status: false, routes: false, vpns: false }
            followWanted = { status: wanted.status || withStatus, routes: wanted.routes || withRoutes, vpns: wanted.vpns || vpnsToo }
            return
        }
        if (apiClient.authToken === "") {
            return
        }
        var opened = apiClient.beginRequestTicket()
        followTicket = opened
        followAskedStatus = withStatus && !checking
        if (followAskedStatus) {
            apiClient.fetchNetworkProtectionStatus()
        }
        if (withRoutes) {
            apiClient.fetchDownloadBrokerRoutes()
        }
        if (vpnsToo) {
            apiClient.fetchNetworkProtectionProfiles()
        }
        apiClient.endRequestTicket(opened)
    }
    function followNext() {
        var wanted = followWanted
        followWanted = null
        if (wanted) {
            followUp(wanted.status, wanted.routes, wanted.vpns)
        }
    }

    // ---- reading an action's answer ----
    // The setup the change under way asked for, and the switch answer the app held before it
    // was sent. The app keeps one switch answer for every switch, whoever asked for it, so only
    // a new answer about this setup is this change's answer.
    property string switchWanted: ""
    property string switchBefore: ""
    // How many different answers about this setup landed since it was sent. An earlier change
    // given up on can answer late about the same setup; with two, neither can be told for this
    // change's own.
    // That can only happen while a change given up on is still out (`switchWary`); otherwise the
    // answer is read as it is.
    property string switchSeen: ""
    property int switchLandings: 0
    property bool switchWary: false
    function expectSwitch(target) {
        switchWanted = String(target)
        switchBefore = JSON.stringify(apiClient.networkProtectionSwitchResult || ({}))
        switchSeen = switchBefore
        switchLandings = 0
        switchWary = unsettled
    }
    function noteSwitchAnswer() {
        if (switchWanted === "") {
            return
        }
        var answer = apiClient.networkProtectionSwitchResult || ({})
        var seen = JSON.stringify(answer)
        if (seen === switchSeen) {
            return
        }
        switchSeen = seen
        var target = answer.targetProfile || answer.target_profile || ({})
        if (text(target.id) === switchWanted) {
            switchLandings += 1
        }
    }
    // True when the action's own request went through: the ticket worked, or only a list the
    // app fetched after it failed.
    function sent(result) {
        return result !== null && result !== undefined && (result.ok === true || Plain.onlyFollowUps(result))
    }
    // What the server answered about this change's setup.
    function switchOutcome() {
        var answer = apiClient.networkProtectionSwitchResult || ({})
        var target = answer.targetProfile || answer.target_profile || ({})
        if (switchWary && switchLandings > 1) {
            return { known: false, worked: false, reason: "", unclear: true }
        }
        if (JSON.stringify(answer) === switchBefore || text(target.id) !== switchWanted) {
            return { known: false, worked: false, reason: "" }
        }
        var blocker = answer.blocker || null
        if (answer.applied === true && blocker === null) {
            return { known: true, worked: true, reason: "" }
        }
        return { known: true, worked: false, reason: blocker ? reasonWords(blocker.code) : "The server did not make the change." }
    }
    // For a change whose request went through: what to say when the change was not made, or ""
    // when it was.
    function refusal(result, notMade, after) {
        var outcome = switchOutcome()
        if (outcome.known) {
            return outcome.worked ? "" : notMade + " " + outcome.reason + after
        }
        // No answer about this setup came; what the server now says is in use tells.
        if (hasStatus && activeId === switchWanted) {
            return ""
        }
        if (outcome.unclear === true || (result && result.ok !== true)) {
            return "Elixir could not tell whether the change was made."  // the status after it did not come
        }
        return notMade + after
    }

    // The ticket of the change of the VPN sent last, and of each one the app stopped waiting for
    // (by ticket: which change it was). Each of those is listened for until its own reply comes.
    property double changeTicket: 0
    property var lateTickets: ({})
    function track(ask, ran) {
        if (ran) {
            changeTicket = ask.ticket
        }
        return ran
    }
    // The app stopped waiting for a change: nothing is shut, but it is kept and said until its
    // own reply comes.
    function giveUp(which) {
        var late = Object.assign({}, lateTickets)
        late[String(changeTicket)] = { which: which, reset: which === "repair" && repairStep === "reset" }
        lateTickets = late
        holdUnsettled("p" + changeTicket)
        followUp(true, true)
    }
    // A good status came in, from a load, a follow-up or "Check again".
    function heardStatus() {
        statusKnown = true
        statusFailed = false
        take()
    }
    // The reply of a change the app had stopped waiting for. It says how that change went, on
    // its row, only while no other change has been sent since and none other given up on is
    // left that could have answered instead.
    function lateAnswer(ticket, result) {
        var info = lateTickets[String(ticket)]
        var late = Object.assign({}, lateTickets)
        delete late[String(ticket)]
        lateTickets = late
        endUnsettled("p" + ticket)
        var ask = info.which === "choose" ? chooseAsk : info.which === "switch" ? switchAsk : info.which === "match" ? matchAsk : repairAsk
        var reset = info.reset === true
        if (ticket === changeTicket && !unsettled && !ask.busy && result.cancelled !== true) {
            if (!sent(result)) {
                ask.fail(ask.words(result))
            } else if (reset) {
                ask.fail("The built-in VPN was reset but has not come back.")   // nothing switched back to it
            } else {
                var refused = String(ask.judge(result) || "")
                if (refused === "") {
                    ask.succeed()
                } else {
                    ask.fail(refused)
                }
            }
        }
        followUp(true, ask !== matchAsk)
    }

    // Each change's own request is in its Ask; what it leaves unknown is asked for again here.
    // A change the app gave up waiting for may still be going on, so what is true is asked too.
    function chooseFinished(ok, result) {
        if (result.cancelled === true) {
            return
        }
        if (result.gaveUp === true) {
            giveUp("choose")
            return
        }
        // A change that went through brought the routes and the status again; one whose request
        // failed may have changed things anyway.
        if (result.waiting === true || !sent(result)) {
            followUp(true, true)
        }
    }
    function switchFinished(ok, result) {
        if (result.cancelled === true) {
            return
        }
        if (result.gaveUp === true) {
            giveUp("switch")
            return
        }
        // The switch rewrites the default routes, and its answer does not bring them.
        followUp(result.waiting === true || !sent(result), true)
    }
    function repairFinished(ok, result) {
        if (result.cancelled === true) {
            return
        }
        if (result.gaveUp === true) {
            giveUp("repair")
            return
        }
        if (result.waiting === true) {
            followUp(true, true)
            return
        }
        if (repairStep === "reset") {
            if (!ok) {
                followUp(true, false)           // see what the reset left behind
                return
            }
            // Downloads were moved to another way while the reset ran (from the classic screen,
            // say): switching back would undo it.
            if (way !== "" && way !== "builtin") {
                repairAsk.fail("Another way of protecting downloads was chosen in the meantime, so Elixir did not switch back to the built-in VPN.")
                return
            }
            track(repairAsk, repairAsk.run(sendSwitchBack))     // the reset leaves the VPN off: switch back to it
            return
        }
        followUp(!sent(result), true)
    }
    function matchFinished(ok, result) {
        if (result.cancelled === true) {
            return
        }
        if (result.gaveUp === true) {
            giveUp("match")
            return
        }
    }

    Ask {
        id: chooseAsk
        failWords: "Could not change how downloads are protected."
        canRetry: false
        judge: function(result) {
            return root.refusal(result, "The change did not finish.", " The default app for torrents and Usenet was changed anyway.")
        }
    }
    Ask {
        id: switchAsk
        failWords: "Could not switch the VPN."
        canRetry: false
        judge: function(result) { return root.refusal(result, "The VPN was not changed.", "") }
    }
    Ask {
        id: repairAsk
        failWords: "Could not repair the built-in VPN."
        canRetry: false
        // Only the switch back says whether the VPN came back.
        judge: function(result) {
            return root.repairStep === "reset" ? "" : root.refusal(result, "The built-in VPN was reset but has not come back.", "")
        }
    }
    Ask {
        id: matchAsk
        failWords: "Could not match Elixir's downloader to the port."
        // "Try again" waits while a change of the VPN runs, and asks first while an earlier one
        // may still be going on, as "Match now" does.
        retryVia: function() { return root.retryMatch() }
        // The answer brought the plan again. The server matches only when it is ready, and it
        // stays ready after a match.
        judge: function(result) {
            var now = apiClient.networkProtectionListenPortSyncPlan || ({})
            return root.text(now.status) === "ready" ? "" : "Not matched. " + root.planWords(now)
        }
    }
    Connections { target: chooseAsk; function onFinished(ok, result) { root.chooseFinished(ok, result) } }
    Connections { target: switchAsk; function onFinished(ok, result) { root.switchFinished(ok, result) } }
    Connections { target: repairAsk; function onFinished(ok, result) { root.repairFinished(ok, result) } }
    Connections { target: matchAsk; function onFinished(ok, result) { root.matchFinished(ok, result) } }

    Connections {
        target: apiClient
        function onNetworkProtectionChanged() {
            root.noteSwitchAnswer()
            root.take()
        }
        // Signed out, or moved to another server: what the app still holds is not this
        // session's, so nothing is claimed from it until it is asked for again.
        function onAuthTokenChanged() {
            if (apiClient.authToken !== "") {
                return
            }
            root.statusKnown = false
            root.statusFailed = false
            root.restIn = false
            root.loaded = false
            root.failed = false
            root.failure = ""
            root.repairTried = false
            root.lateTickets = ({})
            root.forgetUnsettled()
            root.take()
        }
        function onRequestFinished(ticket, ok, result) {
            if (ticket === 0) {
                return
            }
            if (ticket === root.statusTicket) {
                root.statusTicket = 0
                if (ok) {
                    root.heardStatus()
                } else if (!root.statusKnown && result.cancelled !== true) {
                    root.statusFailed = true
                    root.statusFailure = root.statusFailureOf(result)
                    if (!root.loaded && root.restIn) {
                        root.failure = root.firstFailure(result)
                    }
                }
                root.checkLoaded()
            } else if (ticket === root.loadTicket) {
                var askedStatus = root.loadAskedStatus
                root.loadTicket = 0
                root.loadAskedStatus = false
                if (ok) {
                    if (askedStatus) {
                        root.heardStatus()
                    } else {
                        root.take()
                    }
                    root.restIn = true
                    root.checkLoaded()
                } else if (result.cancelled !== true) {
                    // The status may have come although another list did not.
                    if (askedStatus && root.statusCameIn(result)) {
                        root.heardStatus()
                    } else if (askedStatus && !root.statusKnown) {
                        root.statusFailed = true
                        root.statusFailure = root.statusFailureOf(result)
                    }
                    if (!root.loaded) {
                        root.failed = true
                        root.failure = root.firstFailure(result)
                    }
                }
            } else if (root.lateTickets[String(ticket)] !== undefined) {
                root.lateAnswer(ticket, result)
            } else if (ticket === root.followTicket) {
                root.followTicket = 0
                var heard = root.followAskedStatus && result.cancelled !== true && (ok || root.statusCameIn(result))
                root.followAskedStatus = false
                if (heard) {
                    root.heardStatus()
                }
                root.followNext()
            }
        }
    }
    Component.onCompleted: take()
}
