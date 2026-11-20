import QtQuick
import QtQuick.Controls
import QtTest
import "../../src/qml/views" as Views

TestCase {
    id: testCase
    name: "Extensions"
    when: windowShown

    property int openLiveCalls: 0

    Window {
        id: testWindow
        width: 1000
        height: 800
        visible: true

        Item {
            id: host
            anchors.fill: parent
        }
    }

    QtObject {
        id: apiClient
        signal requestFailed(string endpoint, string error)
        signal extensionControlActionCompleted(string targetExtensionId,
                                               string actionId, string message)
        signal extensionControlSettingsUpdated(string targetExtensionId,
                                               string targetInstanceId,
                                               var fieldIds)
        signal extensionAccountSetupStarted(string extensionId, string instanceId,
                                            string setupId, string configureUrl)
        signal extensionAccountSetupStatusReceived(string extensionId, string instanceId,
                                                   string setupId, bool completed)
        signal extensionAccountSetupCompleted(string extensionId, string instanceId,
                                              string setupId)
        signal extensionsRuntimeResetCompleted(string status, string message)
        signal extensionsStatusSummaryChanged()
        signal extensionsCatalogChanged()
        signal extensionsPlanChanged()
        signal extensionUninstalled(string extensionId, string name)
        property var extensionUninstallingIds: []
        property string lastUninstallId: ""
        property string lastUninstallRoute: ""
        property string lastRetrySetupId: ""
        property string authToken: ""
        property string homeRole: "member"
        property string activeProfileType: "account"
        property var capabilities: []
        property var marketplaceSearch: ({})
        property var marketplaceSettings: ({})
        property bool marketplaceSettingsLoading: false
        property var marketplaceSearchResults: []
        property bool marketplaceSearchLoading: false
        property int marketplaceSearchAvailableCount: 0
        property var marketplaceInstallation: ({})
        property var marketplaceInstallTargets: ({})
        property bool marketplaceInstallationLoading: false
        property string marketplaceInstallationNotice: ""
        property bool marketplaceInstallationHasOriginalStart: false
        property bool marketplaceInstallationHasOriginalAction: false
        property int marketplaceClears: 0
        property string baseUrl: "http://127.0.0.1:3000"
        property bool extensionControlLoading: false
        property var extensionControlSurface: ({})
        property int exactFetchCalls: 0
        property int exactUpdateCalls: 0
        property int exactActionCalls: 0
        property int accountSetupCalls: 0
        property string lastExtensionId: ""
        property string lastInstanceId: ""
        property string lastActionId: ""
        property var lastUpdateValues: ({})
        property var extensionsInstalled: [{
            "extension_id": "fixture.live.provider",
            "manifest_json": {
                "provides": [{"capability": "live.catalog_provider"}]
            }
        }]
        property var extensionsAvailable: []
        property var extensionsCore: []
        property var extensionsInstances: []
        property var extensionsSecrets: []
        property var extensionsDesiredBlueprints: []
        property var extensionsStatusItems: [{
            "extensionId": "fixture.live.provider",
            "name": "Fixture Live Provider",
            "version": "1.0.0",
            "kind": "module",
            "trustLevel": "community",
            "enabled": true,
            "severity": "ready",
            "statusCode": "ready",
            "label": "Ready",
            "description": "This extension is ready for Live.",
            "primaryAction": "open",
            "primaryActionLabel": "Open"
        }]
        property int extensionsNeedsAttentionCount: 0
        property var extensionsRuntimeStatus: ({})
        property var extensionsReconcileRun: ({})
        property string extensionsPlanId: ""
        property var extensionsRun: ({})

        function refreshExtensionsCatalog() {}
        function clearMarketplaceSearch() { marketplaceClears++ }
        function fetchCurrentMarketplaceInstallation() {}
        function startMarketplaceSearch(text, tags, cursor) {}
        function pollMarketplaceSearch() {}
        function pollMarketplaceSettings() {}
        function acceptMarketplaceSearchResults() {}
        function fetchExtensionsCatalog() {}
        function fetchExtensionInstances() {}
        function fetchInstanceSecrets() {}
        function fetchDesiredBlueprints() {}
        function fetchExtensionStatusSummary() {}
        function fetchLatestReconcileRun() {}
        function accessTokenExpired() { return false }
        function expireAuth() {}
        function fetchExtensionControlSurfaceForInstance(extensionId, instanceId) {
            exactFetchCalls += 1
            lastExtensionId = extensionId
            lastInstanceId = instanceId
        }
        function fetchExtensionControlSurface() {}
        function updateExtensionControlSurfaceSettingsForInstance(extensionId, instanceId, values) {
            exactUpdateCalls += 1
            lastExtensionId = extensionId
            lastInstanceId = instanceId
            lastUpdateValues = values
        }
        function updateExtensionControlSurfaceSettings(extensionId, values) {
            exactUpdateCalls += 1
            lastExtensionId = extensionId
            lastInstanceId = ""
            lastUpdateValues = values
        }
        function invokeExtensionControlActionForInstance(extensionId, instanceId, actionId, params) {
            exactActionCalls += 1
            lastExtensionId = extensionId
            lastInstanceId = instanceId
            lastActionId = actionId
        }
        function invokeExtensionControlAction() {}
        function startExtensionAccountSetup(extensionId, instanceId) {
            accountSetupCalls += 1
            lastExtensionId = extensionId
            lastInstanceId = instanceId
        }
        function checkExtensionAccountSetup() {}
        function uninstallExtension(extensionId) {
            lastUninstallId = extensionId
            lastUninstallRoute = "extensions"
        }
        function uninstallMarketplaceExtension(extensionId) {
            lastUninstallId = extensionId
            lastUninstallRoute = "marketplace"
        }
        function retryExtensionSetup(extensionId) { lastRetrySetupId = extensionId }
    }

    Component {
        id: extensionsViewComponent
        Views.ExtensionsView {}
    }

    Component {
        id: extensionControlViewComponent
        Views.ExtensionControlView {}
    }
    Component { id: stackViewComponent; StackView {} }

    function init() {
        apiClient.authToken = ""
        apiClient.homeRole = "member"; apiClient.activeProfileType = "account"
        apiClient.capabilities = []; apiClient.marketplaceClears = 0
        apiClient.extensionsStatusItems = [{
            "extensionId": "fixture.live.provider",
            "name": "Fixture Live Provider",
            "version": "1.0.0",
            "kind": "module",
            "trustLevel": "community",
            "enabled": true,
            "severity": "ready",
            "statusCode": "ready",
            "label": "Ready",
            "description": "This extension is ready for Live.",
            "primaryAction": "open",
            "primaryActionLabel": "Open"
        }]
        apiClient.extensionsNeedsAttentionCount = 0
        apiClient.extensionControlSurface = ({})
        apiClient.exactFetchCalls = 0
        apiClient.exactUpdateCalls = 0
        apiClient.exactActionCalls = 0
        apiClient.accountSetupCalls = 0
        apiClient.lastExtensionId = ""
        apiClient.lastInstanceId = ""
        apiClient.lastActionId = ""
        apiClient.lastUpdateValues = ({})
        apiClient.lastUninstallId = ""
        apiClient.lastUninstallRoute = ""
        apiClient.lastRetrySetupId = ""
    }

    function bundleStatusItems() {
        function item(id, name, kind, severity, extra) {
            var value = {
                "extensionId": id, "name": name, "version": "1.0.0", "kind": kind,
                "trustLevel": "community", "enabled": true, "severity": severity,
                "statusCode": severity, "label": severity, "description": name + " status",
                "primaryAction": "open", "primaryActionLabel": "Open", "canUninstall": false
            }
            for (var key in extra) {
                value[key] = extra[key]
            }
            return value
        }
        return [
            item("elx:fixture/arr-stack", "Arr Stack", "module", "ready",
                 {"bundleMemberCount": 2, "canUninstall": true}),
            item("stack.abc12345.sonarr", "Sonarr", "module", "ready",
                 {"bundleId": "elx:fixture/arr-stack"}),
            item("stack.abc12345.setup", "Arr Stack", "blueprint", "ready",
                 {"bundleId": "elx:fixture/arr-stack"}),
            item("elixir.modules.qbittorrent", "qBittorrent", "module", "ready", {})
        ]
    }

    function visibleUninstallButtons(view) {
        var found = []
        function walk(node) {
            if (!node) {
                return
            }
            if (node.objectName === "extensionsUninstallButton" && node.visible) {
                found.push(node)
            }
            var children = node.children || []
            for (var i = 0; i < children.length; ++i) {
                walk(children[i])
            }
        }
        walk(view)
        return found
    }

    function test_bundle_parts_live_on_the_bundle_page_with_uninstall_on_top_level_cards() {
        apiClient.authToken = "owner-access"
        apiClient.extensionsStatusItems = bundleStatusItems()
        var stack = createTemporaryObject(stackViewComponent, host, {width: 1000, height: 800})
        stack.push(extensionsViewComponent, {stackView: stack})
        var view = stack.currentItem
        verify(view)

        // The list shows the bundle's card, not its parts.
        var ids = view.installedCards().map(function(card) { return card.entry.extension_id })
        compare(ids.sort(), ["elixir.modules.qbittorrent", "elx:fixture/arr-stack"])
        // Uninstall is offered on the bundle, never on a built-in.
        tryVerify(function() { return visibleUninstallButtons(view).length === 1 })

        // Opening the bundle shows its parts on their own page.
        var bundleCard = view.installedCards().filter(function(card) {
            return card.entry.extension_id === "elx:fixture/arr-stack"
        })[0]
        verify(view.isBundleCard(bundleCard))
        view.openCard(bundleCard)
        tryCompare(stack, "depth", 2)
        var page = stack.currentItem
        compare(page.bundleId, "elx:fixture/arr-stack")
        // The bundle and its app; its setup step is shown on the bundle's card.
        compare(page.installedCards().length, 2)
        verify(!page.isBundleCard(bundleCard))

        // A marketplace bundle uninstalls through the marketplace's route.
        page.requestUninstall(bundleCard)
        page.confirmUninstall()
        compare(apiClient.lastUninstallId, "elx:fixture/arr-stack")
        compare(apiClient.lastUninstallRoute, "marketplace")
        apiClient.extensionUninstalled("elx:fixture/arr-stack", "Arr Stack")
        tryCompare(stack, "depth", 1)
    }

    function test_failed_stack_setup_offers_retry() {
        apiClient.authToken = "owner-access"
        var items = bundleStatusItems()
        items[0].severity = "attention"
        items[0].statusCode = "stack_setup_failed"
        items[0].primaryAction = "retry_setup"
        items[0].primaryActionLabel = "Retry setup"
        apiClient.extensionsStatusItems = items
        var view = createTemporaryObject(extensionsViewComponent, host, {"width": 1000, "height": 800})
        verify(view)
        var card = view.attentionCards()[0]
        compare(card.entry.extension_id, "elx:fixture/arr-stack")
        compare(view.primaryActionFor(card).label, "Retry setup")
        view.retrySetup(card)
        compare(apiClient.lastRetrySetupId, "elx:fixture/arr-stack")
    }

    function test_ready_live_provider_can_open_live() {
        openLiveCalls = 0
        var view = createTemporaryObject(extensionsViewComponent, host, {
            "width": 1000,
            "height": 800,
            "openLiveRequested": function() { testCase.openLiveCalls += 1 }
        })
        verify(view)

        var openLive = findChild(view, "extensionsOpenLiveButton")
        tryVerify(function() { return openLive && openLive.visible })
        mouseClick(openLive)
        compare(openLiveCalls, 1)
    }

    function test_community_marketplace_navigation_preserves_owner_scope() {
        var stack = createTemporaryObject(stackViewComponent, host, {width: 1000, height: 800})
        stack.push(extensionsViewComponent, {stackView: stack})
        var view = stack.currentItem
        var button = findChild(view, "communityMarketplaceButton")
        verify(button); verify(!button.visible)
        apiClient.authToken = "owner-token"; apiClient.homeRole = "owner"
        apiClient.capabilities = ["extensions_manage", "settings_manage", "server_admin"]
        verify(button.visible); verify(button.enabled)
        button.clicked()
        tryCompare(stack, "depth", 2)
        compare(stack.currentItem.objectName, "communityMarketplaceView")
        compare(stack.currentItem.client, apiClient)
        verify(stack.currentItem.canManage)
        apiClient.activeProfileType = "managed"
        verify(!stack.currentItem.canManage)
        stack.pop()
        tryCompare(stack, "depth", 1)
        tryVerify(function() { return apiClient.marketplaceClears > 0 })
    }

    function test_live_provider_startup_is_dynamic_progress_not_needs_setup() {
        apiClient.authToken = "owner-access"
        apiClient.extensionsStatusItems = [{
            "extensionId": "fixture.live.provider",
            "name": "Fixture Live Provider",
            "version": "1.0.0",
            "kind": "module",
            "trustLevel": "community",
            "enabled": true,
            "severity": "progress",
            "statusCode": "runtime_starting",
            "label": "Connecting",
            "description": "The Live provider is reachable and becoming ready.",
            "primaryAction": "open",
            "primaryActionLabel": "Open"
        }]

        var view = createTemporaryObject(extensionsViewComponent, host, {
            "width": 1000,
            "height": 800,
            "openLiveRequested": function() { testCase.openLiveCalls += 1 }
        })
        verify(view)
        compare(view.progressCards().length, 1)
        compare(view.attentionCards().length, 0)

        var card = findChild(view, "extensionsProgressCard")
        var indicator = findChild(view, "extensionsProgressIndicator")
        var label = findChild(view, "extensionsProgressLabel")
        tryVerify(function() { return card && card.visible })
        verify(indicator)
        compare(indicator.running, true)
        compare(label.text, "Connecting")

        var openLive = findChild(view, "extensionsOpenLiveButton")
        verify(!openLive || !openLive.visible)
    }

    function test_live_account_actions_target_the_exact_instance() {
        var extensionId = "fixture.live.provider"
        var instanceId = "80000000-0000-4000-8000-000000000008"
        apiClient.authToken = "owner-access"
        apiClient.extensionControlSurface = {
            "extensionId": extensionId,
            "instanceId": instanceId,
            "name": "Fixture Live Provider",
            "version": "1.0.0",
            "kind": "module",
            "trustLevel": "community",
            "enabled": true,
            "status": {
                "health": "ready",
                "summary": "Ready",
                "details": []
            },
            "sections": [],
            "actions": []
        }
        var view = createTemporaryObject(extensionControlViewComponent, host, {
            "width": 900,
            "height": 700,
            "extensionId": extensionId,
            "instanceId": instanceId
        })
        verify(view)
        tryCompare(apiClient, "exactFetchCalls", 1)
        compare(apiClient.lastExtensionId, extensionId)
        compare(apiClient.lastInstanceId, instanceId)

        view.runAction({
            "id": "start_live_account_setup",
            "params": {
                "accountSetup": "external",
                "instanceId": instanceId
            }
        })
        compare(apiClient.accountSetupCalls, 1)
        compare(apiClient.lastExtensionId, extensionId)
        compare(apiClient.lastInstanceId, instanceId)

        view.updateField({ "id": "token", "readonly": false }, "value")
        compare(apiClient.exactUpdateCalls, 1)
        view.runPreparedAction({
            "id": "disconnect_live_account",
            "confirmText": ""
        }, {})
        compare(apiClient.exactActionCalls, 1)
        compare(apiClient.lastActionId, "disconnect_live_account")
        compare(apiClient.lastInstanceId, instanceId)
    }

    function test_live_account_save_is_plaintext_batched_and_reports_progress() {
        var extensionId = "fixture.live.provider"
        var instanceId = "80000000-0000-4000-8000-000000000008"
        var accountSection = {
            "id": "liveAccount",
            "title": "Account",
            "description": "Connect the account used by this Live provider.",
            "fields": [
                {
                    "id": "plutoUsername",
                    "label": "Pluto TV email",
                    "fieldType": "text",
                    "value": null,
                    "required": true,
                    "readonly": false,
                    "secret": true
                },
                {
                    "id": "plutoPassword",
                    "label": "Pluto TV password",
                    "fieldType": "password",
                    "value": null,
                    "required": true,
                    "readonly": false,
                    "secret": true
                }
            ],
            "entities": [],
            "actions": []
        }
        apiClient.authToken = "owner-access"
        apiClient.extensionControlSurface = {
            "extensionId": extensionId,
            "instanceId": instanceId,
            "name": "Fixture Live Provider",
            "version": "1.0.0",
            "kind": "module",
            "trustLevel": "community",
            "enabled": true,
            "status": {
                "health": "needs_setup",
                "summary": "Needs account",
                "details": []
            },
            "sections": [accountSection],
            "actions": []
        }

        var view = createTemporaryObject(extensionControlViewComponent, host, {
            "width": 900,
            "height": 700,
            "extensionId": extensionId,
            "instanceId": instanceId
        })
        verify(view)

        var emailEditor = findChild(
                    view, "extensionControlFieldEditor_plutoUsername")
        var passwordEditor = findChild(
                    view, "extensionControlFieldEditor_plutoPassword")
        var connectButton = findChild(
                    view, "extensionControlAccountSaveButton")
        tryVerify(function() {
            return emailEditor && passwordEditor && connectButton
        })
        compare(emailEditor.echoMode, TextInput.Normal)
        compare(passwordEditor.echoMode, TextInput.Normal)

        view.setFieldDraftValue(accountSection.fields[0], "viewer@example.com")
        view.setFieldDraftValue(accountSection.fields[1], "plain-password")
        compare(view.fieldEditorValue(accountSection.fields[0]),
                "viewer@example.com")
        compare(view.fieldEditorValue(accountSection.fields[1]),
                "plain-password")
        verify(view.liveAccountCanSubmit(accountSection))

        view.submitLiveAccount(accountSection)
        compare(apiClient.exactUpdateCalls, 1)
        compare(apiClient.lastExtensionId, extensionId)
        compare(apiClient.lastInstanceId, instanceId)
        compare(apiClient.lastUpdateValues.plutoUsername, "viewer@example.com")
        compare(apiClient.lastUpdateValues.plutoPassword, "plain-password")
        compare(view.activeSettingsState, "saving")
        compare(connectButton.text, "Saving...")

        apiClient.extensionControlSettingsUpdated(
                    extensionId,
                    instanceId,
                    ["plutoPassword", "plutoUsername"])
        tryCompare(view, "activeSettingsState", "saved")
        compare(connectButton.text, "Connected")
        verify(view.activeSettingsMessage.indexOf("Connecting the provider") >= 0)
        compare(view.fieldEditorValue(accountSection.fields[1]),
                "plain-password")
    }

    function test_live_account_save_failure_is_visible_and_retryable() {
        var extensionId = "fixture.live.provider"
        var instanceId = "80000000-0000-4000-8000-000000000008"
        var field = {
            "id": "plutoPassword",
            "label": "Pluto TV password",
            "fieldType": "password",
            "value": null,
            "required": true,
            "readonly": false,
            "secret": true
        }
        var section = {
            "id": "liveAccount",
            "fields": [field]
        }
        apiClient.authToken = "owner-access"
        apiClient.extensionControlSurface = {
            "extensionId": extensionId,
            "instanceId": instanceId,
            "name": "Fixture Live Provider",
            "version": "1.0.0",
            "kind": "module",
            "trustLevel": "community",
            "enabled": true,
            "status": {
                "health": "needs_setup",
                "summary": "Needs account",
                "details": []
            },
            "sections": [section],
            "actions": []
        }

        var view = createTemporaryObject(extensionControlViewComponent, host, {
            "width": 900,
            "height": 700,
            "extensionId": extensionId,
            "instanceId": instanceId
        })
        verify(view)
        view.setFieldDraftValue(field, "plain-password")
        view.submitLiveAccount(section)
        compare(view.activeSettingsState, "saving")

        apiClient.requestFailed(
                    "/api/v1/extensions/" + extensionId
                    + "/control-surface?instanceId=" + instanceId,
                    "Pluto rejected those account details.")
        tryCompare(view, "activeSettingsState", "error")
        compare(view.activeSettingsMessage,
                "Pluto rejected those account details.")
        var connectButton = findChild(
                    view, "extensionControlAccountSaveButton")
        tryVerify(function() { return connectButton !== null })
        compare(connectButton.text, "Try again")
        compare(view.fieldEditorValue(field), "plain-password")
    }
}
