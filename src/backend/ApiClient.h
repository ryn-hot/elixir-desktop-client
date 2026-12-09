#pragma once

#include <QObject>
#include <QNetworkAccessManager>
#include <QJsonArray>
#include <QJsonObject>
#include <QDateTime>
#include <QElapsedTimer>
#include <QList>
#include <QSet>
#include <QStringList>
#include <QTimer>
#include <QUrl>
#include <QVariant>
#include <functional>
#include <memory>

class QJsonDocument;
class QNetworkReply;

class ApiClient : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString baseUrl READ baseUrl WRITE setBaseUrl NOTIFY baseUrlChanged)
    Q_PROPERTY(QString authToken READ authToken WRITE setAuthToken NOTIFY authTokenChanged)
    Q_PROPERTY(QString accessTokenExpiresAt READ accessTokenExpiresAt WRITE setAccessTokenExpiresAt NOTIFY accessTokenExpiresAtChanged)
    Q_PROPERTY(bool hasRefreshToken READ hasRefreshToken NOTIFY refreshTokenChanged)
    Q_PROPERTY(bool refreshInFlight READ refreshInFlight NOTIFY refreshInFlightChanged)
    Q_PROPERTY(QString sessionId READ sessionId NOTIFY sessionStateChanged)
    Q_PROPERTY(QString homeId READ homeId NOTIFY sessionStateChanged)
    Q_PROPERTY(QString activeProfileId READ activeProfileId NOTIFY sessionStateChanged)
    Q_PROPERTY(QString activeProfileName READ activeProfileName NOTIFY sessionStateChanged)
    Q_PROPERTY(QString activeProfileType READ activeProfileType NOTIFY sessionStateChanged)
    Q_PROPERTY(QString homeRole READ homeRole NOTIFY sessionStateChanged)
    Q_PROPERTY(QStringList capabilities READ capabilities NOTIFY sessionStateChanged)
    Q_PROPERTY(qint64 capabilityRevision READ capabilityRevision NOTIFY sessionStateChanged)
    Q_PROPERTY(QVariantList profiles READ profiles NOTIFY profilesChanged)
    Q_PROPERTY(QVariantMap clientCapabilities READ clientCapabilities WRITE setClientCapabilities NOTIFY clientCapabilitiesChanged)
    Q_PROPERTY(QString networkType READ networkType WRITE setNetworkType NOTIFY networkTypeChanged)
    Q_PROPERTY(QVariantList extensionsInstalled READ extensionsInstalled NOTIFY extensionsCatalogChanged)
    Q_PROPERTY(QVariantList extensionsAvailable READ extensionsAvailable NOTIFY extensionsCatalogChanged)
    Q_PROPERTY(QVariantList extensionsCore READ extensionsCore NOTIFY extensionsCatalogChanged)
    Q_PROPERTY(QStringList extensionUninstallingIds READ extensionUninstallingIds NOTIFY extensionUninstallingChanged)
    Q_PROPERTY(QVariantList extensionsInstances READ extensionsInstances NOTIFY extensionsInstancesChanged)
    Q_PROPERTY(QVariantList extensionsSecrets READ extensionsSecrets NOTIFY extensionsSecretsChanged)
    Q_PROPERTY(QVariantMap extensionsPlan READ extensionsPlan NOTIFY extensionsPlanChanged)
    Q_PROPERTY(QVariantList extensionsPlanConflicts READ extensionsPlanConflicts NOTIFY extensionsPlanChanged)
    Q_PROPERTY(QString extensionsPlanId READ extensionsPlanId NOTIFY extensionsPlanChanged)
    Q_PROPERTY(QVariantMap extensionsRun READ extensionsRun NOTIFY extensionsRunChanged)
    Q_PROPERTY(QVariantList extensionsRunSteps READ extensionsRunSteps NOTIFY extensionsRunChanged)
    Q_PROPERTY(QString extensionsRunId READ extensionsRunId NOTIFY extensionsRunChanged)
    Q_PROPERTY(QVariantList extensionsRuns READ extensionsRuns NOTIFY extensionsRunsChanged)
    Q_PROPERTY(QVariantMap extensionsReconcileRun READ extensionsReconcileRun NOTIFY extensionsReconcileRunChanged)
    Q_PROPERTY(QVariantList extensionsDesiredBlueprints READ extensionsDesiredBlueprints NOTIFY extensionsDesiredBlueprintsChanged)
    Q_PROPERTY(QVariantList extensionsStatusItems READ extensionsStatusItems NOTIFY extensionsStatusSummaryChanged)
    Q_PROPERTY(int extensionsNeedsAttentionCount READ extensionsNeedsAttentionCount NOTIFY extensionsStatusSummaryChanged)
    Q_PROPERTY(QVariantMap extensionsRuntimeStatus READ extensionsRuntimeStatus NOTIFY extensionsStatusSummaryChanged)
    Q_PROPERTY(QVariantMap extensionControlSurface READ extensionControlSurface NOTIFY extensionControlSurfaceChanged)
    Q_PROPERTY(bool extensionControlLoading READ extensionControlLoading NOTIFY extensionControlLoadingChanged)
    Q_PROPERTY(QString extensionsLastRefreshedAt READ extensionsLastRefreshedAt NOTIFY extensionsLastRefreshedAtChanged)
    Q_PROPERTY(QString extensionsLastRefreshSuccessAt READ extensionsLastRefreshSuccessAt NOTIFY extensionsLastRefreshSuccessAtChanged)
    Q_PROPERTY(QString extensionsLastRefreshError READ extensionsLastRefreshError NOTIFY extensionsLastRefreshErrorChanged)
    Q_PROPERTY(QString extensionsDownloaderProfile READ extensionsDownloaderProfile NOTIFY extensionsDownloaderSettingsChanged)
    Q_PROPERTY(QString extensionsDownloaderDefaultProfile READ extensionsDownloaderDefaultProfile NOTIFY extensionsDownloaderSettingsChanged)
    Q_PROPERTY(QString extensionsDownloaderProfileSource READ extensionsDownloaderProfileSource NOTIFY extensionsDownloaderSettingsChanged)
    Q_PROPERTY(QString extensionsDownloaderProfileUpdatedAt READ extensionsDownloaderProfileUpdatedAt NOTIFY extensionsDownloaderSettingsChanged)
    Q_PROPERTY(int extensionsDownloaderPendingUpdateCount READ extensionsDownloaderPendingUpdateCount NOTIFY extensionsDownloaderSettingsChanged)
    Q_PROPERTY(QVariantList extensionsDownloaderProfileOptions READ extensionsDownloaderProfileOptions NOTIFY extensionsDownloaderSettingsChanged)
    Q_PROPERTY(QVariantList extensionsDownloaderTelemetry READ extensionsDownloaderTelemetry NOTIFY extensionsDownloaderSettingsChanged)
    Q_PROPERTY(QVariantMap networkProtectionStatus READ networkProtectionStatus NOTIFY networkProtectionChanged)
    Q_PROPERTY(QVariantMap networkProtectionWarpDisclosure READ networkProtectionWarpDisclosure NOTIFY networkProtectionChanged)
    Q_PROPERTY(QVariantMap networkProtectionWarpProfile READ networkProtectionWarpProfile NOTIFY networkProtectionChanged)
    Q_PROPERTY(QVariantMap networkProtectionWarpDiagnostics READ networkProtectionWarpDiagnostics NOTIFY networkProtectionChanged)
    Q_PROPERTY(QVariantMap networkProtectionProfiles READ networkProtectionProfiles NOTIFY networkProtectionChanged)
    Q_PROPERTY(QVariantMap networkProtectionImportResult READ networkProtectionImportResult NOTIFY networkProtectionChanged)
    Q_PROPERTY(QVariantMap networkProtectionSwitchResult READ networkProtectionSwitchResult NOTIFY networkProtectionChanged)
    Q_PROPERTY(QVariantMap networkProtectionProviderPresets READ networkProtectionProviderPresets NOTIFY networkProtectionChanged)
    Q_PROPERTY(QVariantMap networkProtectionListenPortSyncPlan READ networkProtectionListenPortSyncPlan NOTIFY networkProtectionChanged)
    Q_PROPERTY(QVariantMap downloadBrokerRoutes READ downloadBrokerRoutes NOTIFY networkProtectionChanged)
    Q_PROPERTY(bool networkProtectionLoading READ networkProtectionLoading NOTIFY networkProtectionLoadingChanged)
    Q_PROPERTY(QVariantMap liveEgressStatus READ liveEgressStatus NOTIFY liveEgressChanged)
    Q_PROPERTY(bool liveEgressLoading READ liveEgressLoading NOTIFY liveEgressLoadingChanged)
    Q_PROPERTY(QVariantMap playbackHardwareReadiness READ playbackHardwareReadiness NOTIFY playbackHardwareChanged)
    Q_PROPERTY(QVariantList playbackHardwareWarnings READ playbackHardwareWarnings NOTIFY playbackHardwareChanged)
    Q_PROPERTY(bool playbackHardwareLoading READ playbackHardwareLoading NOTIFY playbackHardwareLoadingChanged)
    Q_PROPERTY(QVariantMap animeInferenceSettings READ animeInferenceSettings NOTIFY animeInferenceSettingsChanged)
    Q_PROPERTY(bool animeInferenceSettingsLoading READ animeInferenceSettingsLoading NOTIFY animeInferenceSettingsLoadingChanged)
    Q_PROPERTY(QVariantMap marketplaceSettings READ marketplaceSettings NOTIFY marketplaceSettingsChanged)
    Q_PROPERTY(bool marketplaceSettingsLoading READ marketplaceSettingsLoading NOTIFY marketplaceSettingsLoadingChanged)
    // True while the in-flight read is only a background status poll.
    Q_PROPERTY(bool marketplaceSettingsPolling READ marketplaceSettingsPolling NOTIFY marketplaceSettingsLoadingChanged)
    Q_PROPERTY(bool marketplaceConnectionSaving READ marketplaceConnectionSaving NOTIFY marketplaceConnectionChanged)
    Q_PROPERTY(QString marketplaceConnectionNotice READ marketplaceConnectionNotice NOTIFY marketplaceConnectionChanged)
    Q_PROPERTY(QVariantMap marketplaceSearch READ marketplaceSearch NOTIFY marketplaceSearchChanged)
    Q_PROPERTY(QVariantList marketplaceSearchResults READ marketplaceSearchResults NOTIFY marketplaceSearchResultsChanged)
    Q_PROPERTY(bool marketplaceSearchLoading READ marketplaceSearchLoading NOTIFY marketplaceSearchChanged)
    Q_PROPERTY(int marketplaceSearchAvailableCount READ marketplaceSearchAvailableCount NOTIFY marketplaceSearchChanged)
    Q_PROPERTY(QVariantMap marketplaceInstallTargets READ marketplaceInstallTargets NOTIFY marketplaceInstallationChanged)
    Q_PROPERTY(QVariantMap marketplaceDirectReference READ marketplaceDirectReference NOTIFY marketplaceInstallationChanged)
    Q_PROPERTY(bool marketplaceDirectReferenceLoading READ marketplaceDirectReferenceLoading NOTIFY marketplaceInstallationChanged)
    Q_PROPERTY(QVariantMap marketplaceInstallation READ marketplaceInstallation NOTIFY marketplaceInstallationChanged)
    Q_PROPERTY(bool marketplaceInstallationLoading READ marketplaceInstallationLoading NOTIFY marketplaceInstallationChanged)
    Q_PROPERTY(QString marketplaceInstallationNotice READ marketplaceInstallationNotice NOTIFY marketplaceInstallationChanged)
    Q_PROPERTY(bool marketplaceInstallationHasOriginalStart READ marketplaceInstallationHasOriginalStart NOTIFY marketplaceInstallationChanged)
    Q_PROPERTY(bool marketplaceInstallationHasOriginalAction READ marketplaceInstallationHasOriginalAction NOTIFY marketplaceInstallationChanged)
    Q_PROPERTY(QVariantMap playbackAdminDiagnostics READ playbackAdminDiagnostics NOTIFY playbackAdminDiagnosticsChanged)
    Q_PROPERTY(bool playbackAdminDiagnosticsLoading READ playbackAdminDiagnosticsLoading NOTIFY playbackAdminDiagnosticsLoadingChanged)
    Q_PROPERTY(QVariantMap playbackInteractionPreferences READ playbackInteractionPreferences NOTIFY playbackInteractionPreferencesChanged)
    Q_PROPERTY(QVariantList mediaSegmentJobs READ mediaSegmentJobs NOTIFY mediaSegmentJobsChanged)
    Q_PROPERTY(bool mediaSegmentJobsLoading READ mediaSegmentJobsLoading NOTIFY mediaSegmentJobsLoadingChanged)
    Q_PROPERTY(bool mediaSegmentWorkerRunning READ mediaSegmentWorkerRunning NOTIFY mediaSegmentWorkerRunningChanged)
    Q_PROPERTY(QVariantList mediaSegmentCandidates READ mediaSegmentCandidates NOTIFY mediaSegmentCandidatesChanged)
    Q_PROPERTY(bool mediaSegmentCandidatesLoading READ mediaSegmentCandidatesLoading NOTIFY mediaSegmentCandidatesLoadingChanged)
    Q_PROPERTY(QVariantList mediaInteractionLibraries READ mediaInteractionLibraries NOTIFY mediaInteractionLibrariesChanged)
    Q_PROPERTY(bool mediaInteractionLibrariesLoading READ mediaInteractionLibrariesLoading NOTIFY mediaInteractionLibrariesLoadingChanged)
    Q_PROPERTY(QVariantMap mediaFindResult READ mediaFindResult NOTIFY mediaFindResultChanged)
    Q_PROPERTY(bool mediaFindLoading READ mediaFindLoading NOTIFY mediaFindLoadingChanged)
    Q_PROPERTY(QVariantMap mediaManagerPreferences READ mediaManagerPreferences NOTIFY mediaManagerPreferencesChanged)
    Q_PROPERTY(QVariantMap mediaAddResult READ mediaAddResult NOTIFY mediaAddResultChanged)
    Q_PROPERTY(bool mediaAddLoading READ mediaAddLoading NOTIFY mediaAddLoadingChanged)
    Q_PROPERTY(QVariantMap mediaScopePreview READ mediaScopePreview NOTIFY mediaScopePreviewChanged)
    Q_PROPERTY(bool mediaScopePreviewLoading READ mediaScopePreviewLoading NOTIFY mediaScopePreviewLoadingChanged)
    Q_PROPERTY(QVariantMap mediaAcquisitionStatus READ mediaAcquisitionStatus NOTIFY mediaAcquisitionChanged)
    Q_PROPERTY(QVariantList mediaAcquisitionItems READ mediaAcquisitionItems NOTIFY mediaAcquisitionChanged)
    Q_PROPERTY(int mediaAcquisitionActiveCount READ mediaAcquisitionActiveCount NOTIFY mediaAcquisitionChanged)
    Q_PROPERTY(int mediaAcquisitionDownloadingCount READ mediaAcquisitionDownloadingCount NOTIFY mediaAcquisitionChanged)
    Q_PROPERTY(int mediaAcquisitionNeedsAttentionCount READ mediaAcquisitionNeedsAttentionCount NOTIFY mediaAcquisitionChanged)
    Q_PROPERTY(QVariantList acquisitionReviewReleases READ acquisitionReviewReleases NOTIFY acquisitionReviewChanged)
    Q_PROPERTY(QVariantMap acquisitionReviewDetail READ acquisitionReviewDetail NOTIFY acquisitionReviewDetailChanged)
    Q_PROPERTY(QVariantMap acquisitionSubscriptionCoverage READ acquisitionSubscriptionCoverage NOTIFY acquisitionSubscriptionCoverageChanged)
    Q_PROPERTY(bool acquisitionReviewLoading READ acquisitionReviewLoading NOTIFY acquisitionReviewLoadingChanged)
    Q_PROPERTY(bool signInKeptUnanswered READ signInKeptUnanswered NOTIFY signInKeptUnansweredChanged)

