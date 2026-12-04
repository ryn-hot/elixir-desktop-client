#include "backend/ApiClient.h"
#include "backend/LivePlaybackTarget.h"
#include "backend/LivePlayerController.h"
#include "backend/MpvItem.h"
#include "live/LiveApiClient.h"
#include "live/LiveTypes.h"
#include "support/DeterministicScheduler.h"
#include "support/LocalHttpServer.h"
#include "support/ScriptedNetworkAccessManager.h"

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSettings>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

#include <algorithm>
#include <array>
#include <cstddef>
#include <functional>

namespace {

const QString kProviderId =
    QStringLiteral("0a6efebd-f2ad-4bbb-b199-6f0fa820ca5d");
const QString kSessionId =
    QStringLiteral("5ad4cbcb-45df-43af-896c-caba52ab56a4");
const QString kSourceKey = QStringLiteral("lvk1.source.abcdefghijklmnopqrstuv");
const QString kRotatedSourceKey =
    QStringLiteral("lvk1.source.rotatedabcdefghijklmn");
const QString kBackupSourceKey =
    QStringLiteral("lvk1.source.backupabcdefghijklmnop");

QJsonObject meta() {
  return {
      {QStringLiteral("requestId"),
       QStringLiteral("01J2H3D5W6Y7Z8A9B0C1D2E3F4")},
      {QStringLiteral("generatedAt"), QStringLiteral("2026-07-12T20:00:00Z")},
      {QStringLiteral("cacheState"), QStringLiteral("none")},
      {QStringLiteral("partial"), false}};
}

QByteArray createdResponse(bool relay = false, bool inconsistentToken = false,
                           bool egressFallback = false) {
  const QDateTime now = QDateTime::currentDateTimeUtc();
  QJsonObject object{
      {QStringLiteral("sessionId"), kSessionId},
      {QStringLiteral("revision"), 3},
      {QStringLiteral("deliveryMode"), relay ? QStringLiteral("server_relay")
                                             : QStringLiteral("client_direct")},
      {QStringLiteral("decisionReason"),
       relay ? QStringLiteral("relay_required")
             : QStringLiteral("public_compatible_direct")},
      {QStringLiteral("egress"),
       QJsonObject{{QStringLiteral("mode"),
                    egressFallback ? QStringLiteral("direct_fallback")
                                   : QStringLiteral("server_default")},
                   {QStringLiteral("fallbackReason"),
                    egressFallback ? QJsonValue(QStringLiteral(
                                         "protected_egress_unavailable"))
                                   : QJsonValue(QJsonValue::Null)}}},
      {QStringLiteral("playbackUrl"),
       relay
           ? QStringLiteral("/api/v1/live/sessions/") + kSessionId +
                 QStringLiteral("/delivery/hls/manifest.m3u8")
           : QStringLiteral("https://public.example.invalid/live/master.m3u8")},
      {QStringLiteral("expiresAt"),
       now.addSecs(120).toString(Qt::ISODateWithMs)},
      {QStringLiteral("hardExpiresAt"),
       now.addSecs(43'200).toString(Qt::ISODateWithMs)},
      {QStringLiteral("heartbeatIntervalSeconds"), 30},
      {QStringLiteral("live"),
       QJsonObject{{QStringLiteral("seekable"), true},
                   {QStringLiteral("windowSeconds"), 1800},
                   {QStringLiteral("targetLatencySeconds"), QJsonValue::Null}}},
      {QStringLiteral("selectedSource"),
       QJsonObject{{QStringLiteral("sourceKey"), kSourceKey},
                   {QStringLiteral("label"), QStringLiteral("Primary")},
                   {QStringLiteral("quality"), QStringLiteral("1080p")}}},
      {QStringLiteral("availableSources"),
       QJsonArray{
           QJsonObject{{QStringLiteral("sourceKey"), kSourceKey},
                       {QStringLiteral("label"), QStringLiteral("Primary")},
                       {QStringLiteral("quality"), QStringLiteral("1080p")}},
           QJsonObject{{QStringLiteral("sourceKey"), kBackupSourceKey},
                       {QStringLiteral("label"), QStringLiteral("Backup")},
                       {QStringLiteral("quality"), QStringLiteral("720p")}}}},
      {QStringLiteral("trackPreferences"),
       QJsonObject{
           {QStringLiteral("audio"),
            QJsonObject{{QStringLiteral("trackId"), QStringLiteral("audio-2")},
                        {QStringLiteral("language"), QStringLiteral("es")},
                        {QStringLiteral("title"), QStringLiteral("Spanish")}}},
           {QStringLiteral("subtitle"),
            QJsonObject{{QStringLiteral("trackId"), QStringLiteral("no")},
                        {QStringLiteral("language"), QJsonValue::Null},
                        {QStringLiteral("title"), QJsonValue::Null}}}}},
  };
  if (relay || inconsistentToken) {
    object.insert(QStringLiteral("tokenRevision"), 1);
    object.insert(QStringLiteral("sessionToken"),
                  QStringLiteral("elx-live-token-v1.test-secret-value"));
  }
  return QJsonDocument(object).toJson(QJsonDocument::Compact);
}

QByteArray
detailResponse(qint64 revision = 4,
               const QString &state = QStringLiteral("playing"),
               const QString &sourceKey = kSourceKey,
               const QString &sourceLabel = QStringLiteral("Primary"),
               const QString &quality = QStringLiteral("1080p")) {
  const QDateTime now = QDateTime::currentDateTimeUtc();
  const QJsonObject data{
      {QStringLiteral("sessionId"), kSessionId},
      {QStringLiteral("revision"), revision},
      {QStringLiteral("state"), state},
      {QStringLiteral("deliveryMode"), QStringLiteral("client_direct")},
      {QStringLiteral("protocol"), QStringLiteral("hls")},
      {QStringLiteral("selectedSource"),
       QJsonObject{{QStringLiteral("sourceKey"), sourceKey},
                   {QStringLiteral("label"), sourceLabel},
                   {QStringLiteral("quality"), quality}}},
      {QStringLiteral("availableSources"),
       QJsonArray{
           QJsonObject{{QStringLiteral("sourceKey"), sourceKey},
                       {QStringLiteral("label"), sourceLabel},
                       {QStringLiteral("quality"), quality}},
           QJsonObject{
               {QStringLiteral("sourceKey"),
                sourceKey == kBackupSourceKey ? kSourceKey : kBackupSourceKey},
               {QStringLiteral("label"), sourceKey == kBackupSourceKey
                                             ? QStringLiteral("Primary")
                                             : QStringLiteral("Backup")},
               {QStringLiteral("quality"), sourceKey == kBackupSourceKey
                                               ? QStringLiteral("1080p")
                                               : QStringLiteral("720p")}}}},
      {QStringLiteral("trackPreferences"),
       QJsonObject{
           {QStringLiteral("audio"),
            QJsonObject{{QStringLiteral("trackId"), QStringLiteral("audio-2")},
                        {QStringLiteral("language"), QStringLiteral("es")},
                        {QStringLiteral("title"), QStringLiteral("Spanish")}}},
           {QStringLiteral("subtitle"),
            QJsonObject{{QStringLiteral("trackId"), QStringLiteral("no")},
                        {QStringLiteral("language"), QJsonValue::Null},
                        {QStringLiteral("title"), QJsonValue::Null}}}}},
      {QStringLiteral("expiresAt"),
       now.addSecs(150).toString(Qt::ISODateWithMs)},
      {QStringLiteral("hardExpiresAt"),
       now.addSecs(43'200).toString(Qt::ISODateWithMs)},
      {QStringLiteral("errorCode"), QJsonValue::Null},
      {QStringLiteral("timeline"),
       QJsonArray{
           QJsonObject{{QStringLiteral("at"), now.toString(Qt::ISODateWithMs)},
                       {QStringLiteral("revision"), revision},
                       {QStringLiteral("state"), state},
                       {QStringLiteral("reason"), QJsonValue::Null}}}},
  };
  return QJsonDocument(QJsonObject{{QStringLiteral("data"), data},
                                   {QStringLiteral("meta"), meta()},
                                   {QStringLiteral("errors"), QJsonArray{}}})
      .toJson(QJsonDocument::Compact);
}

QByteArray recoveredResponse(qint64 revision, const QString &sourceKey,
                             const QString &sourceLabel,
                             const QByteArray &token) {
  QJsonObject object = QJsonDocument::fromJson(createdResponse(true)).object();
  object.insert(QStringLiteral("revision"), revision);
  object.insert(QStringLiteral("tokenRevision"), revision);
  object.insert(QStringLiteral("sessionToken"), QString::fromUtf8(token));
  object.insert(
      QStringLiteral("selectedSource"),
      QJsonObject{{QStringLiteral("sourceKey"), sourceKey},
                  {QStringLiteral("label"), sourceLabel},
                  {QStringLiteral("quality"), QStringLiteral("1080p")}});
  object.insert(
      QStringLiteral("availableSources"),
      QJsonArray{
          QJsonObject{{QStringLiteral("sourceKey"), sourceKey},
                      {QStringLiteral("label"), sourceLabel},
                      {QStringLiteral("quality"), QStringLiteral("1080p")}},
          QJsonObject{
              {QStringLiteral("sourceKey"),
               sourceKey == kBackupSourceKey ? kSourceKey : kBackupSourceKey},
              {QStringLiteral("label"), QStringLiteral("Alternative")},
              {QStringLiteral("quality"), QStringLiteral("720p")}}});
  return QJsonDocument(object).toJson(QJsonDocument::Compact);
}

QByteArray expiringCreatedResponse() {
  QJsonObject object = QJsonDocument::fromJson(createdResponse(true)).object();
  object.insert(
      QStringLiteral("expiresAt"),
      QDateTime::currentDateTimeUtc().addSecs(30).toString(Qt::ISODateWithMs));
  return QJsonDocument(object).toJson(QJsonDocument::Compact);
}

QByteArray errorResponse(
    const QString &code, bool retryable = true,
    const QString &message = QStringLiteral("Live recovery fixture failure")) {
  return QJsonDocument(
             QJsonObject{{QStringLiteral("data"), QJsonValue::Null},
                         {QStringLiteral("meta"), meta()},
                         {QStringLiteral("errors"),
                          QJsonArray{QJsonObject{
                              {QStringLiteral("code"), code},
                              {QStringLiteral("message"), message},
                              {QStringLiteral("retryable"), retryable}}}}})
      .toJson(QJsonDocument::Compact);
}

ScriptedHttpResponse jsonResponse(const QByteArray &body, int status = 200,
                                  qint64 delayMs = 0) {
  ScriptedHttpResponse response;
  response.statusCode = status;
  response.headers.append(
      {QByteArrayLiteral("content-type"),
       QByteArrayLiteral("application/json; charset=utf-8")});
  response.body = body;
  response.delayMs = delayMs;
  return response;
}

ScriptedHttpResponse emptyResponse(int status = 204) {
  ScriptedHttpResponse response;
  response.statusCode = status;
  return response;
}

QByteArray header(const CapturedNetworkRequest &request,
                  const QByteArray &name) {
  for (const auto &[candidate, value] : request.headers) {
    if (candidate.compare(name, Qt::CaseInsensitive) == 0) {
      return value;
    }
  }
  return {};
}

class FakePlaybackTarget final : public LivePlaybackTarget {
public:
  void prepareLivePlayback(const QByteArray &sessionToken,
                           const QString &deliveryMode,
                           bool lowLatency) override {
    ++prepareCount;
    token = sessionToken;
    mode = deliveryMode;
    lowLatencyEnabled = lowLatency;
  }

  void loadLiveUrl(const QUrl &value) override {
    ++loadCount;
    url = value;
  }

  void clearLivePlayback() override {
    ++clearCount;
    std::fill(token.begin(), token.end(), '\0');
    token.clear();
    mode.clear();
    url.clear();
  }

  int prepareCount{0};
  int loadCount{0};
  int clearCount{0};
  QByteArray token;
  QString mode;
  QUrl url;
  bool lowLatencyEnabled{false};
};

const QString kSecondSessionId =
    QStringLiteral("7d1f2e3a-4b5c-4d6e-8f70-8192a3b4c5d6");
const QString kThirdSessionId =
    QStringLiteral("8e2a3b4c-5d6e-4f70-8a1b-2c3d4e5f6a7b");
const QString kAccountSessionId =
    QStringLiteral("a1000000-0000-4000-8000-000000000001");
const QString kOtherAccountSessionId =
    QStringLiteral("a2000000-0000-4000-8000-000000000002");
const QString kProfileOne =
    QStringLiteral("b1000000-0000-4000-8000-000000000001");
const QString kProfileTwo =
    QStringLiteral("b2000000-0000-4000-8000-000000000002");

// The session state a signed-in person has, as the app's client holds it.
QVariantMap accountState(const QString &accountSessionId, qint64 rightsNumber,
                         const QString &profileId = kProfileOne) {
  return {{QStringLiteral("session_id"), accountSessionId},
          {QStringLiteral("home_id"),
           QStringLiteral("c1000000-0000-4000-8000-000000000001")},
          {QStringLiteral("active_profile_id"), profileId},
          {QStringLiteral("active_profile_name"), QStringLiteral("Someone")},
          {QStringLiteral("active_profile_type"), QStringLiteral("standard")},
          {QStringLiteral("role"), QStringLiteral("member")},
          {QStringLiteral("capabilities"),
           QStringList{QStringLiteral("live.play")}},
          {QStringLiteral("capability_revision"), rightsNumber}};
}

// The same answer for another playback.
QByteArray forSession(QByteArray body, const QString &sessionId) {
  body.replace(kSessionId.toUtf8(), sessionId.toUtf8());
  return body;
}

bool isEnd(const CapturedNetworkRequest &request) {
  return request.operation == QNetworkAccessManager::CustomOperation;
}

QList<CapturedNetworkRequest>
endsSent(const ScriptedNetworkAccessManager &network) {
  QList<CapturedNetworkRequest> ends;
  for (const CapturedNetworkRequest &request : network.capturedRequests()) {
    if (isEnd(request)) {
      ends.append(request);
    }
  }
  return ends;
}

QString endedSession(const CapturedNetworkRequest &request) {
  return request.url.path().section(QLatin1Char('/'), -1);
}

// The ends kept for later, oldest first: the four single keys hold the oldest, a list the rest.
QStringList keptEnds() {
  QSettings settings;
  QStringList ids;
  const QString oldest =
      settings.value(QStringLiteral("live/pendingEndSessionId")).toString();
  if (!oldest.isEmpty()) {
    ids.append(oldest);
  }
  const int size = settings.beginReadArray(QStringLiteral("live/pendingEndQueue"));
  for (int index = 0; index < size; ++index) {
    settings.setArrayIndex(index);
    ids.append(settings.value(QStringLiteral("sessionId")).toString());
  }
  settings.endArray();
  return ids;
}

// Writes down, in order, what the player and the Live client tell, with the player's values at
// that moment.
void recordOrder(LivePlayerController &controller, LiveApiClient &live,
                 QStringList *entries) {
  QObject::connect(&controller, &LivePlayerController::closedReasonChanged,
                   &controller, [&controller, entries]() {
                     entries->append(QStringLiteral("closedReasonChanged:") +
                                     controller.closedReason());
                   });
  QObject::connect(&controller, &LivePlayerController::errorChanged,
                   &controller, [&controller, entries]() {
                     entries->append(QStringLiteral("errorChanged:") +
                                     controller.errorCode());
                   });
  QObject::connect(&controller, &LivePlayerController::stateChanged,
                   &controller, [&controller, entries]() {
                     entries->append(QStringLiteral("stateChanged:") +
                                     controller.state());
                   });
  QObject::connect(&live, &LiveApiClient::requestCancelled, &controller,
                   [entries](quint64, quint64) {
                     entries->append(QStringLiteral("requestCancelled"));
                   });
}

// Starts a playback on the scripted network (its start and first heartbeat answered) and plays.
void startAndPlay(LivePlayerController &controller,
                  DeterministicScheduler &scheduler,
                  const QVariant &expectedEndUtc = {}) {
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"),
                   QStringLiteral("Fixture Event"), expectedEndUtc);
  scheduler.runDue();
  scheduler.runDue();
  controller.observeMpv({{QStringLiteral("coreIdle"), false},
                         {QStringLiteral("pausedForCache"), false},
                         {QStringLiteral("paused"), false}});
}

} // namespace

class LivePlayerTests final : public QObject {
  Q_OBJECT

private slots:
  void initTestCase();
  void init();
  void destroyedAttachedPlayerIsNotReused();
  void nullableExpectedEndStartsPlaybackThroughMetaObject();
  void sessionContractsEnforceTokenModeAndUtcBounds();
  void serverPlaybackUrlIsBoundToExactSessionDeliveryRoute();
  void sessionFailureRetainsMessageAndRetryability();
  void lpi2AccountRequiredDoesNotRetryOrFailOver();
  void n11AuthorizedDirectFallbackLoadsWithoutAnotherPrompt();
  void c30SourcesTrackPreferencesAndDvrBoundsAreStrict();
  void controllerCreatesHeartbeatsObservesAndClearsWithoutLibraryCalls();
  void relayTokenIsHeaderScopedAndClearedBetweenLoads();
  void routeExitCancelsInflightHeartbeatWithoutFailureReentry();
  void failedEndIsRetriedOnTheNextAuthenticatedStart();
  void c22RecoveryApiBuildsStrictRefreshAndManualFailoverRequests();
  void c22ControllerRefreshesThenFailsOverWithoutDuplicateActions();
  void c22ManualSourceSwitchRotatesPlaybackExactlyOnce();
  void c22HealthyLeaseRenewalDoesNotReloadPlayback();
  void c22ExpectedEndAndExhaustionDoNotEnterRetryLoops();
  void c22RefreshFailureResyncsRevisionBeforeAutomaticFailover();
  void c22DeliveryModeEscalationResetsPerRouteRecoveryState();
  void c22ReconnectPolicyIsBoundedAndCancellationStopsReloads();
  void c22RouteExitDiscardsDelayedRecoveryReplyAndToken();
  void c22AdvancingPlaybackSuppressesStaleBufferingSignals();
  void c22MpvLifecycleEventsOwnTransportRecovery();
  void cleanupIncompleteOnARefreshTakesTheSameRoadAsBefore();
  void cleanupIncompleteOnAStartSaysTheServersWords();
  void cleanupIncompleteOnAnEndKeepsTheEnd();
  void anUnknownAnswerToAStartFailsAsANetworkFaultDoes();
  void anUnknownAnswerToAHeartbeatTakesTheNetworkRoad();
  void anUnknownAnswerToARenewalReplaysTheStartAsBefore();
  void anUnknownAnswerToAMoveToAnotherPictureReplaysTheStart();
  void anUnknownAnswerToAReplayedStartEndsTheRecoveryAsBefore();
  void anUnknownAnswerToAnEndKeepsTheEnd();
  void closedReasonIsEmptyUntilTheAppClosesAPlayback();
  void aChangeOfSignInClosesWithItsReason();
  void theSignInChangeIsToldBeforeAnyCancellation_data();
  void theSignInChangeIsToldBeforeAnyCancellation();
  void theProgrammesEndClosesWithItsReason();
  void theServerSayingEndedClosesWithItsReason();
  void aFailureKeepsNoReason();
  void thePersonsOwnStopHasNoReason();
  void aNewStartEmptiesTheReason();
  void aLiveEndGoesWithItsSignInAtASignOut();
  void aLiveEndIsHandedOutBeforeTheLogout();
  void aLiveEndGoesToTheServerItWasOpenedOn();
  void anEndOfAnotherSignInIsKeptNotSent();
  void aSecondEndIsNotDroppedWhileTheFirstIsOut();
  void keptEndsWaitInLineAndGoAtTheNextChance();
  void anEndCancelledAfterANewStartDoesNotBlockLaterEnds();
  void keptEndsAreAShortLine();
  void theQuitWaitsForTheLiveEndAtMostTwoSeconds();
  void aCancelOfEverythingWhileAHeartbeatIsOutSaysTheSignInChangedFirst();
  void aCancelOfEverythingWhileARecoveryIsOutClosesThePlayback();
  void theQuitStartsNoRenewalWhenTheSignInIsNearItsEnd();
  void theQuitsEndIsNotSentAgainAfterARefusal();
  void anEndTurnedAwayInsideTheCallDoesNotBlockItsLaterSending();
  void aLiveEndLeavesWithTheOldProfileBeforeTheProfileIsChosen();
  void aRefusalInsideTheCallEndsAsOneToldLater_data();
  void aRefusalInsideTheCallEndsAsOneToldLater();
  void aStartWithAServerAddressItCannotUseFailsAtOnce();
  void aRefusalInsideTheCallIsHandledOnce();
  void theEndsOwnRoadIsUnchangedInsideAStart();
  void aFailureOfAnEndOnItsWayToldInsideACallIsHeardAtOnce();
  void aKeptEndGoesWhileTheStartAfterItIsRefusedInsideItsCall();
  void aChangeOfPictureRefusedAtEveryStepInsideItsCallsIsHeardOncePerStep();
  void aFailureLeftOverInsideACallIsNotHeardByALaterRequest();

private:
  QTemporaryDir m_settingsDirectory;
};

void LivePlayerTests::initTestCase() {
  QVERIFY(m_settingsDirectory.isValid());
  QCoreApplication::setOrganizationName(QStringLiteral("ElixirC20Tests"));
  QCoreApplication::setApplicationName(QStringLiteral("LivePlayer"));
  QSettings::setDefaultFormat(QSettings::IniFormat);
  QSettings::setPath(QSettings::IniFormat, QSettings::UserScope,
                     m_settingsDirectory.path());
}

void LivePlayerTests::init() { QSettings().clear(); }

void LivePlayerTests::destroyedAttachedPlayerIsNotReused() {
  LivePlayerController controller(nullptr);
  auto *first = new MpvItem;
  QVERIFY(controller.attachPlayer(first));
  delete first;

  auto *second = new MpvItem;
  QVERIFY(controller.attachPlayer(second));
  delete second;
}

void LivePlayerTests::nullableExpectedEndStartsPlaybackThroughMetaObject() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse(false)));
  network.enqueue(jsonResponse(detailResponse()));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  const bool invoked = QMetaObject::invokeMethod(
      &controller, "start", Qt::DirectConnection,
      Q_ARG(QString, kProviderId),
      Q_ARG(QString, QStringLiteral("lvk1.item.abcdefghijklmnop")),
      Q_ARG(QString, QStringLiteral("lvk1.stream.abcdefghijklmnop")),
      Q_ARG(QString, QStringLiteral("Unscheduled Live event")),
      Q_ARG(QVariant, QVariant{}));
  QVERIFY(invoked);
  QCOMPARE(controller.state(), QStringLiteral("creating_session"));
  QCOMPARE(network.capturedRequests().constFirst().transferTimeoutMs, 120'000);

  scheduler.runDue();
  scheduler.runDue();
  QCOMPARE(controller.state(), QStringLiteral("loading"));
  QCOMPARE(target.prepareCount, 1);
  QCOMPARE(target.loadCount, 1);
}

void LivePlayerTests::sessionContractsEnforceTokenModeAndUtcBounds() {
  auto direct = Live::parseSessionCreated(
      QJsonDocument::fromJson(createdResponse(false)));
  QVERIFY2(direct, qPrintable(direct.error));
  QVERIFY(direct.value->sessionToken.isEmpty());
  QCOMPARE(direct.value->heartbeatIntervalSeconds, 30);

  auto relay =
      Live::parseSessionCreated(QJsonDocument::fromJson(createdResponse(true)));
  QVERIFY2(relay, qPrintable(relay.error));
  QVERIFY(!relay.value->sessionToken.isEmpty());

  auto invalid = Live::parseSessionCreated(
      QJsonDocument::fromJson(createdResponse(false, true)));
  QVERIFY(!invalid);
  QVERIFY(invalid.error.contains(QStringLiteral("inconsistent")));

  QJsonObject invalidEgress =
      QJsonDocument::fromJson(createdResponse(true)).object();
  invalidEgress.insert(
      QStringLiteral("egress"),
      QJsonObject{{QStringLiteral("mode"), QStringLiteral("direct_fallback")},
                  {QStringLiteral("fallbackReason"), QJsonValue::Null}});
  const auto rejectedEgress =
      Live::parseSessionCreated(QJsonDocument(invalidEgress));
  QVERIFY(!rejectedEgress);
  QVERIFY(rejectedEgress.error.contains(QStringLiteral("egress")));

  const auto detail =
      Live::parseSessionDetail(QJsonDocument::fromJson(detailResponse()));
  QVERIFY2(detail, qPrintable(detail.error));
  QCOMPARE(detail.value->data.revision, qint64{4});
}

void LivePlayerTests::serverPlaybackUrlIsBoundToExactSessionDeliveryRoute() {
  QJsonObject response =
      QJsonDocument::fromJson(createdResponse(true)).object();
  response.insert(QStringLiteral("playbackUrl"),
                  QStringLiteral("/api/v1/live/admin/providers"));

  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(
      jsonResponse(QJsonDocument(response).toJson(QJsonDocument::Compact)));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();

  QCOMPARE(controller.state(), QStringLiteral("failed"));
  QCOMPARE(controller.errorCode(),
           QStringLiteral("LIVE_CLIENT_PLAYBACK_URL_REJECTED"));
  QCOMPARE(target.prepareCount, 0);
  QCOMPARE(target.loadCount, 0);
}

void LivePlayerTests::sessionFailureRetainsMessageAndRetryability() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(
      errorResponse(QStringLiteral("LIVE_STREAM_UNAVAILABLE"), false,
                    QStringLiteral("The requested Live source is not currently eligible.")),
      422));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();

  QCOMPARE(controller.state(), QStringLiteral("failed"));
  QCOMPARE(controller.errorCode(), QStringLiteral("LIVE_STREAM_UNAVAILABLE"));
  QCOMPARE(controller.failureMessage(),
           QStringLiteral("The requested Live source is not currently eligible."));
  QVERIFY(!controller.failureRetryable());
}

