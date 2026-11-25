import QtQuick 6.5
import QtQuick.Controls 6.5
import QtQuick.Layouts 6.5

import "../components"
import Elixir 1.0

Item {
    id: root
    objectName: "liveView"
    required property var liveModel
    property var itemsModel: liveModel
    property var client: null
    property StackView stackView: null
    property string serverBaseUrl: ""
    property var playerController: null
    property var activeFilters: ({})
    property string lastSelectedProviderId: ""
    property var catalogSelectionByProvider: ({})
    property bool initialized: false
    property int startupRefreshAttempts: 0
    property int startupRefreshMaxAttempts: 24
    property int startupRefreshIntervalMs: 5000
    signal itemRequested(string providerId, string itemKey)

    readonly property int pageMargin: width < 700 ? Theme.space16 : Theme.space32
    readonly property var selectedCatalog: {
        var catalogs = liveModel.catalogs || []
        for (var i = 0; i < catalogs.length; ++i) {
            if (String(catalogs[i].providerId) === String(liveModel.selectedProviderId)
                    && String(catalogs[i].catalogId) === String(liveModel.selectedCatalogId)) {
                return catalogs[i]
            }
        }
        return null
    }
    readonly property var providerNavigationItems: buildProviderNavigationItems()
    readonly property var activeCatalogs: catalogsForProvider(
                                                    String(liveModel.selectedProviderId || ""))
    readonly property int readyProviderCount: {
        var providers = liveModel.providers || []
        var count = 0
        for (var i = 0; i < providers.length; ++i) {
            if (providers[i].readiness === "ready" || providers[i].readiness === "degraded") ++count
        }
        return count
    }
    readonly property var accountProblem: accountProblemForCurrentView()
    readonly property var accountProvider: providerForId(
                                               accountProblem
                                               ? accountProblem.providerId : "")
    readonly property var pageAccountProblem: String(
                                                  liveModel.lastError
                                                  ? liveModel.lastError.code : "")
                                              === "LIVE_ACCOUNT_REQUIRED"
                                              ? liveModel.lastError : null
    readonly property var pageAccountProvider: providerForId(
                                                   pageAccountProblem
                                                   ? pageAccountProblem.providerId : "")
    readonly property int gridColumns: Math.max(1, Math.floor((contentWidth + Theme.space16) / 292))
    readonly property real contentWidth: Math.max(0, width - pageMargin * 2)
    readonly property bool canManageLiveEgress: client
                                                    && client.homeRole === "owner"
                                                    && client.capabilities
                                                    && client.capabilities.indexOf("live_manage") >= 0
                                                    && client.capabilities.indexOf("settings_manage") >= 0
    readonly property var liveEgressStatus: client ? client.liveEgressStatus || ({}) : ({})

    Rectangle {
        anchors.fill: parent
        color: Theme.appBg
        z: -1
    }

    function absoluteArtwork(artwork) {
        if (!artwork || !artwork.url || serverBaseUrl === "") return ""
        var base = String(serverBaseUrl)
        while (base.endsWith("/")) base = base.slice(0, -1)
        return base + String(artwork.url)
    }

    function formatEventTime(value, status) {
        if (!value) return status === "live" ? "Live now" : ""
        var date = new Date(value)
        if (isNaN(date.getTime())) return ""
        if (status === "live") return "Live now - " + Qt.formatTime(date, "h:mm AP")
        return Qt.formatDateTime(date, "ddd, MMM d - h:mm AP")
    }

    function providerName(providerId) {
        var provider = providerForId(providerId)
        return provider ? String(provider.name || "Live provider") : "Live provider"
    }

    function providerForId(providerId) {
        var providers = liveModel.providers || []
        for (var i = 0; i < providers.length; ++i) {
            if (String(providers[i].providerId) === String(providerId))
                return providers[i]
        }
        return null
    }

    function catalogsForProvider(providerId) {
        var result = []
        var catalogs = liveModel.catalogs || []
        var target = String(providerId || "")
        if (target === "") return result
        for (var i = 0; i < catalogs.length; ++i) {
            if (String(catalogs[i].providerId) === target) result.push(catalogs[i])
        }
        return result
    }

    function buildProviderNavigationItems() {
        var providers = liveModel.providers || []
        var catalogs = liveModel.catalogs || []
        var catalogCounts = ({})
        var knownProviders = ({})
        var result = []

        for (var i = 0; i < catalogs.length; ++i) {
            var catalogProviderId = String(catalogs[i].providerId || "")
            if (catalogProviderId === "") continue
            catalogCounts[catalogProviderId] =
                    Number(catalogCounts[catalogProviderId] || 0) + 1
        }
        for (var j = 0; j < providers.length; ++j) {
            var providerId = String(providers[j].providerId || "")
            if (providerId === "") continue
            knownProviders[providerId] = true
            result.push({
                "providerId": providerId,
                "name": String(providers[j].name || "Live provider"),
                "readiness": String(providers[j].readiness || "unknown"),
                "disabledReason": String(providers[j].disabledReason || ""),
                "catalogCount": Number(catalogCounts[providerId] || 0)
            })
        }
        for (var k = 0; k < catalogs.length; ++k) {
            var fallbackProviderId = String(catalogs[k].providerId || "")
            if (fallbackProviderId === "" || knownProviders[fallbackProviderId]) continue
            knownProviders[fallbackProviderId] = true
            result.push({
                "providerId": fallbackProviderId,
                "name": providerName(fallbackProviderId),
                "readiness": "ready",
                "disabledReason": "",
                "catalogCount": Number(catalogCounts[fallbackProviderId] || 0)
            })
        }
        return result
    }

    function catalogFor(providerId, catalogId) {
        var catalogs = catalogsForProvider(providerId)
        var target = String(catalogId || "")
        for (var i = 0; i < catalogs.length; ++i) {
            if (String(catalogs[i].catalogId) === target) return catalogs[i]
        }
        return null
    }

    function rememberCatalog(providerId, catalogId) {
        var provider = String(providerId || "")
        var catalog = String(catalogId || "")
        if (provider === "" || catalog === "") return
        var remembered = ({})
        var current = catalogSelectionByProvider || ({})
        for (var key in current) remembered[key] = current[key]
        remembered[provider] = catalog
        catalogSelectionByProvider = remembered
        lastSelectedProviderId = provider
    }

    function preferredCatalog(providerId) {
        var provider = String(providerId || "")
        var catalogs = catalogsForProvider(provider)
        if (catalogs.length === 0) return null

        var rememberedId = String((catalogSelectionByProvider || ({}))[provider] || "")
        var remembered = catalogFor(provider, rememberedId)
        if (remembered) return remembered

        if (String(liveModel.selectedProviderId || "") === provider) {
            var selected = catalogFor(provider, liveModel.selectedCatalogId)
            if (selected) return selected
        }
        return catalogs[0]
    }

    function accountProblemForCurrentView() {
        var current = liveModel.lastError || ({})
        if (String(current.code || "") === "LIVE_ACCOUNT_REQUIRED") return current
        var failures = liveModel.errors || []
        for (var i = 0; i < failures.length; ++i) {
            if (String(failures[i].code || "") === "LIVE_ACCOUNT_REQUIRED") return failures[i]
        }
        if (readyProviderCount === 0) {
            var providers = liveModel.providers || []
            for (var j = 0; j < providers.length; ++j) {
                if (String(providers[j].accountState || "") === "needs_account") {
                    return ({ "code": "LIVE_ACCOUNT_REQUIRED",
                              "providerId": providers[j].providerId })
                }
            }
        }
        return null
    }

    function accountActionLabel(provider) {
        var target = provider || accountProvider
        return target
                && String(target.accountState || "") === "needs_account"
                ? "Connect account" : "Reconnect account"
    }

    function openProviderAccount(provider) {
        var target = provider || accountProvider
        if (!stackView || !target) return
        stackView.push(Qt.resolvedUrl("ExtensionControlView.qml"), {
            stackView: stackView,
            extensionId: String(target.extensionId || ""),
            instanceId: String(target.instanceId || "")
        })
    }

    function egressModeStrength(mode) {
        if (mode === "require_protected") return 2
        if (mode === "prefer_protected") return 1
        return 0
    }

    function selectedEgressMode() {
        var selected = liveEgressStatus.defaultPolicy || ({ mode: "off" })
        var selectedRank = 0
        var assignments = liveEgressStatus.assignments || []
        for (var i = 0; i < assignments.length; ++i) {
            var assignment = assignments[i]
            var rank = -1
            if (String(assignment.scopeType || "") === "server_default") {
                rank = 1
            } else if (String(assignment.scopeType || "") === "profile"
                       && String(assignment.scopeKey || "")
                              === String(client ? client.activeProfileId || "" : "")) {
                rank = 2
            }
            if (rank < 0) continue
            var strength = egressModeStrength(String(assignment.mode || "off"))
            var selectedStrength = egressModeStrength(String(selected.mode || "off"))
            if (strength > selectedStrength || (strength === selectedStrength && rank >= selectedRank)) {
                selected = assignment
                selectedRank = rank
            }
        }
        return String(selected.mode || "off")
    }

    function egressButtonText() {
        if (client && client.liveEgressLoading && liveEgressStatus.enabled === undefined)
            return "VPN: Loading"
        if (liveEgressStatus.enabled === false) return "VPN: Unavailable"
        var mode = selectedEgressMode()
        if (mode === "require_protected") return "VPN: Required"
        if (mode === "prefer_protected") return "VPN: Preferred"
        return "VPN: Off"
    }

    function noticeText() {
        if (liveModel.lastError && liveModel.lastError.message)
            return String(liveModel.lastError.message)
        var failures = liveModel.errors || []
        if (failures.length > 0) {
            var labels = []
            for (var i = 0; i < failures.length; ++i) {
                labels.push(providerName(failures[i].providerId) + ": " +
                            String(failures[i].message || "Unavailable"))
            }
            return labels.join(" / ")
        }
        if (liveModel.partial) return "Some Live providers could not be reached."
        return "Showing recently cached Live results."
    }

    function ensureSelection() {
        var catalogs = liveModel.catalogs || []
        if (liveModel.catalogIndexLoading || catalogs.length === 0) return

        var selected = catalogFor(liveModel.selectedProviderId,
                                  liveModel.selectedCatalogId)
        if (selected) {
            rememberCatalog(selected.providerId, selected.catalogId)
            return
        }

        var providerId = String(liveModel.selectedProviderId || "")
        if (catalogsForProvider(providerId).length === 0) {
            providerId = lastSelectedProviderId
        }
        if (catalogsForProvider(providerId).length === 0) {
            var providers = providerNavigationItems || []
            providerId = ""
            for (var i = 0; i < providers.length; ++i) {
                if (Number(providers[i].catalogCount || 0) > 0) {
                    providerId = String(providers[i].providerId)
                    break
                }
            }
        }

        var catalog = preferredCatalog(providerId)
        if (catalog) selectCatalog(catalog)
    }

    function selectCatalog(catalog) {
        if (!catalog) return
        var providerId = String(catalog.providerId || "")
        var catalogId = String(catalog.catalogId || "")
        if (providerId === "" || catalogId === "") return
        rememberCatalog(providerId, catalogId)
        if (String(liveModel.selectedProviderId || "") === providerId
                && String(liveModel.selectedCatalogId || "") === catalogId) return
        activeFilters = ({})
        liveModel.selectCatalog(providerId, catalogId, activeFilters)
    }

    function selectProvider(providerId) {
        var catalog = preferredCatalog(providerId)
        if (catalog) selectCatalog(catalog)
    }

    function openItem(providerId, itemKey) {
        root.itemRequested(providerId, itemKey)
        if (stackView) {
            stackView.push(Qt.resolvedUrl("LiveDetailsView.qml"), {
                stackView: stackView,
                liveModel: liveModel,
                client: client,
                playerController: playerController,
                serverBaseUrl: serverBaseUrl,
                providerId: providerId,
                itemKey: itemKey
            })
        }
    }

    function shouldRetryStartup() {
        if (!initialized || !visible || liveModel.catalogIndexLoading
                || startupRefreshAttempts >= startupRefreshMaxAttempts
                || (liveModel.catalogs || []).length > 0) {
            return false
        }
        var providers = liveModel.providers || []
        if (providers.length === 0 || readyProviderCount === 0) {
            return true
        }
        if (liveModel.lastError && liveModel.lastError.retryable) {
            return true
        }
        var failures = liveModel.errors || []
        for (var i = 0; i < failures.length; ++i) {
            if (failures[i] && failures[i].retryable) {
                return true
            }
        }
        return false
    }

    Component.onCompleted: {
        initialized = true
        if (canManageLiveEgress) client.fetchLiveEgressStatus()
        if ((liveModel.providers || []).length === 0 && !liveModel.catalogIndexLoading) {
            liveModel.refreshIndex()
        } else {
            ensureSelection()
        }
    }

    Connections {
        target: root.liveModel
        function onCatalogsChanged() {
            if ((root.liveModel.catalogs || []).length > 0) {
                root.startupRefreshAttempts = 0
            }
            root.ensureSelection()
        }
        function onLoadingChanged() {
            root.ensureSelection()
        }
    }

    Timer {
        id: startupRefreshTimer
        objectName: "liveStartupRefreshTimer"
        interval: root.startupRefreshIntervalMs
        repeat: true
        running: root.shouldRetryStartup()
        onTriggered: {
            if (!root.shouldRetryStartup()) {
                return
            }
            root.startupRefreshAttempts += 1
            root.liveModel.refreshIndex()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: root.pageMargin
        anchors.rightMargin: root.pageMargin
        anchors.topMargin: Theme.space24
        anchors.bottomMargin: Theme.space16
        spacing: Theme.space16

        RowLayout {
            Layout.fillWidth: true
            spacing: root.width < 700 ? Theme.space8 : Theme.space16

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.space4
                Label {
                    text: "Live"
                    color: Theme.textPrimary
                    font.family: Theme.fontDisplay
                    font.pixelSize: 30
                    font.weight: Font.Bold
                }
                Label {
                    text: (root.liveModel.catalogs || []).length + " catalog" +
                          ((root.liveModel.catalogs || []).length === 1 ? "" : "s") + " / " +
                          (root.liveModel.providers || []).length + " provider" +
                          ((root.liveModel.providers || []).length === 1 ? "" : "s")
                    color: Theme.textSecondary
                    font.family: Theme.fontBody
                    font.pixelSize: 13
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            ActionButton {
                id: liveEgressPolicyButton
                objectName: "liveEgressPolicyButton"
                text: root.width < 520 ? "VPN" : root.egressButtonText()
                iconSource: "qrc:/icons/settings.svg"
                compact: true
                visible: root.canManageLiveEgress
                enabled: Boolean(root.client) && !root.client.liveEgressLoading
                Accessible.name: root.egressButtonText() + ". Configure Live VPN routing"
                onClicked: {
                    if (root.liveEgressStatus.enabled === undefined)
                        root.client.fetchLiveEgressStatus()
                    liveEgressPolicyPopup.open()
                }

                ToolTip.visible: hovered
                ToolTip.text: "Configure Live VPN routing"
            }

            ActionButton {
                objectName: "liveRefreshButton"
                text: "Refresh"
                iconSource: "qrc:/icons/activity.svg"
                compact: true
                enabled: !root.liveModel.catalogIndexLoading && !root.liveModel.pageLoading
                Accessible.name: "Refresh Live streams"
                onClicked: root.liveModel.refreshIndex()
            }
        }

        Rectangle {
            objectName: "liveNoticeBanner"
            Layout.fillWidth: true
            Layout.preferredHeight: noticeRow.implicitHeight + Theme.space16
            radius: Theme.radius6
            color: root.liveModel.lastError && root.liveModel.lastError.message
                   ? Theme.accentDangerSoft : (root.liveModel.stale ? Theme.accentInfoSoft : Theme.panelSoft)
            border.color: root.liveModel.lastError && root.liveModel.lastError.message
                          ? Theme.accentDanger : (root.liveModel.stale ? Theme.accentInfo : Theme.borderSubtle)
            visible: ((root.liveModel.lastError && root.liveModel.lastError.message)
                      && eventGrid.count > 0)
                     || (root.liveModel.stale && eventGrid.count > 0)
                     || root.liveModel.partial
                     || ((root.liveModel.errors || []).length > 0
                         && !(root.liveModel.lastError && root.liveModel.lastError.message))

            RowLayout {
                id: noticeRow
                anchors.fill: parent
                anchors.margins: Theme.space8
                spacing: Theme.space10
                Label {
                    objectName: "liveNoticeText"
                    Layout.fillWidth: true
                    text: root.noticeText()
                    textFormat: Text.PlainText
                    color: Theme.textPrimary
                    wrapMode: Text.Wrap
                    font.pixelSize: 12
                }
                ActionButton {
                    text: root.accountActionLabel()
                    compact: true
                    variant: "primary"
                    visible: Boolean(root.accountProblem && root.accountProvider)
                    onClicked: root.openProviderAccount()
                }
                ActionButton {
                    text: "Retry"
                    compact: true
                    visible: Boolean(root.liveModel.lastError && root.liveModel.lastError.retryable)
                    onClicked: root.liveModel.selectedCatalogId ? root.liveModel.refreshPage()
                                                               : root.liveModel.refreshIndex()
                }
            }
        }

        Item {
            objectName: "liveIndexLoading"
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.liveModel.catalogIndexLoading && (root.liveModel.catalogs || []).length === 0
            BusyIndicator {
                anchors.centerIn: parent
                running: parent.visible
                Accessible.name: "Loading Live catalogs"
            }
        }

        EmptyState {
            objectName: "liveEmptyProviders"
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            title: "No Live providers"
            message: "No enabled Live-compatible extensions were found."
            actionText: "Refresh"
            visible: root.initialized && !root.liveModel.catalogIndexLoading
                     && (root.liveModel.providers || []).length === 0
            onActionRequested: root.liveModel.refreshIndex()
        }

        EmptyState {
            objectName: "liveProvidersUnavailable"
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            title: root.accountProblem ? "Live provider needs an account"
                                       : "Live providers unavailable"
            message: root.accountProblem
                     ? "Connect the provider account to load its Live catalogs."
                     : "Your installed Live providers are not ready."
            actionText: root.accountProblem ? root.accountActionLabel() : "Retry"
            visible: !root.liveModel.catalogIndexLoading
                     && (root.liveModel.providers || []).length > 0
                     && root.readyProviderCount === 0
            onActionRequested: root.accountProblem ? root.openProviderAccount()
                                                   : root.liveModel.refreshIndex()
        }

        EmptyState {
            objectName: "liveEmptyCatalogs"
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            title: "No Live catalogs"
            message: "The active providers did not publish any catalogs."
            actionText: "Refresh"
            visible: !root.liveModel.catalogIndexLoading && root.readyProviderCount > 0
                     && (root.liveModel.catalogs || []).length === 0
            onActionRequested: root.liveModel.refreshIndex()
        }

        ListView {
            id: providerTabs
            objectName: "liveProviderTabs"
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? 42 : 0
            orientation: ListView.Horizontal
            spacing: Theme.space8
            clip: true
            model: root.providerNavigationItems
            visible: count > 1
            keyNavigationEnabled: true
            keyNavigationWraps: true

            delegate: Button {
                id: providerTab
                objectName: "liveProviderTab"
                required property var modelData
                height: 38
                implicitWidth: Math.max(128, providerLabel.implicitWidth + 32)
                text: String(modelData.name || "Live provider")
                enabled: Number(modelData.catalogCount || 0) > 0
                checked: String(modelData.providerId) ===
                         String(root.liveModel.selectedProviderId)
                checkable: true
                focusPolicy: Qt.StrongFocus
                Accessible.name: text + " Live provider"
                Accessible.description: enabled
                        ? Number(modelData.catalogCount) + " available catalog" +
                          (Number(modelData.catalogCount) === 1 ? "" : "s")
                        : String(modelData.disabledReason || "No Live catalogs are currently available.")
                onClicked: root.selectProvider(modelData.providerId)

                background: Rectangle {
                    radius: Theme.radius6
                    color: providerTab.checked ? Theme.surfaceRaised
                                               : (providerTab.hovered
                                                  ? Theme.surfaceHover : Theme.surface)
                    border.width: providerTab.checked || providerTab.activeFocus ? 1 : 0
                    border.color: providerTab.checked ? Theme.accent : Theme.textPrimary
                }

                contentItem: Label {
                    id: providerLabel
                    text: providerTab.text
                    textFormat: Text.PlainText
                    color: !providerTab.enabled ? Theme.textDisabled
                                                : (providerTab.checked
                                                   ? Theme.accentText : Theme.textPrimary)
                    font.pixelSize: 13
                    font.weight: providerTab.checked ? Font.DemiBold : Font.Normal
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }

                ToolTip.visible: hovered
                ToolTip.text: Accessible.description
            }
        }

        ListView {
            id: catalogTabs
            objectName: "liveCatalogTabs"
            Layout.fillWidth: true
            Layout.preferredHeight: 42
            orientation: ListView.Horizontal
            spacing: Theme.space8
            clip: true
            model: root.activeCatalogs
            visible: count > 0
            keyNavigationEnabled: true
            keyNavigationWraps: true

            delegate: Button {
                id: catalogTab
                objectName: "liveCatalogTab"
                required property var modelData
                height: 36
                implicitWidth: Math.max(112, tabLabel.implicitWidth + 28)
                text: String(modelData.name || "Catalog")
                checked: String(modelData.providerId) === String(root.liveModel.selectedProviderId)
                         && String(modelData.catalogId) === String(root.liveModel.selectedCatalogId)
                checkable: true
                focusPolicy: Qt.StrongFocus
                Accessible.name: text + " Live catalog"
                onClicked: root.selectCatalog(modelData)
                background: Rectangle {
                    radius: Theme.radius6
                    color: catalogTab.checked ? Theme.accent : (catalogTab.hovered ? Theme.surfaceHover : Theme.surface)
                    border.color: catalogTab.activeFocus ? Theme.textPrimary : Theme.borderSubtle
                }
                contentItem: Label {
                    id: tabLabel
                    text: catalogTab.text
                    textFormat: Text.PlainText
                    color: catalogTab.checked ? Theme.textOnAccent : Theme.textPrimary
                    font.pixelSize: 12
                    font.weight: catalogTab.checked ? Font.DemiBold : Font.Normal
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
            }
        }

        LiveFilterBar {
            Layout.fillWidth: true
            definitions: root.selectedCatalog ? root.selectedCatalog.filters || [] : []
            values: root.activeFilters
            onFiltersEdited: function(values) {
                root.activeFilters = values
                if (root.selectedCatalog) {
                    root.liveModel.selectCatalog(
                        String(root.selectedCatalog.providerId),
                        String(root.selectedCatalog.catalogId),
                        values)
                }
            }
        }

        Item {
            id: livePageContent
            objectName: "livePageContent"
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: 180
            visible: Boolean(root.liveModel.selectedCatalogId)

            Item {
                objectName: "livePageLoading"
                anchors.fill: parent
                visible: root.liveModel.pageLoading && eventGrid.count === 0
                BusyIndicator {
                    anchors.centerIn: parent
                    running: parent.visible
                    Accessible.name: "Loading Live events"
                }
            }

            EmptyState {
                objectName: "livePageError"
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: implicitHeight
                title: root.pageAccountProblem ? "Live provider needs an account"
                                               : "Live provider unavailable"
                message: String(root.liveModel.lastError.message || "The selected catalog could not be loaded.")
                actionText: root.pageAccountProblem
                            ? root.accountActionLabel(root.pageAccountProvider) : "Retry"
                visible: !root.liveModel.pageLoading && eventGrid.count === 0
                         && Boolean(root.liveModel.lastError.message)
                onActionRequested: root.pageAccountProblem
                                   ? root.openProviderAccount(root.pageAccountProvider)
                                   : root.liveModel.refreshPage()
            }

            EmptyState {
                objectName: "liveEmptyPage"
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: implicitHeight
                title: "Nothing live here"
                message: "No events match the current catalog and filters."
                actionText: "Refresh"
                visible: !root.liveModel.pageLoading && eventGrid.count === 0
                         && !root.liveModel.lastError.message
                onActionRequested: root.liveModel.refreshPage()
            }

            GridView {
                id: eventGrid
                objectName: "liveEventGrid"
                anchors.fill: parent
                visible: count > 0
                clip: true
                model: root.itemsModel
                cellWidth: width / root.gridColumns
                cellHeight: 248
                keyNavigationEnabled: true
                keyNavigationWraps: true
                boundsBehavior: Flickable.StopAtBounds

                delegate: LiveEventCard {
                    required property var model
                    width: Math.max(0, eventGrid.cellWidth - Theme.space16)
                    height: 232
                    itemData: ({
                        "providerId": model.providerId,
                        "itemKey": model.itemKey,
                        "itemType": model.itemType,
                        "title": model.title,
                        "subtitle": model.subtitle,
                        "description": model.description,
                        "status": model.status,
                        "poster": model.poster,
                        "background": model.background,
                        "logo": model.logo,
                        "categories": model.categories,
                        "badges": model.badges,
                        "facts": model.facts
                    })
                    artworkSource: root.absoluteArtwork(model.background || model.poster)
                    timeText: root.formatEventTime(model.startsAtLocal, model.status)
                    sourceText: root.providerName(model.providerId)
                    onActivated: function(provider, key) { root.openItem(provider, key) }
                }

                footer: Item {
                    width: eventGrid.width
                    height: root.liveModel.hasMore ? 58 : Theme.space16
                    ActionButton {
                        objectName: "liveLoadMore"
                        anchors.centerIn: parent
                        text: root.liveModel.loadingMore ? "Loading" : "Load more"
                        enabled: !root.liveModel.loadingMore
                        visible: root.liveModel.hasMore
                        onClicked: root.liveModel.loadMoreItems()
                    }
                }
            }
        }
    }

    Popup {
        id: liveEgressPolicyPopup
        objectName: "liveEgressPolicyPopup"
        parent: root
        width: Math.min(620, root.width - root.pageMargin * 2)
        height: Math.min(liveEgressSettings.implicitHeight + Theme.space24,
                         root.height - Theme.space32)
        x: Math.max(root.pageMargin, root.width - root.pageMargin - width)
        y: Math.min(root.height - height - Theme.space16, Theme.space24 + Theme.space56)
        padding: Theme.space12
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            color: Theme.surfaceRaised
            border.color: Theme.borderSubtle
            radius: Theme.radius6
        }

        contentItem: Flickable {
            contentWidth: width
            contentHeight: liveEgressSettings.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}

            LiveNetworkSettingsView {
                id: liveEgressSettings
                objectName: "liveToolbarNetworkSettings"
                width: parent.width
                height: implicitHeight
                client: root.client
                scopeType: "profile"
            }
        }
    }
}