public:
    explicit ApiClient(QObject *parent = nullptr);

    QString baseUrl() const;
    void setBaseUrl(const QString &value);

    QString authToken() const;
    void setAuthToken(const QString &value);

    QString accessTokenExpiresAt() const;
    void setAccessTokenExpiresAt(const QString &value);
    Q_INVOKABLE bool accessTokenExpired(int skewSeconds = 0) const;
    Q_INVOKABLE bool accessTokenNearExpiry(int skewSeconds = 60) const;
    Q_INVOKABLE void expireAuth(const QString &message = QString());

    QString refreshToken() const;
    void setRefreshToken(const QString &value);
    bool hasRefreshToken() const;
    bool refreshInFlight() const;
    QString sessionId() const;
    QString homeId() const;
    QString activeProfileId() const;
    QString activeProfileName() const;
    QString activeProfileType() const;
    QString homeRole() const;
    QStringList capabilities() const;
    qint64 capabilityRevision() const;
    QVariantMap sessionState() const;
    void setSessionState(const QVariantMap &state);
    QVariantList profiles() const;

    QVariantMap clientCapabilities() const;
    void setClientCapabilities(const QVariantMap &value);

    QString networkType() const;
    void setNetworkType(const QString &value);

    QVariantList extensionsInstalled() const;
    QVariantList extensionsAvailable() const;
    QVariantList extensionsCore() const;
    QStringList extensionUninstallingIds() const;
    QString extensionsLastRefreshedAt() const;
    QString extensionsLastRefreshSuccessAt() const;
    QString extensionsLastRefreshError() const;
    QVariantList extensionsInstances() const;
    QVariantList extensionsSecrets() const;
    QVariantMap extensionsPlan() const;
    QVariantList extensionsPlanConflicts() const;
    QString extensionsPlanId() const;
    QVariantMap extensionsRun() const;
    QVariantList extensionsRunSteps() const;
    QString extensionsRunId() const;
    QVariantList extensionsRuns() const;
    QVariantMap extensionsReconcileRun() const;
    QVariantList extensionsDesiredBlueprints() const;
    QVariantList extensionsStatusItems() const;
    int extensionsNeedsAttentionCount() const;
    QVariantMap extensionsRuntimeStatus() const;
    QVariantMap extensionControlSurface() const;
    bool extensionControlLoading() const;
    QString extensionsDownloaderProfile() const;
    QString extensionsDownloaderDefaultProfile() const;
    QString extensionsDownloaderProfileSource() const;
    QString extensionsDownloaderProfileUpdatedAt() const;
    int extensionsDownloaderPendingUpdateCount() const;
    QVariantList extensionsDownloaderProfileOptions() const;
    QVariantList extensionsDownloaderTelemetry() const;
    QVariantMap networkProtectionStatus() const;
    QVariantMap networkProtectionWarpDisclosure() const;
    QVariantMap networkProtectionWarpProfile() const;
    QVariantMap networkProtectionWarpDiagnostics() const;
    QVariantMap networkProtectionProfiles() const;
    QVariantMap networkProtectionImportResult() const;
    QVariantMap networkProtectionSwitchResult() const;
    QVariantMap networkProtectionProviderPresets() const;
    QVariantMap networkProtectionListenPortSyncPlan() const;
    QVariantMap downloadBrokerRoutes() const;
    bool networkProtectionLoading() const;
    QVariantMap liveEgressStatus() const;
    bool liveEgressLoading() const;
    QVariantMap playbackHardwareReadiness() const;
    QVariantList playbackHardwareWarnings() const;
    bool playbackHardwareLoading() const;
    QVariantMap animeInferenceSettings() const;
    bool animeInferenceSettingsLoading() const;
    QVariantMap marketplaceSettings() const;
    bool marketplaceSettingsLoading() const;
    bool marketplaceSettingsPolling() const;
    bool marketplaceConnectionSaving() const;
    QString marketplaceConnectionNotice() const;
    QVariantMap marketplaceSearch() const;
    QVariantList marketplaceSearchResults() const;
    bool marketplaceSearchLoading() const;
    int marketplaceSearchAvailableCount() const;
    QVariantMap marketplaceInstallTargets() const;
    QVariantMap marketplaceDirectReference() const;
    bool marketplaceDirectReferenceLoading() const;
    QVariantMap marketplaceInstallation() const;
    bool marketplaceInstallationLoading() const;
    QString marketplaceInstallationNotice() const;
    bool marketplaceInstallationHasOriginalStart() const;
    bool marketplaceInstallationHasOriginalAction() const;
    QVariantMap playbackAdminDiagnostics() const;
    bool playbackAdminDiagnosticsLoading() const;
    QVariantMap playbackInteractionPreferences() const;
    QVariantList mediaSegmentJobs() const;
    bool mediaSegmentJobsLoading() const;
    bool mediaSegmentWorkerRunning() const;
    QVariantList mediaSegmentCandidates() const;
    bool mediaSegmentCandidatesLoading() const;
    QVariantList mediaInteractionLibraries() const;
    bool mediaInteractionLibrariesLoading() const;
    QVariantMap mediaFindResult() const;
    bool mediaFindLoading() const;
    QVariantMap mediaManagerPreferences() const;
    QVariantMap mediaAddResult() const;
    bool mediaAddLoading() const;
    QVariantMap mediaScopePreview() const;
    bool mediaScopePreviewLoading() const;
    QVariantMap mediaAcquisitionStatus() const;
    QVariantList mediaAcquisitionItems() const;
    int mediaAcquisitionActiveCount() const;
    int mediaAcquisitionDownloadingCount() const;
    int mediaAcquisitionNeedsAttentionCount() const;
    QVariantList acquisitionReviewReleases() const;
    QVariantMap acquisitionReviewDetail() const;
    QVariantMap acquisitionSubscriptionCoverage() const;
    bool acquisitionReviewLoading() const;

    Q_INVOKABLE void login(const QString &email, const QString &password);
    Q_INVOKABLE void signup(const QString &email, const QString &password, const QString &setupCode = QString());
    Q_INVOKABLE void restoreSession();
    Q_INVOKABLE void refreshAuth();
    Q_INVOKABLE void logout();
    // Forgets the sign-in on this computer at once (logoutCompleted comes before this returns),
    // then tells the server in the background, giving up after timeoutMs (1000 to 30000).
    // serverToldOfSignOut reports how that went; it is not sent when there was no sign-in.
    Q_INVOKABLE void signOutTellingServer(int timeoutMs);
    Q_INVOKABLE void fetchProfiles();
    Q_INVOKABLE void selectProfile(const QString &profileId, const QString &pin = QString());
    Q_INVOKABLE void startPasswordReset(const QString &email);
    Q_INVOKABLE void completePasswordReset(const QString &token, const QString &newPassword);
    Q_INVOKABLE void fetchLibrary();
    Q_INVOKABLE void fetchMediaDetails(const QString &mediaItemId);
    Q_INVOKABLE void analyzeMediaSegments(
        const QString &mediaItemId,
        const QString &itemType,
        bool force = false);
    Q_INVOKABLE void fetchItemMediaSegments(
        const QString &mediaItemId,
        const QString &itemType);
    Q_INVOKABLE void disableMediaSegment(
        const QString &segmentId,
        const QString &reason = QString());
    Q_INVOKABLE void deleteLibraryItem(const QString &mediaItemId, bool stopTracking = false);
    Q_INVOKABLE void deleteLibraryItemWithAction(const QString &mediaItemId, const QString &ownerReleaseAction, bool bestEffort = false);
    Q_INVOKABLE void deleteEpisode(const QString &episodeId, bool blockInElixir = false);
    Q_INVOKABLE void restoreEpisode(const QString &episodeId);
    Q_INVOKABLE void restoreBlockedEpisodes(const QString &mediaItemId);
    Q_INVOKABLE void fetchSeasons(const QString &seriesId);
    Q_INVOKABLE void fetchSeasonDetail(const QString &seasonId);
    Q_INVOKABLE void fetchEpisodes(const QString &seasonId);
    // The numbers and names of a season's episodes, for a card that says which episode a series
    // stopped in. The same request as fetchEpisodes, kept apart from it: the answer comes on
    // episodeNamesReceived alone, and a failure reaches no shared signal (requestFailed,
    // requestFailedDetailed), so no other screen takes it for its own. A request ticket still
    // hears of the failure.
    Q_INVOKABLE void fetchEpisodeNames(const QString &seasonId);
    Q_INVOKABLE void startPlayback(const QString &mediaItemId, const QString &preferredFileId);
    Q_INVOKABLE void startEpisodePlayback(const QString &mediaItemId, const QString &episodeId);
    Q_INVOKABLE void retryLastPlayback();
    Q_INVOKABLE void retryLastPlaybackFrom(double seconds);
    Q_INVOKABLE void retryLastPlaybackWithLowerQuality(double seconds, int maxBitrateBps);
    Q_INVOKABLE void seekPlayback(const QString &sessionId, double seconds, bool prepareBitmap = false);
    Q_INVOKABLE void preparePlaybackBitmapSeek(const QString &sessionId, double seconds);
    Q_INVOKABLE void requestPlaybackSubtitleTracks(const QString &sessionId);
    Q_INVOKABLE void requestPlaybackTimeline(const QString &sessionId);
    Q_INVOKABLE void requestPlaybackTimelinePage(
        const QString &sessionId, const QString &revision, const QString &page);
    Q_INVOKABLE void searchPlaybackSubtitles(const QString &sessionId, const QString &language);
    Q_INVOKABLE void downloadPlaybackSubtitle(const QString &sessionId, const QString &resultId);
    Q_INVOKABLE void startPlaybackSubtitleTiming(
        const QString &sessionId, const QString &trackId, const QString &mediaRevision,
        int audioStreamIndex = -1);
    Q_INVOKABLE void requestPlaybackSubtitleTiming(const QString &sessionId, const QString &jobId);
    Q_INVOKABLE void cancelPlaybackSubtitleTiming(const QString &sessionId, const QString &jobId);
    Q_INVOKABLE void applyPlaybackSubtitleTiming(const QString &sessionId, const QString &jobId);
    Q_INVOKABLE void selectPlaybackSubtitle(
        const QString &sessionId, const QString &trackId, const QString &mediaRevision,
        double position, bool paused, int audioStreamIndex = -1, bool prepareBitmap = false);
    Q_INVOKABLE void pollSession(const QString &sessionId);
    Q_INVOKABLE void heartbeatSession(const QString &sessionId);
    Q_INVOKABLE void reportPlaybackProgress(
        const QString &sessionId,
        double positionSeconds,
        double durationSeconds = -1.0,
        bool paused = false,
        const QString &eventType = QString(),
        const QVariantMap &progressMetadata = QVariantMap());
    Q_INVOKABLE void endSession(
        const QString &sessionId,
        double positionSeconds = -1.0,
        double durationSeconds = -1.0,
        const QString &eventType = QString());
    bool endSessionBlocking(const QString &sessionId, int timeoutMs = 1500);
    Q_INVOKABLE void runScan(bool forceMetadata);
    Q_INVOKABLE void fetchReviewQueue(const QString &status, int limit, int offset);
    Q_INVOKABLE void fetchReviewQueueDetail(const QString &reviewId);
    Q_INVOKABLE void applyReviewMatch(const QString &reviewId, const QString &libraryType, const QVariantMap &externalIds, const QString &normalizedKey = QString());
    Q_INVOKABLE void fetchExtensionsCatalog();
    Q_INVOKABLE void refreshExtensionsCatalog();
    Q_INVOKABLE void installExtension(const QString &downloadUrl);
    Q_INVOKABLE void installExtensionSource(const QString &downloadUrl, const QString &packagePath = QString());
    Q_INVOKABLE void enableExtension(const QString &extensionId);
    Q_INVOKABLE void disableExtension(const QString &extensionId);
    Q_INVOKABLE void uninstallExtension(const QString &extensionId);
    // A marketplace install (`elx:` id, including a stack and all its parts).
    Q_INVOKABLE void uninstallMarketplaceExtension(const QString &extensionId);
    // Runs a stack's automatic setup again after it failed.
    Q_INVOKABLE void retryExtensionSetup(const QString &extensionId);
    Q_INVOKABLE void fetchExtensionInstances(const QString &extensionId = QString());
    Q_INVOKABLE void createExtensionInstance(const QString &extensionId, const QString &instanceName, const QString &configJson);
    Q_INVOKABLE void updateExtensionInstanceConfig(const QString &instanceId, const QString &configJson);
    Q_INVOKABLE void setExtensionInstanceEnabled(const QString &instanceId, bool enabled);
    Q_INVOKABLE void deleteExtensionInstance(const QString &instanceId);
    Q_INVOKABLE void rollbackExtensionInstance(const QString &instanceId);
    Q_INVOKABLE void createSecret(const QString &scope, const QString &scopeId, const QString &key, const QString &value, bool rotatable = false);
    Q_INVOKABLE void createInstanceSecret(const QString &instanceId, const QString &key, const QString &value, bool rotatable = false);
    Q_INVOKABLE void fetchInstanceSecrets(const QString &instanceId = QString());
    Q_INVOKABLE void rotateSecret(const QString &secretId, const QString &value = QString());
    Q_INVOKABLE void applyBlueprintPlan(const QString &blueprintId, const QString &paramsJson = QString());
    Q_INVOKABLE void confirmExtensionsPlan(const QString &planId);
    Q_INVOKABLE void cancelExtensionsPlan(const QString &planId);
    Q_INVOKABLE void fetchExtensionRunDetail(const QString &runId);
    Q_INVOKABLE void fetchExtensionRuns(int limit = 20);
    Q_INVOKABLE void clearExtensionRuns();
    Q_INVOKABLE void fetchLatestReconcileRun();
    Q_INVOKABLE void reconcileNow();
    Q_INVOKABLE void resetExtensionsRuntime();
    Q_INVOKABLE void fetchDesiredBlueprints(const QString &applied = QString());
    Q_INVOKABLE void clearDesiredBlueprints(const QString &applied = QString());
    Q_INVOKABLE void fetchExtensionStatusSummary();
    Q_INVOKABLE void fetchExtensionControlSurface(const QString &extensionId);
    Q_INVOKABLE void fetchExtensionControlSurfaceForInstance(
        const QString &extensionId, const QString &instanceId);
    Q_INVOKABLE void updateExtensionControlSurfaceSettings(const QString &extensionId, const QVariantMap &values);
    Q_INVOKABLE void updateExtensionControlSurfaceSettingsForInstance(
        const QString &extensionId, const QString &instanceId,
        const QVariantMap &values);
    Q_INVOKABLE void invokeExtensionControlAction(
        const QString &extensionId,
        const QString &actionId,
        const QVariantMap &params = QVariantMap());
    Q_INVOKABLE void invokeExtensionControlActionForInstance(
        const QString &extensionId, const QString &instanceId,
        const QString &actionId, const QVariantMap &params = QVariantMap());
    Q_INVOKABLE void startExtensionAccountSetup(
        const QString &extensionId, const QString &instanceId);
    Q_INVOKABLE void checkExtensionAccountSetup(
        const QString &extensionId, const QString &instanceId,
        const QString &setupId);
    Q_INVOKABLE void fetchDownloaderProfile();
    Q_INVOKABLE void updateDownloaderProfile(const QString &profile);
    Q_INVOKABLE void fetchNetworkProtectionStatus();
    Q_INVOKABLE void fetchNetworkProtectionProfiles();
    Q_INVOKABLE void fetchNetworkProtectionWarpDisclosure();
    Q_INVOKABLE void fetchNetworkProtectionWarpDiagnostics();
    Q_INVOKABLE void fetchNetworkProtectionProviderPresets();
    Q_INVOKABLE void fetchNetworkProtectionListenPortSyncPlan();
    Q_INVOKABLE void fetchLiveEgressStatus();
    Q_INVOKABLE void updateLiveEgressPolicy(
        const QString &scopeType,
        const QString &scopeId,
        const QString &mode,
        const QString &policyId,
        bool allowFallback,
        qint64 expectedRevision);
    Q_INVOKABLE void applyNetworkProtectionListenPortSync();
    Q_INVOKABLE void fetchPlaybackHardwareReadiness(bool diagnostics = false);
    Q_INVOKABLE void fetchPlaybackHardwareWarnings();
    Q_INVOKABLE void refreshPlaybackHardwareStatus(bool diagnostics = false);
    Q_INVOKABLE void fetchAnimeInferenceSettings();
    Q_INVOKABLE void setAnimeInferenceSlowHardwareEnabled(bool enabled);
    Q_INVOKABLE void fetchMarketplaceSettings();
    Q_INVOKABLE void pollMarketplaceSettings();
    Q_INVOKABLE void retryMarketplaceConnection();
    Q_INVOKABLE void saveMarketplaceSettings(const QVariantMap &preferences);
    Q_INVOKABLE void saveMarketplaceWireguard(const QString &config);
    Q_INVOKABLE void saveMarketplaceProviderSetup(bool enabled, const QString &consentVersion);
    Q_INVOKABLE void startMarketplaceSearch(const QString &text, const QStringList &tags, const QString &cursor = QString(), bool prepareCatalog = false);
    Q_INVOKABLE void pollMarketplaceSearch();
    Q_INVOKABLE void acceptMarketplaceSearchResults();
    Q_INVOKABLE void clearMarketplaceSearch();
    Q_INVOKABLE void fetchMarketplaceInstallTargets(const QString &extensionId, const QVariantMap &cursor = QVariantMap());
    Q_INVOKABLE void previewMarketplaceDirectReference(const QString &publicationJson);
    Q_INVOKABLE void clearMarketplaceDirectReference();
    Q_INVOKABLE void fetchMarketplaceDirectInstallTargets(const QVariantMap &cursor = QVariantMap());
    Q_INVOKABLE void startMarketplaceDirectInstallation(const QString &name, const QString &instanceId, bool acceptUnqualified);
    Q_INVOKABLE void fetchCurrentMarketplaceInstallation();
    Q_INVOKABLE void pollMarketplaceInstallation();
    void clearMarketplaceInstallation();
    Q_INVOKABLE void startMarketplaceInstallation(const QString &extensionId, const QString &releaseId, const QString &name, const QString &instanceId = QString());
    Q_INVOKABLE void retryMarketplaceInstallationStart();
    Q_INVOKABLE void approveMarketplaceInstallation(bool automaticUpdates);
    Q_INVOKABLE void submitMarketplaceInstallationSetup(const QVariantMap &credentials);
    Q_INVOKABLE void activateMarketplaceInstallation();
    Q_INVOKABLE void cancelMarketplaceInstallation();
    Q_INVOKABLE void retryMarketplaceInstallationStage();
    Q_INVOKABLE void retryMarketplaceInstallationAction();
    Q_INVOKABLE void fetchPlaybackAdminDiagnostics();
    Q_INVOKABLE void stopPlaybackAdminSession(const QString &sessionId);
    // Like stopPlaybackAdminSession, but a 401 that survives a renewed sign-in means the
    // playback session is gone, not the sign-in: playbackSessionAlreadyEnded instead of a
    // sign-out. A 401 with no way to renew is an ordinary failure, also without a sign-out.
    Q_INVOKABLE void stopPlaybackSessionIfStillThere(const QString &sessionId);
    Q_INVOKABLE void applyFirstRunDownloadSetup(const QString &choice);
    Q_INVOKABLE void createCloudflareWarpProfile();
    Q_INVOKABLE void resetCloudflareWarpProfile(bool recreate = true);
    Q_INVOKABLE void importWireGuardProfile(const QString &name, const QString &config);
    Q_INVOKABLE void importWireGuardProfileWithOptions(
        const QString &name,
        const QString &config,
        const QString &provider,
        int forwardedPort = 0,
        const QString &forwardedPortProtocol = QString(),
        const QString &forwardedPortSource = QString());
    Q_INVOKABLE void importOpenVpnProfile(
        const QString &name,
        const QString &config,
        const QString &username = QString(),
        const QString &password = QString());
    Q_INVOKABLE void importOpenVpnProfileWithOptions(
        const QString &name,
        const QString &config,
        const QString &username = QString(),
        const QString &password = QString(),
        const QString &provider = QString(),
        int forwardedPort = 0,
        const QString &forwardedPortProtocol = QString(),
        const QString &forwardedPortSource = QString());
    // These two overwrite the saved profile profileId instead of adding a new one. They send
    // what the matching ...WithOptions call sends, plus profileId, and take the answer the
    // same way. The OpenVPN password is sent as typed, not trimmed.
    Q_INVOKABLE void replaceWireGuardProfile(
        const QString &profileId,
        const QString &name,
        const QString &config,
        const QString &provider,
        int forwardedPort,
        const QString &forwardedPortProtocol,
        const QString &forwardedPortSource);
    Q_INVOKABLE void replaceOpenVpnProfile(
        const QString &profileId,
        const QString &name,
        const QString &config,
        const QString &username,
        const QString &password,
        const QString &provider,
        int forwardedPort,
        const QString &forwardedPortProtocol,
        const QString &forwardedPortSource);
    Q_INVOKABLE void switchNetworkProtectionProfile(const QString &targetProfileId, bool apply = true);
    Q_INVOKABLE void fetchDownloadBrokerRoutes();
    Q_INVOKABLE void updateDownloadBrokerRoute(const QString &logicalId, const QString &bindingKind);
    Q_INVOKABLE void updateDownloadBrokerRouteForOwner(
        const QString &logicalId,
        const QString &bindingKind,
        const QString &ownerId);
    // The server replaces a route's whole binding on every change, so this one also sends back
    // the route's folder, category, network profile and pinned provider from keep.
    Q_INVOKABLE void updateDownloadBrokerRouteKeeping(
        const QString &logicalId,
        const QString &bindingKind,
        const QString &ownerId,
        const QVariantMap &keep);
    Q_INVOKABLE void findMedia(
        const QString &query,
        const QString &mediaType,
        const QVariantList &providerIds = QVariantList());
    Q_INVOKABLE void addMediaToManager(
        const QString &mediaType,
        const QVariantMap &item,
        const QString &managerProviderId = QString(),
        const QVariantMap &options = QVariantMap());
    Q_INVOKABLE void addMediaToAcquisition(
        const QString &mediaType,
        const QVariantMap &item,
        const QVariantMap &options = QVariantMap());
    Q_INVOKABLE void fetchFindMediaScopePreview(
        const QString &mediaType,
        const QVariantMap &item,
        const QString &sourceProviderId = QString());
    Q_INVOKABLE void addScopedMediaFromFind(
        const QString &mediaType,
        const QVariantMap &item,
        const QString &sourceProviderId,
        const QVariantMap &scope,
        const QString &routePolicy = QString(),
        const QVariantMap &animeAudioPreference = QVariantMap());
    Q_INVOKABLE void fetchManagerPreferences();
    Q_INVOKABLE void fetchPlaybackInteractionPreferences();
    Q_INVOKABLE void updatePlaybackInteractionPreferences(const QVariantMap &preferences);
    Q_INVOKABLE void fetchMediaSegmentJobs(
        const QString &status = QString(),
        const QString &providerKind = QString(),
        const QString &jobType = QString(),
        int limit = 30);
    Q_INVOKABLE void runMediaSegmentWorker();
    Q_INVOKABLE void fetchMediaSegmentCandidates(
        const QString &validationState = QString(),
        const QString &providerKind = QString(),
        bool lowConfidence = true,
        int limit = 30);
    Q_INVOKABLE void fetchMediaInteractionLibraries();
    Q_INVOKABLE void updateMediaInteractionLibrarySettings(
        const QString &sourceConfigId,
        const QVariantMap &settings);
    Q_INVOKABLE void updateMediaItemWatchState(
        const QString &mediaItemId,
        const QString &itemType,
        const QString &action,
        int durationSeconds = 0);
    // Reads the watched flag and resume position of one movie or episode. Changes nothing held
    // here; the answer comes on mediaWatchStateReceived.
    Q_INVOKABLE void fetchMediaItemWatchState(const QString &itemType, const QString &mediaItemId);
    Q_INVOKABLE void cancelMediaSegmentJob(
        const QString &jobId,
        const QString &reason = QString());
    Q_INVOKABLE void retryMediaSegmentJob(
        const QString &jobId,
        const QString &reason = QString());
    Q_INVOKABLE void updateManagerPreferences(
        const QString &movieProviderId,
        const QString &seriesProviderId,
        const QString &animeProviderId,
        const QString &movieSourceProviderId = QString(),
        const QString &seriesSourceProviderId = QString(),
        const QString &animeSourceProviderId = QString(),
        const QVariantMap &languagePreference = QVariantMap());
    Q_INVOKABLE void updateStreamHttpEgressPolicy(const QString &policy);
    Q_INVOKABLE void fetchMediaAcquisition(int limit = 12);
    Q_INVOKABLE void findAnotherRelease(const QString &intentId);
    Q_INVOKABLE void retryAcquisitionRequest(
        const QString &subscriptionId,
        const QString &reason = QString());
    Q_INVOKABLE void cancelAcquisitionSubscription(
        const QString &subscriptionId,
        const QString &mode = QString(),
        const QString &reason = QString(),
        bool deleteFiles = false);
    Q_INVOKABLE void fetchAcquisitionReleases(
        const QString &state = QString(),
        const QString &subscriptionId = QString(),
        int limit = 50);
    Q_INVOKABLE void fetchAcquisitionRelease(const QString &releaseId);
    Q_INVOKABLE void fetchAcquisitionSubscriptionCoverage(const QString &subscriptionId);
    Q_INVOKABLE void inspectAcquisitionRelease(const QString &releaseId, const QVariantMap &request);
    Q_INVOKABLE void approveAcquisitionRelease(const QString &releaseId, const QVariantMap &request);
    Q_INVOKABLE void rejectAcquisitionRelease(const QString &releaseId, const QVariantMap &request);
    Q_INVOKABLE void retryAcquisitionRelease(const QString &releaseId, const QVariantMap &request);