void LivePlayerTests::lpi2AccountRequiredDoesNotRetryOrFailOver() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse(true)));
  network.enqueue(jsonResponse(detailResponse(4)));
  network.enqueue(jsonResponse(
      errorResponse(
          QStringLiteral("LIVE_ACCOUNT_REQUIRED"),
          false,
          QStringLiteral("Connect or reconnect this Live provider account.")),
      409));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();
  controller.observeMpv(
      {{QStringLiteral("error"), QStringLiteral("HTTP 401 Unauthorized")}});
  scheduler.runDue();
  scheduler.runDue();

  QCOMPARE(controller.state(), QStringLiteral("unavailable"));
  QCOMPARE(controller.errorCode(), QStringLiteral("LIVE_ACCOUNT_REQUIRED"));
  QVERIFY(!controller.failureRetryable());
  const qsizetype requestCount = network.capturedRequests().size();
  QVERIFY(std::any_of(
      network.capturedRequests().cbegin(),
      network.capturedRequests().cend(),
      [](const CapturedNetworkRequest &request) {
        return request.url.path().endsWith(QStringLiteral("/refresh"));
      }));
  QVERIFY(std::none_of(
      network.capturedRequests().cbegin(),
      network.capturedRequests().cend(),
      [](const CapturedNetworkRequest &request) {
        return request.url.path().endsWith(QStringLiteral("/failover"));
      }));
  scheduler.runDue();
  QCOMPARE(network.capturedRequests().size(), requestCount);
}

void LivePlayerTests::n11AuthorizedDirectFallbackLoadsWithoutAnotherPrompt() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse(true, false, true)));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();

  QCOMPARE(controller.state(), QStringLiteral("loading"));
  QCOMPARE(controller.egressMode(), QStringLiteral("direct_fallback"));
  QCOMPARE(target.prepareCount, 1);
  QCOMPARE(target.loadCount, 1);

  controller.stop();
  scheduler.runDue();
}

void LivePlayerTests::c30SourcesTrackPreferencesAndDvrBoundsAreStrict() {
  auto parsed = Live::parseSessionCreated(
      QJsonDocument::fromJson(createdResponse(false)));
  QVERIFY2(parsed, qPrintable(parsed.error));
  QCOMPARE(parsed.value->availableSources.size(), 2);
  QVERIFY(parsed.value->trackPreferences.audio.has_value());
  QCOMPARE(parsed.value->trackPreferences.audio->language,
           QStringLiteral("es"));
  QVERIFY(parsed.value->trackPreferences.subtitle.has_value());
  QCOMPARE(parsed.value->trackPreferences.subtitle->trackId,
           QStringLiteral("no"));

  QJsonObject duplicate =
      QJsonDocument::fromJson(createdResponse(false)).object();
  QJsonArray sources =
      duplicate.value(QStringLiteral("availableSources")).toArray();
  sources.append(sources.first());
  duplicate.insert(QStringLiteral("availableSources"), sources);
  const auto rejected = Live::parseSessionCreated(QJsonDocument(duplicate));
  QVERIFY(!rejected);
  QVERIFY(rejected.error.contains(QStringLiteral("duplicate")));

  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(jsonResponse(detailResponse(5)));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();
  QCOMPARE(controller.availableSources().size(), 2);
  QCOMPARE(controller.preferredAudioTrack().value(QStringLiteral("language")),
           QStringLiteral("es"));
  QCOMPARE(controller.preferredSubtitleTrack().value(QStringLiteral("trackId")),
           QStringLiteral("no"));
  QCOMPARE(controller.clampWindowPosition(-100.0), 0.0);
  QCOMPARE(controller.clampWindowPosition(2'000.0), 1'800.0);

  controller.observeMpv(
      {{QStringLiteral("coreIdle"), false},
       {QStringLiteral("pausedForCache"), false},
       {QStringLiteral("paused"), false},
       {QStringLiteral("distanceFromLiveEdgeSeconds"), 10.0},
       {QStringLiteral("audioTracks"),
        QVariantList{
            QVariantMap{{QStringLiteral("id"), QStringLiteral("audio-1")},
                        {QStringLiteral("language"), QStringLiteral("en")},
                        {QStringLiteral("title"), QStringLiteral("Main")}},
            QVariantMap{{QStringLiteral("id"), QStringLiteral("audio-2")},
                        {QStringLiteral("language"), QStringLiteral("es")},
                        {QStringLiteral("title"), QStringLiteral("Spanish")}}}},
       {QStringLiteral("subtitleTracks"), QVariantList{}},
       {QStringLiteral("audioTrackId"), QStringLiteral("audio-2")},
       {QStringLiteral("subtitleTrackId"), QStringLiteral("no")}});
  QCOMPARE(controller.seekDeltaForWindowPosition(-5.0), -1'790.0);
  QCOMPARE(controller.seekDeltaForWindowPosition(99'000.0), 10.0);
  controller.selectTrack(QStringLiteral("audio"), QStringLiteral("audio-2"));
  scheduler.runDue();
  QCOMPARE(network.capturedRequests().size(), 3);
  const QJsonObject heartbeat =
      QJsonDocument::fromJson(network.capturedRequests().at(2).body).object();
  QCOMPARE(heartbeat.value(QStringLiteral("audioTrackId")).toString(),
           QStringLiteral("audio-2"));
  QCOMPARE(heartbeat.value(QStringLiteral("audioTrackLanguage")).toString(),
           QStringLiteral("es"));
  QCOMPARE(heartbeat.value(QStringLiteral("audioTrackTitle")).toString(),
           QStringLiteral("Spanish"));
  QCOMPARE(heartbeat.value(QStringLiteral("subtitleTrackId")).toString(),
           QStringLiteral("no"));

  controller.stop();
  scheduler.runDue();
}

void LivePlayerTests::
    controllerCreatesHeartbeatsObservesAndClearsWithoutLibraryCalls() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"),
                   QStringLiteral("Fixture Event"));
  QCOMPARE(controller.state(), QStringLiteral("creating_session"));
  scheduler.runDue();
  scheduler.runDue();

  QCOMPARE(target.prepareCount, 1);
  QCOMPARE(target.loadCount, 1);
  QVERIFY(target.token.isEmpty());
  QCOMPARE(target.mode, QStringLiteral("client_direct"));
  QCOMPARE(target.url, QUrl(QStringLiteral(
                           "https://public.example.invalid/live/master.m3u8")));
  QCOMPARE(controller.revision(), qint64{4});
  QCOMPARE(network.capturedRequests().size(), 2);
  QCOMPARE(network.capturedRequests().at(0).operation,
           QNetworkAccessManager::PostOperation);
  QCOMPARE(network.capturedRequests().at(0).url.path(),
           QStringLiteral("/api/v1/live/sessions"));
  QVERIFY(!header(network.capturedRequests().at(0),
                  QByteArrayLiteral("Idempotency-Key"))
               .isEmpty());
  const QJsonObject createBody =
      QJsonDocument::fromJson(network.capturedRequests().at(0).body).object();
  QCOMPARE(createBody.value(QStringLiteral("providerId")).toString(),
           kProviderId);
  QVERIFY(!createBody.contains(QStringLiteral("mediaId")));

  const QJsonObject heartbeat =
      QJsonDocument::fromJson(network.capturedRequests().at(1).body).object();
  QCOMPARE(heartbeat.value(QStringLiteral("expectedRevision")).toInteger(),
           qint64{3});
  QCOMPARE(heartbeat.value(QStringLiteral("playerState")).toString(),
           QStringLiteral("loading"));
  for (const QString &forbidden :
       {QStringLiteral("positionSeconds"), QStringLiteral("durationSeconds"),
        QStringLiteral("mediaItemId"), QStringLiteral("eventType")}) {
    QVERIFY(!heartbeat.contains(forbidden));
  }

  controller.observeMpv(
      {{QStringLiteral("pausedForCache"), true},
       {QStringLiteral("distanceFromLiveEdgeSeconds"), 7.5},
       {QStringLiteral("audioTracks"),
        QVariantList{
            QVariantMap{{QStringLiteral("id"), QStringLiteral("audio-1")}}}},
       {QStringLiteral("subtitleTracks"), QVariantList{}}});
  QCOMPARE(controller.state(), QStringLiteral("buffering"));
  QVERIFY(controller.buffering());
  QCOMPARE(controller.distanceFromLiveEdge(), 7.5);

  controller.observeMpv({{QStringLiteral("pausedForCache"), true},
                         {QStringLiteral("coreIdle"), false},
                         {QStringLiteral("paused"), true}});
  QCOMPARE(controller.state(), QStringLiteral("paused"));
  QVERIFY(!controller.buffering());

  controller.observeMpv({{QStringLiteral("pausedForCache"), false},
                         {QStringLiteral("coreIdle"), false},
                         {QStringLiteral("paused"), false}});
  QCOMPARE(controller.state(), QStringLiteral("playing"));
  controller.routeExited();
  QCOMPARE(controller.state(), QStringLiteral("idle"));
  QVERIFY(target.token.isEmpty());
  QVERIFY(target.clearCount >= 2);
  scheduler.runDue();
  QCOMPARE(network.capturedRequests().size(), 3);
  QCOMPARE(network.capturedRequests().last().url.path(),
           QStringLiteral("/api/v1/live/sessions/") + kSessionId);
  QVERIFY(network.capturedRequests().last().url.query().contains(
      QStringLiteral("expectedRevision=4")));

  for (const CapturedNetworkRequest &request : network.capturedRequests()) {
    QVERIFY(request.url.path().startsWith(QStringLiteral("/api/v1/live/")));
    QVERIFY(!request.url.path().contains(QStringLiteral("playback/progress")));
    QVERIFY(!request.url.path().contains(QStringLiteral("media-interactions")));
    QVERIFY(!request.url.path().contains(QStringLiteral("up-next")));
    QVERIFY(!request.url.query().contains(QStringLiteral("token"),
                                          Qt::CaseInsensitive));
  }
}

void LivePlayerTests::relayTokenIsHeaderScopedAndClearedBetweenLoads() {
  QCOMPARE(MpvItem::authorizationHeaderFields(
               QStringLiteral("elx-live-token-v1.test-secret-value")),
           QVariantList{QStringLiteral(
               "Authorization: Bearer elx-live-token-v1.test-secret-value")});
  QVERIFY(MpvItem::authorizationHeaderFields(
              QStringLiteral("elx-live-token-v1.bad\r\nInjected: yes"))
              .isEmpty());
  QVERIFY(MpvItem::authorizationHeaderFields(QString()).isEmpty());

  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example:8443"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse(true)));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();
  QCOMPARE(target.token,
           QByteArrayLiteral("elx-live-token-v1.test-secret-value"));
  QCOMPARE(target.url,
           QUrl(QStringLiteral("https://server.example:8443/api/v1/live/sessions/") +
                kSessionId + QStringLiteral("/delivery/hls/manifest.m3u8")));
  QVERIFY(!target.url.hasQuery());

  controller.stop();
  QVERIFY(target.token.isEmpty());
  scheduler.runDue();
  QVERIFY(QSettings()
              .value(QStringLiteral("live/pendingEndSessionId"))
              .toString()
              .isEmpty());
}

void LivePlayerTests::routeExitCancelsInflightHeartbeatWithoutFailureReentry() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse(), 200, 50));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  QCOMPARE(controller.state(), QStringLiteral("loading"));
  QCOMPARE(network.capturedRequests().size(), 2);

  controller.routeExited();
  QCOMPARE(controller.state(), QStringLiteral("idle"));
  QVERIFY(controller.errorCode().isEmpty());
  QCOMPARE(network.capturedRequests().size(), 3);
  scheduler.runDue();
  scheduler.advance(50);
  QCOMPARE(controller.state(), QStringLiteral("idle"));
  QVERIFY(target.token.isEmpty());
}

