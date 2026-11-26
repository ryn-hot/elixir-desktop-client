import QtQuick 6.5
import QtQuick.Controls 6.5
import QtQuick.Layouts 6.5

import "../components"
import Elixir 1.0

Item {
    id: root
    objectName: "acquisitionView"
    property StackView stackView: null
    property string focusIntentId: ""
    property var batchExpansionByIntentId: ({})
    property var progressRenderedPercentByKey: ({})
    property var diagnosticsExpansionByKey: ({})
    property var pendingAcquisitionAction: null

    function fieldValue(objectValue, snakeKey, camelKey) {
        if (!objectValue) {
            return ""
        }
        var value = objectValue[camelKey]
        if (value === undefined && snakeKey !== "") {
            value = objectValue[snakeKey]
        }
        return value === undefined || value === null ? "" : value
    }

    function listValue(objectValue, snakeKey, camelKey) {
        if (!objectValue) {
            return []
        }
        var value = objectValue[camelKey]
        if (value === undefined && snakeKey !== "") {
            value = objectValue[snakeKey]
        }
        return value === undefined || value === null ? [] : value
    }

    function acquisitionPhase(item) {
        return String((item && (item.phase || item.stage)) || "")
    }

    function displayText(value, context) {
        var text = String(value || "")
        if (text === "") return ""
        if (context === "Debrid account" && text === "Add account") {
            return "Add debrid account"
        }
        text = text.split("Real-Debrid API token is not configured").join("Add debrid account")
        text = text.split("Real Debrid API token is not configured").join("Add debrid account")
        if (text === "Direct HTTPS debrid") {
            return "Direct HTTPS debrid download"
        }
        if (text === "acquisition.http_stream.default") {
            return "HTTP stream download"
        }
        return text
    }

    function evidenceValue(evidence) {
        if (!evidence) {
            return ""
        }
        return displayText(evidence.value, String(evidence.label || ""))
    }

    function acquisitionChildren(item) {
        if (!item) {
            return []
        }
        var value = item.children
        return value === undefined || value === null ? [] : value
    }

    function normalizedStatusText(value) {
        return String(value || "").trim().toLowerCase()
    }

    function childPhaseLabel(child) {
        return normalizedStatusText((child && (child.phaseLabel || child.stageLabel || "")) || "")
    }

    function childStatusValue(child) {
        return normalizedStatusText((child && (child.status || child.state || "")) || "")
    }

    function childIsImported(child) {
        var phase = acquisitionPhase(child)
        var status = childStatusValue(child)
        var label = childPhaseLabel(child)
        return phase === "completed" || phase === "ready" || phase === "imported" ||
               status === "completed" || status === "ready" || status === "imported" ||
               status === "downloaded" || label === "downloaded" || label === "imported"
    }

    function childIsNoResults(child) {
        var phase = acquisitionPhase(child)
        var status = childStatusValue(child)
        var label = childPhaseLabel(child)
        return phase === "no_results" || status === "no_results" || label === "no results"
    }

    function acquisitionEvidenceCount(item, label) {
        var evidence = (item && item.evidence) || []
        var wanted = normalizedStatusText(label)
        for (var i = 0; i < evidence.length; ++i) {
            if (normalizedStatusText(evidence[i].label) !== wanted) {
                continue
            }
            var text = String(evidence[i].value || "")
            var match = text.match(/[0-9]+/)
            if (match && match.length > 0) {
                return Number(match[0])
            }
        }
        return -1
    }

    function terminalSourceSummary(item) {
        var source = String((item && item.source) || "")
        if (!item || (source !== "acquisition_subscription" && source !== "source_acquisition")) {
            return ""
        }
        var phase = acquisitionPhase(item)
        if (phase !== "completed" && phase !== "ready") {
            return ""
        }

        var children = acquisitionChildren(item)
        if (children.length <= 0) {
            return ""
        }

        var imported = acquisitionEvidenceCount(item, "Imported")
        var noResults = acquisitionEvidenceCount(item, "No results")
        if (imported < 0 && noResults < 0) {
            imported = 0
            noResults = 0
            for (var i = 0; i < children.length; ++i) {
                if (childIsNoResults(children[i])) {
                    noResults += 1
                } else if (childIsImported(children[i])) {
                    imported += 1
                }
            }
        } else {
            imported = Math.max(0, imported)
            noResults = Math.max(0, noResults)
        }

        var total = acquisitionEvidenceCount(item, "Targets")
        if (total < 0) {
            total = Number(item.targetCount || item.displayedChildCount || children.length)
        }
        if (!isFinite(total) || total <= 0) {
            total = children.length
        }

        if (imported + noResults < total) {
            return ""
        }

        return imported + " imported, " + noResults + " no results out of " +
               total + " " + (total === 1 ? "target" : "targets") + "."
    }

    function acquisitionHeadline(item) {
        var summary = terminalSourceSummary(item)
        if (summary !== "") {
            return summary
        }
        return displayText((item && (item.headline || item.description)) || "", "headline")
    }

    function acquisitionDetail(item) {
        if (terminalSourceSummary(item) !== "") {
            var requestLabel = String((item && item.requestLabel) || "")
            return requestLabel !== "" ? requestLabel + "." : ""
        }
        return displayText((item && item.detail) || "", "detail")
    }

    function terminalSourceHadImports(item) {
        if (terminalSourceSummary(item) === "") {
            return false
        }
        var imported = acquisitionEvidenceCount(item, "Imported")
        if (imported >= 0) {
            return imported > 0
        }
        var children = acquisitionChildren(item)
        for (var i = 0; i < children.length; ++i) {
            if (childIsImported(children[i])) {
                return true
            }
        }
        return false
    }

    function acquisitionStageLabel(item) {
        if (terminalSourceSummary(item) !== "") {
            return terminalSourceHadImports(item) ? "Downloaded" : "Completed"
        }
        return String((item && (item.phaseLabel || item.stageLabel || item.phase || item.stage)) || "")
    }

    function showChildTargets(item) {
        if (terminalSourceSummary(item) !== "") {
            return false
        }
        return acquisitionChildren(item).length > 0
    }

    function batchUnitLabel(item, count) {
        return count === 1 ? "download" : "downloads"
    }

    function batchSectionTitle(item, count) {
        var total = Number((item && item.targetCount) || count)
        var hidden = Number((item && item.hiddenChildCount) || 0)
        if (hidden > 0) {
            return count + " of " + total + " targets shown"
        }
        return total + " " + (total === 1 ? "target" : "targets")
    }

    function acquisitionItemKey(item) {
        if (!item) {
            return ""
        }
        return String(item.intentId || item.id || item.title || "")
    }

    function isFocusedItem(item) {
        return focusIntentId !== "" && acquisitionItemKey(item) === focusIntentId
    }

    function isBatchExpanded(item, childCount) {
        var key = acquisitionItemKey(item)
        if (key === "" || batchExpansionByIntentId[key] === undefined) {
            return childCount <= 5
        }
        return !!batchExpansionByIntentId[key]
    }

    function setBatchExpanded(item, expanded) {
        var key = acquisitionItemKey(item)
        if (key === "") {
            return
        }
        var next = {}
        var current = batchExpansionByIntentId || {}
        for (var existingKey in current) {
            next[existingKey] = current[existingKey]
        }
        next[key] = expanded
        batchExpansionByIntentId = next
    }

    function blockerBorderColor(blocker) {
        var severity = String((blocker && blocker.severity) || "").toLowerCase()
        return severity === "warning" ? Theme.attention : Theme.accentDanger
    }

    function blockerFillColor(blocker) {
        var severity = String((blocker && blocker.severity) || "").toLowerCase()
        return severity === "warning" ? Theme.attentionSoft : Theme.accentDangerSoft
    }

    function phaseBorderColor(phase) {
        if (phase === "needs_attention" || phase === "failed" ||
                phase === "review_required" || phase === "quarantined") {
            return Theme.accentDanger
        }
        if (phase === "finding_another_release" || phase === "staged" || phase === "submitted") {
            return Theme.accent
        }
        if (phase === "downloading" || phase === "materializing" ||
                phase === "post_processing" || phase === "importing") {
            return Theme.accent
        }
        if (phase === "completed" || phase === "ready") {
            return Theme.accentSuccess
        }
        if (phase === "accepted_by_manager" || phase === "queued_in_downloader") {
            return Theme.accent
        }
        return Theme.border
    }

    function phaseFillColor(phase) {
        if (phase === "needs_attention" || phase === "failed" ||
                phase === "review_required" || phase === "quarantined") {
            return Theme.accentDangerSoft
        }
        if (phase === "finding_another_release" || phase === "staged" || phase === "submitted") {
            return Theme.accentSoft
        }
        if (phase === "downloading" || phase === "materializing" ||
                phase === "post_processing" || phase === "importing") {
            return Theme.accentSoft
        }
        if (phase === "completed" || phase === "ready") {
            return Theme.accentSuccessSoft
        }
        if (phase === "accepted_by_manager" || phase === "queued_in_downloader") {
            return Theme.accentSoft
        }
        return Theme.backgroundCardRaised
    }

    function formatRate(value) {
        if (value === undefined || value === null || Number(value) <= 0) {
            return ""
        }
        var units = ["B/s", "KB/s", "MB/s", "GB/s"]
        var amount = Number(value)
        var unit = 0
        while (amount >= 1024 && unit < units.length - 1) {
            amount /= 1024
            unit += 1
        }
        return amount.toFixed(amount >= 100 || unit === 0 ? 0 : 1) + " " + units[unit]
    }

    function formatBytes(value) {
        if (value === undefined || value === null || Number(value) <= 0) {
            return ""
        }
        var units = ["B", "KiB", "MiB", "GiB", "TiB"]
        var amount = Number(value)
        var unit = 0
        while (amount >= 1024 && unit < units.length - 1) {
            amount /= 1024
            unit += 1
        }
        return amount.toFixed(amount >= 100 || unit === 0 ? 0 : 1) + " " + units[unit]
    }

    function formatEtaSeconds(value) {
        if (value === undefined || value === null) {
            return ""
        }
        var seconds = Math.max(0, Number(value))
        if (!isFinite(seconds) || seconds <= 0) {
            return ""
        }
        var hours = Math.floor(seconds / 3600)
        var minutes = Math.floor((seconds % 3600) / 60)
        if (hours > 0) {
            return hours + "h " + minutes + "m"
        }
        return Math.max(1, minutes) + "m"
    }

    function formatAvailability(value) {
        if (value === undefined || value === null || !isFinite(Number(value)) || Number(value) < 0) {
            return ""
        }
        return Number(value).toFixed(Number(value) >= 10 ? 1 : 2) + "x"
    }

    function routeLogicalId(item) {
        return String(fieldValue(item, "route_logical_id", "routeLogicalId") || "")
    }

    function isHttpStreamRoute(item) {
        return routeLogicalId(item) === "acquisition.http_stream.default"
    }

    function sourceSuiteForItem(item) {
        var suite = fieldValue(item, "source_suite", "sourceSuite")
        return suite === "" ? null : suite
    }

    function sourceSuiteLabel(suite) {
        return String(fieldValue(suite, "label", "label") || "Elixir Extension Suite")
    }

    function sourceSuitePrimaryLabel(suite) {
        return String(fieldValue(suite, "primary_provider_label", "primaryProviderLabel") ||
                      fieldValue(suite, "primary_extension_name", "primaryExtensionName") ||
                      fieldValue(suite, "primary_implementation", "primaryImplementation") ||
                      "")
    }

    function sourceSuiteImplementationLabel(suite) {
        return String(fieldValue(suite, "primary_implementation", "primaryImplementation") || "")
    }

    function routeDisplayLabel(item) {
        if (isHttpStreamRoute(item)) {
            var evidenceLabel = routeEvidenceLabel(item)
            if (evidenceLabel !== "") {
                return evidenceLabel
            }
            return "HTTP stream download"
        }
        var routeProvider = String(fieldValue(item, "route_provider_label", "routeProviderLabel") || "")
        if (routeProvider.trim() !== "") {
            return routeProvider
        }
        var downloader = String(fieldValue(item, "downloader_label", "downloaderLabel") || "")
        if (downloader.trim() !== "") {
            return displayText(downloader, "Route")
        }
        return displayText(routeLogicalId(item), "Route")
    }

    function routeEvidenceLabel(item) {
        var evidence = (item && item.evidence) || []
        for (var i = 0; i < evidence.length; ++i) {
            if (normalizedStatusText(evidence[i].label) !== "route") {
                continue
            }
            var value = displayText(evidence[i].value, "Route")
            if (value !== "" && value !== "HTTP stream download") {
                return value
            }
        }
        var egress = fieldValue(fieldValue(item, "stream_runtime", "streamRuntime"), "egress", "egress")
        return String(fieldValue(egress, "route_label", "routeLabel") || "")
    }

    function sourceSuiteDiagnosticsKey(item) {
        return String(fieldValue(item, "id", "id") ||
                      fieldValue(item, "release_id", "releaseId") ||
                      fieldValue(item, "download_id", "downloadId") ||
                      acquisitionItemKey(item))
    }

    function sourceSuiteDiagnosticsExpanded(item) {
        var key = sourceSuiteDiagnosticsKey(item)
        return key !== "" && diagnosticsExpansionByKey[key] === true
    }

    function setSourceSuiteDiagnosticsExpanded(item, expanded) {
        var key = sourceSuiteDiagnosticsKey(item)
        if (key === "") {
            return
        }
        var next = {}
        var current = diagnosticsExpansionByKey || {}
        for (var existingKey in current) {
            next[existingKey] = current[existingKey]
        }
        next[key] = expanded
        diagnosticsExpansionByKey = next
    }

    function sourceSuiteDiagnosticsLines(item) {
        var suite = sourceSuiteForItem(item)
        if (!suite) {
            return []
        }
        var lines = []
        lines.push("Suite: " + sourceSuiteLabel(suite))
        var provider = sourceSuitePrimaryLabel(suite)
        if (provider !== "") {
            lines.push("Primary provider: " + provider)
        }
        var implementation = sourceSuiteImplementationLabel(suite)
        if (implementation !== "") {
            lines.push("Implementation: " + implementation)
        }
        var route = routeDisplayLabel(item)
        if (route !== "") {
            lines.push("Route: " + route)
        }
        var contributors = listValue(suite, "contributors", "contributors")
        if (contributors.length > 0) {
            for (var i = 0; i < contributors.length; ++i) {
                var contributor = contributors[i]
                var label = String(fieldValue(contributor, "provider_label", "providerLabel") ||
                                   fieldValue(contributor, "extension_name", "extensionName") ||
                                   fieldValue(contributor, "implementation", "implementation") ||
                                   "Provider")
                var suffix = fieldValue(contributor, "primary", "primary") === true ? "primary" : "contributor"
                lines.push(label + " (" + suffix + ")")
                var warnings = listValue(contributor, "warnings", "warnings")
                for (var j = 0; j < warnings.length; ++j) {
                    lines.push("Warning: " + String(warnings[j]))
                }
            }
        }
        return lines
    }

    function transferMetricParts(item) {
        var parts = []
        if (!item) {
            return parts
        }
        var suite = sourceSuiteForItem(item)
        if (suite) {
            parts.push({ label: "Source", value: sourceSuiteLabel(suite), tone: "neutral" })
            var primaryProvider = sourceSuitePrimaryLabel(suite)
            if (primaryProvider !== "") {
                parts.push({ label: "Provider", value: primaryProvider, tone: "neutral" })
            }
        } else if (item.sourceProviderLabel !== undefined && item.sourceProviderLabel !== null
                   && String(item.sourceProviderLabel).trim() !== "") {
            parts.push({ label: "Source", value: String(item.sourceProviderLabel), tone: "neutral" })
        }
        var routeLabel = routeDisplayLabel(item)
        if (routeLabel !== "") {
            parts.push({ label: "Route", value: routeLabel, tone: isHttpStreamRoute(item) ? "success" : "neutral" })
        }
        var size = formatBytes(item.sizeBytes)
        if (size !== "") {
            parts.push({ label: "Size", value: size, tone: "neutral" })
        }
        var downloaded = formatBytes(item.downloadedBytes)
        if (downloaded !== "") {
            parts.push({ label: "Done", value: downloaded, tone: "neutral" })
        }
        var down = formatRate(item.downloadRateBps)
        if (down !== "") {
            parts.push({ label: "Down", value: down, tone: "success" })
        }
        var up = formatRate(item.uploadRateBps)
        if (up !== "") {
            parts.push({ label: "Up", value: up, tone: "neutral" })
        }
        var eta = formatEtaSeconds(item.etaSeconds)
        if (eta !== "") {
            parts.push({ label: "ETA", value: eta, tone: "neutral" })
        }
        if (item.connectedSeeds !== undefined && item.connectedSeeds !== null) {
            var seedValue = String(item.connectedSeeds)
            if (item.knownSeeds !== undefined && item.knownSeeds !== null) {
                seedValue += " (" + item.knownSeeds + ")"
            }
            parts.push({ label: "Seeds", value: seedValue, tone: Number(item.connectedSeeds) > 0 ? "success" : "warning" })
        }
        if (item.connectedPeers !== undefined && item.connectedPeers !== null) {
            var peerValue = String(item.connectedPeers)
            if (item.knownPeers !== undefined && item.knownPeers !== null) {
                peerValue += " (" + item.knownPeers + ")"
            }
            parts.push({ label: "Peers", value: peerValue, tone: "neutral" })
        }
        var availability = formatAvailability(item.availability)
        if (availability !== "") {
            parts.push({ label: "Availability", value: availability, tone: Number(item.availability) >= 1 ? "success" : "warning" })
        }
        if (item.category !== undefined && item.category !== null && String(item.category).trim() !== "") {
            parts.push({ label: "Category", value: String(item.category), tone: "neutral" })
        }
        return parts
    }

    function phaseShowsProgress(phase) {
        return phase === "downloading" || phase === "materializing" ||
               phase === "post_processing" || phase === "importing"
    }

    function phaseShowsMetrics(phase) {
        return phase !== "completed"
    }

    function progressVisible(item) {
        if (!item || !phaseShowsProgress(acquisitionPhase(item))) {
            return false
        }
        return rawProgressPercent(item) !== null
    }

    function rawProgressPercent(item) {
        if (!item) {
            return null
        }

        var byteValue = byteProgressPercent(item)
        if (byteValue !== null) {
            return byteValue
        }

        if (item.progressPercent === undefined || item.progressPercent === null) {
            return null
        }
        var value = Number(item.progressPercent)
        if (!isFinite(value)) {
            return null
        }
        return Math.max(0, Math.min(100, value))
    }

    function byteProgressPercent(item) {
        if (!item) {
            return null
        }

        var downloaded = Number(item.downloadedBytes)
        var size = Number(item.sizeBytes)
        if (!isFinite(downloaded) || !isFinite(size) || size <= 0 || downloaded < 0) {
            return null
        }
        return Math.max(0, Math.min(100, downloaded * 100 / size))
    }

    function progressIdentity(item) {
        if (!item) {
            return ""
        }
        var key = acquisitionItemKey(item)
        var releaseId = String(item.releaseId || "")
        var downloadId = String(item.downloadId || "")
        var phase = acquisitionPhase(item)
        var byteProgress = byteProgressPercent(item)
        var source = byteProgress !== null
                   ? ("bytes:" + String(item.sizeBytes || ""))
                   : "reported"
        if (releaseId !== "" || downloadId !== "") {
            return key + "|" + phase + "|" + source + "|" + releaseId + "|" + downloadId
        }
        return key + "|" + phase + "|" + source + "|aggregate|" + String(item.targetCount || item.displayedChildCount || "")
    }

    function displayProgressPercent(item) {
        var value = rawProgressPercent(item)
        return value === null ? null : Math.max(0, Math.min(100, Number(value)))
    }

    function progressValue(item) {
        var value = displayProgressPercent(item)
        return value === null ? 0 : Math.max(0, Math.min(100, Number(value)))
    }

    function cachedRenderedProgressPercent(key, fallback) {
        var fallbackValue = Number(fallback)
        fallbackValue = isFinite(fallbackValue) ? Math.max(0, Math.min(100, fallbackValue)) : 0
        if (key === "") {
            return fallbackValue
        }

        var previous = Number(progressRenderedPercentByKey[key])
        if (!isFinite(previous)) {
            return fallbackValue
        }

        previous = Math.max(0, Math.min(100, previous))
        if (previous <= fallbackValue || Math.abs(previous - fallbackValue) <= 1) {
            return previous
        }
        return fallbackValue
    }

    function recordRenderedProgressPercent(key, value) {
        if (key === "") {
            return
        }
        var percent = Number(value)
        if (!isFinite(percent)) {
            return
        }
        progressRenderedPercentByKey[key] = Math.max(0, Math.min(100, percent))
    }

    function progressSummary(item, displayValue) {
        var value = Number(displayValue)
        if (!isFinite(value)) {
            value = progressValue(item)
        }
        value = Math.max(0, Math.min(100, value))
        var parts = []
        parts.push(value.toFixed(value > 0 && value < 10 ? 1 : 0) + "%")

        var downloaded = formatBytes(item && item.downloadedBytes)
        var size = formatBytes(item && item.sizeBytes)
        if (downloaded !== "" && size !== "") {
            parts.push(downloaded + " of " + size)
        } else if (downloaded !== "") {
            parts.push(downloaded)
        }

        return parts.join(" · ")
    }

    function progressFillColor(item) {
        var phase = acquisitionPhase(item)
        if (phase === "completed" || phase === "ready") {
            return Theme.accentSuccess
        }
        if (phase === "needs_attention" || phase === "failed" ||
                phase === "review_required" || phase === "quarantined") {
            return Theme.accentDanger
        }
        return Theme.accent
    }

    function aggregateProgressVisible(item) {
        if (!progressVisible(item)) {
            return false
        }
        var children = acquisitionChildren(item)
        return children.length !== 1 || !progressVisible(children[0])
    }

    function childStatusDetail(child) {
        if (!child) {
            return ""
        }
        var blockerDetail = String((child.blocker && child.blocker.detail) || "")
        if (blockerDetail !== "") {
            return displayText(blockerDetail, "blocker")
        }
        var detail = String(child.detail || "")
        if (detail !== "") {
            return displayText(detail, "detail")
        }
        var headline = String(child.headline || "")
        if (headline !== "") {
            return displayText(headline, "headline")
        }
        return ""
    }

    function runAcquisitionAction(action, item) {
        var confirmText = String(action.confirmText || action.confirm_text || "")
        if (confirmText !== "") {
            pendingAcquisitionAction = {
                action: action,
                item: item
            }
            acquisitionActionConfirmText.text = confirmText
            acquisitionActionConfirmDialog.title = String(action.label || "Confirm action")
            acquisitionActionConfirmDialog.open()
            return
        }
        executeAcquisitionAction(action, item)
    }

    function executeAcquisitionAction(action, item) {
        var actionId = String(action.id || "")
        if (actionId === "remove_acquisition_request" || actionId === "cancel_acquisition_downloads") {
            var subscriptionId = String(action.subscriptionId || action.subscription_id || "")
            if (subscriptionId === "" && item) {
                subscriptionId = String(item.intentId || item.intent_id || "")
            }
            if (subscriptionId !== "") {
                apiClient.cancelAcquisitionSubscription(
                    subscriptionId,
                    String(action.cancelMode || action.cancel_mode || "dismiss"),
                    "User requested acquisition removal from Acquisition.",
                    false)
            }
            return
        }
        if (actionId === "find_another_release") {
            var retryReleaseId = String(action.releaseId || action.release_id || "")
            if (retryReleaseId !== "") {
                apiClient.retryAcquisitionRelease(retryReleaseId, {
                    mode: String(action.retryMode || action.retry_mode || "source_discovery"),
                    reason: "Find another release from acquisition status."
                })
                return
            }
            apiClient.findAnotherRelease(String(item.intentId || item.intent_id || ""))
            return
        }
        if (actionId === "open_review") {
            var releaseId = String(action.releaseId || action.release_id || "")
            if (releaseId !== "" && stackView) {
                stackView.push(Qt.resolvedUrl("AcquisitionReviewView.qml"), {
                    stackView: stackView,
                    releaseId: releaseId,
                    subscriptionId: String(action.subscriptionId || action.subscription_id || "")
                })
            }
            return
        }
        if (actionId === "open_show" || String(action.navigateView || action.navigate_view || "") === "media_detail") {
            var mediaItemId = String(action.navigateMediaItemId || action.navigate_media_item_id || item.mediaItemId || item.media_item_id || "")
            if (mediaItemId !== "" && stackView) {
                stackView.push(stackView.detailsPage !== undefined ? stackView.detailsPage : Qt.resolvedUrl("DetailsView.qml"), {
                    stackView: stackView,
                    mediaId: mediaItemId
                })
            }
            return
        }
        if (actionId === "retry_missing") {
            var retrySubscriptionId = String(action.subscriptionId || action.subscription_id || "")
            if (retrySubscriptionId === "" && item) {
                retrySubscriptionId = String(item.intentId || item.intent_id || "")
            }
            if (retrySubscriptionId !== "") {
                apiClient.retryAcquisitionRequest(
                    retrySubscriptionId,
                    "User retried missing targets from Acquisition.")
            }
            return
        }
        if (actionId === "retry_import") {
            var importReleaseId = String(action.releaseId || action.release_id || "")
            if (importReleaseId !== "") {
                apiClient.retryAcquisitionRelease(importReleaseId, {
                    mode: String(action.retryMode || action.retry_mode || "import"),
                    reason: "Retry import from acquisition status."
                })
            }
            return
        }
        var extensionId = String(action.navigateExtensionId || action.navigate_extension_id || "")
        var view = String(action.navigateView || action.navigate_view || "")
        if (extensionId !== "" && (view === "" || view === "extension_control")) {
            if (stackView) {
                stackView.push(Qt.resolvedUrl("ExtensionControlView.qml"), {
                    stackView: stackView,
                    extensionId: extensionId
                })
            }
        }
    }

    Component.onCompleted: {
        if (apiClient.authToken !== "") {
            apiClient.fetchMediaAcquisition(focusIntentId === "" ? 12 : 50)
            apiClient.fetchAcquisitionReleases("review_required", "", 50)
        }
    }

    component AcquisitionProgressMeter : Item {
        id: meter
        property string progressKey: ""
        property real percent: 0
        property real initialPercent: percent
        property string summary: ""
        property color fillColor: Theme.accent
        property real renderedPercent: 0
        property bool animationReady: false
        property bool componentReady: false
        readonly property real boundedPercent: {
            var value = Number(percent)
            return isFinite(value) ? Math.max(0, Math.min(100, value)) : 0
        }
        readonly property real boundedRenderedPercent: {
            var value = Number(renderedPercent)
            return isFinite(value) ? Math.max(0, Math.min(100, value)) : 0
        }
        readonly property real boundedInitialPercent: {
            var value = Number(initialPercent)
            return isFinite(value) ? Math.max(0, Math.min(100, value)) : boundedPercent
        }

        function restoreRenderedPercent() {
            animationReady = false
            renderedPercent = boundedInitialPercent
            Qt.callLater(function() {
                animationReady = true
                renderedPercent = boundedPercent
            })
        }

        implicitHeight: progressColumn.implicitHeight

        Component.onCompleted: {
            componentReady = true
            restoreRenderedPercent()
        }

        onProgressKeyChanged: {
            if (componentReady) {
                restoreRenderedPercent()
            }
        }

        onBoundedPercentChanged: {
            if (animationReady) {
                renderedPercent = boundedPercent
            } else {
                renderedPercent = boundedInitialPercent
            }
        }

        Behavior on renderedPercent {
            enabled: meter.animationReady
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutCubic
            }
        }

        ColumnLayout {
            id: progressColumn
            anchors.fill: parent
            spacing: 4

            Label {
                Layout.fillWidth: true
                text: meter.summary
                color: Theme.textSecondary
                font.pixelSize: 10
                font.family: Theme.fontBody
                horizontalAlignment: Text.AlignRight
                visible: text !== ""
            }

            Rectangle {
                id: progressTrack
                Layout.fillWidth: true
                Layout.preferredHeight: 7
                radius: 3
                clip: true
                color: Theme.panelSoft
                border.color: Theme.border

                Rectangle {
                    x: 1
                    y: 1
                    width: meter.boundedRenderedPercent <= 0
                           ? 0
                           : Math.max(2, (progressTrack.width - 2) * meter.boundedRenderedPercent / 100)
                    height: Math.max(0, progressTrack.height - 2)
                    radius: 2
                    color: meter.fillColor
                    visible: width > 0
                }
            }
        }
    }

    ScrollView {
        id: scrollView
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        contentHeight: pageContent.implicitHeight

        ColumnLayout {
            id: pageContent
            width: scrollView.availableWidth
            spacing: Theme.spacingLarge

            Item {
                Layout.fillWidth: true
                height: Theme.spacingLarge
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.spacingXLarge
                Layout.rightMargin: Theme.spacingXLarge
                spacing: Theme.spacingMedium

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingSmall

                    Label {
                        text: "Acquisition"
                        color: Theme.textPrimary
                        font.pixelSize: 24
                        font.family: Theme.fontDisplay
                    }

                    Label {
                        text: {
                            var active = apiClient.mediaAcquisitionActiveCount
                            var downloading = apiClient.mediaAcquisitionDownloadingCount
                            var attention = apiClient.mediaAcquisitionNeedsAttentionCount
                            var parts = []
                            if (active > 0) parts.push(active + " active")
                            if (downloading > 0) parts.push(downloading + " downloading")
                            if (attention > 0) parts.push(attention + " need attention")
                            var rate = formatRate((apiClient.mediaAcquisitionStatus || {}).totalDownloadRateBps)
                            if (rate !== "") parts.push(rate)
                            return parts.length > 0
                                   ? parts.join(" • ")
                                   : "Track requests, downloads, and import progress here."
                        }
                        color: Theme.textSecondary
                        font.pixelSize: 12
                        font.family: Theme.fontBody
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }

                Button {
                    text: "Refresh"
                    onClicked: {
                        apiClient.fetchMediaAcquisition()
                        apiClient.fetchAcquisitionReleases("review_required", "", 50)
                    }
                    background: Rectangle {
                        radius: Theme.radiusSmall
                        color: Theme.backgroundCardRaised
                        border.color: Theme.border
                    }
                    contentItem: Label {
                        text: parent.text
                        color: Theme.textPrimary
                        font.pixelSize: 11
                        font.family: Theme.fontBody
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.spacingXLarge
                Layout.rightMargin: Theme.spacingXLarge
                radius: Theme.radiusLarge
                color: Theme.accentDangerSoft
                border.color: Theme.accentDanger
                visible: (apiClient.acquisitionReviewReleases || []).length > 0
                implicitHeight: reviewNoticeContent.implicitHeight + Theme.spacingMedium * 2

                RowLayout {
                    id: reviewNoticeContent
                    anchors.fill: parent
                    anchors.margins: Theme.spacingMedium
                    spacing: Theme.spacingMedium

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Label {
                            Layout.fillWidth: true
                            text: "Review needed"
                            color: Theme.textPrimary
                            font.pixelSize: 14
                            font.family: Theme.fontBody
                            font.weight: Font.DemiBold
                        }

                        Label {
                            Layout.fillWidth: true
                            text: (apiClient.acquisitionReviewReleases || []).length + " release" +
                                  ((apiClient.acquisitionReviewReleases || []).length === 1 ? "" : "s") +
                                  " need manual review before acquisition can continue."
                            color: Theme.textSecondary
                            font.pixelSize: 11
                            font.family: Theme.fontBody
                            wrapMode: Text.WordWrap
                        }
                    }

                    Button {
                        id: openFirstReviewButton
                        text: "Review needed"
                        onClicked: {
                            var rows = apiClient.acquisitionReviewReleases || []
                            if (rows.length === 0 || !stackView) return
                            var rel = rows[0].release || ({})
                            var releaseId = String(rel.releaseId || rel.release_id || "")
                            if (releaseId === "") return
                            stackView.push(Qt.resolvedUrl("AcquisitionReviewView.qml"), {
                                stackView: stackView,
                                releaseId: releaseId,
                                subscriptionId: String(rel.subscriptionId || rel.subscription_id || "")
                            })
                        }
                        background: Rectangle {
                            radius: Theme.radiusSmall
                            color: Theme.attention
                            border.color: Theme.attention
                        }
                        contentItem: Label {
                            text: openFirstReviewButton.text
                            color: "#111111"
                            font.pixelSize: 11
                            font.family: Theme.fontBody
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.spacingXLarge
                Layout.rightMargin: Theme.spacingXLarge
                radius: Theme.radiusLarge
                color: Theme.backgroundCard
                border.color: Theme.border
                visible: (apiClient.mediaAcquisitionItems || []).length === 0
                         && (apiClient.acquisitionReviewReleases || []).length === 0
                implicitHeight: emptyState.implicitHeight + Theme.spacingLarge * 2

                ColumnLayout {
                    id: emptyState
                    anchors.fill: parent
                    anchors.margins: Theme.spacingLarge
                    spacing: Theme.spacingMedium

                    Label {
                        Layout.fillWidth: true
                        text: "Nothing is being acquired right now."
                        color: Theme.textPrimary
                        font.pixelSize: 16
                        font.family: Theme.fontDisplay
                        wrapMode: Text.WordWrap
                    }

                    Label {
                        Layout.fillWidth: true
                        text: "When you add media from Find Media, its search, download, and import progress will appear here."
                        color: Theme.textSecondary
                        font.pixelSize: 12
                        font.family: Theme.fontBody
                        wrapMode: Text.WordWrap
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.spacingXLarge
                Layout.rightMargin: Theme.spacingXLarge
                spacing: Theme.spacingMedium
                visible: (apiClient.mediaAcquisitionItems || []).length > 0

                Repeater {
                    model: apiClient.mediaAcquisitionItems || []

                    delegate: Rectangle {
                        id: acquisitionCard
                        required property var modelData
                        property var acquisitionItem: modelData
                        readonly property var childItems: root.acquisitionChildren(modelData)
                        readonly property real itemProgressPercent: root.progressValue(modelData)
                        readonly property bool showChildRows: root.showChildTargets(modelData)
                        readonly property string itemKey: root.acquisitionItemKey(modelData)
                        property bool batchExpanded: root.isBatchExpanded(modelData, childItems.length)
                        readonly property int collapsedChildCount: showChildRows ? Math.max(0, childItems.length - 5) : 0

                        Layout.fillWidth: true
                        radius: Theme.radiusLarge
                        color: Theme.backgroundCard
                        border.color: root.isFocusedItem(modelData)
                                      ? Theme.accent
                                      : root.phaseBorderColor(root.acquisitionPhase(modelData))
                        border.width: root.isFocusedItem(modelData) ? 2 : 1
                        implicitHeight: itemContent.implicitHeight + Theme.spacingLarge * 2

                        ColumnLayout {
                            id: itemContent
                            anchors.fill: parent
                            anchors.margins: Theme.spacingLarge
                            spacing: Theme.spacingMedium

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spacingSmall

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: Theme.spacingSmall

                                    Label {
                                        Layout.fillWidth: true
                                        text: String(modelData.title || "Media")
                                        color: Theme.textPrimary
                                        font.pixelSize: 18
                                        font.family: Theme.fontDisplay
                                        wrapMode: Text.WordWrap
                                    }

                                    Label {
                                        Layout.fillWidth: true
                                        text: root.acquisitionHeadline(modelData)
                                        color: Theme.textPrimary
                                        font.pixelSize: 13
                                        font.family: Theme.fontBody
                                        wrapMode: Text.WordWrap
                                        visible: text !== ""
                                    }

                                    Label {
                                        Layout.fillWidth: true
                                        text: root.acquisitionDetail(modelData)
                                        color: Theme.textSecondary
                                        font.pixelSize: 12
                                        font.family: Theme.fontBody
                                        wrapMode: Text.WordWrap
                                        visible: text !== ""
                                    }
                                }

                                Rectangle {
                                    radius: Theme.radiusSmall
                                    color: root.phaseFillColor(root.acquisitionPhase(modelData))
                                    border.color: root.phaseBorderColor(root.acquisitionPhase(modelData))
                                    implicitWidth: stageLabel.implicitWidth + 12
                                    implicitHeight: stageLabel.implicitHeight + 4

                                    Label {
                                        id: stageLabel
                                        anchors.centerIn: parent
                                        text: root.acquisitionStageLabel(modelData)
                                        color: Theme.textPrimary
                                        font.pixelSize: 10
                                        font.family: Theme.fontBody
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                radius: Theme.radiusSmall
                                color: root.blockerFillColor(modelData.blocker)
                                border.color: root.blockerBorderColor(modelData.blocker)
                                visible: modelData.blocker !== undefined
                                         && modelData.blocker !== null
                                         && String(modelData.blocker.detail || "") !== ""
                                implicitHeight: blockerColumn.implicitHeight + 12

                                ColumnLayout {
                                    id: blockerColumn
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    spacing: 4

                                    Label {
                                        Layout.fillWidth: true
                                        text: root.displayText((modelData.blocker && (modelData.blocker.title || modelData.blocker.code)) || "", "blocker")
                                        color: Theme.textPrimary
                                        font.pixelSize: 11
                                        font.family: Theme.fontBody
                                        wrapMode: Text.WordWrap
                                    }

                                    Label {
                                        Layout.fillWidth: true
                                        text: root.displayText((modelData.blocker && modelData.blocker.detail) || "", "blocker")
                                        color: Theme.textSecondary
                                        font.pixelSize: 11
                                        font.family: Theme.fontBody
                                        wrapMode: Text.WordWrap
                                        visible: text !== ""
                                    }
                                }
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: Theme.spacingSmall
                                visible: root.phaseShowsMetrics(root.acquisitionPhase(modelData))

                                Repeater {
                                    model: (function() {
                                        var parts = []
                                        if (modelData.requestLabel) {
                                            parts.push({
                                                label: "Request",
                                                value: modelData.requestLabel,
                                                tone: modelData.oneShot ? "success" : "neutral"
                                            })
                                        }
                                        if (modelData.managerLabel) {
                                            parts.push({ label: "Manager", value: modelData.managerLabel, tone: "neutral" })
                                        }
                                        var evidence = modelData.evidence || []
                                        for (var i = 0; i < evidence.length; ++i) {
                                            parts.push({
                                                label: evidence[i].label,
                                                value: root.evidenceValue(evidence[i]),
                                                tone: evidence[i].tone
                                            })
                                        }
                                        var eta = formatEtaSeconds(modelData.etaSeconds)
                                        if (eta !== "") {
                                            parts.push({ label: "ETA", value: eta, tone: "neutral" })
                                        }
                                        return parts
                                    })()
                                    delegate: Rectangle {
                                        required property var modelData
                                        radius: Theme.radiusSmall
                                        color: Theme.backgroundCardRaised
                                        border.color: modelData.tone === "success"
                                                      ? Theme.accentSuccess
                                                      : (modelData.tone === "warning"
                                                         ? Theme.attention
                                                         : Theme.border)
                                        implicitHeight: 28
                                        implicitWidth: metricLabel.implicitWidth + 18

                                        Label {
                                            id: metricLabel
                                            anchors.centerIn: parent
                                            text: String(modelData.label + ": " + root.displayText(modelData.value, modelData.label))
                                            color: Theme.textSecondary
                                            font.pixelSize: 11
                                            font.family: Theme.fontBody
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                radius: Theme.radiusMedium
                                color: Theme.backgroundCardRaised
                                border.color: Theme.border
                                visible: acquisitionCard.showChildRows
                                implicitHeight: batchColumn.implicitHeight + 12

                                ColumnLayout {
                                    id: batchColumn
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    spacing: 6

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: Theme.spacingSmall

                                        Label {
                                            Layout.fillWidth: true
                                            text: root.batchSectionTitle(acquisitionCard.acquisitionItem, acquisitionCard.childItems.length)
                                            color: Theme.textPrimary
                                            font.pixelSize: 11
                                            font.family: Theme.fontBody
                                        }

                                        Button {
                                            visible: acquisitionCard.collapsedChildCount > 0
                                            text: acquisitionCard.batchExpanded
                                                  ? "Hide"
                                                  : ("Show " + acquisitionCard.collapsedChildCount + " more")
                                            onClicked: root.setBatchExpanded(
                                                           acquisitionCard.acquisitionItem,
                                                           !acquisitionCard.batchExpanded)
                                            background: Rectangle {
                                                radius: Theme.radiusSmall
                                                color: Theme.backgroundCard
                                                border.color: Theme.border
                                            }
                                            contentItem: Label {
                                                text: parent.text
                                                color: Theme.textSecondary
                                                font.pixelSize: 10
                                                font.family: Theme.fontBody
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                            }
                                        }
                                    }

                                    Repeater {
                                        model: !acquisitionCard.showChildRows
                                               ? []
                                               : acquisitionCard.batchExpanded
                                               ? acquisitionCard.childItems
                                               : acquisitionCard.childItems.slice(0, 5)

                                        delegate: Rectangle {
                                            required property var modelData
                                            readonly property real childProgressPercent: root.progressValue(modelData)
                                            Layout.fillWidth: true
                                            radius: Theme.radiusSmall
                                            color: Theme.backgroundCard
                                            border.color: root.phaseBorderColor(root.acquisitionPhase(modelData))
                                            implicitHeight: childColumn.implicitHeight + 10

                                            ColumnLayout {
                                                id: childColumn
                                                anchors.fill: parent
                                                anchors.margins: 5
                                                spacing: 4

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 6

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 2

                                                        Label {
                                                            Layout.fillWidth: true
                                                            text: String(modelData.title || "Item")
                                                            color: Theme.textPrimary
                                                            font.pixelSize: 12
                                                            font.family: Theme.fontBody
                                                            wrapMode: Text.WordWrap
                                                        }

                                                        Label {
                                                            Layout.fillWidth: true
                                                            text: String(modelData.subtitle || "")
                                                            color: Theme.textSecondary
                                                            font.pixelSize: 10
                                                            font.family: Theme.fontBody
                                                            wrapMode: Text.WordWrap
                                                            visible: text !== ""
                                                        }
                                                    }

                                                    Rectangle {
                                                        radius: Theme.radiusSmall
                                                        color: root.phaseFillColor(root.acquisitionPhase(modelData))
                                                        border.color: root.phaseBorderColor(root.acquisitionPhase(modelData))
                                                        implicitWidth: childStageLabel.implicitWidth + 10
                                                        implicitHeight: childStageLabel.implicitHeight + 4

                                                        Label {
                                                            id: childStageLabel
                                                            anchors.centerIn: parent
                                                            text: String(modelData.phaseLabel || modelData.stageLabel || modelData.phase || modelData.stage || "")
                                                            color: Theme.textPrimary
                                                            font.pixelSize: 10
                                                            font.family: Theme.fontBody
                                                        }
                                                    }
                                                }

                                                Label {
                                                    Layout.fillWidth: true
                                                    text: root.childStatusDetail(modelData)
                                                    color: Theme.textSecondary
                                                    font.pixelSize: 10
                                                    font.family: Theme.fontBody
                                                    wrapMode: Text.WordWrap
                                                    visible: text !== ""
                                                }

                                                Flow {
                                                    Layout.fillWidth: true
                                                    spacing: 5
                                                    visible: root.transferMetricParts(modelData).length > 0

                                                    Repeater {
                                                        model: root.transferMetricParts(modelData)

                                                        delegate: Rectangle {
                                                            required property var modelData
                                                            radius: Theme.radiusSmall
                                                            color: Theme.backgroundCardRaised
                                                            border.color: modelData.tone === "success"
                                                                          ? Theme.accentSuccess
                                                                          : (modelData.tone === "warning"
                                                                             ? Theme.attention
                                                                             : Theme.border)
                                                            implicitHeight: 24
                                                            implicitWidth: transferMetricLabel.implicitWidth + 14

                                                            Label {
                                                                id: transferMetricLabel
                                                                anchors.centerIn: parent
                                                                text: String(modelData.label + ": " + modelData.value)
                                                                color: Theme.textSecondary
                                                                font.pixelSize: 10
                                                                font.family: Theme.fontBody
                                                            }
                                                        }
                                                    }
                                                }

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 5
                                                    visible: root.sourceSuiteForItem(modelData) !== null

                                                    Item {
                                                        Layout.fillWidth: true
                                                        Layout.preferredHeight: 1
                                                    }

                                                    Button {
                                                        id: diagnosticsToggleButton
                                                        text: root.sourceSuiteDiagnosticsExpanded(modelData)
                                                              ? "Hide diagnostics"
                                                              : "Diagnostics"
                                                        onClicked: root.setSourceSuiteDiagnosticsExpanded(
                                                                       modelData,
                                                                       !root.sourceSuiteDiagnosticsExpanded(modelData))
                                                        background: Rectangle {
                                                            radius: Theme.radiusSmall
                                                            color: Theme.backgroundCardRaised
                                                            border.color: Theme.border
                                                        }
                                                        contentItem: Label {
                                                            text: diagnosticsToggleButton.text
                                                            color: Theme.textSecondary
                                                            font.pixelSize: 10
                                                            font.family: Theme.fontBody
                                                            horizontalAlignment: Text.AlignHCenter
                                                            verticalAlignment: Text.AlignVCenter
                                                        }
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    radius: Theme.radiusSmall
                                                    color: Theme.backgroundCardRaised
                                                    border.color: Theme.border
                                                    visible: root.sourceSuiteDiagnosticsExpanded(modelData)
                                                    implicitHeight: diagnosticsColumn.implicitHeight + 8

                                                    ColumnLayout {
                                                        id: diagnosticsColumn
                                                        anchors.left: parent.left
                                                        anchors.right: parent.right
                                                        anchors.top: parent.top
                                                        anchors.margins: 4
                                                        spacing: 3

                                                        Repeater {
                                                            model: root.sourceSuiteDiagnosticsLines(modelData)

                                                            delegate: Label {
                                                                required property var modelData
                                                                Layout.fillWidth: true
                                                                text: String(modelData)
                                                                color: Theme.textMuted
                                                                font.pixelSize: 10
                                                                font.family: Theme.fontBody
                                                                wrapMode: Text.WordWrap
                                                            }
                                                        }
                                                    }
                                                }

                                                AcquisitionProgressMeter {
                                                    Layout.fillWidth: true
                                                    progressKey: root.progressIdentity(modelData)
                                                    initialPercent: root.cachedRenderedProgressPercent(root.progressIdentity(modelData), childProgressPercent)
                                                    percent: childProgressPercent
                                                    summary: root.progressSummary(modelData, childProgressPercent)
                                                    fillColor: root.progressFillColor(modelData)
                                                    visible: root.progressVisible(modelData)
                                                    onRenderedPercentChanged: root.recordRenderedProgressPercent(root.progressIdentity(modelData), renderedPercent)
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spacingSmall
                                visible: (modelData.actions || []).length > 0

                                Repeater {
                                    model: modelData.actions || []

                                    delegate: Button {
                                        required property var modelData
                                        text: root.displayText(modelData.label || "", "action")
                                        visible: text !== ""
                                        onClicked: {
                                            root.runAcquisitionAction(modelData, acquisitionCard.acquisitionItem)
                                        }
                                        background: Rectangle {
                                            radius: Theme.radiusSmall
                                            color: modelData.kind === "danger"
                                                   ? Theme.accentDangerSoft
                                                   : (modelData.kind === "primary"
                                                   ? Theme.accent
                                                   : Theme.backgroundCardRaised)
                                            border.color: modelData.kind === "danger"
                                                          ? Theme.accentDanger
                                                          : (modelData.kind === "primary"
                                                          ? Theme.accent
                                                          : Theme.border)
                                        }
                                        contentItem: Label {
                                            text: parent.text
                                            color: Theme.textPrimary
                                            font.pixelSize: 11
                                            font.family: Theme.fontBody
                                            horizontalAlignment: Text.AlignHCenter
                                            verticalAlignment: Text.AlignVCenter
                                        }
                                    }
                                }
                            }

                            AcquisitionProgressMeter {
                                Layout.fillWidth: true
                                progressKey: root.progressIdentity(modelData)
                                initialPercent: root.cachedRenderedProgressPercent(root.progressIdentity(modelData), acquisitionCard.itemProgressPercent)
                                percent: acquisitionCard.itemProgressPercent
                                summary: root.progressSummary(modelData, acquisitionCard.itemProgressPercent)
                                fillColor: root.progressFillColor(modelData)
                                visible: root.aggregateProgressVisible(modelData)
                                onRenderedPercentChanged: root.recordRenderedProgressPercent(root.progressIdentity(modelData), renderedPercent)
                            }
                        }
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                height: Theme.spacingXLarge
            }
        }
    }

    Dialog {
        id: acquisitionActionConfirmDialog
        modal: true
        anchors.centerIn: parent
        standardButtons: Dialog.Cancel | Dialog.Ok
        width: Math.min(root.width - 48, 420)
        onAccepted: {
            if (root.pendingAcquisitionAction) {
                root.executeAcquisitionAction(
                    root.pendingAcquisitionAction.action,
                    root.pendingAcquisitionAction.item)
            }
            root.pendingAcquisitionAction = null
        }
        onRejected: root.pendingAcquisitionAction = null

        contentItem: Label {
            id: acquisitionActionConfirmText
            width: acquisitionActionConfirmDialog.width - 48
            wrapMode: Text.WordWrap
            color: Theme.textPrimary
            font.pixelSize: 13
            font.family: Theme.fontBody
        }
    }
}