signals:
    void baseUrlChanged();
    void authTokenChanged();
    // Told while a sign-in that is ending still holds, with its server: at a sign-out, when the
    // sign-in is forgotten, at a change of server or of profile. A part that must tell the server
    // something under that sign-in does it here.
    void signInEnding();
    void accessTokenExpiresAtChanged();
    void refreshTokenChanged();
    void refreshInFlightChanged();
    void sessionStateChanged();
    void profilesChanged();
    void clientCapabilitiesChanged();
    void networkTypeChanged();
    void extensionsCatalogChanged();
    void extensionUninstallingChanged();
    void extensionUninstalled(const QString &extensionId, const QString &name);
    void extensionsInstancesChanged();
    void extensionsSecretsChanged();
    void extensionsPlanChanged();
    void extensionsRunChanged();
    void extensionsRunsChanged();
    void extensionsReconcileRunChanged();
    void extensionsDesiredBlueprintsChanged();
    void extensionsStatusSummaryChanged();
    void extensionControlSurfaceChanged();
    void extensionControlLoadingChanged();
    void extensionsLastRefreshedAtChanged();
    void extensionsLastRefreshSuccessAtChanged();
    void extensionsLastRefreshErrorChanged();
    void extensionsDownloaderSettingsChanged();
    void networkProtectionChanged();
    void networkProtectionLoadingChanged();
    void liveEgressChanged();
    void liveEgressLoadingChanged();
    void playbackHardwareChanged();
    void playbackHardwareLoadingChanged();
    void animeInferenceSettingsChanged();
    void animeInferenceSettingsLoadingChanged();
    void marketplaceSettingsChanged();
    void marketplaceSettingsLoadingChanged();
    void marketplaceSettingsSaved();
    void marketplaceConnectionChanged();
    void marketplaceSearchChanged();
    void marketplaceSearchResultsChanged();
    void marketplaceInstallationChanged();
    void playbackAdminDiagnosticsChanged();
    void playbackAdminDiagnosticsLoadingChanged();
    void playbackInteractionPreferencesChanged();
    void mediaSegmentJobsChanged();
    void mediaSegmentJobsLoadingChanged();
    void mediaSegmentWorkerRunningChanged();
    void mediaSegmentCandidatesChanged();
    void mediaSegmentCandidatesLoadingChanged();
    void mediaInteractionLibrariesChanged();
    void mediaInteractionLibrariesLoadingChanged();
    void mediaInteractionLibrarySettingsUpdated(const QString &sourceConfigId, const QVariantMap &library);
    void mediaSegmentJobActionCompleted(const QString &jobId, const QString &action, const QVariantMap &job);
    void mediaSegmentWorkerRunCompleted(const QVariantMap &summary);
    void mediaSegmentAnalysisCompleted(const QString &mediaItemId, const QVariantMap &summary);
    void itemMediaSegmentsReceived(
        const QString &mediaItemId,
        const QString &itemType,
        const QVariantMap &segments);
    void mediaSegmentDisabled(const QString &segmentId, const QVariantMap &result);
    void mediaWatchStateUpdated(
        const QString &mediaItemId,
        const QString &itemType,
        const QString &action,
        const QVariantMap &playbackState);
    void mediaWatchStateReceived(
        const QString &mediaItemId,
        const QString &itemType,
        const QVariantMap &playbackState);
    void mediaFindResultChanged();
    void mediaFindLoadingChanged();
    void mediaManagerPreferencesChanged();
    void mediaAddResultChanged();
    void mediaAddLoadingChanged();
    void mediaScopePreviewChanged();
    void mediaScopePreviewLoadingChanged();
    void mediaAcquisitionChanged();
    void acquisitionReviewChanged();
    void acquisitionReviewDetailChanged();
    void acquisitionSubscriptionCoverageChanged();
    void acquisitionReviewLoadingChanged();
    void acquisitionReviewActionCompleted(const QString &releaseId, const QString &action, const QVariantMap &detail);
    void extensionsRuntimeResetCompleted(const QString &status, const QString &message);
    void extensionControlActionCompleted(
        const QString &extensionId,
        const QString &actionId,
        const QString &message);
    void extensionControlSettingsUpdated(
        const QString &extensionId,
        const QString &instanceId,
        const QStringList &fieldIds);
    void extensionAccountSetupStarted(
        const QString &extensionId, const QString &instanceId,
        const QString &setupId, const QString &configureUrl);
    void extensionAccountSetupStatusReceived(
        const QString &extensionId, const QString &instanceId,
        const QString &setupId, bool completed);
    void extensionAccountSetupCompleted(
        const QString &extensionId, const QString &instanceId,
        const QString &setupId);
    void secretRotated(const QString &secretId, const QString &value);
    void desiredBlueprintsCleared(int deleted);
    void runsCleared(int deleted);

    void loginSucceeded();
    void loginFailed(const QString &error);
    void sessionRestored();
    void sessionRestoreFailed(const QString &error);
    void logoutCompleted();
    // told is true for a 2xx answer or a 401; otherwise problem says why in a few words.
    void serverToldOfSignOut(bool told, const QString &problem);
    void playbackSessionAlreadyEnded(const QString &sessionId);
    void profilesReceived(const QVariantList &profiles);
    void profileSelected(const QString &profileId);
    void authExpired(const QString &message);
    void passwordResetStarted(const QString &token, const QString &expiresAt);
    void passwordResetCompleted();
    void passwordResetFailed(const QString &error);
    void libraryReceived(const QVariantList &items);
    void mediaDetailsReceived(const QVariantMap &details);
    void mediaItemDeleted(const QString &mediaItemId, const QVariantMap &result);
    void episodeDeleted(const QString &episodeId, const QVariantMap &result);
    void episodeRestored(const QString &episodeId, const QVariantMap &result);
    void blockedEpisodesRestored(const QString &mediaItemId, const QVariantMap &result);
    void seasonsReceived(const QString &seriesId, const QVariantList &seasons);
    void seasonDetailReceived(const QString &seasonId, const QVariantMap &detail);
    void episodesReceived(const QString &seasonId, const QVariantList &episodes);
    // One map per episode of the season: id, season, episode, absolute (0 when there is none), title
    // (on one line; empty when the episode has none).
    void episodeNamesReceived(const QString &seasonId, const QVariantList &episodes);
    void playbackStarted(const QVariantMap &info);
    void playbackExtrasReceived(
        const QString &sessionId, const QString &operation, const QVariantMap &data);
    void playbackExtrasFailed(
        const QString &sessionId, const QString &operation, const QString &message);
    void playbackFailed(const QVariantMap &error);
    void sessionPolled(const QVariantMap &info);
    void seekCompleted(const QString &sessionId, double positionSeconds);
    void seekFailed(const QString &sessionId, const QString &error, double seconds);
    void bitmapSeekPreparationRequired(const QString &sessionId, double seconds);
    void scanCompleted();
    void reviewQueueReceived(const QVariantList &items);
    void reviewDetailReceived(const QVariantMap &detail);
    void reviewApplied(const QString &reviewId);
    void requestFailed(const QString &endpoint, const QString &error);
    void requestFailedDetailed(const QString &endpoint, const QVariantMap &error);
    // A seek, heartbeat or progress report was refused again after the sign-in was renewed: the
    // server no longer holds this playback. Nobody is signed out; a seek also tells seekFailed.
    void playbackSessionGone(const QString &sessionId);

