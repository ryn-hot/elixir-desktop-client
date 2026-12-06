import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "../../src/qml/glasshouse/addons" as Addons
import "support" as Support

// The add-on store's rows in Settings > Add-ons & sources, with the real Settings page, its real
// store and the real part, on the stand-in client of the add-on pages (the person is the one who
// runs the server, with every right): seven rows in order, the status row's words, a sheet that
// asks before the safe connection, helping run the store and paid support are turned on, a
// question before the safe connection is turned off, each change sent at once and alone and said
// on its own row, the VPN file kept hidden and emptied, "Try connecting again" busy through its
// own press, the details built only when opened, the refusals, and nothing asked out of sight.
TestCase {
    id: testCase
    name: "GlasshouseSettingsStoreRows"
    when: windowShown

    // A fresh stand-in for each test; the page and its stores find it by this name.
    property var apiClient: null
    property var page: null

    Support.SettingsSession { id: sessionManager }
    Support.SettingsDiscovery { id: serverDiscovery }
    Support.SettingsOnline { id: controlPlaneClient }

    // The add-on pages' stand-in, with the few values the page's other stores listen to, so that
    // the whole page can stand on it.
    Component {
        id: clientMaker
        Support.AddonsClient {
            property var playbackInteractionPreferences: ({})
            property var playbackAdminDiagnostics: ({})
            property bool playbackAdminDiagnosticsLoading: false
            property var playbackHardwareReadiness: ({})
            property var playbackHardwareWarnings: []
            property var animeInferenceSettings: ({})
            signal playbackHardwareChanged()
            property string extensionsLastRefreshedAt: ""
            property string extensionsLastRefreshSuccessAt: ""
            property string extensionsLastRefreshError: ""
        }
    }

    Window {
        id: testWindow
        width: 1280; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component {
        id: storeGroup
        Settings.SettingsPane {
            groupId: "sources"
            Settings.SourcesStorePart {}
        }
    }
    Component { id: emptyGroup; Settings.SettingsPane {} }
    Component {
        id: pageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            open: "sources"
            groupSources: ({
                "library": emptyGroup, "playback": emptyGroup, "privacy": emptyGroup, "sources": storeGroup,
                "people": emptyGroup, "server": emptyGroup, "advanced": emptyGroup
            })
        }
    }

    readonly property string conflictSaid: "marketplace preferences changed; reload before retrying"
    readonly property string onSaid: "VPN consent saved. The server will connect using its retained marketplace identity; wait for protected status."
    readonly property var storeRows: ["sources.store", "sources.store-vpn", "sources.store-help", "sources.store-limit",
                                      "sources.store-paid", "sources.store-file", "sources.store-details"]

    function init() {
        apiClient = createTemporaryObject(clientMaker, testCase)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }
    // The page goes before its client, so that nothing it shows reads a client that is gone.
    function cleanup() {
        if (page !== null) {
            page.destroy()
            page = null
            wait(0)
        }
    }

    // ---- helpers ----

    // A turn passes: the client's posted ends, then whatever the stores left for later.
    function pass() {
        for (var i = 0; i < 3; ++i) {
            apiClient.turn()
            wait(0)
        }
    }
    function makePage(props) {
        page = createTemporaryObject(pageComponent, host, props || ({}))
        verify(page !== null)
        pass()
        return page
    }
    // The page, with the store's first read answered.
    function shown(answer) {
        makePage()
        verify(apiClient.storeSettingsArrive(answer === undefined ? apiClient.sampleStoreSettings() : answer) !== 0)
        pass()
        compare(store().phase, "shown")
        waitForRendering(page)
        return page
    }
    function store() { return page.storeSettings }
    function group() { return findChild(page, "settingsLoader:sources").item }
    function part() { return child(group(), "sourcesStorePart") }
    function child(item, name) {
        var found = findChild(item, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function row(name) { return child(group(), "setting:" + name) }
    function count(kind) {
        return apiClient.requests.filter(function(one) { return one.kind === kind }).length
    }
    function sample(change) {
        var answer = apiClient.sampleStoreSettings()
        if (typeof change === "function") {
            change(answer)
        }
        return answer
    }
    function vpnOff() {
        return sample(function(answer) {
            answer.provider_setup.enabled = false
            answer.provider_setup.consent_current = false
            answer.runtime_status = "not_connected"
            answer.runtime = { phase: "not_connected", participation: null }
            answer.participation_applied = false
        })
    }
    // The store in one running state, as the client takes it: the running part's phase follows,
    // and nothing runs but the connection; `retryOwner` says whether the server will try again.
    function state(status, retryOwner, seconds) {
        return sample(function(answer) {
            answer.runtime_status = status
            answer.runtime = { phase: status, participation: null }
            answer.participation_applied = false
            answer.startup = { configured: true, retry_owner_present: retryOwner === true,
                               retry_after_seconds: retryOwner === true && seconds !== undefined ? seconds : null }
        })
    }
    function retryable(seconds) {
        return sample(function(answer) {
            answer.runtime_status = "failed"
            answer.runtime = { phase: "failed", participation: null }
            answer.participation_applied = false
            answer.startup = { configured: true, retry_owner_present: true, retry_after_seconds: seconds === undefined ? 30 : seconds }
        })
    }
    function bring(name) {
        verify(group().reveal(name))
        waitForRendering(page)
    }
    function termsSheet() { return part().termsSheet }
    function fileSheet() { return part().fileSheet }
    function up(sheet) { tryVerify(function() { return sheet !== null && sheet.opened }) }
    function down(sheet) { tryVerify(function() { return !sheet.visible }) }
    // The first save's sent preferences.
    function sentPreferences() { return apiClient.lastRequest("storeSave").body.preferences }

    // ---- the rows ----

    function test_the_store_section_has_its_seven_rows_in_order_for_the_owner() {
        shown()
        compare(page.index.group("sources").sections[3].rows, storeRows)
        var lastY = -1
        for (var i = 0; i < storeRows.length; ++i) {
            var one = row(storeRows[i])
            compare(page.index.row(storeRows[i]).who, "owner")
            compare(one.title, page.index.row(storeRows[i]).title)
            if (storeRows[i] === "sources.store-details") {
                continue
            }
            verify(one.visible, storeRows[i] + " is shown")
            var y = one.mapToItem(group().contentItem, 0, 0).y
            verify(y > lastY, storeRows[i] + " comes after the row before it")
            lastY = y
        }
        verify(row("sources.store-details").visible)
        compare(row("sources.store-vpn").title, "Connect the store safely")
        compare(row("sources.store").help, "Whether the add-on store is connected right now, and what it is doing.")
        // An admin who is not the owner gets none of them, and the section is hidden.
        apiClient.homeRole = "admin"
        for (var r = 0; r < storeRows.length; ++r) {
            verify(!row(storeRows[r]).visible, storeRows[r] + " is the owner's")
        }
        verify(!child(group(), "section:the-add-on-store").visible)
    }

    function test_the_status_row_says_each_state_data() {
        return [
            { tag: "not set up here", answer: function() { return apiClient.sampleStoreSettingsNotSetUp() },
              word: "Not set up here", tone: "quiet",
              line: "This server is not set up to run the add-on store. That is done on the server's computer." },
            { tag: "could not check just now", runOut: true, answer: function() { return sample() },
              word: "Could not check", tone: "quiet", line: "Could not check just now. This shows what it last knew." },
            { tag: "connected", answer: function() { return sample() }, word: "Connected", tone: "good", line: "" },
            { tag: "never saved", answer: function() { return apiClient.sampleStoreSettingsFresh() },
              word: "Not connected", tone: "quiet", line: "It connects once your choices below are saved." },
            { tag: "starting", answer: function() { return state("starting", false) },
              word: "Connecting", tone: "busy", line: "Connecting to the other servers." },
            { tag: "not connected", answer: function() { return state("not_connected", false) },
              word: "Not connected", tone: "quiet", line: "Nothing on the server is trying to connect it. Check the server's computer." },
            { tag: "stopped", answer: function() { return state("stopped", false) },
              word: "Stopped", tone: "quiet", line: "The add-on store has stopped on the server." },
            { tag: "not working", answer: function() { return state("failed", false) },
              word: "Not working", tone: "bad", line: "The add-on store could not start its safe connection." },
            { tag: "stopped and the server will try again, with no time given", answer: function() { return state("stopped", true) },
              word: "Connecting", tone: "busy", line: "It will try again." },
            { tag: "failed and the server will try again", answer: function() { return retryable(30) },
              word: "Connecting", tone: "busy", line: "It tries again within 1 minute." }
        ]
    }
    function test_the_status_row_says_each_state(data) {
        shown(data.answer())
        if (data.runOut === true) {
            verify(apiClient.settingsRunOut())
            pass()
        }
        var status = row("sources.store")
        var word = child(status, "storeConnectionWord")
        compare(word.text, data.word)
        compare(word.tone, data.tone)
        compare(status.detail, data.line)
    }

    function test_the_status_row_while_waiting_and_after_a_failed_first_read() {
        makePage()
        var status = row("sources.store")
        compare(child(status, "storeConnectionWord").text, "Checking…")
        tryVerify(function() { return child(group(), "storeSettingsNotice").visible })
        compare(child(group(), "loadNoticeLoading").text, "Checking the add-on store…")
        verify(apiClient.storeRequestFails("storeSettings", "database is locked", undefined, { status: 500 }) !== 0)
        pass()
        compare(store().phase, "failed")
        compare(child(status, "storeConnectionWord").text, "Could not check")
        compare(status.detail, "The server said: “database is locked”.")
        compare(child(group(), "loadNoticeFailed").text, "Could not check the add-on store.")
        verify(!row("sources.store-help").visible)
        waitForRendering(page)
        mouseClick(child(group(), "loadNoticeAgain"))
        pass()
        compare(count("storeSettings"), 2)
    }

    // ---- the safe connection ----

    function test_turning_the_safe_connection_on_asks_first_and_sends_after_agree() {
        shown(vpnOff())
        var toggle = child(row("sources.store-vpn"), "storeVpnSwitch")
        verify(!toggle.checked)
        verify(toggle.enabled)
        bring("sources.store-vpn")
        mouseClick(toggle)
        up(termsSheet())
        compare(count("storeProvider"), 0, "nothing before the answer")
        compare(child(termsSheet().contentItem, "sheetTitle").text, "Connect the store safely")
        compare(child(termsSheet().contentItem, "storeTermsAgree").text, "Agree and turn on")
        compare(child(termsSheet().contentItem, "storeTermsLink:0").text, "Cloudflare's terms")
        compare(child(termsSheet().contentItem, "storeTermsLink:1").text, "Cloudflare's privacy policy")
        mouseClick(child(termsSheet().contentItem, "storeTermsCancel"))
        down(termsSheet())
        pass()
        compare(count("storeProvider"), 0, "Cancel sends nothing")
        waitForRendering(page)
        mouseClick(toggle)
        up(termsSheet())
        mouseClick(child(termsSheet().contentItem, "storeTermsAgree"))
        down(termsSheet())
        pass()
        compare(count("storeProvider"), 1)
        compare(apiClient.lastRequest("storeProvider").body.enabled, true)
        verify(!toggle.checked, "the switch waits on its old value")
        verify(toggle.busy)
        var answer = state("starting", false)
        answer.provider_setup = { schema_version: 1, revision: 4, enabled: true, consent_current: true,
                                  consent_version: "elixir-marketplace-warp-v1" }
        verify(apiClient.storeProviderSaved(answer) === 0)
        pass()
        verify(apiClient.storeSettingsArrive(sample(function(a) { a.provider_setup.revision = 4 })) !== 0)
        pass()
        verify(toggle.checked)
        verify(!toggle.busy)
        compare(row("sources.store-vpn").problem, "")
    }

    function test_turning_the_safe_connection_off_asks_first() {
        shown()
        var toggle = child(row("sources.store-vpn"), "storeVpnSwitch")
        verify(toggle.checked)
        compare(child(row("sources.store-vpn"), "storeVpnWord").text, "Connected")
        bring("sources.store-vpn")
        mouseClick(toggle)
        tryVerify(function() { return page.sheet.opened })
        compare(child(page.sheet.contentItem, "confirmTitle").text, "Turn off the store's safe connection?")
        compare(child(page.sheet.contentItem, "confirmMessage").text, "The add-on store stops until it is turned on again.")
        compare(child(page.sheet.contentItem, "confirmAccept").text, "Turn off")
        compare(count("storeProvider"), 0)
        mouseClick(child(page.sheet.contentItem, "confirmCancel"))
        tryVerify(function() { return !page.sheet.visible })
        compare(count("storeProvider"), 0)
        waitForRendering(page)
        mouseClick(toggle)
        tryVerify(function() { return page.sheet.opened })
        mouseClick(child(page.sheet.contentItem, "confirmAccept"))
        tryVerify(function() { return !page.sheet.visible })
        pass()
        compare(count("storeProvider"), 1)
        compare(apiClient.lastRequest("storeProvider").body.enabled, false)
        compare(apiClient.lastRequest("storeProvider").body.consent_version, null)
    }

    // ---- helping run the store, the data limit, paid support ----

    function test_automatic_asks_first_and_off_does_not() {
        shown(sample(function(a) { a.settings.preferences.contribution = "off" }))
        var choice = child(row("sources.store-help"), "storeHelpChoice")
        compare(choice.index, 0)
        choice.picked(1)
        up(termsSheet())
        compare(count("storeSave"), 0, "nothing before the agreement")
        compare(child(termsSheet().contentItem, "storeTermsBody").text, apiClient.disclosureWords().contribution)
        compare(child(termsSheet().contentItem, "sheetTitle").text, "Help run the store for others")
        mouseClick(child(termsSheet().contentItem, "storeTermsAgree"))
        down(termsSheet())
        pass()
        compare(count("storeSave"), 1)
        compare(sentPreferences().contribution, "auto")
        compare(sentPreferences().contribution_disclosure_version, 1)
        compare(choice.index, 0, "busy on its old value")
        verify(choice.busy)
        verify(apiClient.storeSaved(sample()) !== 0)
        pass()
        compare(choice.index, 1)
        verify(!choice.busy)
        verify(child(row("sources.store-help"), "rowSaved").visible)
        // Off asks nothing.
        choice.picked(0)
        pass()
        verify(!termsSheet().visible)
        compare(count("storeSave"), 2)
        compare(sentPreferences().contribution, "off")
        // Picking the choice already shown does nothing.
        verify(apiClient.storeSaved(sample(function(a) { a.settings.preferences.contribution = "off" })) !== 0)
        pass()
        choice.picked(0)
        pass()
        compare(count("storeSave"), 2)
    }

    function test_always_on_at_the_server_is_shown_as_automatic_with_its_line() {
        shown(sample(function(a) { a.settings.preferences.contribution = "on" }))
        compare(child(row("sources.store-help"), "storeHelpChoice").index, 1)
        compare(row("sources.store-help").detail, "Set to always on at the server.")
    }

    // The switch and its link sit at the right of the row. When the page is so narrow that the
    // control goes under the words, they start at the left, where the words start.
    function test_a_control_with_a_link_starts_at_the_left_when_it_is_under_its_words() {
        shown()
        var paid = row("sources.store-paid"), help = row("sources.store-help")
        var toggle = child(paid, "storePaidSwitch"), means = child(paid, "storePaidMeans")
        verify(!paid.under)
        compare(Math.round(toggle.mapToItem(paid, 0, 0).x + toggle.width), paid.width - 18)
        compare(Math.round(means.mapToItem(paid, 0, 0).x + means.width), paid.width - 18)
        page.anchors.fill = undefined
        page.width = 728
        waitForRendering(page)
        tryVerify(function() { return paid.under && help.under })
        tryCompare(toggle, "x", 0)
        compare(Math.round(toggle.mapToItem(paid, 0, 0).x), 18)
        compare(Math.round(means.mapToItem(paid, 0, 0).x), 18)
        var words = child(paid, "rowHelp")
        verify(toggle.mapToItem(paid, 0, 0).y >= words.mapToItem(paid, 0, 0).y + words.height)
        compare(Math.round(child(help, "storeHelpMeans").mapToItem(help, 0, 0).x),
                Math.round(child(help, "storeHelpChoice").mapToItem(help, 0, 0).x))
    }

    function test_paid_support_on_asks_first_and_off_does_not() {
        shown()
        var toggle = child(row("sources.store-paid"), "storePaidSwitch")
        verify(!toggle.checked)
        bring("sources.store-paid")
        mouseClick(toggle)
        up(termsSheet())
        compare(count("storeSave"), 0)
        compare(child(termsSheet().contentItem, "sheetTitle").text, "Optional paid support")
        compare(child(termsSheet().contentItem, "storeTermsBody").text, apiClient.disclosureWords().issuer)
        mouseClick(child(termsSheet().contentItem, "storeTermsAgree"))
        down(termsSheet())
        pass()
        compare(count("storeSave"), 1)
        compare(sentPreferences().paid_support_consent, true)
        compare(sentPreferences().issuer_disclosure_version, 1)
        verify(apiClient.storeSaved(sample(function(a) {
            a.settings.preferences.paid_support_consent = true
            a.settings.preferences.issuer_disclosure_version = 1
        })) !== 0)
        pass()
        verify(toggle.checked)
        waitForRendering(page)
        mouseClick(toggle)
        pass()
        verify(!termsSheet().visible, "turning it off asks nothing")
        compare(count("storeSave"), 2)
        compare(sentPreferences().paid_support_consent, false)
    }

    function test_the_data_limit_is_sent_at_once_and_busy_on_its_old_value() {
        shown()
        var choice = child(row("sources.store-limit"), "storeLimitChoice")
        compare(choice.index, 1)
        compare(choice.options, ["Not sure", "No", "Yes"])
        choice.picked(2)
        pass()
        compare(count("storeSave"), 1)
        compare(sentPreferences().metering, "metered")
        compare(sentPreferences().contribution, "auto", "the one change only")
        compare(choice.index, 1)
        verify(choice.busy)
        // The other rows are not live meanwhile; the pressed one stays reachable.
        verify(!child(row("sources.store-help"), "storeHelpChoice").enabled)
        verify(!child(row("sources.store-paid"), "storePaidSwitch").enabled)
        verify(choice.enabled)
        verify(apiClient.storeSaved(sample(function(a) { a.settings.preferences.metering = "metered" })) !== 0)
        pass()
        compare(choice.index, 2)
        verify(!choice.busy)
        verify(child(row("sources.store-help"), "storeHelpChoice").enabled)
    }

    function test_what_this_means_shows_the_servers_words_in_full_with_only_close() {
        shown()
        var links = ["storeHelpMeans", "storePaidMeans"]
        var bodies = [apiClient.disclosureWords().contribution, apiClient.disclosureWords().issuer]
        var rowsOf = ["sources.store-help", "sources.store-paid"]
        for (var i = 0; i < links.length; ++i) {
            var holder = row(rowsOf[i])
            var link = child(holder, links[i])
            compare(link.text, "What this means")
            // It is in the row's own control, on the right, under the control.
            verify(link.mapToItem(holder, 0, 0).x > holder.width / 2)
            bring(rowsOf[i])
            mouseClick(link)
            up(termsSheet())
            compare(child(termsSheet().contentItem, "storeTermsBody").text, bodies[i])
            verify(!child(termsSheet().contentItem, "storeTermsAgree").visible)
            compare(child(termsSheet().contentItem, "storeTermsCancel").text, "Close")
            mouseClick(child(termsSheet().contentItem, "storeTermsCancel"))
            down(termsSheet())
            // By the keyboard: Return, then Space.
            link.forceActiveFocus()
            keyClick(Qt.Key_Return)
            up(termsSheet())
            keyClick(Qt.Key_Escape)
            down(termsSheet())
            tryVerify(function() { return link.activeFocus }, 2000, "the keyboard comes back to the link")
            keyClick(Qt.Key_Space)
            up(termsSheet())
            keyClick(Qt.Key_Escape)
            down(termsSheet())
        }
        compare(count("storeSave"), 0)
    }

    function test_a_conflict_is_said_on_the_row_that_was_pressed_only() {
        shown()
        child(row("sources.store-limit"), "storeLimitChoice").picked(0)
        pass()
        verify(apiClient.storeSaveFails(conflictSaid, undefined, { status: 409, code: "conflict" }) !== 0)
        pass()
        compare(row("sources.store-limit").problem,
                "These choices were changed somewhere else. They show as they are now; change it again if you still want to.")
        compare(row("sources.store-help").problem, "")
        compare(row("sources.store-paid").problem, "")
        compare(count("storeSettings"), 2, "one read fills the answer again")
        verify(apiClient.storeSettingsArrive(sample(function(a) { a.settings.preferences.metering = "unknown"; a.settings.revision = 8 })) !== 0)
        pass()
        compare(child(row("sources.store-limit"), "storeLimitChoice").index, 0)
    }

    // ---- your own VPN file ----

    function test_a_pasted_file_of_many_lines_is_kept_whole() {
        shown()
        mouseClick(child(row("sources.store-file"), "storeVpnFileButton"))
        up(fileSheet())
        var field = child(fileSheet().contentItem, "storeVpnFileField")
        var file = "[Interface]\nPrivateKey = kept-nowhere-4f1c\nAddress = 10.2.0.2/32\n\n[Peer]\nPublicKey = abc\nEndpoint = 203.0.113.5:51820"
        clipboard.text = file
        clipboard.selectAll()
        clipboard.copy()
        field.takeFocus()
        keySequence(StandardKey.Paste)
        compare(field.text, file)
        mouseClick(child(fileSheet().contentItem, "storeVpnFileSave"))
        pass()
        compare(count("storeWireguard"), 1)
        compare(field.text, "")
        clipboard.text = ""
    }
    TextEdit { id: clipboard; visible: false }

    // The kind of file the server takes is read before the field, whole, in the sheet's width.
    function test_the_vpn_file_sheet_says_what_kind_of_file_before_the_field() {
        shown()
        mouseClick(child(row("sources.store-file"), "storeVpnFileButton"))
        up(fileSheet())
        var sheet = fileSheet()
        var field = child(sheet.contentItem, "storeVpnFileField")
        var said = [
            { name: "storeVpnFileLine",
              words: "For the add-on store only. Your downloads keep their own VPN. It is used when your server is set up for your own file." },
            { name: "storeVpnFileKind",
              words: "Use a WireGuard file made only for the store, not one your downloads or add-ons already use. It must send all IPv4 traffic through the VPN, to a VPN server at a public IP address." },
            { name: "storeVpnFileNeeds",
              words: "This is for people who run their own VPN. It does not set up the free VPN. Website names are looked up in the store's own safe way." }
        ]
        var above = -1
        for (var i = 0; i < said.length; ++i) {
            var line = child(sheet.contentItem, said[i].name)
            verify(line.visible, said[i].name + " shown")
            compare(line.text, said[i].words)
            compare(line.wrapMode, Text.WordWrap)
            compare(line.width, sheet.innerWidth)
            compare(line.lineCount > 0 && !line.truncated, true, said[i].name + " whole")
            var top = line.mapToItem(sheet.contentItem, 0, 0).y
            verify(top > above, said[i].name + " follows the line before it")
            above = top + line.height - 1
        }
        verify(field.mapToItem(sheet.contentItem, 0, 0).y > above, "the field comes after the words")
    }

    function test_the_vpn_file_sheet_hides_empties_and_says_saved() {
        shown()
        var button = child(row("sources.store-file"), "storeVpnFileButton")
        compare(button.text, "Use your own VPN file…")
        compare(row("sources.store-file").detail, "")
        mouseClick(button)
        up(fileSheet())
        compare(fileSheet().objectName, "storeVpnFileSheet")
        var field = child(fileSheet().contentItem, "storeVpnFileField")
        verify(child(field, "keySheetReveal:vpnFile") !== null)
        compare(field.echoMode, TextInput.Password)
        var save = child(fileSheet().contentItem, "storeVpnFileSave")
        // Spaces are nothing to send.
        field.text = "   "
        verify(!save.enabled)
        // Cancel empties it.
        field.text = "[Interface]"
        verify(save.enabled)
        mouseClick(child(fileSheet().contentItem, "storeVpnFileCancel"))
        down(fileSheet())
        compare(field.text, "")
        // Escape empties it.
        mouseClick(button)
        up(fileSheet())
        field.text = "[Interface]"
        field.takeFocus()
        keyClick(Qt.Key_Escape)
        down(fileSheet())
        compare(field.text, "")
        // The press empties it, and the file goes once.
        mouseClick(button)
        up(fileSheet())
        field.text = "[Interface]\nPrivateKey = kept-nowhere-4f1c"
        mouseClick(save)
        compare(field.text, "")
        pass()
        compare(count("storeWireguard"), 1)
        compare(apiClient.lastRequest("storeWireguard").body.config, "<hidden>")
        verify(fileSheet().opened, "the sheet waits for the answer")
        verify(apiClient.storeWireguardSaved() === 0)
        pass()
        verify(apiClient.storeSettingsArrive(sample()) !== 0)
        pass()
        down(fileSheet())
        compare(row("sources.store-file").detail, "Your VPN file is saved.")
        compare(row("sources.store-file").detailTone, "good")
        compare(button.text, "Replace…")
        // A sign-out empties a field that holds something, and closes the sheet.
        mouseClick(button)
        up(fileSheet())
        field.text = "[Interface]"
        apiClient.signOut()
        pass()
        down(fileSheet())
        compare(field.text, "")
    }

    function test_a_vpn_file_the_server_refused_keeps_the_sheet_with_the_reason() {
        shown()
        mouseClick(child(row("sources.store-file"), "storeVpnFileButton"))
        up(fileSheet())
        var field = child(fileSheet().contentItem, "storeVpnFileField")
        field.text = "[Interface]"
        mouseClick(child(fileSheet().contentItem, "storeVpnFileSave"))
        pass()
        verify(apiClient.storeRequestFails("storeWireguard", "database is locked", undefined, { status: 500 }) !== 0)
        pass()
        verify(fileSheet().opened)
        compare(field.text, "")
        compare(child(fileSheet().contentItem, "storeVpnFileProblem").text,
                "Could not save the VPN file. The server said: “database is locked”.")
    }

    // ---- trying again, the details ----

    function test_try_connecting_again_only_when_the_server_can_and_it_is_not_connected() {
        shown()
        verify(!child(row("sources.store"), "storeRetryConnection").visible, "connected: nothing to try")
        verify(store().checkAgain())
        pass()
        verify(apiClient.storeSettingsArrive(retryable(30)) !== 0)
        pass()
        verify(child(row("sources.store"), "storeRetryConnection").visible)
        compare(child(row("sources.store"), "storeRetryConnection").text, "Try connecting again")
        store().checkAgain()
        pass()
        verify(apiClient.storeSettingsArrive(state("failed", false)) !== 0)
        pass()
        verify(!child(row("sources.store"), "storeRetryConnection").visible, "nothing on the server would try")
    }

    function test_try_connecting_again_stays_busy_through_its_own_press() {
        shown(retryable(30))
        var button = child(row("sources.store"), "storeRetryConnection")
        verify(button.enabled)
        mouseClick(button)
        pass()
        compare(count("storeRetry"), 1)
        verify(store().writing)
        verify(apiClient.marketplaceConnectionSaving)
        verify(button.visible)
        verify(button.busy)
        compare(button.text, "Trying…")
        verify(apiClient.storeRetryAnswers(true) === 0)
        pass()
        verify(button.visible)
        verify(apiClient.storeSettingsArrive(retryable(30)) !== 0)
        pass()
        verify(!button.busy)
        verify(button.done)
        compare(row("sources.store").problem, "")
        // The server said nothing is set to try: said on the row.
        waitForRendering(page)
        mouseClick(button)
        pass()
        verify(apiClient.storeRetryAnswers(false) === 0)
        pass()
        verify(apiClient.storeSettingsArrive(retryable(30)) !== 0)
        pass()
        compare(row("sources.store").problem, "Nothing on the server is set to connect it right now. Check the server's computer.")
    }

    function test_the_details_are_closed_and_built_only_when_opened() {
        shown()
        var details = row("sources.store-details")
        verify(details.visible)
        var toggle = child(details, "storeDetailsToggle")
        compare(toggle.text, "Show details")
        compare(toggle.Accessible.description, "Closed")
        verify(findChild(group(), "storeDetail:getting") === null)
        bring("sources.store-details")
        mouseClick(toggle)
        compare(toggle.text, "Hide details")
        compare(toggle.Accessible.description, "Open")
        var ids = ["getting", "sharingList", "passing", "sharingFiles", "inUse", "list", "lastNews"]
        for (var i = 0; i < ids.length; ++i) {
            verify(findChild(group(), "storeDetail:" + ids[i]) !== null, ids[i])
        }
        compare(findChild(group(), "storeDetail:getting").shownValue, "On")
        compare(findChild(group(), "storeDetail:lastNews").shownValue, "95 seconds ago")
        verify(!child(details, "storeDetailsStale").visible)
        verify(apiClient.settingsRunOut())
        pass()
        verify(child(details, "storeDetailsStale").visible)
        compare(child(details, "storeDetailsStale").text, "Could not check just now. This shows what it last knew.")
        mouseClick(toggle)
        tryVerify(function() { return findChild(group(), "storeDetail:getting") === null })
    }

    // ---- helping run the store before its agreement is recorded ----

    function test_a_server_never_saved_shows_helping_off_and_automatic_asks_first() {
        shown(apiClient.sampleStoreSettingsFresh())
        var choice = child(row("sources.store-help"), "storeHelpChoice")
        compare(choice.index, 0, "nothing agreed: Off")
        compare(row("sources.store-help").detail, "")
        choice.picked(1)
        up(termsSheet())
        compare(count("storeSave"), 0, "nothing before the agreement")
        compare(child(termsSheet().contentItem, "sheetTitle").text, "Help run the store for others")
        mouseClick(child(termsSheet().contentItem, "storeTermsAgree"))
        down(termsSheet())
        pass()
        compare(count("storeSave"), 1)
        compare(sentPreferences().contribution, "auto")
        compare(sentPreferences().contribution_disclosure_version, 1)
    }

    function test_the_always_on_line_is_said_only_when_agreed_data() {
        return [
            { tag: "always on, agreed", version: 1, index: 1, line: "Set to always on at the server." },
            { tag: "always on, never agreed", version: null, index: 0, line: "" }
        ]
    }
    function test_the_always_on_line_is_said_only_when_agreed(data) {
        shown(sample(function(a) {
            a.settings.preferences.contribution = "on"
            a.settings.preferences.contribution_disclosure_version = data.version
        }))
        compare(child(row("sources.store-help"), "storeHelpChoice").index, data.index)
        compare(row("sources.store-help").detail, data.line)
    }

    // ---- a press the store cannot take is said on its own row ----

    function test_an_agreement_the_store_cannot_send_is_said_on_its_row_data() {
        return [
            { tag: "helping, after the shared answer was emptied", rowName: "sources.store-help", use: "help",
              words: "Could not save. Try again in a moment." },
            { tag: "paid support, after the shared answer was emptied", rowName: "sources.store-paid", use: "paid",
              words: "Could not save. Try again in a moment." },
            { tag: "the safe connection, while another screen's press is out", rowName: "sources.store-vpn", use: "vpn",
              words: "Could not change the safe connection. Try again in a moment." }
        ]
    }
    function test_an_agreement_the_store_cannot_send_is_said_on_its_row(data) {
        shown(data.use === "vpn" ? vpnOff() : sample(function(a) { a.settings.preferences.contribution = "off" }))
        if (data.use === "help") {
            child(row(data.rowName), "storeHelpChoice").picked(1)
        } else {
            var toggle = child(row(data.rowName), data.use === "paid" ? "storePaidSwitch" : "storeVpnSwitch")
            bring(data.rowName)
            mouseClick(toggle)
        }
        up(termsSheet())
        if (data.use === "vpn") {
            apiClient.marketplaceConnectionSaving = true
        } else {
            apiClient.emptyStoreSlots("")
        }
        mouseClick(child(termsSheet().contentItem, "storeTermsAgree"))
        down(termsSheet())
        pass()
        compare(count("storeSave"), 0)
        compare(count("storeProvider"), 0)
        compare(row(data.rowName).problem, data.words)
    }

    function test_turning_the_safe_connection_off_while_it_cannot_go_is_said_on_its_row() {
        shown()
        bring("sources.store-vpn")
        mouseClick(child(row("sources.store-vpn"), "storeVpnSwitch"))
        tryVerify(function() { return page.sheet.opened })
        apiClient.marketplaceConnectionSaving = true
        mouseClick(child(page.sheet.contentItem, "confirmAccept"))
        tryVerify(function() { return !page.sheet.visible })
        pass()
        compare(count("storeProvider"), 0)
        compare(row("sources.store-vpn").problem, "Could not change the safe connection. Try again in a moment.")
    }

    function test_presses_wait_while_the_store_puts_its_answer_back() {
        shown(retryable(30))
        child(row("sources.store-limit"), "storeLimitChoice").picked(0)
        pass()
        verify(apiClient.storeSaveFails("database is locked", undefined, { status: 500 }) !== 0)
        pass()
        verify(store().refilling, "the read that puts the answer back is out")
        verify(!child(row("sources.store"), "storeRetryConnection").enabled)
        mouseClick(child(row("sources.store-file"), "storeVpnFileButton"))
        up(fileSheet())
        var field = child(fileSheet().contentItem, "storeVpnFileField")
        field.text = "[Interface]"
        verify(!child(fileSheet().contentItem, "storeVpnFileSave").enabled)
        // Return in the field still asks: it is said, and the file stays to be sent in a moment.
        field.takeFocus()
        keyClick(Qt.Key_Return)
        pass()
        compare(count("storeWireguard"), 0)
        compare(child(fileSheet().contentItem, "storeVpnFileProblem").text,
                "Could not save the VPN file. Try again in a moment.")
        compare(field.text, "[Interface]")
        field.empty()
    }

    // ---- the safe connection in the "Agree again" state ----

    function test_agree_again_has_its_own_button_and_the_switch_still_turns_off() {
        shown(sample(function(a) { a.provider_setup.consent_current = false }))
        var vpn = row("sources.store-vpn")
        var toggle = child(vpn, "storeVpnSwitch")
        var again = child(vpn, "storeVpnAgreeAgain")
        verify(toggle.checked)
        verify(again.visible)
        compare(again.text, "Agree again")
        verify(!child(vpn, "storeVpnWord").visible, "Agree again is said once")
        bring("sources.store-vpn")
        mouseClick(toggle)
        tryVerify(function() { return page.sheet.opened })
        compare(child(page.sheet.contentItem, "confirmTitle").text, "Turn off the store's safe connection?")
        verify(termsSheet() === null || !termsSheet().visible)
        mouseClick(child(page.sheet.contentItem, "confirmCancel"))
        tryVerify(function() { return !page.sheet.visible })
        waitForRendering(page)
        mouseClick(again)
        up(termsSheet())
        compare(child(termsSheet().contentItem, "storeTermsAgree").text, "Agree and turn on")
        mouseClick(child(termsSheet().contentItem, "storeTermsAgree"))
        down(termsSheet())
        pass()
        compare(count("storeProvider"), 1)
        compare(apiClient.lastRequest("storeProvider").body.enabled, true)
    }

    function test_agree_again_is_shown_only_in_that_state() {
        shown()
        verify(!child(row("sources.store-vpn"), "storeVpnAgreeAgain").visible)
        compare(child(row("sources.store-vpn"), "storeVpnWord").text, "Connected")
    }

    // ---- the keyboard ----

    function test_a_failed_change_keeps_the_keyboard_on_its_control() {
        shown()
        bring("sources.store-limit")
        var choice = child(row("sources.store-limit"), "storeLimitChoice")
        choice.forceActiveFocus()
        verify(choice.activeFocus)
        keyClick(Qt.Key_Right)
        pass()
        compare(count("storeSave"), 1)
        verify(apiClient.storeSaveFails("database is locked", undefined, { status: 500 }) !== 0)
        pass()
        verify(store().refilling)
        verify(choice.activeFocus, "the keyboard stays while the answer is put back")
        verify(!child(row("sources.store-help"), "storeHelpChoice").enabled, "the other rows wait")
        verify(apiClient.storeRequestFails("storeSettings", "database is locked", undefined, { status: 500 }) !== 0)
        pass()
        compare(store().phase, "stale")
        verify(choice.activeFocus, "and after that read failed")
        // A press now cannot go: it is said on the row.
        keyClick(Qt.Key_Left)
        pass()
        compare(count("storeSave"), 1)
        compare(row("sources.store-limit").problem, "Could not save. Try again in a moment.")
        verify(choice.activeFocus)
    }

    function test_the_keyboard_moves_on_when_try_connecting_again_goes() {
        shown(retryable(30))
        var button = child(row("sources.store"), "storeRetryConnection")
        button.forceActiveFocus()
        verify(button.activeFocus)
        keyClick(Qt.Key_Space)
        pass()
        compare(count("storeRetry"), 1)
        verify(apiClient.storeRetryAnswers(true) === 0)
        pass()
        verify(apiClient.storeSettingsArrive(sample()) !== 0)
        pass()
        verify(!button.visible)
        tryVerify(function() { return keyboardInPart() }, 2000, "the keyboard went to the next live control")
        compare(testWindow.activeFocusItem.objectName, "storeVpnSwitch")
    }

    function test_the_keyboard_goes_to_the_panel_when_a_refusal_hides_the_rows() {
        shown()
        bring("sources.store-limit")
        var choice = child(row("sources.store-limit"), "storeLimitChoice")
        choice.forceActiveFocus()
        keyClick(Qt.Key_Right)
        pass()
        verify(apiClient.refuseOwnerNotTold("storeSave") !== 0)
        pass()
        compare(store().phase, "ownerNotTold")
        verify(!row("sources.store-limit").visible)
        tryVerify(function() { return keyboardInPart() }, 2000, "the keyboard is not left with nobody")
        compare(testWindow.activeFocusItem.objectName, "storeSettingsPanelButton")
    }

    function test_the_vpn_file_field_keeps_the_keyboard_while_it_saves() {
        shown()
        mouseClick(child(row("sources.store-file"), "storeVpnFileButton"))
        up(fileSheet())
        var field = child(fileSheet().contentItem, "storeVpnFileField")
        field.text = "[Interface]"
        field.takeFocus()
        verify(field.focused)
        keyClick(Qt.Key_Return)
        compare(count("storeWireguard"), 1)
        verify(store().writing)
        verify(field.focused, "the field keeps the keyboard while its file is out")
        verify(apiClient.storeWireguardSaved() === 0)
        pass()
    }

    // ---- the details ----

    function test_the_details_change_in_place() {
        shown()
        bring("sources.store-details")
        mouseClick(child(row("sources.store-details"), "storeDetailsToggle"))
        var getting = findChild(group(), "storeDetail:getting")
        verify(getting !== null)
        compare(getting.shownValue, "On")
        findChild(store(), "storeSettingsTimer").triggered()
        pass()
        verify(apiClient.storeSettingsArrive(sample(function(a) {
            a.runtime.participation.applied_roles.consumer = false
        })) !== 0)
        pass()
        verify(findChild(group(), "storeDetail:getting") === getting, "the same row, changed in place")
        compare(getting.shownValue, "Off")
    }

    // The window's keyboard is on a control inside the store's part.
    function keyboardInPart() {
        var at = testWindow.activeFocusItem
        var holder = part()
        if (at === null || at === holder) {
            return false
        }
        for (var up = at; up !== null && up !== undefined; up = up.parent) {
            if (up === holder) {
                return true
            }
        }
        return false
    }

    // ---- refusals, who sees what ----

    function test_a_refused_owner_sees_the_panel_and_no_rows_data() {
        return [
            { tag: "not the one who runs it", status: 403, kind: "notOwner" },
            { tag: "a server that cannot tell who runs it", status: 409, kind: "ownerNotTold" }
        ]
    }
    function test_a_refused_owner_sees_the_panel_and_no_rows(data) {
        makePage()
        if (data.status === 403) {
            verify(apiClient.refuseNotOwner("storeSettings") !== 0)
        } else {
            verify(apiClient.refuseOwnerNotTold("storeSettings") !== 0)
        }
        pass()
        compare(store().phase, data.kind)
        var status = row("sources.store")
        verify(status.visible)
        verify(status.stacked)
        var panel = child(status, "addonsPanel")
        verify(panel.visible)
        compare(panel.kind, data.kind)
        for (var i = 1; i < storeRows.length; ++i) {
            verify(!row(storeRows[i]).visible, storeRows[i] + " is hidden")
        }
        verify(!child(group(), "storeSettingsNotice").visible)
        if (data.status === 409) {
            var again = child(panel, "storeSettingsPanelButton")
            verify(again.visible)
            waitForRendering(page)
            mouseClick(again)
            pass()
            compare(count("storeSettings"), 2)
            mouseClick(again)
            pass()
            compare(count("storeSettings"), 2, "asks once while out")
        } else {
            compare(count("storeSettings"), 1)
        }
    }

    function test_someone_the_client_cannot_ask_for_is_told_so() {
        apiClient.activeProfileType = "managed"
        makePage()
        compare(store().phase, "notForThisAccount")
        compare(row("sources.store").detail, "This account cannot change the add-on store's settings.")
        verify(!row("sources.store-help").visible)
        compare(count("storeSettings"), 0)
    }

    function test_the_group_says_changes_are_saved_as_you_make_them() {
        shown()
        var foot = child(group(), "paneFoot")
        verify(foot.visible)
        compare(page.index.group("sources").saves, true)
    }

    function test_nothing_is_asked_while_the_group_is_out_of_sight() {
        makePage({ open: "people" })
        compare(count("storeSettings"), 0)
        page.openGroup("sources")
        pass()
        compare(count("storeSettings"), 1)
        verify(apiClient.storeSettingsArrive(sample()) !== 0)
        pass()
        var clock = findChild(store(), "storeSettingsTimer")
        verify(clock.running)
        page.openGroup("people")
        pass()
        verify(!clock.running)
        clock.triggered()
        pass()
        compare(count("storeSettings"), 1)
        page.openGroup("sources")
        pass()
        compare(count("storeSettings"), 2)
        page.setSearchQuery("add-on")
        pass()
        verify(!store().active)
    }
}
