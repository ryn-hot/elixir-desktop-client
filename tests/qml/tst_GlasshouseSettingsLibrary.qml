import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The Library & folders group of the rebuilt Settings screen: one button that asks the server
// to look through the library again. It is busy while the server looks, cannot be pressed twice,
// and tells a finished look from a failed one and from one the app stopped waiting for.
TestCase {
    id: testCase
    name: "GlasshouseSettingsLibrary"
    when: windowShown

    Support.SettingsClient {
        id: apiClient
    }
    Support.SettingsSession { id: sessionManager }
    Support.SettingsDiscovery { id: serverDiscovery }
    Support.SettingsOnline { id: controlPlaneClient }

    Window {
        id: testWindow
        width: 1280; height: 720
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: emptyGroup; Settings.SettingsPane {} }
    Component {
        id: pageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            groupSources: ({
                "library": "LibraryGroup.qml", "playback": emptyGroup, "privacy": emptyGroup, "sources": emptyGroup,
                "people": emptyGroup, "server": emptyGroup, "advanced": emptyGroup
            })
        }
    }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.homeRole = "owner"
        apiClient.capabilities = ["settings_manage", "library_scan"]
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }
    function makePage() {
        var page = createTemporaryObject(pageComponent, host)
        verify(page !== null)
        apiClient.settleFacts()                              // what the page asks for its own list
        waitForRendering(page)
        return page
    }
    function child(item, name) {
        var found = findChild(item, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function group(page) { return findChild(page, "settingsLoader:library").item }

    function test_the_group_opens_first_and_asks_for_nothing() {
        var page = makePage()
        compare(page.opened, "library")
        var row = child(group(page), "setting:library.scan")
        verify(row.visible)
        compare(row.title, "Look for new files")
        compare(row.help, "Checks your library folders again. The folders themselves are set on the server.")
        compare(child(row, "scanNow").text, "Look now")
        compare(apiClient.calls.length, 0)                   // opening the group looks at nothing
        verify(!child(group(page), "paneFoot").visible)      // nothing here is "saved as you make it"
    }

    function test_looking_is_busy_until_the_server_has_finished_and_cannot_be_asked_twice() {
        var page = makePage()
        var row = child(group(page), "setting:library.scan")
        var button = child(row, "scanNow")
        mouseClick(button)
        compare(apiClient.sent("runScan"), 1)
        compare(apiClient.last("runScan").args[0], false)    // a plain look, as the empty Home's button does
        compare(apiClient.outsideTickets, 0)
        verify(button.busy)
        compare(button.text, "Looking…")
        mouseClick(button)
        button.forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(apiClient.sent("runScan"), 1)                // neither a click nor the keyboard asks again
        apiClient.answer()
        verify(!button.busy)
        verify(button.done)
        compare(button.text, "Done")
        verify(child(row, "rowDetail").visible)
        verify(child(row, "rowDetail").text.indexOf("Finished at ") === 0)
        verify(!child(row, "rowSaved").visible)              // the button says it; the row does not say it twice
        tryCompare(button, "text", "Look now", 6000)         // and it can be asked again afterwards
        mouseClick(button)
        compare(apiClient.sent("runScan"), 2)
    }

    function test_a_failed_look_says_why_beside_the_button() {
        var page = makePage()
        var row = child(group(page), "setting:library.scan")
        mouseClick(child(row, "scanNow"))
        apiClient.answer("The library folder could not be read")
        verify(!child(row, "scanNow").busy)
        compare(child(row, "rowProblemText").text, "Could not look for new files. The server said: \u201CThe library folder could not be read\u201D.")
        verify(!child(row, "rowDetail").visible)
        waitForRendering(page)
        mouseClick(child(row, "rowTryAgain"))
        compare(apiClient.sent("runScan"), 2)
    }

    function test_a_look_the_app_stopped_waiting_for_is_not_called_a_failure() {
        var page = makePage()
        var row = child(group(page), "setting:library.scan")
        mouseClick(child(row, "scanNow"))
        apiClient.answer("Operation timed out")
        verify(!child(row, "rowProblem").visible)
        // the request is over, so whether the server is still looking is not known
        compare(child(row, "rowDetail").text, "The connection ended before the server had finished. It may still be looking; new files show up in your library when it has finished.")
        var button = child(row, "scanNow")
        compare(button.text, "Look now…")
        // the last look may still be going: another is not started without asking
        mouseClick(button)
        tryVerify(function() { return page.sheet.opened })
        compare(child(page.sheet.contentItem, "confirmTitle").text, "Look again?")
        compare(child(page.sheet.contentItem, "confirmMessage").text, "The last look may still be going on the server. Starting another runs the two side by side.")
        compare(child(page.sheet.contentItem, "confirmAccept").text, "Look again")
        mouseClick(child(page.sheet.contentItem, "confirmCancel"))
        tryVerify(function() { return !page.sheet.visible })
        compare(apiClient.sent("runScan"), 1)                // refused: nothing sent
        mouseClick(button)
        tryVerify(function() { return page.sheet.opened })
        mouseClick(child(page.sheet.contentItem, "confirmAccept"))
        tryVerify(function() { return !page.sheet.visible })
        compare(apiClient.sent("runScan"), 2)
        verify(button.busy)
        verify(!child(row, "rowDetail").visible)
        apiClient.answer()
        compare(button.text, "Done")
        verify(child(row, "rowDetail").text.indexOf("Finished at ") === 0)
    }

    // The app stopped waiting, but its request is still out. If that request then fails, the row
    // must not go on saying that the server is looking.
    function test_a_look_that_fails_after_the_app_stopped_waiting_is_said() {
        var page = makePage()
        var row = child(group(page), "setting:library.scan")
        var button = child(row, "scanNow")
        row.ask.limit = 150
        mouseClick(button)
        tryVerify(function() { return !row.ask.busy }, 3000)
        verify(child(row, "rowDetail").text.indexOf("The server is still looking") === 0)
        apiClient.requestFailedDetailed("/api/v1/extensions/catalog", ({ message: "nothing to do with it" }))
        verify(child(row, "rowDetail").text.indexOf("The server is still looking") === 0)
        apiClient.requestFailedDetailed("/api/v1/library/scan?force_metadata=false", ({ message: "Internal Server Error" }))
        compare(child(row, "rowDetail").text, "A look for new files did not finish. You can look again.")
        compare(button.text, "Look now")
        mouseClick(button)                                   // no question now: nothing is going on
        compare(apiClient.sent("runScan"), 2)
        apiClient.answer()
    }

    function test_a_look_that_takes_long_stays_busy_and_one_given_up_on_is_still_going() {
        var page = makePage()
        var row = child(group(page), "setting:library.scan")
        var button = child(row, "scanNow")
        var ask = row.ask
        ask.patience = 60
        ask.limit = 400
        mouseClick(button)
        tryVerify(function() { return ask.waiting })
        verify(button.busy)                                  // still out: a second press would start a second look
        compare(child(row, "rowWaiting").text, "Still looking. A big library can take a while.")
        verify(!child(row, "rowProblem").visible)
        mouseClick(button)
        compare(apiClient.sent("runScan"), 1)
        tryVerify(function() { return !ask.busy }, 3000)     // the app stops waiting
        verify(!child(row, "rowProblem").visible)            // which is not a failure
        compare(child(row, "rowDetail").text, "The server is still looking; the app stopped waiting for it. New files show up in your library when it has finished.")
        verify(findChild(row, "rowTryAgain") === null || !findChild(row, "rowTryAgain").visible)
        compare(button.text, "Look now…")
        // A look ends, and the client says so. It does not say whose look it was (Home can
        // start one too), so the row's words claim no more than that.
        apiClient.scanCompleted()
        verify(child(row, "rowDetail").text.indexOf("A look for new files finished at ") === 0)
        compare(button.text, "Look now")
        // a new look does not carry the last one's time
        mouseClick(button)
        verify(!child(row, "rowDetail").visible)
        apiClient.answer()                                   // the first look's own answer, late: not this press's
        verify(button.busy)
        verify(!child(row, "rowDetail").visible)
        apiClient.answer()
        verify(child(row, "rowDetail").text.indexOf("Finished at ") === 0)
    }

    function test_someone_who_may_not_scan_does_not_get_the_group() {
        apiClient.capabilities = ["settings_manage"]
        var page = makePage()
        verify(findChild(page, "settingsGroup:library") === null)
        verify(page.opened !== "library")
    }
}