private:
    using SuccessHandler = std::function<void(const QJsonDocument &)>;
    using ErrorHandler = std::function<void(const QString &)>;

    struct AccountRequest;
    struct PendingRequest {
        QString method;
        QString path;
        QJsonObject body;
        SuccessHandler onSuccess;
        ErrorHandler onError;
        bool allowNonJson = false;
        bool attachAuthorization = true;
        // Whether this sending really carried a sign-in. Set each time the request is sent, so a
        // request sent again after a renewal records the sending that was answered. Only the
        // refusal of a request that carried a sign-in means the server ended that sign-in.
        bool sentWithSignIn = false;
        int retryCount = 0;
        quint64 generation = 0;
        quint64 ticket = 0;
        bool ticketFollowUp = false;
        bool quiet = false;     // a failure goes to onError and to its ticket, never to the shared signals
        // Set only for requests about one playback session: a 401 is about that session, never
        // a reason to sign out. Runs instead of onSuccess when the session is gone.
        std::function<void()> onPlaybackSessionGone;
        // Runs just before onError with the whole error: status, code and message.
        std::function<void(const QVariantMap &)> onErrorDetail;
        // A request of the sign-in card: told once how it ended (see the end of this class).
        std::shared_ptr<AccountRequest> account;
        // The server's plain "ok" (a JSON string, which QJsonDocument cannot hold) is a success.
        bool acceptPlainOk = false;
        // At most this long, then ended as nothing answered (status 0). 0: no limit. Only the
        // two requests of a renewal of the kept sign-in have one, and the store's removal of an
        // add-on.
        int timeLimitMs = 0;
        qint64 maxResponseBytes = 0;
        bool acceptTimelineJpeg = false;
    };

    QString normalizeBaseUrl(const QString &value) const;
    QUrl makeUrl(const QString &path) const;
    void updateExtensionsCatalog(const QJsonObject &obj);
    void setExtensionUninstalling(const QString &extensionId, bool uninstalling);
    void removeInstalledExtension(const QString &extensionId);
    void updateExtensionsPlan(const QJsonObject &obj);
    void updateExtensionsRun(const QJsonObject &obj);
    void updateExtensionStatusSummary(const QJsonObject &obj);
    void updateExtensionControlSurfaceState(const QJsonObject &obj);
    void updateDownloaderProfileState(const QJsonObject &obj);
    void setNetworkProtectionLoading(bool loading);
    void updateNetworkProtectionStatus(const QJsonObject &obj);
    void updateNetworkProtectionWarpDisclosure(const QJsonObject &obj);
    void updateNetworkProtectionWarpProfile(const QJsonObject &obj);
    void updateNetworkProtectionWarpDiagnostics(const QJsonObject &obj);
    void updateNetworkProtectionProfiles(const QJsonObject &obj);
    void updateNetworkProtectionImportResult(const QJsonObject &obj);
    void updateNetworkProtectionSwitchResult(const QJsonObject &obj);
    void updateNetworkProtectionProviderPresets(const QJsonObject &obj);
    void updateNetworkProtectionListenPortSyncPlan(const QJsonObject &obj);
    void updateDownloadBrokerRoutes(const QJsonObject &obj);
    void setLiveEgressLoading(bool loading);
    void updateLiveEgressStatus(const QJsonObject &obj);
    void setPlaybackHardwareLoading(bool loading);
    void updatePlaybackHardwareReadiness(const QJsonObject &obj);
    void updatePlaybackHardwareWarnings(const QJsonArray &warnings);
    void setAnimeInferenceSettingsLoading(bool loading);
    void updateAnimeInferenceSettings(const QJsonObject &obj);
    void setMarketplaceSettingsLoading(bool loading, bool polling = false);
    void supersedeMarketplaceSettingsPoll();
    bool updateMarketplaceSettings(const QJsonObject &obj, qint64 elapsedMs = 0);
    void readMarketplaceSettings(bool preservePreferences);
    void invalidateMarketplaceRuntime();
    bool updateMarketplaceSearch(const QJsonObject &object, qint64 elapsedMs);
    bool marketplaceSearchFresh() const;
    void failMarketplaceSearch();
    void setMarketplaceSearchLifetime(qint64 milliseconds);
    void readMarketplaceInstallation(bool current, bool followUp = false);
    bool marketplaceDirectReferenceFresh() const;
    void fetchMarketplaceSourceTargets(const QString &extensionId, const QVariantMap &cursor, bool direct);
    void startMarketplaceSourceInstallation(const QString &extensionId, const QString &releaseId, const QString &name, const QString &instanceId, bool direct);
    void failMarketplaceInstallationRead(const QString &message);
    bool marketplaceOwner() const;
    bool marketplaceActionAvailable(const QString &kind) const;
    void marketplaceInstallationMessage(const QString &message);
    void sendOriginalMarketplaceStart();
    void sendMarketplaceInstallationAction(QJsonObject request, bool retry = false);
    void setPlaybackAdminDiagnosticsLoading(bool loading);
    void updatePlaybackAdminDiagnostics(const QJsonObject &obj);
    void setMediaSegmentJobsLoading(bool loading);
    void setMediaSegmentWorkerRunning(bool running);
    void updateMediaSegmentJobs(const QJsonArray &jobs);
    void upsertMediaSegmentJob(const QVariantMap &job);
    void setMediaSegmentCandidatesLoading(bool loading);
    void updateMediaSegmentCandidates(const QJsonArray &candidates);
    void setMediaInteractionLibrariesLoading(bool loading);
    void updateMediaInteractionLibraries(const QJsonArray &libraries);
    void upsertMediaInteractionLibrary(const QVariantMap &library);
    void updateMediaAcquisitionState(const QJsonObject &obj);
    void updateAcquisitionReviewReleases(const QJsonObject &obj);
    void updateAcquisitionReviewDetail(const QJsonObject &obj);
    void updateAcquisitionSubscriptionCoverage(const QJsonObject &obj);
    void setAcquisitionReviewLoading(bool loading);
    void finishMediaAcquisitionFetch();
    void finishAcquisitionReleasesFetch();
    void sendRequest(
        const QString &method,
        const QString &path,
        const QJsonObject &body,
        const SuccessHandler &onSuccess,
        const ErrorHandler &onError = ErrorHandler(),
        bool allowNonJson = false,
        bool quiet = false);
    void submitRequest(PendingRequest request);
    void dispatchRequest(PendingRequest request);
    void queueForRefresh(PendingRequest request);
    void sendNetworkProfileReplacement(
        const QString &path, const QJsonObject &body, const QString &notObjectMessage);
    void beginRefresh(bool restoring = false);
    void finishRefreshSuccess(const QJsonObject &response, bool restoring);
    // refused: the server turned the renewal down (400, 401 or 403). Otherwise the kept sign-in
    // stays and signInKeptUnanswered turns true.
    void finishRefreshFailure(const QString &error, bool restoring, bool refused = true);
    void replayPendingRequests();
    void failPendingRequests(const QString &error, bool dropped = false);
    void cancelOutstandingRequests(const QString &reason);
    void clearAuthenticationState(bool clearRefreshToken);
    bool applyTokenResponse(const QJsonObject &response, QString *error);
    bool applySessionResponse(const QJsonObject &response, QString *error);
    static bool isPublicAuthPath(const QString &path);
    static bool canRefreshRequest(const QString &path);
    void emitRequestError(
        const PendingRequest &request,
        const QVariantMap &errorDetail,
        const QString &message);
    void applyCurrentPlaybackContext(QJsonObject &body) const;
    void sendPlaybackRequest(const QJsonObject &body);
    void sendPlaybackExtra(
        const QString &sessionId, const QString &operation, const QString &method,
        const QString &suffix, const QJsonObject &body = {},
        const QVariantMap &context = {}, bool jpeg = false);
    // Seek, heartbeat and progress: a 401 that outlives a renewed sign-in is playbackSessionGone.
    void sendPlaybackSessionRequest(
        const QString &sessionId,
        const QString &path,
        const QJsonObject &body,
        const SuccessHandler &onSuccess,
        const ErrorHandler &onError = ErrorHandler(),
        bool allowNonJson = false,
        const std::function<void(const QVariantMap &)> &onErrorDetail = {});

    QNetworkAccessManager m_manager;
    QString m_baseUrl;
    QString m_authToken;
    QString m_accessTokenExpiresAt;
    QString m_refreshToken;
    bool m_refreshInFlight = false;
    bool m_refreshRestoring = false;
    bool m_profileSwitchInFlight = false;
    bool m_logoutInFlight = false;
    QString m_sessionId;
    QString m_homeId;
    QString m_activeProfileId;
    QString m_activeProfileName;
    QString m_activeProfileType;
    QString m_homeRole;
    QStringList m_capabilities;
    qint64 m_capabilityRevision = 0;
    QVariantList m_profiles;
    QList<PendingRequest> m_pendingRequests;
    QSet<QNetworkReply *> m_activeReplies;
    quint64 m_requestGeneration = 1;
    QVariantMap m_clientCapabilities;
    QString m_networkType;
    QJsonObject m_lastPlaybackBody;
    QVariantList m_extensionsInstalled;
    QVariantList m_extensionsAvailable;
    QVariantList m_extensionsCore;
    QStringList m_extensionUninstallingIds;
    quint64 m_extensionsCatalogRequestId = 0;
    QVariantList m_extensionsInstances;
    QVariantList m_extensionsSecrets;
    QVariantMap m_extensionsPlan;
    QVariantList m_extensionsPlanConflicts;
    QString m_extensionsPlanId;
    QVariantMap m_extensionsRun;
    QVariantList m_extensionsRunSteps;
    QString m_extensionsRunId;
    QVariantList m_extensionsRuns;
    QVariantMap m_extensionsReconcileRun;
    QVariantList m_extensionsDesiredBlueprints;
    QVariantList m_extensionsStatusItems;
    int m_extensionsNeedsAttentionCount = 0;
    QVariantMap m_extensionsRuntimeStatus;
    QVariantMap m_extensionControlSurface;
    bool m_extensionControlLoading = false;
    quint64 m_extensionControlRequestId = 0;
    QString m_extensionsLastRefreshedAt;
    QString m_extensionsLastRefreshSuccessAt;
    QString m_extensionsLastRefreshError;
    QString m_extensionsDownloaderProfile;
    QString m_extensionsDownloaderDefaultProfile;
    QString m_extensionsDownloaderProfileSource;
    QString m_extensionsDownloaderProfileUpdatedAt;
    int m_extensionsDownloaderPendingUpdateCount = 0;
    QVariantList m_extensionsDownloaderProfileOptions;
    QVariantList m_extensionsDownloaderTelemetry;
    QVariantMap m_networkProtectionStatus;
    QVariantMap m_networkProtectionWarpDisclosure;
    QVariantMap m_networkProtectionWarpProfile;
    QVariantMap m_networkProtectionWarpDiagnostics;
    QVariantMap m_networkProtectionProfiles;
    QVariantMap m_networkProtectionImportResult;
    QVariantMap m_networkProtectionSwitchResult;
    QVariantMap m_networkProtectionProviderPresets;
    QVariantMap m_networkProtectionListenPortSyncPlan;
    QVariantMap m_downloadBrokerRoutes;
    bool m_networkProtectionLoading = false;
    QVariantMap m_liveEgressStatus;
    bool m_liveEgressLoading = false;
    QVariantMap m_playbackHardwareReadiness;
    QVariantList m_playbackHardwareWarnings;
    bool m_playbackHardwareLoading = false;
    QVariantMap m_animeInferenceSettings;
    bool m_animeInferenceSettingsLoading = false;
    QVariantMap m_marketplaceSettings;
    QTimer m_marketplaceRuntimeExpiry;
    bool m_marketplaceSettingsLoading = false;
    bool m_marketplaceSettingsPolling = false;
    quint64 m_marketplaceSettingsRequestId = 0;
    bool m_marketplaceConnectionSaving = false;
    QString m_marketplaceConnectionNotice;
    quint64 m_marketplaceConnectionRequestId = 0;
    QVariantMap m_marketplaceSearch;
    QVariantList m_marketplaceSearchResults;
    QVariantList m_marketplaceSearchLatest;
    QString m_marketplaceSearchId;
    bool m_marketplaceSearchLoading = false;
    bool m_marketplacePrepareCatalog = false;
    quint64 m_marketplaceSearchRequestId = 0;
    QDateTime m_marketplaceSearchReceived;
    QDateTime m_marketplaceSearchUntil;
    QElapsedTimer m_marketplaceSearchAge;
    qint64 m_marketplaceSearchLifetimeMs = 0;
    QTimer m_marketplaceSearchExpiry;
    QVariantMap m_marketplaceInstallTargets;
    QVariantMap m_marketplaceDirectReference;
    QJsonObject m_marketplaceDirectPublication;
    QElapsedTimer m_marketplaceDirectAge;
    qint64 m_marketplaceDirectLifetimeMs = 0;
    QTimer *m_marketplaceDirectExpiry = nullptr;
    bool m_marketplaceDirectLoading = false;
    quint64 m_marketplaceDirectEpoch = 0;
    quint64 m_marketplaceDirectRequestEpoch = 0;
    QVariantMap m_marketplaceInstallation;
    QString m_marketplaceTargetsQuery;
    QString m_marketplaceInstallationId;
    QString m_marketplaceInstallationNotice;
    bool m_marketplaceInstallationLoading = false;
    quint64 m_marketplaceInstallationEpoch = 0;
    QJsonObject m_marketplaceOriginalStart;
    // Never stores setup values: only action kind/mutation and non-secret data.
    QJsonObject m_marketplaceOriginalAction;
    QString m_marketplaceActionOperation;
    QVariantMap m_playbackAdminDiagnostics;
    bool m_playbackAdminDiagnosticsLoading = false;
    QVariantMap m_playbackInteractionPreferences;
    QVariantList m_mediaSegmentJobs;
    bool m_mediaSegmentJobsLoading = false;
    bool m_mediaSegmentWorkerRunning = false;
    QVariantList m_mediaSegmentCandidates;
    bool m_mediaSegmentCandidatesLoading = false;
    QVariantList m_mediaInteractionLibraries;
    bool m_mediaInteractionLibrariesLoading = false;
    QVariantMap m_mediaFindResult;
    bool m_mediaFindLoading = false;
    quint64 m_mediaFindRequestId = 0;
    QVariantMap m_mediaManagerPreferences;
    QVariantMap m_mediaAddResult;
    bool m_mediaAddLoading = false;
    QVariantMap m_mediaScopePreview;
    bool m_mediaScopePreviewLoading = false;
    quint64 m_mediaScopePreviewRequestId = 0;
    QVariantMap m_mediaAcquisitionStatus;
    QVariantList m_mediaAcquisitionItems;
    int m_mediaAcquisitionActiveCount = 0;
    int m_mediaAcquisitionDownloadingCount = 0;
    int m_mediaAcquisitionNeedsAttentionCount = 0;
    bool m_mediaAcquisitionFetchInFlight = false;
    bool m_mediaAcquisitionRefreshQueued = false;
    int m_mediaAcquisitionQueuedLimit = 12;
    QVariantList m_acquisitionReviewReleases;
    QVariantMap m_acquisitionReviewDetail;
    QVariantMap m_acquisitionSubscriptionCoverage;
    bool m_acquisitionReviewLoading = false;
    bool m_acquisitionReleasesFetchInFlight = false;
    bool m_acquisitionReleasesRefreshQueued = false;
    QString m_acquisitionReleasesQueuedState;
    QString m_acquisitionReleasesQueuedSubscriptionId;
    int m_acquisitionReleasesQueuedLimit = 50;

    // Request tickets tie the requests one user action causes to one "finished" signal.
    // How they work and what `result` holds is at the top of ApiClientTickets.cpp.