void LivePlayerTests::failedEndIsRetriedOnTheNextAuthenticatedStart() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  ScriptedHttpResponse failedEnd;
  failedEnd.networkError = QNetworkReply::TemporaryNetworkFailureError;
  network.enqueue(failedEnd);
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget firstTarget;
  {
    LivePlayerController first(&live, &firstTarget);
    first.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                QStringLiteral("lvk1.stream.abcdefghijklmnop"));
    scheduler.runDue();
    scheduler.runDue();
    first.routeExited();
    scheduler.runDue();
  }
  QCOMPARE(
      QSettings().value(QStringLiteral("live/pendingEndSessionId")).toString(),
      kSessionId);

  network.enqueue(emptyResponse());
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  FakePlaybackTarget secondTarget;
  LivePlayerController second(&live, &secondTarget);
  const qsizetype before = network.capturedRequests().size();
  second.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
               QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  QCOMPARE(network.capturedRequests().size(), before + 2);
  QCOMPARE(network.capturedRequests().at(before).url.path(),
           QStringLiteral("/api/v1/live/sessions/") + kSessionId);
  QCOMPARE(network.capturedRequests().at(before + 1).operation,
           QNetworkAccessManager::PostOperation);
  scheduler.runDue();
  scheduler.runDue();
  QVERIFY(QSettings()
              .value(QStringLiteral("live/pendingEndSessionId"))
              .toString()
              .isEmpty());
}

void LivePlayerTests::
    c22RecoveryApiBuildsStrictRefreshAndManualFailoverRequests() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(
      jsonResponse(recoveredResponse(6, kSourceKey, QStringLiteral("Primary"),
                                     QByteArrayLiteral("token-refresh-0001"))));
  network.enqueue(jsonResponse(
      recoveredResponse(9, kBackupSourceKey, QStringLiteral("Backup"),
                        QByteArrayLiteral("token-backup-00002"))));
  LiveApiClient live(&auth, &network);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);

  const quint64 refreshId = live.refreshSession(
      kSessionId, 4, QStringLiteral("upstream_unauthorized"), 11);
  const quint64 failoverId = live.failoverSession(
      kSessionId, 6, QStringLiteral("manual_source_switch"), kBackupSourceKey,
      11);
  QVERIFY(refreshId > 0);
  QVERIFY(failoverId > refreshId);
  scheduler.runDue();

  QCOMPARE(network.capturedRequests().size(), 2);
  const CapturedNetworkRequest &refresh = network.capturedRequests().at(0);
  QCOMPARE(refresh.operation, QNetworkAccessManager::PostOperation);
  QCOMPARE(refresh.transferTimeoutMs, 120'000);
  QCOMPARE(refresh.url.path(), QStringLiteral("/api/v1/live/sessions/") +
                                   kSessionId + QStringLiteral("/refresh"));
  QVERIFY(!refresh.url.hasQuery());
  QCOMPARE(header(refresh, QByteArrayLiteral("Authorization")),
           QByteArrayLiteral("Bearer account-access-token"));
  QJsonObject body = QJsonDocument::fromJson(refresh.body).object();
  QCOMPARE(body.value(QStringLiteral("expectedRevision")).toInteger(),
           qint64{4});
  QCOMPARE(body.value(QStringLiteral("reason")).toString(),
           QStringLiteral("upstream_unauthorized"));
  QVERIFY(!body.contains(QStringLiteral("requestedSourceKey")));

  const CapturedNetworkRequest &failover = network.capturedRequests().at(1);
  QCOMPARE(failover.transferTimeoutMs, 120'000);
  QCOMPARE(failover.url.path(), QStringLiteral("/api/v1/live/sessions/") +
                                    kSessionId + QStringLiteral("/failover"));
  body = QJsonDocument::fromJson(failover.body).object();
  QCOMPARE(body.value(QStringLiteral("reason")).toString(),
           QStringLiteral("manual_source_switch"));
  QCOMPARE(body.value(QStringLiteral("requestedSourceKey")).toString(),
           kBackupSourceKey);

  const quint64 invalidId = live.refreshSession(
      kSessionId, 9, QStringLiteral("manual_source_switch"), 11);
  QVERIFY(invalidId > failoverId);
  QCoreApplication::processEvents();
  QCOMPARE(network.capturedRequests().size(), 2);
  QCOMPARE(failed.size(), 1);
}

void LivePlayerTests::
    c22ControllerRefreshesThenFailsOverWithoutDuplicateActions() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse(true)));
  network.enqueue(jsonResponse(detailResponse(4)));
  network.enqueue(jsonResponse(
      recoveredResponse(6, kRotatedSourceKey, QStringLiteral("Primary"),
                        QByteArrayLiteral("token-refresh-0001"))));
  network.enqueue(jsonResponse(detailResponse(
      7, QStringLiteral("playing"), kRotatedSourceKey,
      QStringLiteral("Primary"))));
  network.enqueue(jsonResponse(
      recoveredResponse(10, kBackupSourceKey, QStringLiteral("Backup"),
                        QByteArrayLiteral("token-backup-00002"))));
  network.enqueue(
      jsonResponse(detailResponse(11, QStringLiteral("playing"),
                                  kBackupSourceKey, QStringLiteral("Backup"))));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();
  QCOMPARE(controller.revision(), qint64{4});

  controller.observeMpv({{QStringLiteral("error"),
                          QStringLiteral("HTTP error 401 Unauthorized")}});
  controller.observeMpv({{QStringLiteral("error"),
                          QStringLiteral("HTTP error 401 Unauthorized")}});
  QCOMPARE(controller.state(), QStringLiteral("refreshing"));
  scheduler.runDue();
  scheduler.runDue();
  QCOMPARE(controller.revision(), qint64{7});
  QCOMPARE(controller.selectedSourceKey(), kRotatedSourceKey);
  QCOMPARE(target.token, QByteArrayLiteral("token-refresh-0001"));

  controller.observeMpv({{QStringLiteral("error"),
                          QStringLiteral("HTTP error 401 Unauthorized")}});
  QCOMPARE(controller.state(), QStringLiteral("switching_source"));
  scheduler.runDue();
  scheduler.runDue();
  QCOMPARE(controller.revision(), qint64{11});
  QCOMPARE(controller.selectedSourceLabel(), QStringLiteral("Backup"));
  QCOMPARE(target.token, QByteArrayLiteral("token-backup-00002"));
  QCOMPARE(target.loadCount, 3);

  int refreshRequests = 0;
  int failoverRequests = 0;
  for (const CapturedNetworkRequest &request : network.capturedRequests()) {
    refreshRequests += request.url.path().endsWith(QStringLiteral("/refresh"));
    failoverRequests +=
        request.url.path().endsWith(QStringLiteral("/failover"));
  }
  QCOMPARE(refreshRequests, 1);
  QCOMPARE(failoverRequests, 1);
  controller.stop();
  scheduler.runDue();
}

void LivePlayerTests::
    c22RefreshFailureResyncsRevisionBeforeAutomaticFailover() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse(true)));
  network.enqueue(jsonResponse(detailResponse(4)));
  network.enqueue(jsonResponse(
      errorResponse(QStringLiteral("LIVE_STREAM_UNAVAILABLE")), 502));
  network.enqueue(jsonResponse(detailResponse(6)));
  network.enqueue(jsonResponse(
      recoveredResponse(9, kBackupSourceKey, QStringLiteral("Backup"),
                        QByteArrayLiteral("token-backup-00002"))));
  network.enqueue(
      jsonResponse(detailResponse(10, QStringLiteral("playing"),
                                  kBackupSourceKey, QStringLiteral("Backup"))));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();
  controller.observeMpv(
      {{QStringLiteral("error"), QStringLiteral("HTTP error 403 Forbidden")}});
  scheduler.runDue();
  scheduler.runDue();
  scheduler.runDue();
  scheduler.runDue();

  QCOMPARE(controller.revision(), qint64{10});
  QCOMPARE(controller.selectedSourceLabel(), QStringLiteral("Backup"));
  QCOMPARE(network.capturedRequests().at(3).operation,
           QNetworkAccessManager::GetOperation);
  const QJsonObject failover =
      QJsonDocument::fromJson(network.capturedRequests().at(4).body).object();
  QCOMPARE(failover.value(QStringLiteral("expectedRevision")).toInteger(),
           qint64{6});
  QCOMPARE(failover.value(QStringLiteral("reason")).toString(),
           QStringLiteral("upstream_forbidden"));
  controller.stop();
  scheduler.runDue();
}

void LivePlayerTests::c22DeliveryModeEscalationResetsPerRouteRecoveryState() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse(false)));
  network.enqueue(jsonResponse(detailResponse(4)));
  network.enqueue(jsonResponse(
      errorResponse(QStringLiteral("LIVE_STREAM_UNAVAILABLE")), 502));
  network.enqueue(jsonResponse(detailResponse(6)));
  network.enqueue(jsonResponse(
      recoveredResponse(9, kSourceKey, QStringLiteral("Primary"),
                        QByteArrayLiteral("route-escalation-token"))));
  network.enqueue(jsonResponse(detailResponse(10)));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();
  controller.observeMpv({{QStringLiteral("error"),
                          QStringLiteral("HTTP error 401 Unauthorized")}});
  scheduler.runDue();
  scheduler.runDue();
  scheduler.runDue();
  scheduler.runDue();

  QCOMPARE(controller.deliveryMode(), QStringLiteral("server_relay"));
  QCOMPARE(controller.selectedSourceKey(), kSourceKey);
  QCOMPARE(target.token, QByteArrayLiteral("route-escalation-token"));

  controller.observeMpv({{QStringLiteral("error"),
                          QStringLiteral("HTTP error 401 Unauthorized")}});
  QCOMPARE(controller.state(), QStringLiteral("refreshing"));
  QVERIFY(network.capturedRequests().last().url.path().endsWith(
      QStringLiteral("/refresh")));
}

void LivePlayerTests::c22ManualSourceSwitchRotatesPlaybackExactlyOnce() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse(true)));
  network.enqueue(jsonResponse(detailResponse(4)));
  network.enqueue(jsonResponse(
      recoveredResponse(7, kBackupSourceKey, QStringLiteral("Backup"),
                        QByteArrayLiteral("manual-backup-token"))));
  network.enqueue(
      jsonResponse(detailResponse(8, QStringLiteral("playing"),
                                  kBackupSourceKey, QStringLiteral("Backup"))));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();

  controller.switchSource(kBackupSourceKey);
  QCOMPARE(controller.state(), QStringLiteral("switching_source"));
  scheduler.runDue();
  scheduler.runDue();

  QCOMPARE(controller.revision(), qint64{8});
  QCOMPARE(controller.selectedSourceLabel(), QStringLiteral("Backup"));
  QCOMPARE(target.token, QByteArrayLiteral("manual-backup-token"));
  QCOMPARE(target.loadCount, 2);
  const CapturedNetworkRequest &request = network.capturedRequests().at(2);
  QCOMPARE(request.url.path(), QStringLiteral("/api/v1/live/sessions/") +
                                   kSessionId + QStringLiteral("/failover"));
  const QJsonObject body = QJsonDocument::fromJson(request.body).object();
  QCOMPARE(body.value(QStringLiteral("expectedRevision")).toInteger(),
           qint64{4});
  QCOMPARE(body.value(QStringLiteral("reason")).toString(),
           QStringLiteral("manual_source_switch"));
  QCOMPARE(body.value(QStringLiteral("requestedSourceKey")).toString(),
           kBackupSourceKey);
  controller.stop();
  scheduler.runDue();
}

void LivePlayerTests::c22HealthyLeaseRenewalDoesNotReloadPlayback() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(expiringCreatedResponse()));
  network.enqueue(jsonResponse(detailResponse(4)));
  network.enqueue(jsonResponse(detailResponse(5)));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();

  QCOMPARE(controller.revision(), qint64{4});
  QCOMPARE(target.prepareCount, 1);
  QCOMPARE(target.loadCount, 1);
  QCOMPARE(network.capturedRequests().size(), 2);
  QCOMPARE(network.capturedRequests().at(1).url.path(),
           QStringLiteral("/api/v1/live/sessions/") + kSessionId +
               QStringLiteral("/heartbeat"));

  controller.observeMpv(
      {{QStringLiteral("coreIdle"), false},
       {QStringLiteral("pausedForCache"), false},
       {QStringLiteral("paused"), false},
       {QStringLiteral("playbackPositionSeconds"), 30.0},
       {QStringLiteral("audioTracks"),
        QVariantList{
            QVariantMap{{QStringLiteral("id"), QStringLiteral("audio-1")},
                        {QStringLiteral("language"), QStringLiteral("en")}}}},
       {QStringLiteral("subtitleTracks"), QVariantList{}},
       {QStringLiteral("audioTrackId"), QStringLiteral("audio-1")},
       {QStringLiteral("subtitleTrackId"), QStringLiteral("no")}});
  controller.sendHeartbeatNow();
  scheduler.runDue();

  QCOMPARE(controller.revision(), qint64{5});
  QCOMPARE(target.prepareCount, 1);
  QCOMPARE(target.loadCount, 1);
  QCOMPARE(network.capturedRequests().size(), 3);
  const QJsonObject renewedLease =
      QJsonDocument::fromJson(network.capturedRequests().at(2).body).object();
  QVERIFY(!renewedLease.contains(QStringLiteral("audioTrackId")));
  QVERIFY(!renewedLease.contains(QStringLiteral("subtitleTrackId")));
  for (const CapturedNetworkRequest &request : network.capturedRequests()) {
    QVERIFY(!request.url.path().endsWith(QStringLiteral("/refresh")));
  }
  controller.stop();
  scheduler.runDue();
}

