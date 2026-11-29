import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The connection half of This server and the People & profiles group of the rebuilt Settings
// screen, with their real store, on stand-ins for the client, the session, server discovery and
// the online account. Nothing here is saved while a person types; switching servers and signing
// out ask first, and a refusal changes nothing; the lists of other servers look by themselves
// when the group opens, and say plainly when they are empty.
TestCase {
    id: testCase
    name: "GlasshouseSettingsServerPeople"
    when: windowShown

    Support.SettingsClient { id: apiClient }
    Support.SettingsSession { id: sessionManager }
    Support.SettingsDiscovery {
        id: serverDiscovery
        // As the real one does: looking at home starts at once and says so, unless it cannot.
        property string cannotLook: ""
        function refreshMdns() {
            noteCall("refreshMdns")
            browsing = cannotLook === ""
            statusMessage = cannotLook !== "" ? cannotLook : "mDNS browsing started."
        }
    }
    Support.SettingsOnline { id: controlPlaneClient }
    // As the app does: a change of server signs the person out, and every request still waiting
    // ends as cancelled.
    Connections {
        target: sessionManager
        function onBaseUrlChanged() { testCase.serverChanged() }
    }
    function serverChanged() {
        var left = apiClient.waiting.slice()
        apiClient.waiting = []
        apiClient.authToken = ""
        for (var i = 0; i < left.length; ++i) {
            apiClient.requestFinished(left[i], false, { ticket: left[i], ok: false, requests: 1, failed: 0,
                                                        cancelled: true, notSent: false, failures: [] })
        }
    }

    Window {
        id: testWindow
        width: 1280; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: serverGroup; Settings.SettingsPane { groupId: "server"; Settings.ServerConnectionPart {} } }
    Component { id: emptyGroup; Settings.SettingsPane {} }
    Component {
        id: serverPageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            open: "server"
            groupSources: ({
                "library": emptyGroup, "playback": emptyGroup, "privacy": emptyGroup, "sources": emptyGroup,
                "people": emptyGroup, "server": serverGroup, "advanced": emptyGroup
            })
        }
    }
    Component {
        id: peoplePageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            open: "people"
            groupSources: ({
                "library": emptyGroup, "playback": emptyGroup, "privacy": emptyGroup, "sources": emptyGroup,
                "people": "PeopleGroup.qml", "server": emptyGroup, "advanced": emptyGroup
            })
        }
    }

    readonly property var serverRows: ["server.address", "server.reach", "server.home", "server.account"]
    readonly property var peopleRows: ["people.sign-out", "people.online", "people.online-sign-out"]

    function init() {
        sessionManager.reset()                               // first: a change of server signs out
        apiClient.forget()
        apiClient.refreshInFlight = false
        apiClient.authToken = "token"
        apiClient.homeRole = "owner"
        apiClient.capabilities = ["settings_view", "settings_manage", "library_scan", "live_manage"]
        serverDiscovery.reset()
        serverDiscovery.cannotLook = ""
        controlPlaneClient.authToken = ""
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function makePage(component) {
        var page = createTemporaryObject(component, host)
        verify(page !== null)
        apiClient.settleFacts()                              // what the page asks for its own list
        waitForRendering(page)
        return page
    }
    // What this app's server was asked, leaving out what the page asks for its own list when it
    // comes back into sight.
    function ownCalls() {
        return apiClient.calls.filter(function(call) {
            return call.name !== "fetchManagerPreferences" && call.name !== "fetchNetworkProtectionStatus"
        }).length
    }
    function child(item, name) {
        var found = findChild(item, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function group(page, id) { return findChild(page, "settingsLoader:" + id).item }
    function row(page, id, name) { return child(group(page, id), "setting:" + name) }
    function bring(page, id, name) {
        verify(group(page, id).reveal(name))
        waitForRendering(page)
    }
    function pick(select, value) {
        select.openMenu()
        tryVerify(function() { return select.open })
        var panel = findChild(select.Overlay.overlay, "selectPanel")
        verify(panel !== null)
        panel.picked(select.indexOfValue(value))
        tryVerify(function() { return !select.menuShowing })
    }
    // The question sheet: waits for it, checks its words, then answers it.
    function question(page) {
        tryVerify(function() { return page.sheet.opened })
        return { title: child(page.sheet.contentItem, "confirmTitle").text, message: child(page.sheet.contentItem, "confirmMessage").text,
                 action: child(page.sheet.contentItem, "confirmAccept").text, destructive: page.sheet.destructive }
    }
    function refuse(page) {
        mouseClick(child(page.sheet.contentItem, "confirmCancel"))
        tryVerify(function() { return !page.sheet.visible })
    }
    function accept(page) {
        mouseClick(child(page.sheet.contentItem, "confirmAccept"))
        tryVerify(function() { return !page.sheet.visible })
    }
    // The line of text inside a Field, which is what a screen reader reads.
    function textLine(item) {
        if (item.cursorPosition !== undefined && item.echoMode !== undefined) {
            return item
        }
        for (var i = 0; i < item.children.length; ++i) {
            var found = textLine(item.children[i])
            if (found !== null) {
                return found
            }
        }
        return null
    }
    // Types into the address field as a person would: clears it, then types.
    function typeAddress(page, text) {
        var field = child(group(page, "server"), "serverAddress")
        mouseClick(field)
        keyClick(Qt.Key_End)
        for (var i = 0; i < 60; ++i) {
            keyClick(Qt.Key_Backspace)
        }
        for (var c = 0; c < text.length; ++c) {
            keyClick(text[c])
        }
        return field
    }

    // ---- This server: the address ----

    function test_the_address_shows_the_one_in_use_and_saves_nothing_while_typing() {
        var page = makePage(serverPageComponent)
        var field = child(group(page, "server"), "serverAddress")
        var connect = child(group(page, "server"), "serverConnect")
        compare(field.text, "http://192.168.1.20:44301")
        compare(field.error, "")
        compare(connect.text, "Connect…")
        verify(!connect.enabled)                             // the address in use: nothing to connect to
        // a screen reader reads the box by the row's title, not by its example address
        var line = textLine(field)
        verify(line !== null)
        compare(line.Accessible.name, row(page, "server", "server.address").title)
        bring(page, "server", "server.address")
        typeAddress(page, "192.168.1.30:44301")
        compare(field.text, "192.168.1.30:44301")
        compare(sessionManager.baseUrl, "http://192.168.1.20:44301")   // not saved while typing
        verify(connect.enabled)
        compare(field.error, "")
        // the same address typed another way is still the one in use
        typeAddress(page, "HTTP://192.168.1.20:44301/")
        verify(!connect.enabled)
        compare(apiClient.calls.length, 0)
    }

    function test_connect_asks_first_and_a_refusal_changes_nothing() {
        var page = makePage(serverPageComponent)
        var addressRow = row(page, "server", "server.address")
        var connect = child(addressRow, "serverConnect")
        bring(page, "server", "server.address")
        typeAddress(page, "192.168.1.30:44301")
        mouseClick(connect)
        var asked = question(page)
        compare(asked.title, "Switch to 192.168.1.30?")
        compare(asked.message, "This app will use the server at 192.168.1.30 instead of 192.168.1.20. You may need to sign in again. To come back, type the old address on the sign-in page.")
        compare(asked.action, "Switch")
        refuse(page)
        compare(sessionManager.baseUrl, "http://192.168.1.20:44301")
        verify(!child(addressRow, "rowSaved").visible)
        compare(child(addressRow, "serverAddress").text, "192.168.1.30:44301")   // what was typed is kept
        mouseClick(connect)
        question(page)
        accept(page)
        compare(sessionManager.baseUrl, "http://192.168.1.30:44301")   // the tidy form
        verify(addressRow.saved)                             // the row's own state at the switch
        compare(apiClient.authToken, "")                     // and, as in the app, the person is signed out
        verify(!addressRow.visible)
        compare(child(addressRow, "serverAddress").text, "http://192.168.1.30:44301")
        verify(!connect.enabled)
        // the field follows the address in use when it changes elsewhere
        sessionManager.baseUrl = "http://10.0.0.5:44301"
        compare(child(addressRow, "serverAddress").text, "http://10.0.0.5:44301")
        compare(apiClient.sent("logout"), 0)                 // the switch itself sends nothing to the server
    }

    function test_return_in_the_field_connects_too_and_still_asks() {
        var page = makePage(serverPageComponent)
        bring(page, "server", "server.address")
        typeAddress(page, "media.example.test")
        keyClick(Qt.Key_Return)
        compare(question(page).title, "Switch to media.example.test?")
        refuse(page)
        compare(sessionManager.baseUrl, "http://192.168.1.20:44301")
    }

    function test_a_wrong_address_says_why_and_escape_goes_back() {
        var page = makePage(serverPageComponent)
        var addressRow = row(page, "server", "server.address")
        var field = child(addressRow, "serverAddress")
        var connect = child(addressRow, "serverConnect")
        bring(page, "server", "server.address")
        typeAddress(page, "ftp://box")
        compare(field.error, "Use http:// or https:// at the start.")
        verify(!connect.enabled)
        mouseClick(connect)                                  // a press on a disabled button asks nothing
        wait(50)
        verify(!page.sheet.visible)
        typeAddress(page, "http://box:99999")
        compare(field.error, "The number after the colon must be from 1 to 65535.")
        typeAddress(page, "")
        compare(field.error, "Type the server's address.")
        keyClick(Qt.Key_Escape)
        compare(field.text, "http://192.168.1.20:44301")
        compare(field.error, "")
        compare(sessionManager.baseUrl, "http://192.168.1.20:44301")
    }

    // ---- This server: how to reach it ----

    function test_how_to_reach_is_saved_at_once_and_says_saved() {
        var page = makePage(serverPageComponent)
        var reachRow = row(page, "server", "server.reach")
        var select = child(reachRow, "reachChoice")
        compare(child(reachRow, "selectValue").text, "Automatic (recommended)")
        compare(select.options.length, 3)
        pick(select, "lan")
        compare(sessionManager.networkType, "lan")
        compare(child(reachRow, "selectValue").text, "Only at home")
        verify(child(reachRow, "rowSaved").visible)
        verify(!child(row(page, "server", "server.address"), "rowSaved").visible)
        // a value set some other way is shown, not changed
        sessionManager.networkType = "overlay"
        compare(child(reachRow, "selectValue").text, "Set some other way")
        compare(sessionManager.networkType, "overlay")
        compare(apiClient.calls.length, 0)
    }

    // ---- This server: other servers ----

    function test_opening_the_group_looks_by_itself_and_only_while_in_sight() {
        var page = makePage(serverPageComponent)
        compare(JSON.stringify(serverDiscovery.calls), JSON.stringify(["refreshMdns"]))   // not signed in online: home only
        compare(child(group(page, "server"), "homeEmpty").text, "Looking for servers at home…")
        verify(child(group(page, "server"), "lookAgain").busy)
        compare(child(group(page, "server"), "accountEmpty").text, "You are not signed in to your online account.")
        page.visible = false
        wait(20)
        compare(serverDiscovery.count("refreshMdns"), 1)
        compare(serverDiscovery.count("probeAll"), 0)
        page.visible = true
        // back in sight: still looking at home, so it checks what it has found
        compare(serverDiscovery.count("refreshMdns"), 1)
        compare(serverDiscovery.count("probeAll"), 1)
        // once looking has stopped, leaving and coming back looks again, once
        serverDiscovery.browsing = false
        page.openGroup("people")
        compare(serverDiscovery.count("refreshMdns"), 1)
        page.openGroup("server")
        compare(serverDiscovery.count("refreshMdns"), 2)
        page.openGroup("server")
        compare(serverDiscovery.count("refreshMdns"), 2)
        compare(ownCalls(), 0)                   // nothing goes to this app's server
    }

    function test_nothing_is_looked_for_while_signed_out() {
        apiClient.authToken = ""
        var page = makePage(serverPageComponent)
        compare(serverDiscovery.calls.length, 0)
        compare(findChild(page, "settingsLoader:server").item, null)   // no group is shown at all
        page.openGroup("server")
        compare(serverDiscovery.calls.length, 0)
    }

    function test_the_home_list_shows_each_server_and_whether_it_answers() {
        var page = makePage(serverPageComponent)
        var home = row(page, "server", "server.home")
        serverDiscovery.add(serverDiscovery.home, "Den", "192.168.1.30:44301", "lan", true, "OK")
        serverDiscovery.add(serverDiscovery.home, "", "http://192.168.1.20:44301", "lan", true, "OK")
        serverDiscovery.add(serverDiscovery.home, "Attic", "192.168.1.40:44301", "lan", false, "")
        serverDiscovery.add(serverDiscovery.home, "Garage", "", "", false, "")
        waitForRendering(page)
        verify(!child(home, "homeEmpty").visible)
        var den = child(home, "homeServer:0"), mine = child(home, "homeServer:1")
        var attic = child(home, "homeServer:2"), garage = child(home, "homeServer:3")
        compare(den.title, "Den")
        compare(den.detail, "192.168.1.30 · At home")
        compare(child(den, "statusWord").text, "Answers")
        compare(child(den, "serverAnswer").tone, "good")
        verify(child(den, "useServer").visible)
        verify(!child(den, "thisServer").visible)
        compare(mine.title, "Elixir server")                  // no name: plain words
        verify(child(mine, "thisServer").visible)            // the one in use: marked, no button
        verify(!child(mine, "useServer").visible)
        compare(child(attic, "statusWord").text, "Checking…")
        compare(child(attic, "serverAnswer").tone, "busy")
        compare(child(garage, "statusWord").text, "No address to reach it")
        verify(!child(garage, "useServer").visible)
        compare(garage.detail, "")
        // a line is updated in place when its server has been checked
        serverDiscovery.home.setProperty(2, "selectedDetail", "connection refused")
        compare(child(attic, "statusWord").text, "Not answering")
        compare(child(attic, "serverAnswer").tone, "bad")
        serverDiscovery.home.setProperty(2, "selectedReachable", true)
        compare(child(attic, "statusWord").text, "Answers")
        verify(child(home, "homeServer:2") === attic)
    }

    function test_use_asks_first_then_switches() {
        var page = makePage(serverPageComponent)
        var home = row(page, "server", "server.home")
        serverDiscovery.add(serverDiscovery.home, "Den", "192.168.1.30:44301", "lan", true, "OK")
        bring(page, "server", "server.home")
        var use = child(child(home, "homeServer:0"), "useServer")
        compare(use.text, "Use…")
        mouseClick(use)
        var asked = question(page)
        compare(asked.title, "Switch to Den?")
        compare(asked.message, "This app will use Den at 192.168.1.30 instead of 192.168.1.20. You may need to sign in again. To come back, type the old address on the sign-in page.")
        compare(asked.action, "Switch")
        refuse(page)
        compare(sessionManager.baseUrl, "http://192.168.1.20:44301")
        verify(!child(home, "rowSaved").visible)
        mouseClick(use)
        question(page)
        // the server's address changes while the question is up: the one asked about is used
        serverDiscovery.home.setProperty(0, "selectedEndpoint", "192.168.1.31:44301")
        accept(page)
        compare(sessionManager.baseUrl, "http://192.168.1.30:44301")
        compare(sessionManager.networkType, "auto")          // how to reach the server stays as set
        verify(home.saved)
        compare(apiClient.authToken, "")
        compare(apiClient.calls.length, 0)
    }

    function test_look_again_says_what_it_found_and_checks_what_is_listed() {
        serverDiscovery.cannotLook = "mDNS browse failed: no network"
        var page = makePage(serverPageComponent)
        var home = row(page, "server", "server.home")
        var again = child(home, "lookAgain")
        compare(child(home, "homeEmpty").text, "Could not look for servers at home.")
        verify(!again.busy)
        // the row's own button sits at its top right, level with the title
        verify(again.mapToItem(home, 0, 0).y < child(home, "rowTitle").mapToItem(home, 0, 0).y + 20)
        verify(again.mapToItem(home, 0, 0).x > home.width / 2)
        page.server.lookingFor = 300
        serverDiscovery.cannotLook = ""
        bring(page, "server", "server.home")
        mouseClick(again)
        compare(serverDiscovery.count("refreshMdns"), 2)
        verify(again.busy)
        compare(child(home, "homeEmpty").text, "Looking for servers at home…")
        mouseClick(again)                                    // while it looks, a second press starts nothing new
        compare(serverDiscovery.count("refreshMdns"), 2)
        tryCompare(child(home, "homeEmpty"), "text", "No servers found at home.")
        verify(!again.busy)
        // with servers listed, a press checks each of them and keeps the list
        serverDiscovery.add(serverDiscovery.home, "Den", "192.168.1.30:44301", "lan", true, "OK")
        waitForRendering(page)
        var checks = serverDiscovery.count("probeAll")
        mouseClick(again)
        compare(serverDiscovery.count("probeAll"), checks + 1)
        compare(serverDiscovery.count("refreshMdns"), 2)
        verify(findChild(home, "homeServer:0") !== null)
        compare(ownCalls(), 0)
    }

    function test_the_account_list_shows_only_while_signed_in_to_it() {
        // not signed in: that, and nothing else, even with servers left from before
        serverDiscovery.add(serverDiscovery.account, "Cabin", "203.0.113.4:44301", "wan", true, "OK")
        var page = makePage(serverPageComponent)
        var account = row(page, "server", "server.account")
        compare(child(account, "accountEmpty").text, "You are not signed in to your online account.")
        verify(!child(account, "accountServer:0").visible)
        compare(serverDiscovery.count("refreshRegistry"), 0)
    }

    function test_the_account_list_when_signed_in() {
        controlPlaneClient.authToken = "online"
        var page = makePage(serverPageComponent)
        var account = row(page, "server", "server.account")
        compare(serverDiscovery.count("refreshRegistry"), 1)
        compare(child(account, "accountEmpty").text, "Getting the servers on your online account…")
        serverDiscovery.statusMessage = "Found 0 registry server(s)."
        compare(child(account, "accountEmpty").text, "No servers are saved to your online account.")
        serverDiscovery.add(serverDiscovery.account, "Cabin", "203.0.113.4:44301", "wan", true, "OK")
        waitForRendering(page)
        verify(!child(account, "accountEmpty").visible)
        var cabin = child(account, "accountServer:0")
        verify(cabin.visible)
        compare(cabin.detail, "203.0.113.4 · Over the internet")
        compare(child(cabin, "statusWord").text, "Answers")
        verify(child(cabin, "useServer").visible)
        verify(!child(account, "rowDetail").visible)
        // a later failure is said under the list it is about
        serverDiscovery.statusMessage = "Registry fetch failed: invalid or expired token"
        compare(child(account, "rowDetail").text, "Your sign-in to the online account has run out. Sign in to it again on the sign-in page, under More options.")
        verify(child(account, "rowDetail").visible)
        // using one asks first, as at home
        bring(page, "server", "server.account")
        mouseClick(child(cabin, "useServer"))
        compare(question(page).title, "Switch to Cabin?")
        accept(page)
        compare(sessionManager.baseUrl, "http://203.0.113.4:44301")
        verify(account.saved)
        verify(!row(page, "server", "server.home").saved)
    }

    // ---- People: signing out ----

    function test_sign_out_asks_first_and_then_forgets_the_sign_in_without_sending_anything() {
        var page = makePage(peoplePageComponent)
        var signOutRow = row(page, "people", "people.sign-out")
        var button = child(signOutRow, "signOut")
        compare(button.text, "Sign out…")
        compare(button.variant, "destructive")
        compare(signOutRow.ask, null)                        // nothing to wait for
        bring(page, "people", "people.sign-out")
        mouseClick(button)
        var asked = question(page)
        compare(asked.title, "Sign out of this server?")
        compare(asked.message, "This computer forgets your sign-in, and the server is told to end it. You will need to sign in again to use Elixir here.")
        compare(asked.action, "Sign out")
        verify(asked.destructive)
        refuse(page)
        compare(sessionManager.authCleared, 0)
        compare(apiClient.authToken, "token")
        mouseClick(button)
        question(page)
        accept(page)
        compare(sessionManager.authCleared, 1)               // at once: nothing can hang
        compare(apiClient.authToken, "")
        compare(apiClient.sent("logout"), 0)
        compare(apiClient.sent("signOutTellingServer"), 1)   // the server is told, in the background
        verify(signOutRow.saved)
        verify(!signOutRow.visible)                          // signed out: the page shows nothing more
    }

    // The app renews the sign-in by itself when it is about to run out, and that renewal may
    // never end if the server has stopped answering. Signing out does not wait for it: it is the
    // person's way out. It stops the renewal, so that its answer cannot bring the sign-in back.
    function test_a_sign_out_agreed_to_during_a_renewal_that_never_ends_signs_out_at_once() {
        var page = makePage(peoplePageComponent)
        apiClient.dropped = 0
        var signOutRow = row(page, "people", "people.sign-out")
        var button = child(signOutRow, "signOut")
        bring(page, "people", "people.sign-out")
        apiClient.refreshInFlight = true                     // and it stays so
        mouseClick(button)
        question(page)
        accept(page)
        compare(sessionManager.authCleared, 1)               // at once
        compare(apiClient.authToken, "")
        verify(!button.busy)
        compare(apiClient.dropped, 1)                        // the renewal is dropped with everything else under way
        verify(!apiClient.refreshInFlight)
        compare(apiClient.sent("logout"), 0)
        compare(apiClient.sent("signOutTellingServer"), 1)
    }

    function test_the_rows_that_save_here_keep_room_for_saved_from_the_start() {
        var people = makePage(peoplePageComponent)
        verify(row(people, "people", "people.sign-out").savesHere)
        verify(row(people, "people", "people.online").savesHere)
        people.destroy()
        var page = makePage(serverPageComponent)
        verify(row(page, "server", "server.address").savesHere)
        verify(row(page, "server", "server.reach").savesHere)
    }

    function test_switching_server_with_a_request_waiting_ends_it_quietly() {
        var page = makePage(serverPageComponent)
        var addressRow = row(page, "server", "server.address")
        // a request from elsewhere in the app is still out when the server changes
        var ticket = apiClient.beginRequestTicket()
        apiClient.note("fetchSomething", [])
        apiClient.endRequestTicket(ticket)
        bring(page, "server", "server.address")
        typeAddress(page, "192.168.1.30:44301")
        mouseClick(child(addressRow, "serverConnect"))
        question(page)
        accept(page)
        compare(apiClient.waiting.length, 0)
        compare(page.server.answers, "")                     // a cancelled request says nothing of the new server
        compare(page.server.summary, "192.168.1.30")
        compare(apiClient.calls.length, 1)                   // and nothing new is sent
        var discovered = serverDiscovery.calls.length
        wait(50)
        compare(serverDiscovery.calls.length, discovered)
    }

    function test_the_online_account_line_and_its_sign_out() {
        sessionManager.controlPlaneEmail = "someone@example.test"
        var page = makePage(peoplePageComponent)
        var online = row(page, "people", "people.online")
        var status = child(online, "onlineStatus")
        compare(status.text, "Not signed in")
        compare(status.tone, "quiet")
        verify(!row(page, "people", "people.online-sign-out").visible)   // nothing to sign out of
        controlPlaneClient.authToken = "online"
        compare(status.text, "Signed in")                    // never the email typed on the Connect screen
        compare(status.tone, "good")
        var signOutRow = row(page, "people", "people.online-sign-out")
        verify(signOutRow.visible)
        bring(page, "people", "people.online-sign-out")
        mouseClick(child(signOutRow, "onlineSignOut"))
        var asked = question(page)
        compare(asked.title, "Sign out of your online account?")
        compare(asked.message, "This computer forgets your online account. You stay signed in to this server. To see the servers on your account again, sign in to it on the sign-in page, under More options.")
        compare(asked.action, "Sign out")
        refuse(page)
        compare(sessionManager.onlineCleared, 0)
        compare(controlPlaneClient.authToken, "online")
        mouseClick(child(signOutRow, "onlineSignOut"))
        question(page)
        accept(page)
        compare(sessionManager.onlineCleared, 1)
        compare(status.text, "Not signed in")
        verify(!signOutRow.visible)
        verify(child(online, "rowSaved").visible)
        compare(child(online, "rowSaved").text, "Signed out")
        compare(apiClient.calls.length, 0)                   // nothing is sent for it
    }

    // ---- who sees the rows, and their words ----

    function test_everyone_signed_in_sees_these_rows() {
        controlPlaneClient.authToken = "online"
        var people = [
            { role: "owner", capabilities: ["settings_view", "settings_manage"] },
            { role: "admin", capabilities: ["settings_view", "settings_manage"] },
            { role: "member", capabilities: ["settings_view"] }
        ]
        for (var p = 0; p < people.length; ++p) {
            apiClient.homeRole = people[p].role
            apiClient.capabilities = people[p].capabilities
            var serverPage = makePage(serverPageComponent)
            for (var i = 0; i < serverRows.length; ++i) {
                verify(row(serverPage, "server", serverRows[i]).visible, serverRows[i] + " for " + people[p].role)
            }
            serverPage.destroy()
            var peoplePage = makePage(peoplePageComponent)
            for (var j = 0; j < peopleRows.length; ++j) {
                verify(row(peoplePage, "people", peopleRows[j]).visible, peopleRows[j] + " for " + people[p].role)
            }
            peoplePage.destroy()
            wait(0)
        }
    }

    function test_the_rows_carry_the_words_of_the_index() {
        controlPlaneClient.authToken = "online"
        var serverPage = makePage(serverPageComponent)
        var sections = serverPage.index.group("server").sections
        compare(sections[0].id, "connection")
        compare(sections[1].id, "other-servers")
        compare(sections[0].rows.concat(sections[1].rows), serverRows)
        for (var i = 0; i < serverRows.length; ++i) {
            var one = row(serverPage, "server", serverRows[i])
            compare(one.title, serverPage.index.row(serverRows[i]).title)
            compare(one.help, serverPage.index.row(serverRows[i]).help)
            compare(child(one, "rowTitle").text, one.title)
        }
        verify(child(group(serverPage, "server"), "section:connection").visible)
        verify(child(group(serverPage, "server"), "section:other-servers").visible)

        var peoplePage = makePage(peoplePageComponent)
        var listed = []
        var peopleSections = peoplePage.index.group("people").sections
        for (var s = 0; s < peopleSections.length; ++s) {
            listed = listed.concat(peopleSections[s].rows)
        }
        compare(listed, peopleRows)
        for (var j = 0; j < peopleRows.length; ++j) {
            var line = row(peoplePage, "people", peopleRows[j])
            compare(line.title, peoplePage.index.row(peopleRows[j]).title)
            compare(line.help, peoplePage.index.row(peopleRows[j]).help)
        }
        compare(child(group(peoplePage, "people"), "paneTitle").text, "People & profiles")
        verify(!child(group(peoplePage, "people"), "paneFoot").visible)   // nothing here is a saved setting
    }
}