public:
    Q_INVOKABLE quint64 beginRequestTicket();
    Q_INVOKABLE void endRequestTicket(quint64 ticket);

signals:
    void requestFinished(quint64 ticket, bool ok, const QVariantMap &result);

private:
    struct TicketState {
        int outstanding = 0;
        int requests = 0;
        bool open = true;
        bool cancelled = false;
        QVariantList failures;
    };
    // What is in force right now: a ticket a screen opened, or the handlers of a request.
    struct TicketScope {
        quint64 ticket = 0;
        bool followUp = false;
        bool handler = false;
    };

    void adoptTicket(PendingRequest &request);
    void finishTicketRequest(const PendingRequest &request, const std::function<void()> &handlers);
    void settleTicketRequest(const PendingRequest &request, bool cancelled);
    void noteTicketFailure(const QString &endpoint, const QString &error);
    void finishTicketIfDone(quint64 ticket);

    QHash<quint64, TicketState> m_tickets;
    QList<TicketScope> m_ticketScopes;
    quint64 m_lastTicket = 0;
    bool m_ticketFailuresWatched = false;

public:
    // The downloads of mediaAcquisitionItems in the same order, each as one line of compact
    // JSON. A screen that takes the list at every look tells an unchanged download by its text
    // and reads only the ones that changed: reading the list itself from QML, value by value,
    // costs about a millisecond for each download. Made when first asked for after the list
    // changed, then kept.
    Q_INVOKABLE QStringList mediaAcquisitionItemTexts();