void LivePlayerTests::c22ExpectedEndAndExhaustionDoNotEnterRetryLoops() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));

  {
    DeterministicScheduler scheduler;
    ScriptedNetworkAccessManager network(scheduler);
    network.enqueue(jsonResponse(createdResponse()));
    network.enqueue(jsonResponse(detailResponse(4)));
    network.enqueue(emptyResponse());
    LiveApiClient live(&auth, &network);
    FakePlaybackTarget target;
    LivePlayerController controller(&live, &target);
    controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                     QStringLiteral("lvk1.stream.abcdefghijklmnop"), {},
                     QDateTime::currentDateTimeUtc().addSecs(5));
    scheduler.runDue();
    scheduler.runDue();
    controller.observeMpv({{QStringLiteral("eofReached"), true}});
    QCOMPARE(controller.state(), QStringLiteral("ended"));
    scheduler.runDue();
    for (const CapturedNetworkRequest &request : network.capturedRequests()) {
      QVERIFY(!request.url.path().endsWith(QStringLiteral("/refresh")));
      QVERIFY(!request.url.path().endsWith(QStringLiteral("/failover")));
    }
  }

  {
    DeterministicScheduler scheduler;
    ScriptedNetworkAccessManager network(scheduler);
    network.enqueue(jsonResponse(createdResponse(true)));
    network.enqueue(jsonResponse(detailResponse(4)));
    network.enqueue(jsonResponse(
        errorResponse(QStringLiteral("LIVE_FAILOVER_EXHAUSTED"), false), 503));
    network.enqueue(emptyResponse());
    LiveApiClient live(&auth, &network);
    FakePlaybackTarget target;
    LivePlayerController controller(&live, &target);
    controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                     QStringLiteral("lvk1.stream.abcdefghijklmnop"));
    scheduler.runDue();
    scheduler.runDue();
    controller.observeMpv(
        {{QStringLiteral("error"), QStringLiteral("HTTP 401 Unauthorized")}});
    scheduler.runDue();
    scheduler.runDue();
    QCOMPARE(controller.state(), QStringLiteral("unavailable"));
    QCOMPARE(controller.errorCode(), QStringLiteral("LIVE_FAILOVER_EXHAUSTED"));
    const qsizetype requestCount = network.capturedRequests().size();
    scheduler.runDue();
    QCOMPARE(network.capturedRequests().size(), requestCount);
  }
}

void LivePlayerTests::c22ReconnectPolicyIsBoundedAndCancellationStopsReloads() {
  constexpr std::array<int, 5> caps{1'000, 2'000, 4'000, 8'000, 15'000};
  for (int attempt = 0; attempt < static_cast<int>(caps.size()); ++attempt) {
    const int delay =
        LivePlayerController::reconnectDelayMs(kSessionId, attempt);
    QVERIFY(delay >= 0);
    QVERIFY(delay <= caps[static_cast<std::size_t>(attempt)]);
    QCOMPARE(delay,
             LivePlayerController::reconnectDelayMs(kSessionId, attempt));
  }
  QCOMPARE(LivePlayerController::reconnectDelayMs(kSessionId, 5), -1);

  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse(4)));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();

  const qsizetype beforeInvalidSwitch = network.capturedRequests().size();
  controller.switchSource(kSourceKey);
  QCOMPARE(controller.errorCode(),
           QStringLiteral("LIVE_CLIENT_INVALID_REQUEST"));
  QCOMPARE(network.capturedRequests().size(), beforeInvalidSwitch);

  controller.observeMpv(
      {{QStringLiteral("error"), QStringLiteral("connection reset")}});
  QCOMPARE(controller.state(), QStringLiteral("reconnecting"));
  QCOMPARE(controller.reconnectAttempt(), 1);
  controller.retryRecoveryNow();
  QCOMPARE(controller.state(), QStringLiteral("loading"));
  QCOMPARE(target.loadCount, 2);
  controller.observeMpv({{QStringLiteral("eofReached"), true}});
  QCOMPARE(controller.reconnectAttempt(), 2);
  controller.cancelRecovery();
  QCOMPARE(controller.state(), QStringLiteral("unavailable"));
  const int loads = target.loadCount;
  scheduler.runDue();
  QCOMPARE(target.loadCount, loads);
}

void LivePlayerTests::c22RouteExitDiscardsDelayedRecoveryReplyAndToken() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse(true)));
  network.enqueue(jsonResponse(detailResponse(4)));
  network.enqueue(
      jsonResponse(recoveredResponse(6, kSourceKey, QStringLiteral("Primary"),
                                     QByteArrayLiteral("late-secret-token")),
                   200, 50));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();
  controller.observeMpv(
      {{QStringLiteral("error"), QStringLiteral("HTTP 410 Gone")}});
  QCOMPARE(controller.state(), QStringLiteral("refreshing"));
  controller.routeExited();
  QCOMPARE(controller.state(), QStringLiteral("idle"));
  scheduler.runDue();
  scheduler.advance(50);
  QCOMPARE(controller.state(), QStringLiteral("idle"));
  QCOMPARE(target.loadCount, 1);
  QVERIFY(target.token.isEmpty());
}

void LivePlayerTests::c22AdvancingPlaybackSuppressesStaleBufferingSignals() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse(4)));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();

  controller.observeMpv({
      {QStringLiteral("coreIdle"), true},
      {QStringLiteral("pausedForCache"), true},
      {QStringLiteral("playbackPositionSeconds"), 10.0},
  });
  QCOMPARE(controller.state(), QStringLiteral("playing"));
  QVERIFY(!controller.buffering());

  controller.observeMpv({
      {QStringLiteral("coreIdle"), true},
      {QStringLiteral("pausedForCache"), true},
      {QStringLiteral("playbackPositionSeconds"), 10.0},
  });
  QCOMPARE(controller.state(), QStringLiteral("buffering"));

  controller.observeMpv({
      {QStringLiteral("coreIdle"), true},
      {QStringLiteral("pausedForCache"), true},
      {QStringLiteral("playbackPositionSeconds"), 10.5},
  });
  QCOMPARE(controller.state(), QStringLiteral("playing"));
  QVERIFY(!controller.buffering());
  controller.stop();
  scheduler.runDue();
}

void LivePlayerTests::c22MpvLifecycleEventsOwnTransportRecovery() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse(4)));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();

  MpvItem player;
  QVERIFY(controller.attachPlayer(&player));
  QVERIFY(QMetaObject::invokeMethod(&player, "liveFileLoaded",
                                    Qt::DirectConnection));
  QCOMPARE(controller.state(), QStringLiteral("playing"));
  QVERIFY(QMetaObject::invokeMethod(&player, "liveFileEnded",
                                    Qt::DirectConnection,
                                    Q_ARG(QString, QStringLiteral("stop"))));
  QCOMPARE(controller.state(), QStringLiteral("playing"));
  QVERIFY(QMetaObject::invokeMethod(&player, "liveFileEnded",
                                    Qt::DirectConnection,
                                    Q_ARG(QString, QStringLiteral("error"))));
  QCOMPARE(controller.state(), QStringLiteral("reconnecting"));
  QCOMPARE(controller.reconnectAttempt(), 1);
  controller.stop();
  scheduler.runDue();
}

namespace {

const QString kCleanupIncomplete =
    QStringLiteral("The Live session ended, but delivery cleanup is incomplete.");

} // namespace

void LivePlayerTests::cleanupIncompleteOnARefreshTakesTheSameRoadAsBefore() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse(true)));
  network.enqueue(jsonResponse(detailResponse(4)));
  network.enqueue(jsonResponse(
      errorResponse(QStringLiteral("LIVE_CLEANUP_INCOMPLETE"), true,
                    kCleanupIncomplete),
      503));
  // The replayed start is held, so that what follows the refusal is seen alone.
  network.enqueue(jsonResponse(createdResponse(true), 200, 60'000));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();
  QCOMPARE(controller.revision(), qint64{4});
  const QByteArray idempotencyKey =
      header(network.capturedRequests().constFirst(), "Idempotency-Key");
  QVERIFY(!idempotencyKey.isEmpty());

  controller.observeMpv({{QStringLiteral("error"),
                          QStringLiteral("HTTP error 401 Unauthorized")}});
  controller.observeMpv({{QStringLiteral("error"),
                          QStringLiteral("HTTP error 401 Unauthorized")}});
  QCOMPARE(controller.state(), QStringLiteral("refreshing"));
  const qsizetype before = network.capturedRequests().size();
  QVERIFY(network.capturedRequests().constLast().url.path().endsWith(
      QStringLiteral("/refresh")));
  scheduler.runDue();

  // The refusal replays the start once with the same key, as a network fault did.
  QCOMPARE(network.capturedRequests().size(), before + 1);
  const CapturedNetworkRequest &replay = network.capturedRequests().constLast();
  QCOMPARE(replay.operation, QNetworkAccessManager::PostOperation);
  QCOMPARE(replay.url.path(), QStringLiteral("/api/v1/live/sessions"));
  QCOMPARE(header(replay, "Idempotency-Key"), idempotencyKey);
  QCOMPARE(controller.state(), QStringLiteral("refreshing"));
  controller.routeExited();
  scheduler.runDue();
}

void LivePlayerTests::cleanupIncompleteOnAStartSaysTheServersWords() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(
      errorResponse(QStringLiteral("LIVE_CLEANUP_INCOMPLETE"), true,
                    kCleanupIncomplete),
      503));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();

  QCOMPARE(controller.state(), QStringLiteral("failed"));
  QCOMPARE(controller.errorCode(), QStringLiteral("LIVE_CLEANUP_INCOMPLETE"));
  QCOMPARE(controller.failureMessage(), kCleanupIncomplete);
  QVERIFY(controller.failureRetryable());
  scheduler.runDue();
  QCOMPARE(network.capturedRequests().size(), 1);
  QCOMPARE(target.loadCount, 0);
}

void LivePlayerTests::cleanupIncompleteOnAnEndKeepsTheEnd() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(jsonResponse(
      errorResponse(QStringLiteral("LIVE_CLEANUP_INCOMPLETE"), true,
                    kCleanupIncomplete),
      503));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();
  controller.routeExited();
  scheduler.runDue();

  QCOMPARE(network.capturedRequests().constLast().operation,
           QNetworkAccessManager::CustomOperation);
  QCOMPARE(failed.count(), 1);
  QCOMPARE(failed.first().at(3).toMap().value(QStringLiteral("code")).toString(),
           QStringLiteral("LIVE_CLEANUP_INCOMPLETE"));
  // Still kept, so the next start sends the end again, as today.
  QCOMPARE(
      QSettings().value(QStringLiteral("live/pendingEndSessionId")).toString(),
      kSessionId);
}

namespace {

const QString kUnknownAnswer =
    QStringLiteral("The server answered in a way Elixir doesn't understand.");

// A refusal in Live's own form with a code this app does not know.
ScriptedHttpResponse unknownRefusal(int status) {
  return jsonResponse(errorResponse(QStringLiteral("LIVE_SOMETHING_NEW"), false,
                                    QStringLiteral("Something new.")),
                      status);
}

// Today's network failure: the server could not be reached at all.
ScriptedHttpResponse unreachable() {
  ScriptedHttpResponse response;
  response.statusCode = 0;
  response.networkError = QNetworkReply::ConnectionRefusedError;
  return response;
}

// Everything the player did on one road, but the code and the words of its failure.
struct Road {
  QStringList events;
  QStringList requests;
  QString state;
  bool retryable{false};
  int loads{0};
  QString source;
  QStringList kept;
  QString errorCode;
  QString message;
};

// Plays one road on the scripted network, refusing its step with `refusal`.
Road travel(const QString &road, const ScriptedHttpResponse &refusal) {
  QSettings().clear();
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  Road result;
  QObject::connect(&controller, &LivePlayerController::stateChanged, &controller,
                   [&controller, &result]() {
                     result.events.append(
                         QStringLiteral("state %1, attempt %2, counting %3")
                             .arg(controller.state())
                             .arg(controller.reconnectAttempt())
                             .arg(controller.reconnectSecondsRemaining() > 0
                                      ? QStringLiteral("yes")
                                      : QStringLiteral("no")));
                   });
  QObject::connect(&controller, &LivePlayerController::errorChanged, &controller,
                   [&controller, &result]() {
                     result.events.append(
                         QStringLiteral("failure, retryable %1")
                             .arg(controller.failureRetryable()
                                      ? QStringLiteral("yes")
                                      : QStringLiteral("no")));
                   });
  const auto playOn = [&]() {
    controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                     QStringLiteral("lvk1.stream.abcdefghijklmnop"));
    scheduler.runDue();
    scheduler.runDue();
    controller.observeMpv({{QStringLiteral("coreIdle"), false},
                           {QStringLiteral("pausedForCache"), false},
                           {QStringLiteral("paused"), false}});
  };
  const auto unauthorized = [&controller]() {
    controller.observeMpv({{QStringLiteral("error"),
                            QStringLiteral("HTTP error 401 Unauthorized")}});
  };

  if (road == QStringLiteral("start")) {
    network.enqueue(refusal);
    controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                     QStringLiteral("lvk1.stream.abcdefghijklmnop"));
    scheduler.runDue();
    scheduler.advance(60'000);
    QCoreApplication::processEvents();
  } else if (road == QStringLiteral("heartbeat")) {
    network.enqueue(jsonResponse(createdResponse()));
    network.enqueue(jsonResponse(detailResponse(4)));
    playOn();
    // Refused, then refused once more after the first reconnect, then answered.
    network.enqueue(refusal);
    controller.sendHeartbeatNow();
    scheduler.runDue();
    result.events.append(QStringLiteral("-- after the refusal"));
    network.enqueue(refusal);
    controller.retryRecoveryNow();
    scheduler.runDue();
    network.enqueue(jsonResponse(detailResponse(5)));
    controller.retryRecoveryNow();
    scheduler.runDue();
    controller.observeMpv({{QStringLiteral("coreIdle"), false},
                           {QStringLiteral("pausedForCache"), false},
                           {QStringLiteral("paused"), false}});
    network.enqueue(emptyResponse());
    controller.stop();
    scheduler.runDue();
  } else if (road == QStringLiteral("renewal") ||
             road == QStringLiteral("replay")) {
    network.enqueue(jsonResponse(createdResponse(true)));
    network.enqueue(jsonResponse(detailResponse(4)));
    controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                     QStringLiteral("lvk1.stream.abcdefghijklmnop"));
    scheduler.runDue();
    scheduler.runDue();
    network.enqueue(refusal);
    if (road == QStringLiteral("renewal")) {
      // The replayed start is answered and the playback goes on.
      network.enqueue(jsonResponse(
          recoveredResponse(5, kSourceKey, QStringLiteral("Primary"),
                            QByteArrayLiteral("token-replayed-0001"))));
      network.enqueue(jsonResponse(detailResponse(6)));
    } else {
      network.enqueue(refusal);
      network.enqueue(emptyResponse());
    }
    unauthorized();
    unauthorized();
    scheduler.runDue();
    scheduler.runDue();
    scheduler.runDue();
    if (road == QStringLiteral("renewal")) {
      result.source = controller.selectedSourceKey();
      network.enqueue(emptyResponse());
      controller.stop();
      scheduler.runDue();
    }
  } else if (road == QStringLiteral("person's move") ||
             road == QStringLiteral("automatic move")) {
    network.enqueue(jsonResponse(createdResponse(true)));
    network.enqueue(jsonResponse(detailResponse(4)));
    controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                     QStringLiteral("lvk1.stream.abcdefghijklmnop"));
    scheduler.runDue();
    scheduler.runDue();
    if (road == QStringLiteral("person's move")) {
      network.enqueue(refusal);
      network.enqueue(jsonResponse(
          recoveredResponse(5, kSourceKey, QStringLiteral("Primary"),
                            QByteArrayLiteral("token-replayed-0001"))));
      network.enqueue(jsonResponse(detailResponse(6)));
      controller.switchSource(kBackupSourceKey);
    } else {
      // A renewal that worked, then the picture refused again: the app moves by itself.
      network.enqueue(jsonResponse(
          recoveredResponse(6, kRotatedSourceKey, QStringLiteral("Primary"),
                            QByteArrayLiteral("token-refresh-0001"))));
      network.enqueue(jsonResponse(detailResponse(
          7, QStringLiteral("playing"), kRotatedSourceKey,
          QStringLiteral("Primary"))));
      unauthorized();
      unauthorized();
      scheduler.runDue();
      scheduler.runDue();
      network.enqueue(refusal);
      network.enqueue(jsonResponse(
          recoveredResponse(8, kRotatedSourceKey, QStringLiteral("Primary"),
                            QByteArrayLiteral("token-replayed-0001"))));
      network.enqueue(jsonResponse(detailResponse(
          9, QStringLiteral("playing"), kRotatedSourceKey,
          QStringLiteral("Primary"))));
      unauthorized();
    }
    scheduler.runDue();
    scheduler.runDue();
    scheduler.runDue();
    result.source = controller.selectedSourceKey();
    network.enqueue(emptyResponse());
    controller.stop();
    scheduler.runDue();
  } else if (road == QStringLiteral("end")) {
    network.enqueue(jsonResponse(createdResponse()));
    network.enqueue(jsonResponse(detailResponse()));
    controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                     QStringLiteral("lvk1.stream.abcdefghijklmnop"));
    scheduler.runDue();
    scheduler.runDue();
    network.enqueue(refusal);
    controller.routeExited();
    scheduler.runDue();
  }

  QByteArray firstKey;
  for (const CapturedNetworkRequest &request : network.capturedRequests()) {
    const QByteArray key = header(request, "Idempotency-Key");
    if (firstKey.isEmpty() && !key.isEmpty()) {
      firstKey = key;
    }
    result.requests.append(
        QStringLiteral("%1 %2%3")
            .arg(request.operation == QNetworkAccessManager::CustomOperation
                     ? QStringLiteral("DELETE")
                     : request.operation == QNetworkAccessManager::GetOperation
                           ? QStringLiteral("GET")
                           : QStringLiteral("POST"),
                 request.url.path(),
                 key.isEmpty() ? QString()
                 : key == firstKey ? QStringLiteral(" with the first key")
                                   : QStringLiteral(" with a new key")));
  }
  result.state = controller.state();
  result.retryable = controller.failureRetryable();
  result.loads = target.loadCount;
  if (result.source.isEmpty()) {
    result.source = controller.selectedSourceKey();
  }
  result.kept = keptEnds();
  result.errorCode = controller.errorCode();
  result.message = controller.failureMessage();
  QSettings().clear();
  return result;
}

