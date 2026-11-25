import QtQuick 6.5
import QtQuick.Controls 6.5
import QtQuick.Layouts 6.5
import "../components"
import Elixir 1.0

Pane {
    id: root
    objectName: "marketplaceInstallationPane"
    property var client: apiClient
    property bool canManage: false
    property var selectedListing: ({})
    property string lastOperation: ""
    property string lastReview: ""
    property string cancellationOperation: ""
    property int targetRefreshes: 0
    readonly property int maximumTargetRefreshes: 30
    property var targetPageCursor: ({})
    // User intent is an instance ID, never a transient ComboBox row number.
    property var selectedTargetInstance: null
    readonly property var operation: client.marketplaceInstallation || ({})
    readonly property var targets: client.marketplaceInstallTargets || ({})
    readonly property bool busy: client.marketplaceInstallationLoading === true
    readonly property string notice: client.marketplaceInstallationNotice || ""
    readonly property var actions: operation.available_actions || []
    // Receipt acknowledgement accepts the decision; source archiving/staging
    // can finish later. Keep observing that SAME operation across this gap.
    readonly property bool approvalAcknowledged: !!operation.latest_action
        && operation.latest_action.kind === "approve" && operation.latest_action.status === "acknowledged"
    readonly property bool hasOperation: !!operation.operation_id
    readonly property bool terminal: ["activated", "cancelled", "stopped"].indexOf(operation.phase) >= 0
    readonly property bool hasChoice: !!selectedListing.extension_id && (!hasOperation || terminal)
    readonly property bool matchingTargets: hasChoice && targets.extension_id === selectedListing.extension_id
    // This enables a request, not an installation or a permission grant.
    readonly property bool reviewAvailable: matchingTargets && targets.review_available === true
        && targets.installation_ready === false
    readonly property var scope: operation.review && operation.review.scope ? operation.review.scope : ({})
    readonly property var keyReview: reviewedKeys()
    readonly property var secretKeys: keyReview.keys
    readonly property bool canUseSecrets: client.capabilities && client.capabilities.indexOf("secrets_manage") >= 0
    readonly property var choices: targetChoices()
    readonly property int chosenTargetIndex: {
        for (var i = 0; i < choices.length; ++i)
            if (choices[i].instance_id === selectedTargetInstance) return i
        return -1
    }
    readonly property bool waitingForTargetReadiness: visible && canManage && hasChoice && matchingTargets
        && !busy && notice === "" && !reviewAvailable && targets.installation_ready === false
        && targetRefreshes < maximumTargetRefreshes
    // "Try again": the listing to request again once the failed attempt is
    // cleared. Starting still needs a fresh target check and the Install gates.
    property var retryListing: null
    property bool retryChecking: false
    onRetryListingChanged: if (!retryListing) retryChecking = false
    readonly property bool authorizationLost: !!operation.preparation && operation.preparation.authorization_lost === true
    // The package never arrived or failed its source check, and nothing was
    // configured or activated: cancelling it discards nothing.
    readonly property bool downloadFailed: operation.phase === "recovery_required" && !authorizationLost
        && !!operation.preparation && operation.preparation.phase === "failed"
        && !operation.configured_instance && !operation.activation_request_id && actions.indexOf("cancel") >= 0
    readonly property bool stoppedEarly: operation.phase === "stopped"
        && !operation.configured_instance && !operation.activation_request_id
    readonly property bool canTryAgain: canManage && !busy && hasOperation && !hasChoice && retryListing === null
        && (downloadFailed || stoppedEarly) && !!originalListing().extension_id
    readonly property bool approved: !!operation.latest_action && operation.latest_action.kind === "approve"
        && operation.latest_action.status === "acknowledged"
    // 1 Download and check, 2 Approve access, 3 Set up, 4 Activate, 5 done.
    readonly property int step: {
        if (hasChoice || !hasOperation) return 0
        var phase = operation.phase
        if (phase === "activated") return 5
        if (phase === "cancelled" || phase === "cancelling") return 0
        if (phase === "awaiting_commit" || phase === "activating") return 4
        if (phase === "awaiting_setup" || phase === "installing") return 3
        if (phase === "awaiting_approval") return 2
        if (approved && (phase === "preparing" || phase === "staging")) return 3
        return 1
    }
    visible: canManage && (hasChoice || hasOperation || busy || notice !== "")
    padding: 12
    implicitHeight: content.implicitHeight + topPadding + bottomPadding
    background: Rectangle { radius: 8; color: Theme.backgroundCardRaised; border.color: Theme.border }

    function reviewedKeys() {
        var raw = scope.secret_keys
        if (!raw || typeof raw !== "object" || typeof raw.length !== "number" || raw.length > 64) return {valid:false, keys:[]}
        var keys = []
        for (var i = 0; i < raw.length; ++i) {
            if (typeof raw[i] !== "string" || !/^[A-Za-z0-9_.-]{1,64}$/.test(raw[i]) || keys.indexOf(raw[i]) >= 0)
                return {valid:false, keys:[]}
            keys.push(raw[i])
        }
        return {valid:true, keys:keys}
    }
    function targetChoices() {
        var rows = [{name:"A new instance", instance_id:""}]
        if (!matchingTargets) return rows
        var instances = targets.instances || []
        for (var i = 0; i < instances.length; ++i) {
            var row = instances[i]
            if (!row.pending && row.controls)
                rows.push({name:row.name + " · " + row.instance_id.slice(0,8), instance_id:row.instance_id})
        }
        return rows
    }
    // The search listing a failed attempt was for, as the Install button
    // would request it. Developer references need their own consent again.
    function originalListing() {
        var request = operation.initial_request || ({})
        if (request.direct_reference || !request.extension_id || !operation.release_id) return ({})
        if (selectedListing.extension_id === request.extension_id && selectedListing.release_id === operation.release_id
            && !selectedListing.direct_reference)
            return selectedListing
        var target = request.target || ({})
        var id = String(request.extension_id)
        return {extension_id:request.extension_id, release_id:operation.release_id,
            name:target.name || id.slice(id.lastIndexOf("/") + 1)}
    }
    function tryAgain() {
        if (!canTryAgain) return
        retryListing = originalListing()
        // Nothing was configured or activated; there is nothing to confirm.
        if (downloadFailed) client.cancelMarketplaceInstallation()
        else Qt.callLater(continueRetry)
    }
    function continueRetry() {
        if (!retryListing || retryChecking || busy || (hasOperation && !terminal)) return
        var card = retryListing
        inspect(card)
        retryListing = card
        retryChecking = true
    }
    // Starts only from a FRESH target check for the same listing, through the
    // same gates as pressing Install.
    function autoStartRetry() {
        if (!retryListing || !retryChecking || busy || !reviewAvailable
            || selectedListing.extension_id !== retryListing.extension_id) return
        retryListing = null; retryChecking = false
        start()
    }
    function inspect(card) {
        if (!canManage || busy || (hasOperation && !terminal)) return
        retryListing = null
        targetRefreshes = 0; targetPageCursor = ({}); selectedTargetInstance = ""
        selectedListing = {extension_id:card.extension_id, release_id:card.release_id, name:card.name}
        targetChoice.currentIndex = 0
        instanceName.text = card.name
        client.fetchMarketplaceInstallTargets(card.extension_id)
    }
    function inspectDirect(preview) {
        if (!canManage || busy || (hasOperation && !terminal) || !preview.reference_id || preview.signatures_verified !== true) return
        targetRefreshes = 0; targetPageCursor = ({}); selectedTargetInstance = ""
        selectedListing = {extension_id:preview.extension_id,release_id:preview.release_id,name:preview.name,direct_reference:preview.reference_id}
        unqualifiedConsent.checked = false
        targetChoice.currentIndex = 0
        instanceName.text = preview.name
        client.fetchMarketplaceDirectInstallTargets()
    }
    function refreshChoices(cursor, automatic) {
        if (!canManage || busy || !hasChoice) return
        targetPageCursor = cursor || ({})
        if (!automatic) targetRefreshes = 0
        if (selectedListing.direct_reference) client.fetchMarketplaceDirectInstallTargets(targetPageCursor)
        else client.fetchMarketplaceInstallTargets(selectedListing.extension_id,targetPageCursor)
    }
    function syncTargetChoice() {
        // Called after model updates; read the LATEST intent rather than a
        // captured row or old response. A removed instance stays unselected.
        if (root) targetChoice.currentIndex = chosenTargetIndex
    }
    function retryTargetReadiness() {
        if (!waitingForTargetReadiness) return
        targetRefreshes++
        refreshChoices(targetPageCursor,true)
    }
    function directAccepted() {
        return !selectedListing.direct_reference || (unqualifiedConsent.checked
            && (client.marketplaceDirectReference || ({})).reference_id === selectedListing.direct_reference)
    }
    function start() {
        if (!canManage || busy || !reviewAvailable || !hasChoice || !directAccepted()
            || targetChoice.currentIndex !== chosenTargetIndex) return
        var row = choices[chosenTargetIndex]
        if (row) {
            targetRefreshes = maximumTargetRefreshes
            if (selectedListing.direct_reference) client.startMarketplaceDirectInstallation(instanceName.text,row.instance_id,true)
            else client.startMarketplaceInstallation(selectedListing.extension_id, selectedListing.release_id, instanceName.text, row.instance_id)
        }
    }
    function clearSecrets() {
        if (!credentials) return
        for (var i = 0; i < credentials.count; ++i) {
            var row = credentials.itemAt(i)
            if (row) row.valueField.clear()
        }
    }
    function submitSetup() {
        if (!canManage || busy || actions.indexOf("setup") < 0 || !keyReview.valid || (secretKeys.length && !canUseSecrets)) return
        var values = {}
        for (var i = 0; i < credentials.count; ++i) {
            var row = credentials.itemAt(i)
            if (row && row.valueField.text !== "") values[secretKeys[i]] = row.valueField.text
        }
        client.submitMarketplaceInstallationSetup(values)
        clearSecrets()
    }
    function checkStatus() {
        if (!canManage || busy) return
        if (hasOperation) client.pollMarketplaceInstallation()
        else client.fetchCurrentMarketplaceInstallation()
    }
    function confirmCancellation() {
        if (!canManage || busy || !hasOperation || actions.indexOf("cancel") < 0) return
        cancellationOperation = operation.operation_id
        cancelConfirmation.open()
    }
    function operationLabel() {
        var request = operation.initial_request || ({})
        var id = request.extension_id || "Extension request"
        var name = id.slice(id.lastIndexOf("/") + 1)
        var target = request.target || ({})
        return "Installing " + (target.kind === "new" && target.name ? target.name
            : name + (target.instance_id ? " · instance " + target.instance_id.slice(0,8) : ""))
    }
    // Containers a stack declares: official images pinned to an exact
    // fingerprint, run by Elixir under its own sandbox (listed for approval).
    function stackText() {
        var review = (root.operation && root.operation.review) || ({})
        var stack = review.stack || []
        if (!stack.length) return ""
        var lines = ["This extension runs these official app images, each locked to an exact fingerprint, in Elixir's sandbox:"]
        for (var i=0; i<stack.length; ++i) {
            var item = stack[i], image = String(item.image || ""), at = image.indexOf("@sha256:")
            var folders = (item.folders || []).map(function(folder) {
                var host = String(folder).split(":")[0]
                return host === "{downloads}" ? "Downloads" : host.indexOf("{media}/") === 0 ? "Media library: " + host.slice(8) : host
            })
            lines.push("• " + (item.name || item.member) + ": " + (at > 0 ? image.slice(0, at) + " (fingerprint " + image.slice(at + 8, at + 20) + "…)" : image)
                + (folders.length ? "; folders: " + folders.join(", ") : "; no folders")
                + (item.web_port ? "; web page through Elixir only" : ""))
        }
        return lines.join("\n")
    }
    function resourceText() {
        var runtime = scope.runtime
        if (!runtime) return ""
        var temporary = 0, mounts = runtime.temporary_mounts || []
        for (var i=0; i<mounts.length; ++i) temporary += mounts[i].bytes
        return "Requested limits, not measured usage: " + runtime.memory_bytes/1048576 + " MiB memory, "
            + runtime.cpu_millicores/1000 + " CPU cores, " + (runtime.state_bytes || 0)/1048576
            + " MiB saved state, " + temporary/1048576 + " MiB temporary storage."
    }
    function phaseText() {
        if (hasChoice) {
            if (retryListing) return "Trying again: checking the listing is still current…"
            return "Choose where to install it, then press Install. Nothing runs until you approve what it can do."
        }
        if (authorizationLost)
            return "Owner authorization could not be confirmed. Sign in and check the original request before starting again."
        if (approved && (operation.phase === "preparing" || operation.phase === "staging"))
            return "Approved. Getting it ready for setup…"
        switch (operation.phase) {
        case "awaiting_approval": return approvalAcknowledged
            ? "Approved. Getting it ready for setup…"
            : "Check what this extension can do, then approve to continue. Popularity is not a safety review."
        case "awaiting_setup": return secretKeys.length
            ? "Fill in any settings you want, then continue. Blank fields keep their current values."
            : "Nothing needs setting up. Continue to check the installation."
        case "installing": return "Checking the installation…"
        case "awaiting_commit": return "Ready. Activate to turn it on."
        case "activating": return "Activating…"
        case "activated": return "Installed and active. Whether it is running is shown with your other extensions."
        case "cancelled": return "This install was cancelled. Anything already active was kept."
        case "stopped": return "This install stopped before it finished. Nothing new was activated."
        case "cancelling": return "Cancelling…"
        case "recovery_required":
            if (downloadFailed)
                return "The download failed: no server sharing this extension could be reached, or the package did not match its public source. Nothing was installed."
            return "This install needs recovery. Check status, retry this step, or cancel when available."
        default: return hasOperation
            ? "Downloading the package from a server that shares it, then checking it against its public source. This can take a few minutes. It may wait for free resources; playback starts and seeks take priority."
            : "Choose a listing to install."
        }
    }
    function permissionText(name) {
        var known = {
            "network.egress": "Reach the internet",
            "runtime.manage_containers": "Run its own app containers in Elixir's sandbox",
            "drivers.configure.downloader.torrent": "Set up Elixir's torrent downloader",
            "drivers.configure.downloader.nzb": "Set up Elixir's Usenet downloader",
            "drivers.configure.indexer.registry": "Manage indexers",
            "drivers.configure.media.manager.movies": "Manage your movie library",
            "drivers.configure.media.manager.tv": "Manage your TV library"
        }
        return (known[name] || "Use " + name) + " (" + name + ")"
    }
    Component.onCompleted: {
        if (canManage && client.authToken !== "" && typeof client.fetchCurrentMarketplaceInstallation === "function")
            client.fetchCurrentMarketplaceInstallation()
    }
    Component.onDestruction: clearSecrets()
    onCanManageChanged: if (!canManage) { clearSecrets(); targetRefreshes = maximumTargetRefreshes; selectedTargetInstance = null; if (cancelConfirmation) cancelConfirmation.close() }
    onCanUseSecretsChanged: if (!canUseSecrets) clearSecrets()
    onVisibleChanged: if (!visible) clearSecrets()
    onChoicesChanged: Qt.callLater(syncTargetChoice)
    onSelectedTargetInstanceChanged: Qt.callLater(syncTargetChoice)
    onTargetsChanged: if (retryListing) Qt.callLater(autoStartRetry)
    onNoticeChanged: if (notice !== "") retryListing = null
    Connections {
        target: root.client
        ignoreUnknownSignals: true
        function onSessionStateChanged() { root.clearSecrets(); root.targetRefreshes = root.maximumTargetRefreshes; root.selectedTargetInstance = null; root.selectedListing = ({}); root.retryListing = null }
        function onMarketplaceInstallationChanged() {
            if (root.selectedListing.direct_reference && (root.client.marketplaceDirectReference || ({})).reference_id !== root.selectedListing.direct_reference) {
                root.selectedListing = ({})
                unqualifiedConsent.checked = false
            }
            var operation = root.operation.operation_id || ""
            var review = root.operation.review_id || ""
            if (operation !== root.lastOperation || review !== root.lastReview) {
                root.clearSecrets()
                automaticUpdates.checked = false
                cancelConfirmation.close()
            }
            root.lastOperation = operation; root.lastReview = review
            // The failed attempt is now cleared: check the listing again.
            if (root.retryListing && !root.retryChecking && root.hasOperation && root.terminal)
                Qt.callLater(root.continueRetry)
        }
    }
    Timer {
        objectName: "marketplaceTargetReadinessTimer"
        interval: 2000; repeat: true
        running: root.waitingForTargetReadiness
        onTriggered: root.retryTargetReadiness()
    }
    Timer {
        objectName: "marketplaceInstallationPollTimer"
        interval: 1000; repeat: true
        running: root.visible && root.canManage && !root.busy && root.hasOperation
            && (["queued","capturing_target","selecting_source","preparing","staging","installing","activating","cancelling"].indexOf(root.operation.phase) >= 0
                || (root.operation.phase === "awaiting_approval" && root.approvalAcknowledged)
                || (!!root.operation.latest_action && ["queued","running"].indexOf(root.operation.latest_action.status) >= 0))
        onTriggered: root.client.pollMarketplaceInstallation()
    }
    ColumnLayout {
        id: content
        anchors.left: parent.left; anchors.right: parent.right
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            Label { objectName: "marketplaceInstallationTitle"
                text: root.hasChoice ? "Install " + (root.selectedListing.name || "extension")
                    : root.hasOperation ? root.operationLabel() : "Install"
                textFormat: Text.PlainText; wrapMode: Text.Wrap
                color: Theme.textPrimary; font.pixelSize: 18; Layout.fillWidth: true }
            BusyIndicator { implicitWidth: 24; implicitHeight: 24; visible: running
                running: root.busy || !!root.retryListing
                    || (root.step === 1 && ["recovery_required", "stopped"].indexOf(root.operation.phase) < 0) }
        }
        // Where this install is: done steps are ticked, the current one is
        // highlighted. Display only; every step keeps its own explicit action.
        Flow {
            objectName: "marketplaceInstallationSteps"
            Layout.fillWidth: true; spacing: 14
            visible: !root.authorizationLost
            Repeater {
                model: ["Download and check", "Approve access", "Set up", "Activate"]
                Label {
                    required property int index
                    required property string modelData
                    readonly property bool done: root.step > index + 1
                    readonly property bool current: root.step === index + 1
                    text: (done ? "✓ " : (index + 1) + " ") + modelData
                    textFormat: Text.PlainText
                    font.bold: current
                    color: done ? Theme.success
                        : current ? (root.downloadFailed || root.operation.phase === "stopped" ? Theme.danger : Theme.accentText)
                        : Theme.textMuted
                }
            }
        }
        Label { objectName: "marketplaceInstallationStatus"; Layout.fillWidth: true; text: root.phaseText()
            textFormat: Text.PlainText; wrapMode: Text.Wrap; color: Theme.textSecondary }
        Label { objectName:"marketplaceInstallationNotice"; Layout.fillWidth:true; visible:text!==""; text:root.notice
            textFormat:Text.PlainText; wrapMode:Text.Wrap; color:Theme.textSecondary }
        ColumnLayout {
            visible: root.hasChoice
            Layout.fillWidth: true
            Label { text: "Install as"; textFormat: Text.PlainText; color: Theme.textSecondary }
            ComboBox { id:targetChoice; objectName:"marketplaceTargetChoice"; Layout.fillWidth:true; model:root.choices; textRole:"name"; enabled:!root.busy
                onModelChanged: Qt.callLater(root.syncTargetChoice)
                onActivated: function(index) {
                    var row = root.choices[index]
                    if (root.canManage && !root.busy && row) root.selectedTargetInstance = row.instance_id
                }
            }
            TextField { id:instanceName; objectName:"marketplaceInstanceName"; Layout.fillWidth:true; maximumLength:128
                Accessible.name:"Instance name"
                visible:targetChoice.currentIndex===0; placeholderText:"Name for this instance"; enabled:!root.busy }
            CheckBox { id:unqualifiedConsent; objectName:"marketplaceUnqualifiedConsent"; visible:!!root.selectedListing.direct_reference; Layout.fillWidth:true
                Layout.minimumWidth:0; text:"I accept this unqualified developer version."
                enabled:root.canManage && !root.busy
                contentItem: Label { text:unqualifiedConsent.text; font:unqualifiedConsent.font; color:Theme.textPrimary
                    textFormat:Text.PlainText; wrapMode:Text.WordWrap; verticalAlignment:Text.AlignVCenter
                    leftPadding:!unqualifiedConsent.mirrored && unqualifiedConsent.indicator ? unqualifiedConsent.indicator.width+unqualifiedConsent.spacing : 0
                    rightPadding:unqualifiedConsent.mirrored && unqualifiedConsent.indicator ? unqualifiedConsent.indicator.width+unqualifiedConsent.spacing : 0 }
            }
            Label { visible:!!root.selectedListing.direct_reference; Layout.fillWidth:true; textFormat:Text.PlainText; wrapMode:Text.Wrap; color:Theme.textSecondary
                text:"Paid adoption is unqualified. Signatures do not prove safe code; source and permission checks are still required." }
            Label { objectName:"marketplaceInstallationAdmission"; Layout.fillWidth:true; visible:!root.reviewAvailable
                text:root.waitingForTargetReadiness ? "Getting ready: your server is confirming this listing. This refreshes on its own; nothing is installed yet."
                    : root.matchingTargets ? "Your server isn't ready to install this yet. Check your server, then check again." : "Checking this listing with your server…"
                textFormat:Text.PlainText; wrapMode:Text.Wrap; color:Theme.textSecondary }
            Flow {
                Layout.fillWidth:true; spacing:8
                ActionButton { objectName:"marketplaceStartInstallation"; variant:"primary"
                    text:root.selectedListing.direct_reference ? "Install developer version" : "Install"
                    enabled:root.canManage && root.reviewAvailable && !root.busy && !root.retryListing && root.chosenTargetIndex >= 0 && targetChoice.currentIndex === root.chosenTargetIndex && root.directAccepted(); onClicked:root.start() }
                ActionButton { objectName:"marketplaceRefreshTargets"; text:"Check again"; visible:!root.reviewAvailable && !root.waitingForTargetReadiness
                    enabled:!root.busy; onClicked:root.refreshChoices() }
                ActionButton { objectName:"marketplaceNextTargets"; text:"More instances"; visible:root.matchingTargets && !!root.targets.next_cursor
                    enabled:!root.busy; onClicked:root.refreshChoices(root.targets.next_cursor) }
            }
        }
        ColumnLayout {
            visible:root.actions.indexOf("approve")>=0
            Layout.fillWidth:true
            Label { Layout.fillWidth:true; textFormat:Text.PlainText; wrapMode:Text.Wrap; color:Theme.textPrimary
                text:"It can:" }
            Label { objectName:"marketplaceRequestedPermissions"; Layout.fillWidth:true; textFormat:Text.PlainText; wrapMode:Text.Wrap; color:Theme.textPrimary
                text:(root.scope.permissions || []).length
                    ? root.scope.permissions.map(function(name) { return "• " + root.permissionText(name) }).join("\n")
                    : "• Nothing beyond running in its sandbox" }
            Label { Layout.fillWidth:true; textFormat:Text.PlainText; wrapMode:Text.Wrap; color:Theme.textSecondary
                text:root.secretKeys.length ? "Settings it asks for: " + root.secretKeys.join(", ") : "It asks for no settings." }
            Label { objectName:"marketplaceRequestedResources"; Layout.fillWidth:true; textFormat:Text.PlainText; wrapMode:Text.Wrap
                color:Theme.textSecondary; text:root.resourceText(); visible:text!=="" }
            Label { objectName:"marketplaceStackContainers"; Layout.fillWidth:true; textFormat:Text.PlainText; wrapMode:Text.Wrap
                color:Theme.textPrimary; text:root.stackText(); visible:text!=="" }
            CheckBox { id:automaticUpdates; objectName:"marketplaceAutomaticUpdates"; text:"Allow automatic updates when enabled on this server"
                enabled:!root.busy && !root.approvalAcknowledged; checked:false; Layout.fillWidth:true
                contentItem: Label { text:automaticUpdates.text; textFormat:Text.PlainText; wrapMode:Text.Wrap
                    leftPadding:automaticUpdates.indicator ? automaticUpdates.indicator.width+automaticUpdates.spacing : 0
                    verticalAlignment:Text.AlignVCenter; color:Theme.textPrimary } }
            ActionButton { objectName:"marketplaceApproveInstallation"; variant:"primary"; text:"Approve and continue"
                enabled:root.canManage && !root.busy && !root.approvalAcknowledged && root.keyReview.valid && (root.secretKeys.length===0 || root.canUseSecrets)
                onClicked:root.client.approveMarketplaceInstallation(automaticUpdates.checked) }
        }
        ColumnLayout {
            id:setup
            visible:root.actions.indexOf("setup")>=0
            Layout.fillWidth:true
            onVisibleChanged: if (!visible) root.clearSecrets()
            Repeater {
                id:credentials; model:root.secretKeys
                ColumnLayout {
                    required property string modelData
                    property alias valueField:password
                    Layout.fillWidth:true
                    Label { text:modelData; textFormat:Text.PlainText; color:Theme.textPrimary; Layout.fillWidth:true; wrapMode:Text.Wrap }
                    TextField { id:password; objectName:"marketplaceCredential_"+modelData; Layout.fillWidth:true
                        Accessible.name:modelData+" credential"
                        echoMode:TextInput.Password; maximumLength:65536; enabled:root.canUseSecrets && !root.busy; placeholderText:"Leave blank to keep the current value" }
                }
            }
            ActionButton { objectName:"marketplaceSubmitSetup"; variant:"primary"; text:root.secretKeys.length ? "Save and continue" : "Continue"
                enabled:root.canManage && !root.busy && root.keyReview.valid && (root.secretKeys.length===0 || root.canUseSecrets)
                onClicked:root.submitSetup() }
        }
        Flow {
            Layout.fillWidth:true; spacing:8
            ActionButton { objectName:"marketplaceActivateInstallation"; variant:"primary"; text:"Activate"; visible:root.actions.indexOf("activate")>=0; enabled:root.canManage && !root.busy; onClicked:root.client.activateMarketplaceInstallation() }
            ActionButton { objectName:"marketplaceTryAgain"; variant:"primary"; text:"Try again"; visible:root.canTryAgain || (!!root.retryListing && !root.hasChoice); enabled:root.canTryAgain; onClicked:root.tryAgain() }
            ActionButton { objectName:"marketplaceRetryStage"; text:"Retry this step"; visible:root.actions.indexOf("retry_stage")>=0; enabled:root.canManage && !root.busy; onClicked:root.client.retryMarketplaceInstallationStage() }
            ActionButton { objectName:"marketplaceCancelInstallation"; text:"Cancel install"; visible:root.actions.indexOf("cancel")>=0 && !root.retryListing; enabled:root.canManage && !root.busy; onClicked:root.confirmCancellation() }
            // Normal steps refresh on their own; this is for a stuck or unclear state.
            ActionButton { objectName:"marketplaceCheckInstallation"; text:"Check status"
                visible:root.hasOperation && !root.hasChoice && (root.authorizationLost || root.notice !== ""
                    || (root.operation.phase === "recovery_required" && !root.downloadFailed))
                enabled:root.canManage && !root.busy; onClicked:root.checkStatus() }
            ActionButton { objectName:"marketplaceRetryOriginalStart"; text:"Send the install request again"; visible:!root.hasOperation && root.client.marketplaceInstallationHasOriginalStart===true; enabled:root.canManage && !root.busy; onClicked:root.client.retryMarketplaceInstallationStart() }
            ActionButton { objectName:"marketplaceRetrySavedDecision"; text:"Retry the last step"; visible:root.notice!=="" && root.client.marketplaceInstallationHasOriginalAction===true; enabled:root.canManage && !root.busy; onClicked:root.client.retryMarketplaceInstallationAction() }
        }
    }
    Dialog {
        id:cancelConfirmation; objectName:"marketplaceCancelConfirmation"; modal:true; title:"Cancel this install?"
        parent:Overlay.overlay
        anchors.centerIn:parent
        // Use the normal width while the overlay has no window yet. A zero-
        // width wrapped body can feed back into the style's implicit sizing.
        width:parent && parent.width>32 ? Math.min(380,parent.width-32) : 380
        standardButtons:Dialog.Ok|Dialog.Cancel
        contentItem: Label { text:"Stop this install? Anything already active is kept."; textFormat:Text.PlainText; wrapMode:Text.Wrap }
        onAccepted: {
            if (root.canManage && !root.busy && root.operation.operation_id===root.cancellationOperation && root.actions.indexOf("cancel")>=0)
                root.client.cancelMarketplaceInstallation()
        }
    }
}