private:
    QStringList m_mediaAcquisitionItemTexts;
    QVariantList m_mediaAcquisitionItemTextsOf;     // the list the texts were made from

    // The sign-in card's calls. Each does what the older call beside it does (login, signup,
    // startPasswordReset, completePasswordReset), with every old signal as before, and gives
    // back a number, never 0, new for each call. Exactly one accountRequestFinished comes for
    // that number, after the old signals, and never before the call has returned; also when
    // the request is dropped (a change of server, a sign-out). detail holds:
    //     kind       "signIn", "createAccount", "resetStart" or "resetComplete"
    //     stage      "request", or "session" when the check after a sign-in failed
    //     status     the HTTP status of the answer, 0 when nothing answered
    //     code       the server's own code word, "" when it gave none
    //     message    the server's or Qt's text, for the record only
    //     answered   an HTTP answer came
    //     readable   the answer was what an Elixir server sends for that request
    //     cancelled  the request was dropped before it ended
    //     retryAfterSeconds  the answer's Retry-After in whole seconds (a 429's wait), 0 when none
    //     resetCode, expiresAt   for a reset's start that worked only; resetCode is "" when the
    //                server answered {"status": "accepted"} without a code (the person who runs
    //                it gives one)
    // ok is true for a sign-in or an account creation only when the session check succeeded
    // too; for a reset only when the server's own answer came.
    // checkServer asks GET <address>/health by itself, outside the app's sign-in and requests,
    // for at most 8 seconds. One serverChecked per number; result holds address (as asked),
    // answered, status, isElixir, name (the server's mdns.name, "" when none), error (Qt's text,
    // for the record only) and timedOut.