// The unknown answer took exactly the road today's network failure takes.
void compareWithTheNetworkRoad(const Road &unknown, const Road &network) {
  QCOMPARE(unknown.requests, network.requests);
  QCOMPARE(unknown.events, network.events);
  QCOMPARE(unknown.state, network.state);
  QCOMPARE(unknown.retryable, network.retryable);
  QCOMPARE(unknown.loads, network.loads);
  QCOMPARE(unknown.source, network.source);
  QCOMPARE(unknown.kept, network.kept);
}

} // namespace

void LivePlayerTests::anUnknownAnswerToAStartFailsAsANetworkFaultDoes() {
  const Road unknown = travel(QStringLiteral("start"), unknownRefusal(503));
  const Road network = travel(QStringLiteral("start"), unreachable());
  QCOMPARE(unknown.state, QStringLiteral("failed"));
  QCOMPARE(unknown.errorCode, QStringLiteral("LIVE_CLIENT_UNKNOWN_ANSWER"));
  QCOMPARE(unknown.message, kUnknownAnswer);
  QVERIFY(unknown.retryable);
  // Nothing is sent again by itself.
  QCOMPARE(unknown.requests,
           QStringList{QStringLiteral("POST /api/v1/live/sessions with the first key")});
  QCOMPARE(network.errorCode, QStringLiteral("LIVE_CLIENT_NETWORK"));
  compareWithTheNetworkRoad(unknown, network);
}

void LivePlayerTests::anUnknownAnswerToAHeartbeatTakesTheNetworkRoad() {
  const Road unknown = travel(QStringLiteral("heartbeat"), unknownRefusal(409));
  const Road network = travel(QStringLiteral("heartbeat"), unreachable());
  // The playback is not ended: it reconnects, as for a network fault.
  const qsizetype after = unknown.events.indexOf(QStringLiteral("-- after the refusal"));
  QVERIFY(after > 0);
  QCOMPARE(unknown.events.at(after - 1),
           QStringLiteral("state reconnecting, attempt 1, counting yes"));
  QVERIFY(!unknown.events.contains(QStringLiteral("state failed, attempt 0, counting no")));
  QVERIFY(!unknown.requests.mid(0, unknown.requests.size() - 1)
               .join(QLatin1Char('\n'))
               .contains(QStringLiteral("DELETE")));
  QCOMPARE(unknown.loads, 3);
  QVERIFY(unknown.kept.isEmpty());
  compareWithTheNetworkRoad(unknown, network);
}

void LivePlayerTests::anUnknownAnswerToARenewalReplaysTheStartAsBefore() {
  const Road unknown = travel(QStringLiteral("renewal"), unknownRefusal(503));
  const Road network = travel(QStringLiteral("renewal"), unreachable());
  QVERIFY(unknown.requests.size() >= 4);
  QVERIFY(unknown.requests.at(2).endsWith(QStringLiteral("/refresh")));
  QCOMPARE(unknown.requests.at(3),
           QStringLiteral("POST /api/v1/live/sessions with the first key"));
  QVERIFY(unknown.events.contains(QStringLiteral("state refreshing, attempt 0, counting no")));
  // The replayed start was answered: the playback went on, with no failure shown.
  QVERIFY(unknown.errorCode.isEmpty());
  QCOMPARE(unknown.loads, 2);
  compareWithTheNetworkRoad(unknown, network);
}

void LivePlayerTests::anUnknownAnswerToAMoveToAnotherPictureReplaysTheStart() {
  for (const QString &road :
       {QStringLiteral("person's move"), QStringLiteral("automatic move")}) {
    const Road unknown = travel(road, unknownRefusal(409));
    const Road network = travel(road, unreachable());
    const qsizetype move = unknown.requests.indexOf(
        QStringLiteral("POST /api/v1/live/sessions/") + kSessionId +
        QStringLiteral("/failover"));
    QVERIFY2(move > 0, qPrintable(road));
    QCOMPARE(unknown.requests.value(move + 1),
             QStringLiteral("POST /api/v1/live/sessions with the first key"));
    // The replayed start brought the picture back: no failure shown.
    QVERIFY2(unknown.errorCode.isEmpty(), qPrintable(road + unknown.errorCode));
    QCOMPARE(unknown.source,
             road == QStringLiteral("person's move") ? kSourceKey : kRotatedSourceKey);
    compareWithTheNetworkRoad(unknown, network);
  }
}

void LivePlayerTests::anUnknownAnswerToAReplayedStartEndsTheRecoveryAsBefore() {
  const Road unknown = travel(QStringLiteral("replay"), unknownRefusal(503));
  const Road network = travel(QStringLiteral("replay"), unreachable());
  QCOMPARE(unknown.state, QStringLiteral("unavailable"));
  QCOMPARE(unknown.errorCode, QStringLiteral("LIVE_CLIENT_UNKNOWN_ANSWER"));
  QCOMPARE(unknown.message, kUnknownAnswer);
  QVERIFY(unknown.retryable);
  // One replay, not a second, then the end.
  QCOMPARE(unknown.requests.count(
               QStringLiteral("POST /api/v1/live/sessions with the first key")),
           2);
  QCOMPARE(unknown.requests.constLast(),
           QStringLiteral("DELETE /api/v1/live/sessions/") + kSessionId);
  compareWithTheNetworkRoad(unknown, network);
}

void LivePlayerTests::anUnknownAnswerToAnEndKeepsTheEnd() {
  const Road unknown = travel(QStringLiteral("end"), unknownRefusal(409));
  const Road network = travel(QStringLiteral("end"), unreachable());
  QCOMPARE(unknown.requests.constLast(),
           QStringLiteral("DELETE /api/v1/live/sessions/") + kSessionId);
  QCOMPARE(unknown.kept, QStringList{kSessionId});
  compareWithTheNetworkRoad(unknown, network);
}

void LivePlayerTests::closedReasonIsEmptyUntilTheAppClosesAPlayback() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  QSignalSpy told(&controller, &LivePlayerController::closedReasonChanged);

  QCOMPARE(controller.closedReason(), QString());
  QCOMPARE(controller.property("closedReason").toString(), QString());
  startAndPlay(controller, scheduler);
  QCOMPARE(controller.state(), QStringLiteral("playing"));
  QCOMPARE(controller.closedReason(), QString());
  QCOMPARE(told.count(), 0);
}

void LivePlayerTests::aChangeOfSignInClosesWithItsReason() {
  QStringList order;
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  auth.setSessionState(accountState(kAccountSessionId, 4));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);
  recordOrder(controller, live, &order);

  auth.setSessionState(accountState(kAccountSessionId, 4, kProfileTwo));

  QCOMPARE(order.count(QStringLiteral("closedReasonChanged:signInChanged")), 1);
  const qsizetype reasonAt =
      order.indexOf(QStringLiteral("closedReasonChanged:signInChanged"));
  const qsizetype idleAt = order.indexOf(QStringLiteral("stateChanged:idle"));
  QVERIFY2(reasonAt >= 0 && idleAt > reasonAt, qPrintable(order.join(u' ')));
  QCOMPARE(controller.closedReason(), QStringLiteral("signInChanged"));
  QCOMPARE(controller.state(), QStringLiteral("idle"));
  scheduler.runDue();
}

void LivePlayerTests::theSignInChangeIsToldBeforeAnyCancellation_data() {
  QTest::addColumn<QString>("road");
  QTest::newRow("the sign-in forgotten") << QStringLiteral("forget");
  QTest::newRow("new rights at a renewal") << QStringLiteral("rights");
  QTest::newRow("a sign-out") << QStringLiteral("logout");
}

void LivePlayerTests::theSignInChangeIsToldBeforeAnyCancellation() {
  QFETCH(QString, road);
  QStringList order;
  LocalHttpServer server;
  QVERIFY(server.start());
  ApiClient auth;
  auth.setBaseUrl(server.baseUrl());
  auth.setAuthToken(QStringLiteral("account-access-token"));
  auth.setSessionState(accountState(kAccountSessionId, 4));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  // A heartbeat held on the wire when the change comes, then the end.
  network.enqueue(jsonResponse(detailResponse(5), 200, 1'000));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);
  controller.sendHeartbeatNow();
  QCOMPARE(network.capturedRequests().size(), 3);
  recordOrder(controller, live, &order);

  if (road == QStringLiteral("forget")) {
    auth.setAuthToken(QString());
  } else if (road == QStringLiteral("rights")) {
    auth.setSessionState(accountState(kAccountSessionId, 5));
  } else {
    QSignalSpy done(&auth, &ApiClient::logoutCompleted);
    auth.logout();
    QVERIFY(done.wait(5'000));
  }
  scheduler.runDue();
  scheduler.advance(1'000);

  const QString record = order.join(u' ');
  QVERIFY2(!order.isEmpty(), qPrintable(record));
  QVERIFY2(order.first() == QStringLiteral("closedReasonChanged:signInChanged"),
           qPrintable(record));
  const QStringList states = order.filter(QStringLiteral("stateChanged:"));
  QVERIFY2(!states.isEmpty() &&
               states.first() == QStringLiteral("stateChanged:idle"),
           qPrintable(record));
  QVERIFY2(order.filter(QStringLiteral("errorChanged:")).isEmpty(),
           qPrintable(record));
  QVERIFY2(!order.contains(QStringLiteral("stateChanged:failed")) &&
               !order.contains(QStringLiteral("stateChanged:unavailable")),
           qPrintable(record));
  QCOMPARE(controller.closedReason(), QStringLiteral("signInChanged"));
  QCOMPARE(controller.state(), QStringLiteral("idle"));
}

void LivePlayerTests::theProgrammesEndClosesWithItsReason() {
  QStringList order;
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(emptyResponse());
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  recordOrder(controller, live, &order);

  // The stream reaches its end close to the listed end.
  startAndPlay(controller, scheduler,
               QDateTime::currentDateTimeUtc().addSecs(-10));
  order.clear();
  controller.observeMpv({{QStringLiteral("eofReached"), true}});
  QCOMPARE(controller.state(), QStringLiteral("ended"));
  QCOMPARE(controller.closedReason(), QStringLiteral("programmeEnded"));
  QVERIFY2(order.indexOf(QStringLiteral("closedReasonChanged:programmeEnded")) <
               order.indexOf(QStringLiteral("stateChanged:ended")),
           qPrintable(order.join(u' ')));
  scheduler.runDue();

  // A break close to the listed end closes too, with the same reason.
  startAndPlay(controller, scheduler,
               QDateTime::currentDateTimeUtc().addSecs(10));
  QCOMPARE(controller.closedReason(), QString());
  controller.observeMpv(
      {{QStringLiteral("error"), QStringLiteral("connection reset")}});
  QCOMPARE(controller.state(), QStringLiteral("ended"));
  QCOMPARE(controller.closedReason(), QStringLiteral("programmeEnded"));
  scheduler.runDue();
}

void LivePlayerTests::theServerSayingEndedClosesWithItsReason() {
  QStringList order;
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse(4, QStringLiteral("ended"))));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  recordOrder(controller, live, &order);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();

  QCOMPARE(controller.state(), QStringLiteral("ended"));
  QCOMPARE(controller.closedReason(), QStringLiteral("serverEnded"));
  QVERIFY2(order.indexOf(QStringLiteral("closedReasonChanged:serverEnded")) <
               order.indexOf(QStringLiteral("stateChanged:ended")),
           qPrintable(order.join(u' ')));
}

void LivePlayerTests::aFailureKeepsNoReason() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse(4, QStringLiteral("ended"))));
  network.enqueue(jsonResponse(
      errorResponse(QStringLiteral("LIVE_STREAM_UNAVAILABLE"), false), 422));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  // Ended by the server first, so that the failure after it has a reason to empty.
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();
  QCOMPARE(controller.closedReason(), QStringLiteral("serverEnded"));

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  QCOMPARE(controller.state(), QStringLiteral("failed"));
  QCOMPARE(controller.errorCode(), QStringLiteral("LIVE_STREAM_UNAVAILABLE"));
  QCOMPARE(controller.closedReason(), QString());
}

void LivePlayerTests::thePersonsOwnStopHasNoReason() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse(4, QStringLiteral("ended"))));
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse(4, QStringLiteral("ended"))));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  QSignalSpy told(&controller, &LivePlayerController::closedReasonChanged);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();
  QCOMPARE(controller.closedReason(), QStringLiteral("serverEnded"));
  controller.routeExited();
  QCOMPARE(controller.closedReason(), QString());
  QCOMPARE(told.count(), 2);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();
  QCOMPARE(controller.closedReason(), QStringLiteral("serverEnded"));
  controller.stop();
  QCOMPARE(controller.closedReason(), QString());
  QCOMPARE(controller.state(), QStringLiteral("ended"));
}

void LivePlayerTests::aNewStartEmptiesTheReason() {
  QStringList order;
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(emptyResponse());
  network.enqueue(jsonResponse(createdResponse()));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);
  auth.setAuthToken(QString());
  QCOMPARE(controller.closedReason(), QStringLiteral("signInChanged"));
  scheduler.runDue();

  auth.setAuthToken(QStringLiteral("account-access-token"));
  recordOrder(controller, live, &order);
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  QCOMPARE(controller.closedReason(), QString());
  QVERIFY2(!order.isEmpty() &&
               order.first() == QStringLiteral("closedReasonChanged:"),
           qPrintable(order.join(u' ')));
  scheduler.runDue();
}

void LivePlayerTests::aLiveEndGoesWithItsSignInAtASignOut() {
  QStringList order;
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  QSignalSpy ended(&live, &LiveApiClient::sessionEnded);
  startAndPlay(controller, scheduler);
  recordOrder(controller, live, &order);

  auth.setAuthToken(QString());

  QCOMPARE(endsSent(network).size(), 1);
  const CapturedNetworkRequest end = endsSent(network).constFirst();
  QCOMPARE(end.url.host(), QStringLiteral("server.example"));
  QCOMPARE(end.url.path(), QStringLiteral("/api/v1/live/sessions/") + kSessionId);
  QCOMPARE(end.url.query(), QStringLiteral("expectedRevision=4"));
  QCOMPARE(header(end, QByteArrayLiteral("Authorization")),
           QByteArrayLiteral("Bearer account-access-token"));
  QCOMPARE(keptEnds(), QStringList{kSessionId});
  scheduler.runDue();
  QCOMPARE(ended.count(), 1);
  QCOMPARE(keptEnds(), QStringList());
  QCOMPARE(controller.closedReason(), QStringLiteral("signInChanged"));
  QVERIFY2(order.indexOf(QStringLiteral("closedReasonChanged:signInChanged")) <
               order.indexOf(QStringLiteral("stateChanged:idle")),
           qPrintable(order.join(u' ')));
}

