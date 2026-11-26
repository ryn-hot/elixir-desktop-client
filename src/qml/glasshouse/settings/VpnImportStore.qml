import QtQuick
import Elixir 1.0
import ".."
import "../Plain.js" as Plain

// What "Add your own VPN…" shows and sends.
//
// `load()` asks the server for the VPN companies it knows. The steps fill in a draft (company,
// kind of settings, the pasted settings text, a name, a user name and password, and the port
// options under "More options"); `problems` says in plain words what each field still needs and
// `ready` is true when nothing does. `add()` sends the draft; `result` then says how it went.
// `useAdded()` switches downloads to the VPN just added, once the person has said yes.
//
// Adding and switching are two actions, not one. Adding only saves the settings: the server
// never starts using them by itself. Switching moves the download apps onto the VPN, pauses
// downloads while it does, can take minutes, and is refused for settings that failed a check.
// So the person sees the checks first and then chooses to switch.
//
// Both actions are the store's own (`importing` and `switching`), not a row's Ask, for three
// reasons. The server's answer is in the body, not the status: an import whose checks failed is
// still a good answer, and so is a switch that did not happen. The answer lands in a property the
// app keeps from earlier answers, so only the store can tell this press's answer from an old one.
// And the app asks for the VPN list and the slow protection check under the same ticket, so the
// ticket ends long after the answer is in: a press counts as answered the moment its answer
// lands. Rows bind to `importing` and `switching` exactly as to an Ask: busy, slow, done, error,
// detail, waiting, retry().
//
// The password is kept only until it is sent: the store clears it as it sends, never logs it,
// and nothing that can send again holds it. The settings text holds the person's private key,
// so it goes too once the VPN is added, when the sheet closes (`clearDraft()`) and on sign-out.
//
// A VPN saved with settings that cannot be used can be corrected in place (`startCorrecting()`
// or, right after such an add, `correctAdded()`). The draft is then for that one VPN: the
// server keeps a VPN's kind, so only settings of its own kind are taken, and `add()` sends the
// replace call with its id. The saved settings are secret and never come back, so the box
// starts empty. The VPN in use is never corrected here: the server would change its settings
// and restart nothing. Everything after the send is as for an add.
Item {
    id: root
    visible: false

    // The store of download protection, handed over by the page. It changes the VPN too, and
    // two changes of the VPN must never run at once.
    property Item partner: null
    // This store's switch is under way. Adding a VPN is not a change of the VPN in use.
    readonly property bool changing: switching.busy
    // A change of the VPN is under way here or in the partner: no other may start.
    readonly property bool vpnBusy: changing || (partner !== null && partner.changing === true)
    // An earlier change of the VPN, here or in the partner, got no answer and may still be going
    // on. The partner keeps that one fact for both stores; this store only tells it.
    readonly property bool unsettled: partner !== null && partner.unsettled === true
    readonly property string unsettledWords: "An earlier change got no answer and may still be going on."
    function tellPartner(name, args) {
        if (partner !== null && typeof partner[name] === "function") {
            partner[name].apply(partner, args)
        }
    }

    // ---- the list of VPN companies ----
    property int loadLimit: 60000
    property bool loaded: false                 // the first answer is in
    property bool failed: false                 // the first answer was a failure
    property string failure: ""
    property double loadTicket: 0
    readonly property bool loading: loadTicket !== 0 && !loaded
    property var presets: []                    // what the server last said, as it said it
    property string presetsSeen: ""

    // Each company a person can choose, in the order shown: the named companies by name, then
    // "Another company" for each kind of settings. Each one is
    //     { id, value, label, provider, kinds, offersPort, portSource, help, portWords, custom }
    // `kinds` lists "wireguard" and/or "openvpn"; `help` says which settings text to paste and
    // whether a user name and password apply; `portWords` says whether a port for faster
    // torrents is offered. The built-in VPN is not here: it is set up in the row above.
    // When the server has sent none (not loaded yet, or it failed) the two "Another company"
    // entries are still offered, so a VPN can be added by hand.
    property var companyOptions: []
    KeyedListModel {
        id: companyRows
        keyFields: ["id"]
        fields: ["id", "value", "label", "provider", "kinds", "offersPort", "portSource", "help", "portWords", "custom"]
    }
    readonly property var companies: companyRows        // the same list, kept in place on screen

    readonly property var kindOptions: [
        { value: "wireguard", label: "WireGuard" },
        { value: "openvpn", label: "OpenVPN" }
    ]
    readonly property var portProtocolOptions: [
        { value: "tcp", label: "TCP (most common)" },
        { value: "udp", label: "UDP" }
    ]
    // Where the port number comes from. The server only notes this; it does not ask the company
    // for a number, so the number itself is always the one typed in.
    readonly property var portSourceOptions: [
        { value: "manual", label: "I set it up with my VPN company" },
        { value: "provider_api", label: "My VPN company gives it out" }
    ]

    function kindWords(kind) { return kind === "openvpn" ? "OpenVPN" : (kind === "wireguard" ? "WireGuard" : "") }
    function listOf(preset, snake, camel) {
        var found = preset[camel]
        if (found === undefined || found === null) {
            found = preset[snake]
        }
        return found && found.length !== undefined ? found : []
    }
    // Which settings text a company gives, from the ways the server says it can be added.
    function kindsOf(preset) {
        var methods = listOf(preset, "import_methods", "importMethods").map(String)
        var kinds = []
        if (methods.indexOf("wireguard_conf") >= 0 || methods.indexOf("paste_conf") >= 0 || methods.indexOf("upload_conf") >= 0) {
            kinds.push("wireguard")
        }
        if (methods.indexOf("openvpn_conf") >= 0 || methods.indexOf("upload_ovpn") >= 0) {
            kinds.push("openvpn")
        }
        return kinds
    }
    function portWordsFor(mode) {
        if (mode === "unsupported") {
            return "This company does not offer a port for faster torrents."
        }
        if (mode === "provider_api") {
            return "This company can give you a port for faster torrents. Add its number under More options."
        }
        if (mode === "manual") {
            return "If this company gave you a port number for torrents, add it under More options."
        }
        return ""
    }
    function helpFor(kinds) {
        if (kinds.length === 2) {
            return "Paste its WireGuard or OpenVPN settings. With OpenVPN, add your VPN user name and password if it gave you one."
        }
        if (kinds[0] === "openvpn") {
            return "Paste its OpenVPN settings, and your VPN user name and password if it gave you one."
        }
        return "Paste its WireGuard settings."
    }
    function company(id, preset) {
        var kinds = kindsOf(preset)
        var mode = String(preset.portForwarding || preset.port_forwarding || "")
        var custom = String(preset.provider || "") === "custom" || String(id).indexOf("custom-") === 0
        return {
            id: String(id),
            value: String(id),
            label: custom ? "Another company (" + kindWords(kinds[0]) + " settings)" : String(preset.name || id),
            provider: String(preset.provider || ""),
            kinds: kinds,
            offersPort: mode === "manual" || mode === "provider_api",
            portSource: mode === "provider_api" ? "provider_api" : "manual",
            help: helpFor(kinds),
            portWords: portWordsFor(mode),
            custom: custom
        }
    }
    // Worked out once each time the server's list changes.
    function takePresets() {
        var named = [], custom = []
        for (var i = 0; i < presets.length; ++i) {
            var preset = presets[i] || ({})
            if (String(preset.id || "") === "" || kindsOf(preset).length === 0) {
                continue                        // the built-in VPN, or a company with no settings text to paste
            }
            var entry = company(preset.id, preset)
            if (entry.custom) {
                custom.push(entry)
            } else {
                named.push(entry)
            }
        }
        named.sort(function(a, b) { return a.label.localeCompare(b.label) })
        var hasWireGuard = custom.some(function(one) { return one.kinds.indexOf("wireguard") >= 0 })
        var hasOpenVpn = custom.some(function(one) { return one.kinds.indexOf("openvpn") >= 0 })
        if (!hasWireGuard) {
            custom.push(company("custom-wireguard", { provider: "custom", importMethods: ["paste_conf"], portForwarding: "manual" }))
        }
        if (!hasOpenVpn) {
            custom.push(company("custom-openvpn", { provider: "custom", importMethods: ["upload_ovpn"], portForwarding: "manual" }))
        }
        companyOptions = named.concat(custom)
        companyRows.setItems(companyOptions)
    }
    function take() {
        var catalog = apiClient.networkProtectionProviderPresets || ({})
        var list = catalog.presets || []
        var seen = JSON.stringify(list)
        if (seen === presetsSeen && companyOptions.length > 0) {
            return
        }
        presetsSeen = seen
        presets = list
        takePresets()
        // A list that comes after its request was let go of is still the server's list.
        if (!loaded && failed && loadTicket === 0 && list.length > 0 && apiClient.authToken !== "") {
            loaded = true
            failed = false
            failure = ""
        }
    }

    // Asks for the companies: once when the steps open, and again when told; one at a time.
    function load() {
        if (loadTicket !== 0 || apiClient.authToken === "") {
            return
        }
        var opened = apiClient.beginRequestTicket()
        loadTicket = opened
        apiClient.fetchNetworkProtectionProviderPresets()
        apiClient.endRequestTicket(opened)
    }
    // A request for the companies that never answers is let go of: a first look says it
    // failed, a later one changes nothing. An answer that still comes is taken from the
    // client's change signal like any other.
    LoadWatch {
        id: loadWatch
        ticket: root.loadTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.loadTicket) {
                return
            }
            root.loadTicket = 0
            if (!root.loaded) {
                root.failed = true
                root.failure = loadWatch.said
            }
        }
    }

    // ---- the draft the steps fill in ----
    property string draftCompany: ""            // a company's id
    property string draftKind: "wireguard"
    property string draftName: ""
    property string draftText: ""               // the pasted settings text
    property string draftUser: ""
    property string draftPassword: ""           // cleared the moment it is sent
    property string draftPort: ""               // typed text; blank is no port
    property string draftPortProtocol: "tcp"
    property string draftPortSource: "manual"
    property bool passwordUsed: false           // a password was sent and cleared; it has to be typed again

    // ---- correcting a saved VPN ----
    property string correctTarget: ""           // the id of the VPN being corrected; "" for an add
    property string correctKind: ""             // its kind of settings, which the server keeps
    property string correctName: ""             // its name when correcting began
    property string correctProvider: ""         // its company, sent again as it was
    readonly property bool correcting: correctTarget !== ""

    // The saved VPN with this id, as the protection store last heard it from the server.
    function savedProfile(id) {
        var list = partner !== null && partner.profiles ? partner.profiles : []
        for (var i = 0; i < list.length; ++i) {
            if (list[i] && String(list[i].id || "") === String(id)) {
                return list[i]
            }
        }
        return null
    }
    function kindOfProfile(kind) {
        return kind === "wireguard_config" ? "wireguard" : kind === "openvpn_config" ? "openvpn" : ""
    }
    function inUseNow(id) {
        return partner !== null && id !== "" && (String(partner.activeId || "") === id || String(partner.vpnInUse || "") === id)
    }
    // A saved WireGuard or OpenVPN VPN whose settings the server could not use, and not the
    // one in use. The list does not say this itself, so the VPN's own status is read.
    function canCorrect(id) {
        var saved = savedProfile(id)
        return saved !== null && kindOfProfile(String(saved.kind || "")) !== ""
            && String(saved.status || "") === "blocked" && !inUseNow(String(id))
    }
    // The company the VPN was added with, or "Another company" of its kind.
    function companyFor(provider, kind) {
        var fallback = ""
        for (var i = 0; i < companyOptions.length; ++i) {
            var one = companyOptions[i]
            if (one.kinds.indexOf(kind) < 0) {
                continue
            }
            if (!one.custom && provider !== "" && one.provider === provider) {
                return one.id
            }
            if (one.custom && fallback === "") {
                fallback = one.id
            }
        }
        return fallback
    }
    function beginCorrecting(id, kind, name, provider) {
        correctTarget = id
        correctKind = kind
        correctName = name
        correctProvider = provider
        draftKind = kind
        draftName = name
        var company = companyFor(provider, kind)
        if (company !== "") {
            chooseCompany(company)
        }
        draftKind = kind
    }
    // Opens the draft for correcting a saved VPN from Your VPNs, with an empty settings box.
    function startCorrecting(id) {
        var target = String(id || "")
        if (importing.busy || !canCorrect(target)) {
            return false
        }
        var saved = savedProfile(target)
        clearDraft()
        var name = String(saved.name || "").trim()
        beginCorrecting(target, kindOfProfile(String(saved.kind)), name !== "" ? name : "Unnamed VPN", String(saved.provider || ""))
        return true
    }
    // Right after an add whose settings cannot be used: corrects that VPN instead of making a
    // second one. What was pasted is kept, to be fixed.
    function correctAdded() {
        if (importing.busy || result === null || result.state !== "not-usable" || inUseNow(result.id)) {
            return false
        }
        beginCorrecting(result.id, result.kind, result.name, sentProvider)
        return true
    }

    readonly property var chosen: {
        for (var i = 0; i < companyOptions.length; ++i) {
            if (companyOptions[i].id === draftCompany) {
                return companyOptions[i]
            }
        }
        return null
    }
    // The kind of settings the pasted text looks like, from the same words the server looks for.
    readonly property string textKind: guessKind(draftText)
    // A user name and password belong only with OpenVPN settings. They are needed when the
    // settings say so (an auth-user-pass line); the server saves the VPN without them, but it
    // cannot be used.
    readonly property bool loginApplies: draftKind === "openvpn"
    readonly property bool loginNeeded: loginApplies && /^\s*auth-user-pass/im.test(draftText)
    // A correction always offers it, whatever company was found for the VPN or whether the list
    // of companies has come: what is sent replaces the saved port, so leaving the port out would
    // remove it without a word.
    readonly property bool portOffered: correcting || (chosen !== null && chosen.offersPort)
    // What the new VPN is called when the name is left blank. Not "My own VPN": that is the
    // name of the choice it sits under.
    readonly property string nameHint: correcting ? correctName
                                     : chosen === null ? "My VPN"
                                     : chosen.custom ? "My " + kindWords(draftKind) + " VPN" : chosen.label

    function guessKind(text) {
        var lower = String(text || "").toLowerCase()
        if (lower.indexOf("[interface]") >= 0 && lower.indexOf("[peer]") >= 0) {
            return "wireguard"
        }
        if (/^\s*client\s*$/m.test(lower) || /^\s*remote\s/m.test(lower)) {
            return "openvpn"
        }
        return ""
    }
    // Picking a company keeps the kind when the company offers it, and otherwise takes the
    // company's own. The port options follow the company, as they always have.
    function chooseCompany(id) {
        draftCompany = String(id)
        var picked = chosen
        if (picked === null) {
            return false
        }
        if (picked.kinds.indexOf(draftKind) < 0) {
            draftKind = picked.kinds.indexOf(textKind) >= 0 ? textKind : picked.kinds[0]
        }
        draftPortSource = picked.portSource
        if (!picked.offersPort) {
            draftPort = ""
        }
        return true
    }
    // False, and nothing changes, when the chosen company does not give that kind.
    function chooseKind(kind) {
        if (kind !== "wireguard" && kind !== "openvpn") {
            return false
        }
        if (correcting && kind !== correctKind) {
            return false                        // the server keeps a saved VPN's kind
        }
        if (chosen !== null && chosen.kinds.indexOf(kind) < 0) {
            return false
        }
        draftKind = kind
        return true
    }
    // Pasting settings text also picks its kind, when the company gives that kind. Not while
    // correcting: the kind is the saved VPN's.
    function setText(text) {
        draftText = String(text || "")
        var kind = guessKind(draftText)
        if (!correcting && kind !== "" && kind !== draftKind && (chosen === null || chosen.kinds.indexOf(kind) >= 0)) {
            draftKind = kind
        }
    }
    function setPassword(text) {
        draftPassword = String(text || "")
        if (draftPassword !== "") {
            passwordUsed = false
        }
    }
    function portNumber() {
        var typed = draftPort.trim()
        if (!/^\d+$/.test(typed)) {
            return 0
        }
        var number = parseInt(typed, 10)
        return number >= 1 && number <= 65535 ? number : 0
    }

    // What each field still needs, in plain words; "" when it needs nothing. Worked out once per
    // change of the draft.
    readonly property var problems: {
        var out = { company: "", kind: "", text: "", name: "", user: "", password: "", port: "", save: "" }
        var picked = chosen
        if (picked === null) {
            if (!correcting) {
                out.company = "Choose your VPN company."
            }
        } else if (picked.kinds.indexOf(draftKind) < 0) {
            out.kind = (picked.custom ? "This choice" : picked.label) + " gives " + kindWords(picked.kinds[0]) + " settings only."
        }
        if (draftText.trim() === "") {
            out.text = "Paste the settings text from your VPN company."
        } else if (correcting && textKind !== "" && textKind !== correctKind) {
            out.text = "This VPN was added with " + kindWords(correctKind) + " settings. Paste " + kindWords(correctKind)
                    + " settings, or add a new VPN for " + kindWords(textKind) + " ones."
        } else if (textKind !== "" && textKind !== draftKind) {
            if (picked !== null && picked.kinds.indexOf(textKind) < 0) {
                out.text = "This looks like " + kindWords(textKind) + " settings, but " + (picked.custom ? "this choice" : picked.label)
                        + " gives " + kindWords(draftKind) + " settings. Paste the " + kindWords(draftKind) + " settings."
            } else {
                out.text = "This looks like " + kindWords(textKind) + " settings. Choose " + kindWords(textKind)
                        + ", or paste the " + kindWords(draftKind) + " settings."
            }
        }
        if (loginApplies) {
            var user = draftUser.trim() !== "", password = draftPassword.trim() !== ""
            if (!user && (loginNeeded || password)) {
                out.user = loginNeeded ? "These settings need your VPN user name." : "Add the user name too: the password is saved only with a user name."
            }
            if (!password && (loginNeeded || user)) {
                out.password = passwordUsed ? "Type your VPN password again."
                             : (loginNeeded ? "These settings need your VPN password." : "Add the password too: the user name is saved only with a password.")
            }
        }
        if (draftPort.trim() !== "") {
            if (!portOffered) {
                out.port = (picked === null || picked.custom ? "This choice" : picked.label) + " does not offer a port for faster torrents."
            } else if (portNumber() === 0) {
                out.port = "A port number is a whole number from 1 to 65535."
            }
        }
        // Correcting the VPN in use would change its settings and restart nothing; and while a
        // change of the VPN runs, it may be moving downloads onto this very one.
        if (correcting) {
            if (inUseNow(correctTarget)) {
                out.save = "This VPN is in use now, so its settings cannot be corrected here."
            } else if (vpnBusy) {
                out.save = "Another change to the VPN is under way. You can save when it is done."
            }
        }
        return out
    }
    readonly property var problemList: {
        var order = ["company", "kind", "text", "name", "user", "password", "port", "save"]
        var out = []
        for (var i = 0; i < order.length; ++i) {
            if (problems[order[i]] !== "") {
                out.push(problems[order[i]])
            }
        }
        return out
    }
    readonly property bool ready: problemList.length === 0
    function missingFor(field) { return problems[field] !== undefined ? problems[field] : "" }

    // Forgets the draft and what the last press said. The sheet calls this when it closes.
    function clearDraft() {
        draftCompany = ""
        draftKind = "wireguard"
        draftName = ""
        draftText = ""
        draftUser = ""
        draftPassword = ""
        draftPort = ""
        draftPortProtocol = "tcp"
        draftPortSource = "manual"
        passwordUsed = false
        correctTarget = ""
        correctKind = ""
        correctName = ""
        correctProvider = ""
        if (!importing.busy) {
            importing.clear()
            result = null
            sentTarget = ""
        }
        if (!switching.busy) {
            switching.clear()
            useResult = null
        }
    }

    // ---- adding the VPN ----
    // How the last add or correction went; null before one. One of
    //     { state: "added", id, name, kind, canUse: true, words, detail: "", checks }
    //     { state: "not-usable", id, name, kind, canUse: false, words, detail, checks }   saved, but a check failed
    //     { state: "refused", canUse: false, words, detail }                         nothing was saved
    // `checks` is a list of { code, status ("pass", "warn", "fail" or "unknown"), words, detail },
    // one per check, worst first; `detail` is the server's own words, to show after ours.
    property var result: null
    property bool sentLogin: false              // the last add sent a user name and password
    property string sentTarget: ""              // the VPN the last press corrected; "" for an add
    property string sentKind: ""                // the kind of settings the last press sent
    property string sentProvider: ""            // the company the last press sent

    // Sends the draft. False when the draft is not ready or an add is already under way.
    function add() {
        if (!ready || importing.busy || apiClient.authToken === "") {
            return false
        }
        // How an earlier switch went is about another VPN: a new add never shows it.
        if (useResult !== null && !switching.busy) {
            switching.clear()
            useResult = null
        }
        // A correction made right after an add would otherwise go on showing that add's answer
        // while it is out, and after one that gets no answer, as if it were this one's.
        if (correcting) {
            result = null
        }
        return importing.run(function() { root.sendImport() })
    }
    // The password goes as it was typed; one made only of spaces counts as none.
    function sendImport() {
        var password = draftPassword.trim() === "" ? "" : draftPassword
        draftPassword = ""
        var user = loginApplies ? draftUser.trim() : ""
        sentLogin = user !== "" && password !== ""
        passwordUsed = loginApplies && password !== ""
        var name = draftName.trim() !== "" ? draftName.trim() : nameHint
        var provider = correcting ? correctProvider : (chosen !== null ? chosen.provider : "")
        var port = portOffered ? portNumber() : 0
        var protocol = port > 0 ? draftPortProtocol : ""
        var source = port > 0 ? draftPortSource : ""
        var target = correctTarget
        sentTarget = target
        sentKind = draftKind
        sentProvider = provider
        if (target !== "") {
            if (draftKind === "openvpn") {
                apiClient.replaceOpenVpnProfile(target, name, draftText, user, password, provider, port, protocol, source)
            } else {
                apiClient.replaceWireGuardProfile(target, name, draftText, provider, port, protocol, source)
            }
        } else if (draftKind === "openvpn") {
            apiClient.importOpenVpnProfileWithOptions(name, draftText, user, password, provider, port, protocol, source)
        } else {
            apiClient.importWireGuardProfileWithOptions(name, draftText, provider, port, protocol, source)
        }
        password = ""
    }

    // Plain words for each check the server runs on pasted settings: [when it passed, when not].
    readonly property var checkWords: ({
        wireguard_interface_section: ["Has your own connection details.", "Your own connection details are missing (the [Interface] part)."],
        wireguard_private_key: ["Has your private key.", "Your private key is missing (the PrivateKey line)."],
        wireguard_address: ["Has your address on the VPN.", "Your address on the VPN is missing (the Address line)."],
        wireguard_peer_section: ["Has the VPN server's details.", "The VPN server's details are missing (the [Peer] part)."],
        wireguard_public_key: ["Has the VPN server's key.", "The VPN server's key is missing (the PublicKey line)."],
        wireguard_endpoint: ["Has the VPN server's address.", "The VPN server's address is missing (the Endpoint line)."],
        wireguard_default_route: ["Sends all download traffic through the VPN.", "May not send all download traffic through the VPN. Elixir checks this again before using it."],
        wireguard_dns: ["Says how to look up web addresses.", "Does not say how to look up web addresses, so Elixir uses its own way."],
        wireguard_hooks: ["Runs no commands of its own.", "Has commands to run when it connects (PreUp or PostUp lines). Elixir does not take those: remove them and try again."],
        openvpn_client_mode: ["Is set up to connect to a VPN server.", "Is not set up to connect to a VPN server (the client line is missing)."],
        openvpn_remote: ["Has the VPN server's address.", "The VPN server's address is missing (the remote line)."],
        openvpn_device: ["Says how to connect.", "Does not say how to connect (the dev line is missing)."],
        openvpn_auth_credentials: ["Needs no user name and password.", "These settings need your VPN user name and password. Add them and try again."]
    })
    function checkLine(check) {
        var code = String(check.code || "")
        var status = String(check.status || "unknown").toLowerCase()
        if (["pass", "warn", "fail"].indexOf(status) < 0) {
            status = "unknown"
        }
        var known = checkWords[code]
        var words
        if (known !== undefined) {
            words = status === "pass" ? known[0] : (status === "unknown" ? "Could not be checked." : known[1])
            if (code === "openvpn_auth_credentials" && status === "pass" && sentLogin) {
                words = "Your VPN user name and password are kept safely."
            }
        } else {
            words = status === "pass" ? "Passed a check."
                  : status === "warn" ? "Something to look at."
                  : status === "fail" ? "Failed a check."
                  : "Could not be checked."
        }
        return { code: code, status: status, words: words, detail: String(check.detail || "") }
    }
    // The checks, one line per check (the server can report one check twice), worst first.
    function checkLines(checks) {
        var rank = { fail: 0, warn: 1, unknown: 2, pass: 3 }
        var byCode = ({}), out = []
        for (var i = 0; i < (checks || []).length; ++i) {
            var line = checkLine(checks[i] || ({}))
            var key = line.code !== "" ? line.code : "#" + i
            if (byCode[key] === undefined) {
                byCode[key] = out.length
                out.push(line)
            } else if (rank[line.status] < rank[out[byCode[key]].status]) {
                out[byCode[key]] = line
            }
        }
        return out.map(function(line, at) { return { line: line, at: at } })
                  .sort(function(a, b) { return rank[a.line.status] - rank[b.line.status] || a.at - b.at })
                  .map(function(one) { return one.line })
    }
    function readImport(answer) {
        var profile = answer.profile || ({})
        if (String(profile.id || "") === "") {
            return null
        }
        // A correction's answer is about the VPN it corrected, and no other.
        if (sentTarget !== "" && String(profile.id) !== sentTarget) {
            return null
        }
        var kind = kindOfProfile(String(profile.kind || ""))
        if (kind === "") {
            kind = sentKind
        }
        var name = String(profile.name || "") !== "" ? String(profile.name) : "Your VPN"
        var checks = checkLines(answer.checks)
        var blocker = answer.blocker
        var blocked = (blocker !== null && blocker !== undefined && String(blocker.code || "") !== "") || String(profile.status || "") === "blocked"
        if (!blocked) {
            var warned = checks.filter(function(one) { return one.status === "warn" }).length
            return {
                state: "added", id: String(profile.id), name: name, kind: kind, canUse: true, checks: checks, detail: "",
                words: name + (sentTarget !== "" ? " is saved." : " is added.") + (warned > 0 ? " Elixir checks it again before using it." : "")
            }
        }
        var worst = checks.length > 0 && checks[0].status === "fail" ? checks[0].words : "Its settings did not pass Elixir's checks."
        return {
            state: "not-usable", id: String(profile.id), name: name, kind: kind, canUse: false, checks: checks,
            words: name + " was saved, but Elixir cannot use it yet. " + worst,
            detail: blocker ? String(blocker.detail || "") : ""
        }
    }

    // The add under way, for rows to bind to as to an Ask. retry() sends the draft again, as it
    // now is: a password has to be typed again first.
    //
    // An add the app stopped waiting for has its answer counted for nothing; the list of VPNs is
    // asked for again so the person can see whether it was added. While such an add's request is
    // still out, the next add is read only when its own request ends, so that the earlier one's
    // late answer cannot settle it.
    Step {
        id: importStep
        answerName: "networkProtectionImportResult"
        failWords: root.sentTarget !== "" ? "Could not save these settings." : "Could not add this VPN."
        unclearWords: root.sentTarget !== "" ? "Elixir could not tell whether these settings were saved. Look in Your VPNs before you try again."
                                             : "Elixir could not tell whether this VPN was added. Look in Your VPNs before you try again."
        keepsLate: false
        read: function(answer) { return root.readImport(answer) }
        resend: function() { return root.add() }
        onFinished: function(ok, said) {
            if (importStep.gaveUp || importStep.unclear) {
                root.tellPartner("followUp", [false, false, true])
                return                          // not known; the error says so
            }
            if (ok) {
                root.result = importStep.outcome
                if (importStep.outcome.state === "added") {
                    root.draftText = ""         // it holds the private key; the server has it now
                    root.draftUser = ""
                    root.passwordUsed = false
                }
            } else {
                root.result = { state: "refused", canUse: false, words: importStep.failWords, detail: said }
            }
        }
    }
    readonly property Item importing: importStep

    // ---- switching to it ----
    // How the last switch went; null before one.
    //     { state: "in-use", id, name, words, detail: "" }
    //     { state: "not-switched", id, name, words, detail }   downloads stay as they were
    property var useResult: null
    property string switchTarget: ""
    property string switchName: ""

    // What to ask before switching; null when there is nothing to switch to.
    readonly property var switchQuestion: result !== null && result.canUse === true ? {
        title: "Use " + result.name + " for downloads now?",
        body: "Downloads pause while Elixir moves them onto this VPN. This can take a few minutes. "
            + "If it does not work, Elixir goes back to what was in use.",
        confirm: "Use " + result.name
    } : null

    // What the sheet hands to the page's question: while an earlier change may still be going
    // on, it says so first and its button is marked as one that can do harm.
    function confirmation(question) {
        if (partner !== null && typeof partner.confirmation === "function") {
            return partner.confirmation(question, false)
        }
        return { title: question.title, message: question.body, confirmText: question.confirm, destructive: false }
    }
    // Switches downloads to the VPN just added. The row asks the person first.
    function useAdded() {
        if (switchQuestion === null || vpnBusy || apiClient.authToken === "") {
            return false
        }
        switchTarget = result.id
        switchName = result.name
        return switching.run(function() { apiClient.switchNetworkProtectionProfile(root.switchTarget, true) })
    }
    readonly property var switchWords: ({
        target_profile_disabled: "This VPN is turned off.",
        active_profile_changed: "The VPN in use changed just now. Look again, then try again.",
        download_network_profile_invalid: "Elixir cannot use these VPN settings.",
        protected_downloaders_missing: "Elixir's downloader is not installed yet, so there is nothing for the VPN to protect.",
        gateway_runtime_unsupported: "Elixir cannot run this kind of VPN on this server.",
        openvpn_auth_incomplete: "This VPN needs its user name and password. Add it again with them.",
        profile_switch_orchestrator_apply_failed: "Elixir's downloader could not be moved onto the VPN.",
        profile_switch_post_apply_verification_failed: "The VPN connected, but downloads were not hidden behind it.",
        profile_switch_rollback_failed: "It did not work, and going back to how downloads were before did not work either. Downloads may not be protected."
    })
    function readSwitch(answer) {
        var target = answer.targetProfile || answer.target_profile || ({})
        if (String(target.id || "") !== switchTarget) {
            return null                         // another switch's answer, or an old one
        }
        if (answer.applied === true) {
            return { state: "in-use", id: switchTarget, name: switchName, words: "Downloads now go through " + switchName + ".", detail: "" }
        }
        var blocker = answer.blocker || ({})
        var code = String(blocker.code || "")
        var why = switchWords[code] !== undefined ? switchWords[code]
                : (/_secret_/.test(code) ? "Elixir could not read the saved settings for this VPN. Add it again." : "")
        // Only that nothing changed is known, not that downloads were protected before.
        var after = code === "profile_switch_rollback_failed" || code === "active_profile_changed" ? "" : " Downloads stay as they were."
        return {
            state: "not-switched", id: switchTarget, name: switchName, detail: String(blocker.detail || ""),
            words: "Elixir did not switch to " + switchName + "." + (why !== "" ? " " + why : "") + after
        }
    }
    // The switch under way, for rows to bind to as to an Ask. It can take minutes: after
    // `patience` it says `stillGoing`, quietly, and stays busy. After `limit` the app stops
    // waiting: nothing is shut because of it, the protection store is told that a change may
    // still be going on and asked how downloads stand, and the reply that still comes says how
    // it went. While an earlier change given up on may still answer, an answer is read only when
    // the press's own request ends, so that the earlier one's late answer cannot settle this press.
    Step {
        id: switchStep
        answerName: "networkProtectionSwitchResult"
        failWords: "Could not switch to this VPN."
        unclearWords: "Elixir could not tell whether downloads were switched to this VPN."
        patience: 90000
        stillGoing: "Still switching. This can take a few minutes. You can close this while it goes on."
        wary: root.unsettled
        read: function(answer) { return root.readSwitch(answer) }
        resend: function() { return root.useAdded() }
        onFinished: function(ok, said) {
            if (switchStep.gaveUp) {
                root.useResult = { state: "unknown", id: root.switchTarget, name: root.switchName, words: switchStep.error, detail: "" }
                root.tellPartner("holdUnsettled", ["i" + switchStep.endedTicket])
                root.tellPartner("followUp", [true, true])
                return
            }
            if (switchStep.unclear) {
                root.useResult = { state: "unknown", id: root.switchTarget, name: root.switchName, words: switchStep.error, detail: "" }
                root.tellPartner("followUp", [true, true])
                return
            }
            if (ok) {
                root.useResult = switchStep.outcome
            } else {
                root.useResult = { state: "not-switched", id: root.switchTarget, name: root.switchName, words: switchStep.failWords, detail: said }
            }
        }
        // A switch given up on has had its own reply: it is no longer one that may still be going on.
        onLateEnded: function(ticket) { root.tellPartner("endUnsettled", ["i" + ticket]) }
    }
    readonly property Item switching: switchStep

    // One press whose answer is read from `answerName` on apiClient, not from the ticket's
    // status. The answer counts the moment it lands, though the ticket goes on while the app
    // asks for the lists that follow it. While an earlier request given up on may still answer
    // about the same thing (`wary`, or one this Step gave up on is still out), it is read only
    // when the press's own ticket ends; two different answers landing meanwhile cannot be told
    // apart, and then `unclear` is true and `error` says so.
    component Step: Item {
        id: step
        visible: false
        property string answerName: ""
        property var read: null                 // function(answer): the outcome, or null when the answer is not this press's
        property var resend: null               // what retry() does
        property string failWords: "That did not work."
        property string unclearWords: "Elixir could not tell how this went."
        property int patience: 0                // milliseconds; 0 never says it is still going
        property string stillGoing: "This is taking a while. It may still finish."
        property int limit: 600000              // milliseconds before giving up waiting; 0 never gives up
        property string gaveUpWords: "No answer came. Check whether it happened before you try again."
        property bool wary: false               // an earlier request elsewhere may still answer about the same thing
        property bool keepsLate: true           // a request given up on still says how it went when it ends
        // The app stopped waiting for the last press; the work may still be going on.
        property bool gaveUp: false
        property bool unclear: false
        property var lateTickets: []            // tickets given up on whose replies have not come
        property double lastTicket: 0           // the ticket of the press sent last
        property bool readsLater: false         // this press is read when its own ticket ends
        property double ticket: 0
        property bool answered: false
        property bool waiting: false            // patience ran out; the answer is still waited for
        // Still busy while waiting: asking again would start the work twice.
        readonly property bool busy: ticket !== 0 && !answered
        property bool slow: false
        property bool done: false               // the server answered; the outcome says what it said
        property string error: ""               // a request that failed: the app's words, then the reason
        property string detail: ""              // the server's own words about the failure
        property var outcome: null
        property string before: ""
        property string seen: ""                // the last answer that landed during this press
        property int landings: 0                // how many different answers for this press landed
        // The request that just ended, for the owner: its ticket, and whether it was one given up on.
        property double endedTicket: 0
        property bool endedLate: false
        signal finished(bool ok, string said)   // `said` is the server's words about a failure
        signal dropped()                        // signed out or changed server under way
        signal lateEnded(double ticket)         // the reply of a request given up on came

        function run(send) {
            if (busy || typeof send !== "function") {
                return false
            }
            clear()
            gaveUp = false
            unclear = false
            readsLater = wary || lateTickets.length > 0
            before = JSON.stringify(apiClient[answerName] || ({}))
            seen = before
            landings = 0
            var opened = apiClient.beginRequestTicket()
            ticket = opened
            lastTicket = opened
            send()
            apiClient.endRequestTicket(opened)
            stepSlow.restart()
            if (patience > 0) {
                stepPatience.restart()
            }
            if (limit > 0) {
                stepLimit.restart()
            }
            return true
        }
        function retry() { return typeof resend === "function" ? resend() : false }
        function clear() {
            answered = false
            waiting = false
            slow = false
            done = false
            error = ""
            detail = ""
            outcome = null
        }
        function forgetLate() {
            gaveUp = false
            lateTickets = []
        }
        function stopTimers() {
            stepSlow.stop()
            stepPatience.stop()
            stepLimit.stop()
            slow = false
            waiting = false
        }
        function settle(said, which, late) {
            endedTicket = which
            endedLate = late
            answered = true
            gaveUp = false
            stopTimers()
            outcome = said
            done = true
            error = ""
            finished(true, "")
        }
        function fail(said, which, late) {
            endedTicket = which
            endedLate = late
            stopTimers()
            ticket = 0
            gaveUp = false
            detail = said
            var why = Plain.reason(said)
            error = why === "" ? failWords : failWords + " " + why
            finished(false, said)
        }
        function notSure() {
            endedTicket = ticket
            endedLate = false
            stopTimers()
            ticket = 0
            unclear = true
            detail = ""
            error = unclearWords
            finished(false, "")
        }
        // The press's own failures, not those of the lists the app asks for after it.
        function ownFailures(result) {
            var failures = result.failures || []
            return failures.filter(function(one) { return one.followUp !== true })
        }

        Timer { id: stepSlow; interval: 150; onTriggered: if (step.busy) step.slow = true }
        Timer {
            id: stepPatience
            interval: Math.max(1, step.patience)
            onTriggered: {
                if (!step.busy) {
                    return
                }
                step.slow = false
                step.waiting = true
            }
        }
        // Gives up on the press. An answer that landed has already settled it, unless it is read
        // at the end; then it cannot be told for this press's own, and nothing is claimed.
        Timer {
            id: stepLimit
            interval: Math.max(1, step.limit)
            onTriggered: {
                if (!step.busy) {
                    return
                }
                var given = step.ticket
                step.endedTicket = given
                step.endedLate = false
                step.lateTickets = step.lateTickets.concat([given])
                step.ticket = 0
                step.stopTimers()
                step.gaveUp = true
                step.detail = ""
                step.error = step.gaveUpWords
                step.finished(false, "")
            }
        }
        Connections {
            target: apiClient
            function onNetworkProtectionChanged() {
                if (step.ticket === 0 || step.answered) {
                    return
                }
                var now = apiClient[step.answerName] || ({})
                var json = JSON.stringify(now)
                if (json === step.before || json === step.seen) {
                    return
                }
                step.seen = json
                var mine = step.read(now)
                if (mine === null) {
                    return
                }
                step.landings += 1
                if (!step.readsLater) {
                    step.settle(mine, step.ticket, false)
                }
            }
            function onRequestFinished(finished, ok, result) {
                if (step.lateTickets.indexOf(finished) >= 0) {
                    step.lateTickets = step.lateTickets.filter(function(one) { return one !== finished })
                    step.lateEnded(finished)
                    // It says how it went only when it is still the last press, none is out, and
                    // no other change given up on is left that could have answered instead.
                    if (!step.keepsLate || finished !== step.lastTicket || step.ticket !== 0
                            || step.wary || step.lateTickets.length > 0 || result.cancelled === true) {
                        return
                    }
                    var failed = step.ownFailures(result)
                    if (failed.length > 0 || result.notSent === true) {
                        step.fail(failed.length > 0 ? String(failed[0].message || "").trim() : "", finished, true)
                        return
                    }
                    var late = step.read(apiClient[step.answerName] || ({}))
                    if (late !== null) {
                        step.settle(late, finished, true)
                    }
                    return
                }
                if (step.ticket === 0 || finished !== step.ticket) {
                    return
                }
                if (step.answered) {
                    step.ticket = 0             // the answer was in already; these were the lists after it
                    return
                }
                if (result.cancelled === true) {
                    step.stopTimers()           // signed out or changed server under way: nothing to report
                    step.ticket = 0
                    step.gaveUp = false
                    step.error = ""
                    step.dropped()
                    return
                }
                var own = step.ownFailures(result)
                if (own.length === 0 && result.notSent !== true) {
                    if (step.readsLater && step.landings > 1) {
                        step.notSure()
                        return
                    }
                    // The answer as it now is (it may be the same answer as last time).
                    var said = step.read(apiClient[step.answerName] || ({}))
                    if (said !== null) {
                        step.settle(said, step.ticket, false)
                        step.ticket = 0
                        return
                    }
                }
                step.fail(own.length > 0 ? String(own[0].message || "").trim() : "", step.ticket, false)
            }
        }
    }

    Connections {
        target: apiClient
        function onNetworkProtectionChanged() {
            root.take()
        }
        function onAuthTokenChanged() {
            if (apiClient.authToken === "") {
                // Nothing of this session's is waited for any more.
                switchStep.forgetLate()
                importStep.forgetLate()
                root.clearDraft()
            }
        }
        function onRequestFinished(ticket, ok, result) {
            if (root.loadTicket === 0 || ticket !== root.loadTicket) {
                return
            }
            root.loadTicket = 0
            if (ok) {
                root.take()
                root.loaded = true
                root.failed = false
                root.failure = ""
            } else if (!root.loaded && result.cancelled !== true) {
                root.failed = true
                var failures = result.failures || []
                root.failure = failures.length > 0 ? String(failures[0].message || "") : ""
            }
        }
    }
    Component.onCompleted: take()
}