public:
    Q_INVOKABLE quint64 signIn(const QString &email, const QString &password);
    // setupCode: the first account's set-up code; sent only when it is not empty.
    Q_INVOKABLE quint64 createAccount(const QString &email, const QString &password, const QString &setupCode = QString());
    Q_INVOKABLE quint64 askPasswordReset(const QString &email);
    Q_INVOKABLE quint64 finishPasswordReset(const QString &code, const QString &newPassword);
    Q_INVOKABLE quint64 checkServer(const QString &address);
    // True after a renewal of the kept sign-in got no answer it could use (nothing answered, none
    // within its time limit, a 5xx, an answer it could not read): the sign-in is kept, and the next renewal that
    // succeeds tells sessionRestored. False again at the next renewal the server answers, a
    // sign-in by hand that worked, a sign-out, and a change of server.
    bool signInKeptUnanswered() const;
    // Each of a renewal's two requests (POST /api/v1/auth/refresh, then GET /api/v1/auth/session)
    // has this long, 20 seconds, to be answered; then it ends as nothing answered and the kept
    // sign-in stays (signInKeptUnanswered). Only a test shortens it.
    int renewalTimeLimitMs() const;
    void setRenewalTimeLimitForTests(int ms);

signals:
    void accountRequestFinished(quint64 id, bool ok, const QVariantMap &detail);
    void serverChecked(quint64 id, const QVariantMap &result);
    void signInKeptUnansweredChanged();