void LivePlayerTests::aLiveEndIsHandedOutBeforeTheLogout() {
  LocalHttpServer server;
  QVERIFY(server.start());
  ApiClient auth;
  auth.setBaseUrl(server.baseUrl());
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);

  QSignalSpy done(&auth, &ApiClient::logoutCompleted);
  auth.logout();
  // The end is already handed to the network when logout() returns, before the server hears of
  // the sign-out.
  QCOMPARE(endsSent(network).size(), 1);
  QCOMPARE(header(endsSent(network).constFirst(),
                  QByteArrayLiteral("Authorization")),
           QByteArrayLiteral("Bearer account-access-token"));
  QCOMPARE(server.count("/api/v1/auth/logout"), 0);
  QVERIFY(done.wait(5'000));
  QCOMPARE(server.count("/api/v1/auth/logout"), 1);
  scheduler.runDue();
  QCOMPARE(keptEnds(), QStringList());
  QCOMPARE(endsSent(network).size(), 1);
}

void LivePlayerTests::aLiveEndGoesToTheServerItWasOpenedOn() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);

  auth.setBaseUrl(QStringLiteral("https://other.example"));
  QCoreApplication::processEvents();

  QCOMPARE(endsSent(network).size(), 1);
  const CapturedNetworkRequest end = endsSent(network).constFirst();
  QCOMPARE(end.url.host(), QStringLiteral("server.example"));
  QCOMPARE(header(end, QByteArrayLiteral("Authorization")),
           QByteArrayLiteral("Bearer account-access-token"));
  for (const CapturedNetworkRequest &request : network.capturedRequests()) {
    QVERIFY(request.url.host() != QStringLiteral("other.example"));
  }
  scheduler.runDue();
  QCOMPARE(keptEnds(), QStringList());
  QCOMPARE(controller.closedReason(), QStringLiteral("signInChanged"));
}

void LivePlayerTests::anEndOfAnotherSignInIsKeptNotSent() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  auth.setSessionState(accountState(kAccountSessionId, 4));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);

  // Another account sign-in comes into force with the token kept: only the Live client's own
  // telling reaches the player, with the new sign-in already in force.
  auth.setSessionState(accountState(kOtherAccountSessionId, 4));
  QCoreApplication::processEvents();
  scheduler.runDue();
  QCOMPARE(endsSent(network).size(), 0);
  QCOMPARE(keptEnds(), QStringList{kSessionId});
  QCOMPARE(QSettings()
               .value(QStringLiteral("live/pendingEndAccountSession"))
               .toString(),
           kAccountSessionId);
  QCOMPARE(controller.closedReason(), QStringLiteral("signInChanged"));

  // Its own sign-in back: the kept end goes, one turn later.
  auth.setSessionState(accountState(kAccountSessionId, 4));
  QCoreApplication::processEvents();
  QCOMPARE(endsSent(network).size(), 1);
  QCOMPARE(endedSession(endsSent(network).constFirst()), kSessionId);
  scheduler.runDue();
  QCOMPARE(keptEnds(), QStringList());
}

void LivePlayerTests::aSecondEndIsNotDroppedWhileTheFirstIsOut() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  ScriptedHttpResponse slowEnd = emptyResponse();
  slowEnd.delayMs = 500;
  network.enqueue(slowEnd);
  network.enqueue(jsonResponse(forSession(createdResponse(), kSecondSessionId)));
  network.enqueue(jsonResponse(forSession(detailResponse(), kSecondSessionId)));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  startAndPlay(controller, scheduler);
  controller.routeExited();
  startAndPlay(controller, scheduler);
  QCOMPARE(controller.sessionId(), kSecondSessionId);
  controller.routeExited();

  const QList<CapturedNetworkRequest> ends = endsSent(network);
  QCOMPARE(ends.size(), 2);
  QCOMPARE(endedSession(ends.at(0)), kSessionId);
  QCOMPARE(endedSession(ends.at(1)), kSecondSessionId);
  QCOMPARE(keptEnds(), (QStringList{kSessionId, kSecondSessionId}));
  scheduler.runDue();
  QCOMPARE(keptEnds(), QStringList{kSessionId});
  scheduler.advance(500);
  QCOMPARE(keptEnds(), QStringList());
  QCOMPARE(endsSent(network).size(), 2);
}

void LivePlayerTests::keptEndsWaitInLineAndGoAtTheNextChance() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  ScriptedHttpResponse lost;
  lost.statusCode = 0;
  lost.networkError = QNetworkReply::TemporaryNetworkFailureError;
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(lost);
  network.enqueue(lost); // the first end, sent again at the second start
  network.enqueue(jsonResponse(forSession(createdResponse(), kSecondSessionId)));
  network.enqueue(jsonResponse(forSession(detailResponse(), kSecondSessionId)));
  network.enqueue(lost);
  network.enqueue(emptyResponse());
  network.enqueue(emptyResponse());
  network.enqueue(jsonResponse(forSession(createdResponse(), kThirdSessionId)));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  startAndPlay(controller, scheduler);
  controller.routeExited();
  scheduler.runDue();
  QCOMPARE(keptEnds(), QStringList{kSessionId});
  startAndPlay(controller, scheduler);
  controller.routeExited();
  scheduler.runDue();
  QCOMPARE(keptEnds(), (QStringList{kSessionId, kSecondSessionId}));

  const qsizetype before = network.capturedRequests().size();
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  QCOMPARE(network.capturedRequests().size(), before + 3);
  QVERIFY(isEnd(network.capturedRequests().at(before)));
  QCOMPARE(endedSession(network.capturedRequests().at(before)), kSessionId);
  QVERIFY(isEnd(network.capturedRequests().at(before + 1)));
  QCOMPARE(endedSession(network.capturedRequests().at(before + 1)),
           kSecondSessionId);
  QCOMPARE(network.capturedRequests().at(before + 2).operation,
           QNetworkAccessManager::PostOperation);
  scheduler.runDue();
  QCOMPARE(keptEnds(), QStringList());
  controller.routeExited();
}

void LivePlayerTests::anEndCancelledAfterANewStartDoesNotBlockLaterEnds() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  ScriptedHttpResponse slowEnd = emptyResponse();
  slowEnd.delayMs = 500;
  network.enqueue(slowEnd);
  network.enqueue(jsonResponse(forSession(createdResponse(), kSecondSessionId)));
  network.enqueue(jsonResponse(forSession(detailResponse(), kSecondSessionId)));
  network.enqueue(emptyResponse());
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  QSignalSpy cancelled(&live, &LiveApiClient::requestCancelled);

  startAndPlay(controller, scheduler);
  controller.routeExited();
  QCOMPARE(endsSent(network).size(), 1);
  startAndPlay(controller, scheduler);
  // The first playback's end is the third request of this client: its start and first heartbeat
  // came before it. Cancelled by hand after the new start, as a cancel of everything did before.
  live.cancelAll();
  live.cancel(3);
  QCOMPARE(cancelled.count(), 1);
  QCOMPARE(cancelled.first().at(0).toULongLong(), quint64{3});
  QCOMPARE(keptEnds(), QStringList{kSessionId});

  controller.routeExited();
  QCOMPARE(endsSent(network).size(), 2);
  QCOMPARE(endedSession(endsSent(network).at(1)), kSecondSessionId);
  scheduler.runDue();
  QCOMPARE(keptEnds(), QStringList{kSessionId});

  // The cancelled end is still kept and goes at the next start.
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  QCOMPARE(endsSent(network).size(), 3);
  QCOMPARE(endedSession(endsSent(network).at(2)), kSessionId);
  scheduler.runDue();
  QCOMPARE(keptEnds(), QStringList());
  controller.routeExited();
}

void LivePlayerTests::keptEndsAreAShortLine() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  ScriptedHttpResponse lost;
  lost.statusCode = 0;
  lost.networkError = QNetworkReply::TemporaryNetworkFailureError;
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  QStringList playbacks;
  for (int index = 0; index < 9; ++index) {
    const QString id =
        QStringLiteral("d000000%1-0000-4000-8000-000000000000").arg(index);
    playbacks.append(id);
    // Every kept end is sent again at each start and is lost again.
    for (qsizetype kept = keptEnds().size(); kept > 0; --kept) {
      network.enqueue(lost);
    }
    network.enqueue(jsonResponse(forSession(createdResponse(), id)));
    network.enqueue(jsonResponse(forSession(detailResponse(), id)));
    network.enqueue(lost);
    startAndPlay(controller, scheduler);
    QCOMPARE(controller.sessionId(), id);
    controller.routeExited();
    scheduler.runDue();
  }
  // Eight at most: the oldest went first.
  QCOMPARE(keptEnds(), playbacks.mid(1));
  QSettings settings;
  QCOMPARE(settings.value(QStringLiteral("live/pendingEndRevision")).toLongLong(),
           qint64{4});
  QCOMPARE(settings.value(QStringLiteral("live/pendingEndServer")).toString(),
           QStringLiteral("https://server.example"));
}

void LivePlayerTests::theQuitWaitsForTheLiveEndAtMostTwoSeconds() {
  LocalHttpServer server;
  QVERIFY(server.start());
  bool holdTheEnd = false;
  server.setHandler([&holdTheEnd](const LocalHttpRequest &request) {
    LocalHttpResponse response;
    if (request.method == "DELETE") {
      response.status = 204;
      response.body = QByteArray();
      response.delayMs = 300;
      response.hold = holdTheEnd;
    } else if (request.path.endsWith("/heartbeat")) {
      response.body = detailResponse();
    } else {
      response.body = createdResponse();
    }
    return response;
  });
  ApiClient auth;
  auth.setBaseUrl(server.baseUrl());
  auth.setAuthToken(QStringLiteral("account-access-token"));
  LiveApiClient live(&auth);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  QTRY_COMPARE_WITH_TIMEOUT(controller.revision(), qint64{4}, 5'000);
  QElapsedTimer clock;
  clock.start();
  QVERIFY(controller.finishBeforeQuit(2'000));
  QVERIFY2(clock.elapsed() < 1'000, qPrintable(QString::number(clock.elapsed())));
  QCOMPARE(keptEnds(), QStringList());
  QCOMPARE(controller.state(), QStringLiteral("ended"));

  holdTheEnd = true;
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  QTRY_COMPARE_WITH_TIMEOUT(controller.revision(), qint64{4}, 5'000);
  clock.restart();
  QVERIFY(!controller.finishBeforeQuit(2'000));
  const qint64 waited = clock.elapsed();
  QVERIFY2(waited >= 1'900 && waited <= 2'600, qPrintable(QString::number(waited)));
  QCOMPARE(keptEnds(), QStringList{kSessionId});
  // Its late answer still clears what was kept.
  server.release();
  QTRY_COMPARE_WITH_TIMEOUT(keptEnds(), QStringList(), 5'000);
}

void LivePlayerTests::aCancelOfEverythingWhileAHeartbeatIsOutSaysTheSignInChangedFirst() {
  QStringList order;
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  // A heartbeat held on the wire when everything is cancelled, then the end.
  network.enqueue(jsonResponse(detailResponse(5), 200, 1'000));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);
  controller.sendHeartbeatNow();
  QCOMPARE(network.capturedRequests().size(), 3);
  recordOrder(controller, live, &order);

  // No sign-in change was told first: only the guard sees the cancelled heartbeat.
  live.cancelAll();

  const QString record = order.join(u' ');
  const qsizetype reasonAt =
      order.indexOf(QStringLiteral("closedReasonChanged:signInChanged"));
  const qsizetype errorAt =
      order.indexOf(QStringLiteral("errorChanged:LIVE_CLIENT_CANCELLED"));
  QVERIFY2(reasonAt >= 0 && errorAt > reasonAt, qPrintable(record));
  QCOMPARE(controller.closedReason(), QStringLiteral("signInChanged"));
  QCOMPARE(controller.errorCode(), QStringLiteral("LIVE_CLIENT_CANCELLED"));
  QCOMPARE(controller.state(), QStringLiteral("failed"));
  QCOMPARE(endsSent(network).size(), 1);
  scheduler.runDue();
  scheduler.advance(1'000);
  QCOMPARE(keptEnds(), QStringList());
}

void LivePlayerTests::aCancelOfEverythingWhileARecoveryIsOutClosesThePlayback() {
  QStringList order;
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("account-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse(true)));
  network.enqueue(jsonResponse(detailResponse(4)));
  // The refresh of the stream is held on the wire when everything is cancelled.
  network.enqueue(jsonResponse(createdResponse(true), 200, 60'000));
  network.enqueue(emptyResponse());
  network.enqueue(jsonResponse(detailResponse(4)));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  scheduler.runDue();
  scheduler.runDue();
  QCOMPARE(controller.revision(), qint64{4});
  controller.observeMpv({{QStringLiteral("error"),
                          QStringLiteral("HTTP error 401 Unauthorized")}});
  controller.observeMpv({{QStringLiteral("error"),
                          QStringLiteral("HTTP error 401 Unauthorized")}});
  QCOMPARE(controller.state(), QStringLiteral("refreshing"));
  QVERIFY(network.capturedRequests().constLast().url.path().endsWith(
      QStringLiteral("/refresh")));
  const qsizetype before = network.capturedRequests().size();
  recordOrder(controller, live, &order);

  live.cancelAll();

  // Closed, as the word says: no recovery goes on, only the playback's end is sent.
  const QString record = order.join(u' ');
  QCOMPARE(controller.state(), QStringLiteral("unavailable"));
  QCOMPARE(controller.closedReason(), QStringLiteral("signInChanged"));
  QCOMPARE(controller.errorCode(), QStringLiteral("LIVE_CLIENT_CANCELLED"));
  const qsizetype reasonAt =
      order.indexOf(QStringLiteral("closedReasonChanged:signInChanged"));
  const qsizetype errorAt =
      order.indexOf(QStringLiteral("errorChanged:LIVE_CLIENT_CANCELLED"));
  QVERIFY2(reasonAt >= 0 && errorAt > reasonAt, qPrintable(record));
  QCOMPARE(network.capturedRequests().size(), before + 1);
  QVERIFY(isEnd(network.capturedRequests().constLast()));
  QVERIFY(target.token.isEmpty());
  scheduler.runDue();
  QCOMPARE(controller.state(), QStringLiteral("unavailable"));
  QCOMPARE(network.capturedRequests().size(), before + 1);
  QCOMPARE(keptEnds(), QStringList());
}

void LivePlayerTests::theQuitStartsNoRenewalWhenTheSignInIsNearItsEnd() {
  LocalHttpServer server;
  QVERIFY(server.start());
  server.setHandler([](const LocalHttpRequest &) {
    LocalHttpResponse response;
    response.hold = true;
    return response;
  });
  ApiClient auth;
  auth.setBaseUrl(server.baseUrl());
  auth.setAuthToken(QStringLiteral("account-access-token"));
  auth.setRefreshToken(QStringLiteral("account-refresh-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);
  QSignalSpy refreshing(&auth, &ApiClient::refreshInFlightChanged);

  // The sign-in's last minute: any other request would wait for a renewal first.
  auth.setAccessTokenExpiresAt(
      QDateTime::currentDateTimeUtc().addSecs(30).toString(Qt::ISODateWithMs));
  QVERIFY(auth.accessTokenNearExpiry());
  QVERIFY(!controller.finishBeforeQuit(50));

  QCOMPARE(refreshing.count(), 0);
  QVERIFY(!auth.refreshInFlight());
  QCOMPARE(server.count("/api/v1/auth/refresh"), 0);
  QCOMPARE(endsSent(network).size(), 1);
  QCOMPARE(header(endsSent(network).constFirst(),
                  QByteArrayLiteral("Authorization")),
           QByteArrayLiteral("Bearer account-access-token"));
  scheduler.runDue();
  QCOMPARE(keptEnds(), QStringList());
}

void LivePlayerTests::theQuitsEndIsNotSentAgainAfterARefusal() {
  LocalHttpServer server;
  QVERIFY(server.start());
  server.setHandler([](const LocalHttpRequest &) {
    LocalHttpResponse response;
    response.hold = true;
    return response;
  });
  ApiClient auth;
  auth.setBaseUrl(server.baseUrl());
  auth.setAuthToken(QStringLiteral("account-access-token"));
  auth.setRefreshToken(QStringLiteral("account-refresh-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(jsonResponse(
      errorResponse(QStringLiteral("LIVE_AUTH_REQUIRED"), false,
                    QStringLiteral("Account authentication is required.")),
      401));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);
  QSignalSpy refreshing(&auth, &ApiClient::refreshInFlightChanged);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);

  QVERIFY(!controller.finishBeforeQuit(10));
  QCOMPARE(endsSent(network).size(), 1);
  // The refusal comes back: the end is kept for the next launch, not sent again after a renewal.
  scheduler.runDue();

  QCOMPARE(failed.count(), 1);
  QCOMPARE(refreshing.count(), 0);
  QCOMPARE(server.count("/api/v1/auth/refresh"), 0);
  QCOMPARE(endsSent(network).size(), 1);
  QCOMPARE(keptEnds(), QStringList{kSessionId});
}

void LivePlayerTests::anEndTurnedAwayInsideTheCallDoesNotBlockItsLaterSending() {
  LocalHttpServer server;
  QVERIFY(server.start());
  server.setHandler([](const LocalHttpRequest &) {
    LocalHttpResponse response;
    response.hold = true;
    return response;
  });
  ApiClient auth;
  auth.setBaseUrl(server.baseUrl());
  auth.setAuthToken(QStringLiteral("account-access-token"));
  auth.setRefreshToken(QStringLiteral("account-refresh-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(emptyResponse());
  network.enqueue(jsonResponse(forSession(createdResponse(), kSecondSessionId)));
  network.enqueue(jsonResponse(forSession(detailResponse(), kSecondSessionId)));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);

  // The sign-in near its end and a renewal held: the line of requests waiting for it fills up.
  auth.setAccessTokenExpiresAt(
      QDateTime::currentDateTimeUtc().addSecs(30).toString(Qt::ISODateWithMs));
  for (int index = 0; index < 64; ++index) {
    Q_UNUSED(live.browseProviders(9))
  }
  QVERIFY(auth.refreshInFlight());
  QCOMPARE(failed.count(), 0);

  // The end is turned away inside the call that sends it.
  controller.routeExited();
  QCOMPARE(failed.count(), 1);
  QCOMPARE(failed.first().at(3).toMap().value(QStringLiteral("code")).toString(),
           QStringLiteral("LIVE_CLIENT_AUTH_QUEUE_FULL"));
  QCOMPARE(endsSent(network).size(), 0);
  QCOMPARE(keptEnds(), QStringList{kSessionId});
  // Nothing of it is waited for at a quit.
  QVERIFY(controller.finishBeforeQuit(0));

  // The sign-in renewed: the kept end goes at the next start.
  auth.setAccessTokenExpiresAt(
      QDateTime::currentDateTimeUtc().addSecs(3'600).toString(Qt::ISODateWithMs));
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  QCOMPARE(endsSent(network).size(), 1);
  QCOMPARE(endedSession(endsSent(network).constFirst()), kSessionId);
  scheduler.runDue();
  QCOMPARE(keptEnds(), QStringList());
  controller.routeExited();
}

void LivePlayerTests::aLiveEndLeavesWithTheOldProfileBeforeTheProfileIsChosen() {
  LocalHttpServer server;
  QVERIFY(server.start());
  ScriptedNetworkAccessManager *liveNetwork = nullptr;
  qsizetype endsWhenTheChoiceArrived = -1;
  server.setHandler([&liveNetwork, &endsWhenTheChoiceArrived](
                        const LocalHttpRequest &request) {
    LocalHttpResponse response;
    if (request.path.endsWith("/select") && liveNetwork) {
      endsWhenTheChoiceArrived = endsSent(*liveNetwork).size();
    }
    response.status = 500;
    response.body = "{}";
    return response;
  });
  ApiClient auth;
  auth.setBaseUrl(server.baseUrl());
  auth.setAuthToken(QStringLiteral("account-access-token"));
  auth.setSessionState(accountState(kAccountSessionId, 4));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  liveNetwork = &network;
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  network.enqueue(emptyResponse());
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);

  auth.selectProfile(kProfileTwo);
  // Handed to the network with the profile's own sign-in before the choice is even made.
  QCOMPARE(endsSent(network).size(), 1);
  QCOMPARE(header(endsSent(network).constFirst(),
                  QByteArrayLiteral("Authorization")),
           QByteArrayLiteral("Bearer account-access-token"));
  QCOMPARE(controller.closedReason(), QStringLiteral("signInChanged"));
  QCOMPARE(controller.state(), QStringLiteral("idle"));
  QTRY_COMPARE_WITH_TIMEOUT(server.count(
                                QByteArrayLiteral("/api/v1/profiles/") +
                                kProfileTwo.toUtf8() + QByteArrayLiteral("/select")),
                            1, 5'000);
  QCOMPARE(endsWhenTheChoiceArrived, qsizetype{1});
  scheduler.runDue();
  QCOMPARE(keptEnds(), QStringList());
  QCOMPARE(endsSent(network).size(), 1);
}

namespace {

const QString kQueueFull = QStringLiteral("LIVE_CLIENT_AUTH_QUEUE_FULL");
const QString kQueueFullMessage =
    QStringLiteral("Too many Live requests are waiting for authentication.");

// The server turning the sign-in away: the Live client then waits for a renewal before it sends
// the request again, and refuses it at once when the line of requests waiting is full.
ScriptedHttpResponse signInTurnedAway(qint64 delayMs = 0) {
  return jsonResponse(
      errorResponse(QStringLiteral("LIVE_AUTH_REQUIRED"), false,
                    QStringLiteral("Account authentication is required.")),
      401, delayMs);
}

// The sign-in near its end and its renewal held: 64 requests fill the line waiting for it, and
// from then on the Live client refuses every new request inside the call that sends it.
void fillTheLineOfRequestsWaitingForASignIn(ApiClient &auth, LiveApiClient &live) {
  auth.setAccessTokenExpiresAt(
      QDateTime::currentDateTimeUtc().addSecs(30).toString(Qt::ISODateWithMs));
  for (int index = 0; index < 64; ++index) {
    Q_UNUSED(live.browseProviders(9))
  }
}

// A sign-in that is not near its end: new requests go straight to the network again.
void renewTheSignIn(ApiClient &auth) {
  auth.setAccessTokenExpiresAt(
      QDateTime::currentDateTimeUtc().addSecs(3'600).toString(Qt::ISODateWithMs));
}

// A server for the app's own sign-in that never answers, so that a renewal stays held.
void holdEveryRequest(LocalHttpServer &server) {
  server.setHandler([](const LocalHttpRequest &) {
    LocalHttpResponse response;
    response.hold = true;
    return response;
  });
}

// Writes down every signal of the player, in order, with the values it shows at that moment.
void recordEverySignal(LivePlayerController &controller, QStringList *events) {
  QObject::connect(&controller, &LivePlayerController::stateChanged, &controller,
                   [&controller, events]() {
                     events->append(QStringLiteral("state ") + controller.state());
                   });
  QObject::connect(&controller, &LivePlayerController::errorChanged, &controller,
                   [&controller, events]() {
                     events->append(QStringLiteral("error %1 | %2 | retryable %3")
                                        .arg(controller.errorCode(),
                                             controller.failureMessage(),
                                             controller.failureRetryable()
                                                 ? QStringLiteral("yes")
                                                 : QStringLiteral("no")));
                   });
  QObject::connect(&controller, &LivePlayerController::closedReasonChanged,
                   &controller, [&controller, events]() {
                     events->append(QStringLiteral("closed ") +
                                    controller.closedReason());
                   });
  QObject::connect(&controller, &LivePlayerController::recoveryChanged, &controller,
                   [&controller, events]() {
                     events->append(QStringLiteral("recovery %1, attempt %2, %3 s")
                                        .arg(controller.recovering()
                                                 ? QStringLiteral("yes")
                                                 : QStringLiteral("no"))
                                        .arg(controller.reconnectAttempt())
                                        .arg(controller.reconnectSecondsRemaining()));
                   });
  QObject::connect(&controller, &LivePlayerController::sessionChanged, &controller,
                   [&controller, events]() {
                     events->append(QStringLiteral("session %1, revision %2, source %3")
                                        .arg(controller.sessionId())
                                        .arg(controller.revision())
                                        .arg(controller.selectedSourceKey()));
                   });
  QObject::connect(&controller, &LivePlayerController::liveWindowChanged, &controller,
                   [events]() { events->append(QStringLiteral("window")); });
  QObject::connect(&controller, &LivePlayerController::observationChanged,
                   &controller,
                   [events]() { events->append(QStringLiteral("observation")); });
  QObject::connect(&controller, &LivePlayerController::egressChanged, &controller,
                   [&controller, events]() {
                     events->append(QStringLiteral("egress ") + controller.egressMode());
                   });
  QObject::connect(&controller, &LivePlayerController::playbackLoadRequested,
                   &controller, [events](const QUrl &url) {
                     // The path only: each road has a sign-in server of its own, on its own port.
                     events->append(QStringLiteral("load ") + url.path());
                   });
  QObject::connect(&controller, &LivePlayerController::playbackCleared, &controller,
                   [events]() { events->append(QStringLiteral("cleared")); });
}

// Everything the player did on one road of a refusal.
struct RefusalRoad {
  QStringList events;
  QStringList requests;
  QString state;
  QString errorCode;
  QString message;
  bool retryable{false};
  QString closedReason;
  bool recovering{false};
  QStringList kept;
  int loads{0};
  // Where, among the requests, is the one that only the later road sends: the refused one.
  qsizetype refusedOnTheNetwork{-1};
};

// Plays one step of the player with the line of requests waiting for a sign-in full. Inside: the
// line is full before the step, so the Live client refuses the step's request inside the call
// that sends it. Later: the step's request goes out, the server turns its sign-in away, the line
// fills, and the same refusal comes on a later turn from the network's answer.
RefusalRoad refuseOneStep(const QString &step, bool inside) {
  QSettings().clear();
  RefusalRoad road;
  LocalHttpServer server;
  if (!server.start()) {
    road.state = QStringLiteral("no server for the sign-in");
    return road;
  }
  holdEveryRequest(server);
  ApiClient auth;
  auth.setBaseUrl(server.baseUrl());
  auth.setAuthToken(QStringLiteral("account-access-token"));
  auth.setRefreshToken(QStringLiteral("account-refresh-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  LivePlayerController controller(&live, &target);
  recordEverySignal(controller, &road.events);

  const auto play = [&](bool relay) {
    network.enqueue(jsonResponse(createdResponse(relay)));
    network.enqueue(jsonResponse(detailResponse(4)));
    startAndPlay(controller, scheduler);
  };
  const auto unauthorized = [&controller]() {
    controller.observeMpv({{QStringLiteral("error"),
                            QStringLiteral("HTTP error 401 Unauthorized")}});
  };
  const auto fill = [&]() { fillTheLineOfRequestsWaitingForASignIn(auth, live); };
  // The step's own request is the one refused.
  const auto refuse = [&](const std::function<void()> &send) {
    if (inside) {
      fill();
      send();
      return;
    }
    road.refusedOnTheNetwork = network.capturedRequests().size();
    network.enqueue(signInTurnedAway());
    send();
    fill();
    scheduler.runDue();
  };
  // The request refused is sent by the player itself after an answer to the step's own one.
  const auto refuseTheNext = [&]() {
    if (inside) {
      fill();
      scheduler.runDue();
      return;
    }
    road.refusedOnTheNetwork = network.capturedRequests().size();
    network.enqueue(signInTurnedAway(1'000));
    scheduler.runDue();
    fill();
    scheduler.advance(1'000);
  };

  if (step == QStringLiteral("start")) {
    refuse([&]() {
      controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                       QStringLiteral("lvk1.stream.abcdefghijklmnop"));
    });
  } else if (step == QStringLiteral("heartbeat")) {
    play(false);
    refuse([&]() { controller.sendHeartbeatNow(); });
  } else if (step == QStringLiteral("renewal")) {
    play(true);
    refuse(unauthorized);
  } else if (step == QStringLiteral("person's move")) {
    play(true);
    refuse([&]() { controller.switchSource(kBackupSourceKey); });
  } else if (step == QStringLiteral("automatic move")) {
    play(true);
    // A renewal that worked, then the picture refused again: the app moves by itself.
    network.enqueue(jsonResponse(
        recoveredResponse(6, kRotatedSourceKey, QStringLiteral("Primary"),
                          QByteArrayLiteral("token-refresh-0001"))));
    network.enqueue(jsonResponse(detailResponse(
        7, QStringLiteral("playing"), kRotatedSourceKey, QStringLiteral("Primary"))));
    unauthorized();
    scheduler.runDue();
    scheduler.runDue();
    refuse(unauthorized);
  } else if (step == QStringLiteral("replayed start")) {
    play(true);
    // The renewal finds no server, so the player starts the playback again with its first key.
    network.enqueue(unreachable());
    unauthorized();
    refuseTheNext();
  } else if (step == QStringLiteral("start after a stop")) {
    play(false);
    // The stop's end goes on the network and is answered at the last turn, on both roads.
    network.enqueue(emptyResponse());
    controller.stop();
    refuse([&]() {
      controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                       QStringLiteral("lvk1.stream.abcdefghijklmnop"));
    });
  } else if (step == QStringLiteral("read after a refused renewal")) {
    play(true);
    // The renewal is refused on a later turn, so the player reads the playback; that read is
    // the request refused, inside its call or on a later turn.
    network.enqueue(jsonResponse(
        errorResponse(QStringLiteral("LIVE_STREAM_UNAVAILABLE")), 502));
    unauthorized();
    refuseTheNext();
  } else if (step == QStringLiteral("conflict's read")) {
    play(false);
    // The heartbeat is told of a conflict, so the player reads the playback.
    network.enqueue(jsonResponse(
        errorResponse(QStringLiteral("LIVE_SESSION_CONFLICT"), false), 409));
    controller.sendHeartbeatNow();
    refuseTheNext();
  }
  scheduler.runDue();

  for (const CapturedNetworkRequest &request : network.capturedRequests()) {
    road.requests.append(
        QStringLiteral("%1 %2")
            .arg(request.operation == QNetworkAccessManager::CustomOperation
                     ? QStringLiteral("DELETE")
                     : request.operation == QNetworkAccessManager::GetOperation
                           ? QStringLiteral("GET")
                           : QStringLiteral("POST"),
                 request.url.path()));
  }
  road.state = controller.state();
  road.errorCode = controller.errorCode();
  road.message = controller.failureMessage();
  road.retryable = controller.failureRetryable();
  road.closedReason = controller.closedReason();
  road.recovering = controller.recovering();
  road.kept = keptEnds();
  road.loads = target.loadCount;
  QSettings().clear();
  return road;
}

} // namespace

void LivePlayerTests::aRefusalInsideTheCallEndsAsOneToldLater_data() {
  QTest::addColumn<QString>("step");
  QTest::addColumn<QString>("end");
  QTest::addColumn<QStringList>("kept");
  const QStringList playback{kSessionId};
  QTest::newRow("start") << QStringLiteral("start") << QStringLiteral("failed")
                         << QStringList{};
  QTest::newRow("heartbeat") << QStringLiteral("heartbeat") << QStringLiteral("failed")
                             << playback;
  QTest::newRow("renewal") << QStringLiteral("renewal")
                           << QStringLiteral("unavailable") << playback;
  QTest::newRow("person's move") << QStringLiteral("person's move")
                                 << QStringLiteral("unavailable") << playback;
  QTest::newRow("automatic move") << QStringLiteral("automatic move")
                                  << QStringLiteral("unavailable") << playback;
  QTest::newRow("replayed start") << QStringLiteral("replayed start")
                                  << QStringLiteral("unavailable") << playback;
  QTest::newRow("conflict's read") << QStringLiteral("conflict's read")
                                   << QStringLiteral("failed") << playback;
  QTest::newRow("start after a stop") << QStringLiteral("start after a stop")
                                      << QStringLiteral("failed") << QStringList{};
  QTest::newRow("read after a refused renewal")
      << QStringLiteral("read after a refused renewal") << QStringLiteral("unavailable")
      << playback;
}

void LivePlayerTests::aRefusalInsideTheCallEndsAsOneToldLater() {
  QFETCH(QString, step);
  QFETCH(QString, end);
  QFETCH(QStringList, kept);
  const RefusalRoad inside = refuseOneStep(step, true);
  RefusalRoad later = refuseOneStep(step, false);

  // Each road ends for good, with the refusal shown. In the rows of a renewal, a move, a
  // replayed start and a conflict's read, the later road also reaches a request that the Live
  // client refuses inside its call (the line is still full), so there both roads go through
  // that handling; the end state of the later road is checked as well as the inside one.
  QCOMPARE(inside.state, end);
  QCOMPARE(later.state, end);
  QCOMPARE(inside.errorCode, kQueueFull);
  QCOMPARE(inside.message, kQueueFullMessage);
  QVERIFY(inside.retryable);
  QVERIFY(!inside.recovering);
  QVERIFY(inside.closedReason.isEmpty());
  // The end the failure sends is refused inside its own call too, and kept for later.
  QCOMPARE(inside.kept, kept);

  // The same, signal by signal, but for the one request that only the later road puts on the
  // network.
  QVERIFY(later.refusedOnTheNetwork >= 0 &&
          later.refusedOnTheNetwork < later.requests.size());
  later.requests.removeAt(later.refusedOnTheNetwork);
  QCOMPARE(inside.events, later.events);
  QCOMPARE(inside.requests, later.requests);
  QCOMPARE(inside.state, later.state);
  QCOMPARE(inside.errorCode, later.errorCode);
  QCOMPARE(inside.message, later.message);
  QCOMPARE(inside.retryable, later.retryable);
  QCOMPARE(inside.closedReason, later.closedReason);
  QCOMPARE(inside.recovering, later.recovering);
  QCOMPARE(inside.kept, later.kept);
  QCOMPARE(inside.loads, later.loads);
}

void LivePlayerTests::aStartWithAServerAddressItCannotUseFailsAtOnce() {
  // Signed in, with a sign-in far from its end, but no server address the client can use.
  ApiClient auth;
  auth.setAuthToken(QStringLiteral("account-access-token"));
  renewTheSignIn(auth);
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  // Made before the player, so that it outlives what the player tells as it goes.
  QStringList order;
  LivePlayerController controller(&live, &target);
  recordOrder(controller, live, &order);

  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));

  // Before any later turn.
  QCOMPARE(controller.state(), QStringLiteral("failed"));
  QCOMPARE(controller.errorCode(), QStringLiteral("LIVE_CLIENT_BASE_URL_INVALID"));
  QCOMPARE(controller.failureMessage(), QStringLiteral("The server URL is invalid."));
  QVERIFY(!controller.failureRetryable());
  QVERIFY(controller.closedReason().isEmpty());
  QCOMPARE(network.capturedRequests().size(), 0);
  QCOMPARE(order, (QStringList{QStringLiteral("errorChanged:"),
                               QStringLiteral("stateChanged:creating_session"),
                               QStringLiteral("errorChanged:LIVE_CLIENT_BASE_URL_INVALID"),
                               QStringLiteral("stateChanged:idle"),
                               QStringLiteral("stateChanged:failed")}));
  scheduler.runDue();
  QCOMPARE(controller.state(), QStringLiteral("failed"));
  QCOMPARE(order.size(), 5);
}

void LivePlayerTests::aRefusalInsideTheCallIsHandledOnce() {
  LocalHttpServer server;
  QVERIFY(server.start());
  holdEveryRequest(server);
  ApiClient auth;
  auth.setBaseUrl(server.baseUrl());
  auth.setAuthToken(QStringLiteral("account-access-token"));
  auth.setRefreshToken(QStringLiteral("account-refresh-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  // Made before the player, so that it outlives what the player tells as it goes.
  QStringList order;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);
  QSignalSpy errors(&controller, &LivePlayerController::errorChanged);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  fillTheLineOfRequestsWaitingForASignIn(auth, live);
  QVERIFY(auth.refreshInFlight());
  QCOMPARE(failed.count(), 0);

  controller.sendHeartbeatNow();

  // The heartbeat is refused once, and so is the end that its failure sends. The player tells
  // the heartbeat's failure once and keeps the end without a word.
  QCOMPARE(failed.count(), 2);
  QVERIFY(failed.at(0).at(2).toString().endsWith(QStringLiteral("/heartbeat")));
  QCOMPARE(QUrl(failed.at(1).at(2).toString()).path(),
           QStringLiteral("/api/v1/live/sessions/") + kSessionId);
  QCOMPARE(errors.count(), 1);
  QCOMPARE(controller.errorCode(), kQueueFull);
  QCOMPARE(controller.state(), QStringLiteral("failed"));
  QCOMPARE(keptEnds(), QStringList{kSessionId});
  scheduler.runDue();
  QCOMPARE(errors.count(), 1);
  QCOMPARE(controller.state(), QStringLiteral("failed"));

  // Nothing is left behind to fail a fresh start.
  renewTheSignIn(auth);
  network.enqueue(emptyResponse());
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  recordOrder(controller, live, &order);
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  QCOMPARE(controller.state(), QStringLiteral("creating_session"));
  scheduler.runDue();
  QCOMPARE(controller.state(), QStringLiteral("loading"));
  QVERIFY(controller.errorCode().isEmpty());
  QCOMPARE(order, (QStringList{QStringLiteral("stateChanged:idle"),
                               QStringLiteral("errorChanged:"),
                               QStringLiteral("stateChanged:creating_session"),
                               QStringLiteral("stateChanged:loading")}));
  QCOMPARE(failed.count(), 2);
  QCOMPARE(keptEnds(), QStringList());
  network.enqueue(emptyResponse());
  controller.routeExited();
  scheduler.runDue();
}

void LivePlayerTests::theEndsOwnRoadIsUnchangedInsideAStart() {
  LocalHttpServer server;
  QVERIFY(server.start());
  holdEveryRequest(server);
  ApiClient auth;
  auth.setBaseUrl(server.baseUrl());
  auth.setAuthToken(QStringLiteral("account-access-token"));
  auth.setRefreshToken(QStringLiteral("account-refresh-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  LiveApiClient live(&auth, &network);
  FakePlaybackTarget target;
  // Made before the player, so that it outlives what the player tells as it goes.
  QStringList order;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  fillTheLineOfRequestsWaitingForASignIn(auth, live);
  controller.routeExited();
  QCOMPARE(failed.count(), 1);
  QCOMPARE(keptEnds(), QStringList{kSessionId});

  recordOrder(controller, live, &order);
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));

  // The kept end is refused inside its own call and stays kept; the start is refused inside its
  // own call and fails with the refusal's code.
  QCOMPARE(failed.count(), 3);
  QCOMPARE(QUrl(failed.at(1).at(2).toString()).path(),
           QStringLiteral("/api/v1/live/sessions/") + kSessionId);
  QCOMPARE(failed.at(2).at(2).toString(), QStringLiteral("/api/v1/live/sessions"));
  QCOMPARE(endsSent(network).size(), 0);
  QCOMPARE(keptEnds(), QStringList{kSessionId});
  QCOMPARE(controller.state(), QStringLiteral("failed"));
  QCOMPARE(controller.errorCode(), kQueueFull);
  QVERIFY(controller.failureRetryable());
  QCOMPARE(order, (QStringList{QStringLiteral("errorChanged:"),
                               QStringLiteral("stateChanged:creating_session"),
                               QStringLiteral("errorChanged:") + kQueueFull,
                               QStringLiteral("stateChanged:idle"),
                               QStringLiteral("stateChanged:failed")}));

  // The sign-in renewed: the kept end goes at the next start.
  renewTheSignIn(auth);
  network.enqueue(emptyResponse());
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
  QCOMPARE(endsSent(network).size(), 1);
  QCOMPARE(endedSession(endsSent(network).constFirst()), kSessionId);
  scheduler.runDue();
  QCOMPARE(keptEnds(), QStringList());
  QCOMPARE(controller.state(), QStringLiteral("loading"));
  network.enqueue(emptyResponse());
  controller.routeExited();
  scheduler.runDue();
}

namespace {

// A playback that plays, on a Live client whose sign-in server never answers a renewal.
struct HeldSignIn {
  LocalHttpServer server;
  ApiClient auth;
  bool started{false};
  HeldSignIn() {
    started = server.start();
    holdEveryRequest(server);
    auth.setBaseUrl(server.baseUrl());
    auth.setAuthToken(QStringLiteral("account-access-token"));
    auth.setRefreshToken(QStringLiteral("account-refresh-token"));
  }
};

void startAgain(LivePlayerController &controller) {
  controller.start(kProviderId, QStringLiteral("lvk1.item.abcdefghijklmnop"),
                   QStringLiteral("lvk1.stream.abcdefghijklmnop"));
}

} // namespace

void LivePlayerTests::aFailureOfAnEndOnItsWayToldInsideACallIsHeardAtOnce() {
  HeldSignIn signIn;
  QVERIFY(signIn.started);
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  LiveApiClient live(&signIn.auth, &network);
  FakePlaybackTarget target;
  // Heard before the player: while the start's own request is refused inside its call, the end
  // still on its way is told as not found, inside that same call.
  quint64 endOnItsWay = 0;
  QObject::connect(
      &live, &LiveApiClient::requestFailed, &live,
      [&live, &endOnItsWay](quint64, quint64, const QString &endpoint,
                            const QVariantMap &) {
        if (endOnItsWay == 0 || endpoint != QStringLiteral("/api/v1/live/sessions")) {
          return;
        }
        const quint64 end = endOnItsWay;
        endOnItsWay = 0;
        emit live.requestFailed(
            end, 1, QStringLiteral("/api/v1/live/sessions/") + kSessionId,
            {{QStringLiteral("code"), QStringLiteral("LIVE_SESSION_NOT_FOUND")},
             {QStringLiteral("message"), QStringLiteral("Not found.")},
             {QStringLiteral("retryable"), false}});
      });
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);
  const quint64 before = live.browseProviders(9);
  controller.routeExited();
  QCOMPARE(endsSent(network).size(), 1);
  QCOMPARE(keptEnds(), QStringList{kSessionId});
  endOnItsWay = before + 1;
  fillTheLineOfRequestsWaitingForASignIn(signIn.auth, live);

  startAgain(controller);

  QCOMPARE(endOnItsWay, quint64{0});
  QCOMPARE(controller.state(), QStringLiteral("failed"));
  QCOMPARE(controller.errorCode(), kQueueFull);
  // The end's failure is its own, heard at once as when told on a later turn: the end is
  // answered, so it is no longer kept. Kept with the start's, it would be dropped unheard.
  QCOMPARE(keptEnds(), QStringList());
}

void LivePlayerTests::aKeptEndGoesWhileTheStartAfterItIsRefusedInsideItsCall() {
  HeldSignIn signIn;
  QVERIFY(signIn.started);
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  LiveApiClient live(&signIn.auth, &network);
  FakePlaybackTarget target;
  QStringList order;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);
  // The end finds no server: it is kept, to go again at the next start.
  controller.routeExited();
  scheduler.runDue();
  QCOMPARE(keptEnds(), QStringList{kSessionId});
  QCOMPARE(endsSent(network).size(), 1);

  // Two sends in one call: the kept end goes, then the line fills, then the start is refused.
  network.enqueue(emptyResponse());
  bool fillAtTheStart = true;
  QObject::connect(&controller, &LivePlayerController::stateChanged, &controller,
                   [&]() {
                     if (fillAtTheStart &&
                         controller.state() == QStringLiteral("creating_session")) {
                       fillAtTheStart = false;
                       fillTheLineOfRequestsWaitingForASignIn(signIn.auth, live);
                     }
                   });
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  recordOrder(controller, live, &order);
  startAgain(controller);

  QVERIFY(!fillAtTheStart);
  QCOMPARE(endsSent(network).size(), 2);
  QCOMPARE(failed.count(), 1);
  QCOMPARE(failed.at(0).at(2).toString(), QStringLiteral("/api/v1/live/sessions"));
  QCOMPARE(controller.state(), QStringLiteral("failed"));
  QCOMPARE(controller.errorCode(), kQueueFull);
  QCOMPARE(order, (QStringList{QStringLiteral("errorChanged:"),
                               QStringLiteral("stateChanged:creating_session"),
                               QStringLiteral("errorChanged:") + kQueueFull,
                               QStringLiteral("stateChanged:idle"),
                               QStringLiteral("stateChanged:failed")}));
  // The end is on its way, untouched by the start's refusal, and its answer clears it.
  QCOMPARE(keptEnds(), QStringList{kSessionId});
  scheduler.runDue();
  QCOMPARE(keptEnds(), QStringList());
  QCOMPARE(controller.state(), QStringLiteral("failed"));
  QCOMPARE(failed.count(), 1);
}

void LivePlayerTests::aChangeOfPictureRefusedAtEveryStepInsideItsCallsIsHeardOncePerStep() {
  HeldSignIn signIn;
  QVERIFY(signIn.started);
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(createdResponse(true)));
  network.enqueue(jsonResponse(detailResponse(4)));
  LiveApiClient live(&signIn.auth, &network);
  FakePlaybackTarget target;
  QStringList order;
  LivePlayerController controller(&live, &target);
  startAndPlay(controller, scheduler);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  QSignalSpy errors(&controller, &LivePlayerController::errorChanged);
  recordOrder(controller, live, &order);
  fillTheLineOfRequestsWaitingForASignIn(signIn.auth, live);

  // The move is refused inside its call; heard there, it replays the start, refused inside its
  // own call; heard there, the playback ends and its end is refused inside its call too.
  controller.switchSource(kBackupSourceKey);

  QCOMPARE(failed.count(), 3);
  QVERIFY(failed.at(0).at(2).toString().endsWith(QStringLiteral("/failover")));
  QCOMPARE(failed.at(1).at(2).toString(), QStringLiteral("/api/v1/live/sessions"));
  QCOMPARE(QUrl(failed.at(2).at(2).toString()).path(),
           QStringLiteral("/api/v1/live/sessions/") + kSessionId);
  QCOMPARE(errors.count(), 1);
  QCOMPARE(order, (QStringList{QStringLiteral("stateChanged:switching_source"),
                               QStringLiteral("stateChanged:refreshing"),
                               QStringLiteral("errorChanged:") + kQueueFull,
                               QStringLiteral("stateChanged:idle"),
                               QStringLiteral("stateChanged:unavailable")}));
  QCOMPARE(controller.errorCode(), kQueueFull);
  QVERIFY(!controller.recovering());
  QCOMPARE(endsSent(network).size(), 0);
  QCOMPARE(keptEnds(), QStringList{kSessionId});
  scheduler.runDue();
  QCOMPARE(failed.count(), 3);
  QCOMPARE(errors.count(), 1);
  QCOMPARE(controller.state(), QStringLiteral("unavailable"));

  // Nothing is left open or kept: a refusal told on a later turn for the next start is heard,
  // and the kept end goes once.
  signIn.auth.setAccessTokenExpiresAt(
      QDateTime::currentDateTimeUtc().addSecs(3'600).toString(Qt::ISODateWithMs));
  network.enqueue(emptyResponse());
  network.enqueue(jsonResponse(
      errorResponse(QStringLiteral("LIVE_PROVIDER_UNAVAILABLE"), true,
                    QStringLiteral("The provider is down.")),
      422));
  startAgain(controller);
  QCOMPARE(endsSent(network).size(), 1);
  QCOMPARE(controller.state(), QStringLiteral("creating_session"));
  scheduler.runDue();
  QCOMPARE(controller.state(), QStringLiteral("failed"));
  QCOMPARE(controller.errorCode(), QStringLiteral("LIVE_PROVIDER_UNAVAILABLE"));
  QCOMPARE(keptEnds(), QStringList());
  QCOMPARE(endsSent(network).size(), 1);

  // And a fresh start plays.
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  startAgain(controller);
  scheduler.runDue();
  scheduler.runDue();
  QCOMPARE(controller.state(), QStringLiteral("loading"));
  QVERIFY(controller.errorCode().isEmpty());
  network.enqueue(emptyResponse());
  controller.routeExited();
  scheduler.runDue();
}

void LivePlayerTests::aFailureLeftOverInsideACallIsNotHeardByALaterRequest() {
  HeldSignIn signIn;
  QVERIFY(signIn.started);
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  LiveApiClient live(&signIn.auth, &network);
  FakePlaybackTarget target;
  // Heard before the player: inside the call of a start that is refused, a failure is told for
  // a request the player does not hold yet, the one its next start will send.
  bool tellTheNextOnesFailure = true;
  QObject::connect(
      &live, &LiveApiClient::requestFailed, &live,
      [&live, &tellTheNextOnesFailure](quint64 requestId, quint64 generation,
                                       const QString &endpoint, const QVariantMap &) {
        if (!tellTheNextOnesFailure || endpoint != QStringLiteral("/api/v1/live/sessions")) {
          return;
        }
        tellTheNextOnesFailure = false;
        emit live.requestFailed(
            requestId + 1, generation + 1, QStringLiteral("/api/v1/live/sessions"),
            {{QStringLiteral("code"), QStringLiteral("LIVE_PROVIDER_UNAVAILABLE")},
             {QStringLiteral("message"), QStringLiteral("Not this start's.")},
             {QStringLiteral("retryable"), true}});
      });
  LivePlayerController controller(&live, &target);
  fillTheLineOfRequestsWaitingForASignIn(signIn.auth, live);

  startAgain(controller);

  // The refused start fails with its own refusal, not the one told for the next.
  QVERIFY(!tellTheNextOnesFailure);
  QCOMPARE(controller.state(), QStringLiteral("failed"));
  QCOMPARE(controller.errorCode(), kQueueFull);

  // The failure left over went with the call: the next start, sent as that very request, plays.
  renewTheSignIn(signIn.auth);
  network.enqueue(jsonResponse(createdResponse()));
  network.enqueue(jsonResponse(detailResponse()));
  startAgain(controller);
  QCOMPARE(controller.state(), QStringLiteral("creating_session"));
  QVERIFY(controller.errorCode().isEmpty());
  scheduler.runDue();
  QCOMPARE(controller.state(), QStringLiteral("loading"));
  QVERIFY(controller.errorCode().isEmpty());
  network.enqueue(emptyResponse());
  controller.routeExited();
  scheduler.runDue();
}

QTEST_GUILESS_MAIN(LivePlayerTests)

#include "LivePlayerTests.moc"