private:
    struct AccountRequest {
        quint64 id = 0;         // 0: an older call, which tells nobody
        QString kind;
        QString stage = QStringLiteral("request");
        int status = 0;
        QString code;
        QString message;
        bool readable = false;
        bool finished = false;
        int retryAfterSeconds = 0;      // the last answer's Retry-After in whole seconds, 0 when none
    };
    std::shared_ptr<AccountRequest> newAccountRequest(const QString &kind, bool tracked);
    void noteAccountAnswer(const PendingRequest &request, int status, const QByteArray &payload);
    void finishAccountRequest(
        const std::shared_ptr<AccountRequest> &account,
        bool ok,
        const QVariantMap &extra = QVariantMap());
    void dropAccountRequest(const PendingRequest &request);
    void sendAccountSignIn(
        const QString &path,
        const QString &email,
        const QString &password,
        const QString &unexpectedMessage,
        const std::shared_ptr<AccountRequest> &account,
        const QString &setupCode = QString());
    void sendPasswordResetStart(const QString &email, const std::shared_ptr<AccountRequest> &account);
    void sendPasswordResetComplete(
        const QString &token,
        const QString &newPassword,
        const std::shared_ptr<AccountRequest> &account);
    void setSignInKeptUnanswered(bool value);

    quint64 m_lastCardRequestId = 0;
    bool m_signInKeptUnanswered = false;
    int m_renewalTimeLimitMs = 20000;

    // The add-on pages' calls.
public:
    // Replaces the value of one saved key (PATCH /api/v1/extensions/secrets/<id>) or removes the
    // key (DELETE), then reads the saved keys again, every key, as createSecret does. The value is
    // sent exactly as given and is never kept or written to a log. Failures come as for every
    // call: requestFailedDetailed, then requestFailed. A request ticket around the call ends once
    // the change and the read have both ended.
    Q_INVOKABLE void updateSecret(const QString &secretId, const QString &value);
    Q_INVOKABLE void deleteSecret(const QString &secretId);
    // The store's requests end after 15 seconds without an answer, the import after 150; the
    // removal of an add-on from the store after 5 minutes, since the server removes it while the
    // request waits (up to a minute only for its locks, then each app of a set). A removal that
    // runs out ends as nothing answered: status 0, code "timed_out", "No answer in time.". Only a
    // test shortens them.
    int marketplaceUsualTimeLimitMs() const;
    int marketplaceRemovalTimeLimitMs() const;
    void setMarketplaceTimeLimitsForTests(int usualMs, int removalMs);

private:
    // Empties every add-on slot (the lists, the status, the last add-on's page, plans and runs,
    // the names of saved keys, the busy marks) and tells each change once, only where the slot
    // held something. While it runs, a request a page starts from one of those change signals is
    // turned away before it is sent, with `reason`: nobody may be signed in any more, or the
    // request would go to the server just left.
    void clearExtensionsState(const QString &reason);
    // Empties Live's network settings (what the server said, and the busy mark) and tells each
    // change once, only where it held something. While it tells, a request asked for from those
    // signals is turned away with `reason`, as for the add-on slots.
    void clearLiveEgressState(const QString &reason);

    bool m_emptyingExtensions = false;
    QString m_emptyingReason;
    // Raised at each status request sent; the newest one whose answer was kept. An answer to an
    // older request than the one kept is thrown away, so the status never steps back.
    quint64 m_extensionStatusRequestId = 0;
    quint64 m_extensionStatusShownId = 0;
    int m_marketplaceUsualLimitMs = 15000;
    int m_marketplaceRemovalLimitMs = 300000;

    // The store pages' calls.
    // True while the install read that is out is the app's own check: a read a page asked for
    // (pollMarketplaceInstallation or fetchCurrentMarketplaceInstallation), not the read the client
    // sends by itself after a start or a decision. A page that holds a press made during such a
    // check sends it when the check ends. Told with the install's own notice.
    Q_PROPERTY(bool marketplaceInstallationPolling READ marketplaceInstallationPolling NOTIFY marketplaceInstallationViewChanged)
    // The last view of an install the server sent, and when it was read (milliseconds since the
    // epoch; 0 when there is none). Kept when a check fails or cannot be read, and across a change
    // of the session that keeps the same person; emptied when the server says it holds no install,
    // at a new start, and when the store is emptied for another person or another server.
    Q_PROPERTY(QVariantMap marketplaceInstallationLastGood READ marketplaceInstallationLastGood NOTIFY marketplaceInstallationViewChanged)
    Q_PROPERTY(qint64 marketplaceInstallationLastGoodAt READ marketplaceInstallationLastGoodAt NOTIFY marketplaceInstallationViewChanged)

public:
    bool marketplaceInstallationPolling() const;
    QVariantMap marketplaceInstallationLastGood() const;
    qint64 marketplaceInstallationLastGoodAt() const;

signals:
    // The install's own view: told only when one of its values changed (the install's view and
    // its id, whether an install request is out and whether it is the app's own check, the
    // install's notice, the kept start and decision, the developer's file and its check, the last
    // good view and its time), never by the search, whose every answer tells
    // marketplaceInstallationChanged. A page that follows an install listens here. It comes after
    // marketplaceInstallationChanged, in the same turn.
    void marketplaceInstallationViewChanged();

private:
    QVariantMap marketplaceInstallationView() const;
    void tellMarketplaceInstallationView();
    // Tells marketplaceInstallationChanged as before, then the view's own signal if it changed.
    void tellMarketplaceInstallation();
    QVariantMap m_marketplaceInstallationToldView;
    bool m_marketplaceInstallationPolling = false;
    QVariantMap m_marketplaceInstallationLastGood;
    qint64 m_marketplaceInstallationLastGoodAt = 0;

    // A keyed fingerprint of the last set-up's values, so that the same values can keep their
    // request number and other values get a new one. The values themselves are never kept; the key
    // is made once per client from the system's random source and never leaves this object.
    QByteArray m_marketplaceSetupFingerprint;
    QByteArray m_marketplaceSetupKey;
    QByteArray marketplaceSetupFingerprint(const QJsonArray &credentials);

    // Empties the store's slots: its settings and their busy flags, the connection's line, the
    // search, the install (its view, its targets, the developer's file, the kept start and
    // decision, whether the read out is the app's own check). Every slot first, then each change
    // told once, only where something was held. With a reason (a sign-out, a change of server or
    // of profile), a request a page asks for from inside those signals is turned away with the
    // reason, as when the add-on slots are emptied. Without one (the session changed while the
    // person stays signed in) nothing is turned away. The last good view of an install is kept only
    // when asked to (the same person).
    void clearMarketplaceState(const QString &reason, bool keepLastGood = false);
};
