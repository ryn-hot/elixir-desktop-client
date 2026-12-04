#include "backend/ApiClient.h"
#include "live/LiveApiClient.h"
#include "live/LiveCatalogModel.h"
#include "live/LibraryArtworkReply.h"
#include "live/LiveQmlNetworkAccessManagerFactory.h"
#include "live/LiveTypes.h"
#include "support/DeterministicScheduler.h"
#include "support/LocalHttpServer.h"
#include "support/PictureHttpServer.h"
#include "support/ScriptedNetworkAccessManager.h"

#include <QBuffer>
#include <QImage>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QRegularExpression>
#include <QSignalSpy>
#include <QTest>
#include <QTimeZone>

#include <functional>
#include <memory>

namespace {

const QString kProviderId =
    QStringLiteral("0a6efebd-f2ad-4bbb-b199-6f0fa820ca5d");
const QString kReplacementProviderId =
    QStringLiteral("63a6e1dc-d31f-525a-92e9-b61057bdb76b");
const QString kInstanceId =
    QStringLiteral("a7fbc769-ef8b-4220-a7da-93c58e329091");
const QString kProfileId =
    QStringLiteral("56bb1365-f71d-4a09-88aa-754f37cad251");
const QString kSessionId =
    QStringLiteral("7858b2ee-753e-42d1-9a34-2fa5c9564ea4");
const QString kRuleId = QStringLiteral("36435ae8-da34-4728-9058-369e1574b785");

QJsonObject meta(const QString &cacheState = QStringLiteral("fresh"),
                 bool partial = false) {
  return {
      {QStringLiteral("requestId"),
       QStringLiteral("01J2H3D5W6Y7Z8A9B0C1D2E3F4")},
      {QStringLiteral("generatedAt"), QStringLiteral("2026-07-10T20:00:00Z")},
      {QStringLiteral("cacheState"), cacheState},
      {QStringLiteral("partial"), partial},
  };
}

QJsonObject
item(const QString &title = QStringLiteral("Home vs Away"),
     const QString &startsAt = QStringLiteral("2026-07-10T20:00:00Z"),
     const QString &itemKey = QStringLiteral("lvk1.item.fixture-key-value")) {
  return {
      {QStringLiteral("providerId"), kProviderId},
      {QStringLiteral("itemKey"), itemKey},
      {QStringLiteral("itemType"), QStringLiteral("event")},
      {QStringLiteral("title"), title},
      {QStringLiteral("subtitle"), QStringLiteral("League")},
      {QStringLiteral("description"),
       QStringLiteral("Provider-defined plain text.")},
      {QStringLiteral("status"), QStringLiteral("live")},
      {QStringLiteral("startsAt"), startsAt},
      {QStringLiteral("endsAt"), QStringLiteral("2026-07-10T22:00:00Z")},
      {QStringLiteral("poster"),
       QJsonObject{
           {QStringLiteral("artworkId"),
            QStringLiteral("lvk1.artwork.poster-fixture")},
           {QStringLiteral("url"),
            QStringLiteral("/api/v1/live/artwork/lvk1.artwork.poster-fixture")},
           {QStringLiteral("kind"), QStringLiteral("poster")},
       }},
      {QStringLiteral("background"), QJsonValue::Null},
      {QStringLiteral("logo"), QJsonValue::Null},
      {QStringLiteral("categories"), QJsonArray{QStringLiteral("Football")}},
      {QStringLiteral("badges"), QJsonArray{QStringLiteral("Live")}},
      {QStringLiteral("facts"),
       QJsonArray{QJsonObject{
           {QStringLiteral("label"), QStringLiteral("Commentary")},
           {QStringLiteral("value"), QStringLiteral("English")},
       }}},
  };
}

QByteArray providersEnvelope(const QString &providerId = kProviderId) {
  return QJsonDocument(
             QJsonObject{
                 {QStringLiteral("data"),
                  QJsonArray{QJsonObject{
                      {QStringLiteral("providerId"), providerId},
                      {QStringLiteral("instanceId"), kInstanceId},
                      {QStringLiteral("extensionId"),
                       QStringLiteral("sports.fixture")},
                      {QStringLiteral("name"),
                       QStringLiteral("Fixture Sports")},
                      {QStringLiteral("readiness"), QStringLiteral("ready")},
                      {QStringLiteral("accountState"),
                       QStringLiteral("not_required")},
                      {QStringLiteral("disabledReason"), QJsonValue::Null},
                      {QStringLiteral("contractVersion"), 1},
                      {QStringLiteral("itemTypes"),
                       QJsonArray{QStringLiteral("event")}},
                      {QStringLiteral("protocols"),
                       QJsonArray{QStringLiteral("hls")}},
                  }}},
                 {QStringLiteral("meta"), meta()},
                 {QStringLiteral("errors"), QJsonArray{}},
             })
      .toJson(QJsonDocument::Compact);
}

QByteArray
catalogsEnvelope(const QString &providerId = kProviderId,
                 const QString &catalogId = QStringLiteral("live_events"),
                 const QString &name = QStringLiteral("Live Now")) {
  return QJsonDocument(
             QJsonObject{
                 {QStringLiteral("data"),
                  QJsonArray{QJsonObject{
                      {QStringLiteral("providerId"), providerId},
                      {QStringLiteral("catalogId"), catalogId},
                      {QStringLiteral("name"), name},
                      {QStringLiteral("description"), QJsonValue::Null},
                      {QStringLiteral("itemTypes"),
                       QJsonArray{QStringLiteral("event")}},
                      {QStringLiteral("presentation"),
                       QStringLiteral("landscape")},
                      {QStringLiteral("order"), 10},
                      {QStringLiteral("filters"),
                       QJsonArray{QJsonObject{
                           {QStringLiteral("id"), QStringLiteral("category")},
                           {QStringLiteral("label"),
                            QStringLiteral("Category")},
                           {QStringLiteral("type"),
                            QStringLiteral("multi_select")},
                           {QStringLiteral("required"), false},
                           {QStringLiteral("options"),
                            QJsonArray{QJsonObject{
                                {QStringLiteral("value"),
                                 QStringLiteral("football")},
                                {QStringLiteral("label"),
                                 QStringLiteral("Football")},
                            }}},
                       }}},
                  }}},
                 {QStringLiteral("meta"), meta()},
                 {QStringLiteral("errors"), QJsonArray{}},
             })
      .toJson(QJsonDocument::Compact);
}

QByteArray pageEnvelope(
    const QString &title, const QJsonValue &nextCursor = QJsonValue::Null,
    const QString &startsAt = QStringLiteral("2026-07-10T20:00:00Z"),
    const QString &itemKey = QStringLiteral("lvk1.item.fixture-key-value")) {
  return QJsonDocument(QJsonObject{
                           {QStringLiteral("data"),
                            QJsonObject{
                                {QStringLiteral("providerId"), kProviderId},
                                {QStringLiteral("catalogId"),
                                 QStringLiteral("live_events")},
                                {QStringLiteral("items"),
                                 QJsonArray{item(title, startsAt, itemKey)}},
                                {QStringLiteral("nextCursor"), nextCursor},
                            }},
                           {QStringLiteral("meta"), meta()},
                           {QStringLiteral("errors"), QJsonArray{}},
                       })
      .toJson(QJsonDocument::Compact);
}

QByteArray emptyPageEnvelope(const QString &cacheState) {
  return QJsonDocument(
             QJsonObject{
                 {QStringLiteral("data"),
                  QJsonObject{
                      {QStringLiteral("providerId"), kProviderId},
                      {QStringLiteral("catalogId"),
                       QStringLiteral("live_events")},
                      {QStringLiteral("items"), QJsonArray{}},
                      {QStringLiteral("nextCursor"), QJsonValue::Null},
                  }},
                 {QStringLiteral("meta"), meta(cacheState)},
                 {QStringLiteral("errors"), QJsonArray{}},
             })
      .toJson(QJsonDocument::Compact);
}

QByteArray itemEnvelope() {
  return QJsonDocument(
             QJsonObject{
                 {QStringLiteral("data"),
                  QJsonObject{
                      {QStringLiteral("item"), item()},
                      {QStringLiteral("streams"),
                       QJsonArray{QJsonObject{
                           {QStringLiteral("streamOptionKey"),
                            QStringLiteral("lvk1.stream.primary-fixture")},
                           {QStringLiteral("label"), QStringLiteral("Primary")},
                           {QStringLiteral("quality"), QStringLiteral("1080p")},
                           {QStringLiteral("language"), QStringLiteral("en")},
                           {QStringLiteral("protocolHint"),
                            QStringLiteral("hls")},
                           {QStringLiteral("priority"), 100},
                       }}},
                  }},
                 {QStringLiteral("meta"), meta()},
                 {QStringLiteral("errors"), QJsonArray{}},
             })
      .toJson(QJsonDocument::Compact);
}

QByteArray errorEnvelope() {
  return QJsonDocument(
             QJsonObject{
                 {QStringLiteral("data"), QJsonValue::Null},
                 {QStringLiteral("meta"), meta(QStringLiteral("none"))},
                 {QStringLiteral("errors"),
                  QJsonArray{QJsonObject{
                      {QStringLiteral("code"),
                       QStringLiteral("LIVE_PROVIDER_TIMEOUT")},
                      {QStringLiteral("message"),
                       QStringLiteral("Live provider did not respond in time")},
                      {QStringLiteral("retryable"), true},
                      {QStringLiteral("retryAfterSeconds"), 15},
                      {QStringLiteral("providerId"), kProviderId},
                  }}},
             })
      .toJson(QJsonDocument::Compact);
}

QJsonObject adminMeta() {
  return {
      {QStringLiteral("requestId"),
       QStringLiteral("c0206f86-88ee-44b3-9ef9-a89c20149fb7")},
      {QStringLiteral("generatedAt"), QStringLiteral("2026-07-13T20:00:00Z")},
      {QStringLiteral("cacheState"), QStringLiteral("none")},
      {QStringLiteral("partial"), false},
  };
}

QJsonObject audit(const QString &action, const QString &targetType,
                  const QString &targetId) {
  return {
      {QStringLiteral("auditId"),
       QStringLiteral("f9d28a83-dd72-4f45-a1a0-d04fec22a0e8")},
      {QStringLiteral("action"), action},
      {QStringLiteral("targetType"), targetType},
      {QStringLiteral("targetId"), targetId},
      {QStringLiteral("actor"),
       QJsonObject{
           {QStringLiteral("actorUserId"),
            QStringLiteral("8c0e84e9-af57-4234-a0ae-c24c2c74dca0")},
           {QStringLiteral("displayName"), QStringLiteral("Fixture Owner")},
           {QStringLiteral("homeRole"), QStringLiteral("owner")},
       }},
      {QStringLiteral("occurredAt"), QStringLiteral("2026-07-13T20:00:00Z")},
      {QStringLiteral("recordHash"), QString(64, QLatin1Char('a'))},
  };
}

QJsonObject destinationRule(int revision = 1) {
  return {
      {QStringLiteral("ruleId"), kRuleId},
      {QStringLiteral("providerId"), kProviderId},
      {QStringLiteral("revision"), revision},
      {QStringLiteral("scheme"), QStringLiteral("https")},
      {QStringLiteral("host"), QStringLiteral("origin.example")},
      {QStringLiteral("port"), 443},
      {QStringLiteral("path"), QStringLiteral("/live/")},
      {QStringLiteral("networkScope"), QStringLiteral("public")},
      {QStringLiteral("allowFetch"), true},
      {QStringLiteral("allowCredentials"), false},
      {QStringLiteral("allowClientDisclosure"), false},
      {QStringLiteral("createdBy"),
       QJsonObject{
           {QStringLiteral("actorUserId"),
            QStringLiteral("8c0e84e9-af57-4234-a0ae-c24c2c74dca0")},
           {QStringLiteral("displayName"), QStringLiteral("Fixture Owner")},
           {QStringLiteral("homeRole"), QStringLiteral("owner")},
       }},
      {QStringLiteral("createdAt"), QStringLiteral("2026-07-13T20:00:00Z")},
      {QStringLiteral("updatedAt"), QStringLiteral("2026-07-13T20:00:00Z")},
  };
}

QByteArray adminEnvelope(const QJsonValue &data) {
  return QJsonDocument(QJsonObject{{QStringLiteral("data"), data},
                                   {QStringLiteral("meta"), adminMeta()},
                                   {QStringLiteral("errors"), QJsonArray{}}})
      .toJson(QJsonDocument::Compact);
}

QJsonObject destinationMutation(bool deleted, int revision) {
  return {
      {QStringLiteral("providerId"), kProviderId},
      {QStringLiteral("ruleId"), kRuleId},
      {QStringLiteral("revision"), revision},
      {QStringLiteral("deleted"), deleted},
      {QStringLiteral("rule"), deleted ? QJsonValue(QJsonValue::Null)
                                       : QJsonValue(destinationRule(revision))},
      {QStringLiteral("audit"),
       audit(deleted ? QStringLiteral("destination_rule_delete")
                     : QStringLiteral("destination_rule_update"),
             QStringLiteral("destination_rule"), kRuleId)},
  };
}

QVariantMap destinationDraft() {
  return {{QStringLiteral("scheme"), QStringLiteral("https")},
          {QStringLiteral("host"), QStringLiteral("origin.example")},
          {QStringLiteral("port"), 443},
          {QStringLiteral("path"), QStringLiteral("/live/")},
          {QStringLiteral("networkScope"), QStringLiteral("public")},
          {QStringLiteral("allowFetch"), true},
          {QStringLiteral("allowCredentials"), false},
          {QStringLiteral("allowClientDisclosure"), false}};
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

QByteArray capturedHeader(const CapturedNetworkRequest &request,
                          const QByteArray &name) {
  for (const auto &[candidate, value] : request.headers) {
    if (candidate.compare(name, Qt::CaseInsensitive) == 0) {
      return value;
    }
  }
  return {};
}

// Answers every request with a redirect to a fixed address, and keeps what it was sent.
class RedirectingServer final : public QTcpServer {
public:
  explicit RedirectingServer(QByteArray location)
      : m_location(std::move(location)) {
    connect(this, &QTcpServer::newConnection, this, [this]() {
      while (hasPendingConnections()) {
        QTcpSocket *socket = nextPendingConnection();
        connect(socket, &QTcpSocket::readyRead, this, [this, socket]() {
          m_buffer.append(socket->readAll());
          if (!m_buffer.contains("\r\n\r\n")) {
            return;
          }
          m_received.append(m_buffer);
          m_buffer.clear();
          socket->write("HTTP/1.1 302 Found\r\nLocation: " + m_location +
                        "\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
          socket->disconnectFromHost();
        });
        connect(socket, &QTcpSocket::disconnected, socket,
                &QObject::deleteLater);
      }
    });
  }
  bool start() { return listen(QHostAddress::LocalHost, 0); }
  const QList<QByteArray> &received() const { return m_received; }

private:
  QByteArray m_location;
  QByteArray m_buffer;
  QList<QByteArray> m_received;
};

// Sends one GET through the manager and waits for its answer.
bool fetch(QNetworkAccessManager *manager, const QString &url,
           QVariant *redirectTarget = nullptr) {
  QNetworkReply *reply = manager->get(QNetworkRequest(QUrl(url)));
  QSignalSpy finished(reply, &QNetworkReply::finished);
  const bool done = reply->isFinished() || finished.wait(10'000);
  if (redirectTarget) {
    *redirectTarget =
        reply->attribute(QNetworkRequest::RedirectionTargetAttribute);
  }
  reply->deleteLater();
  return done;
}

QByteArray lastAuthorization(const LocalHttpServer &server) {
  if (server.requests().isEmpty()) {
    return "(no request)";
  }
  return server.requests().constLast().headers.value("authorization");
}

// A real picture of three by two pixels.
QByteArray smallPng() {
  QImage picture(3, 2, QImage::Format_ARGB32);
  picture.fill(Qt::red);
  QByteArray bytes;
  QBuffer buffer(&bytes);
  buffer.open(QIODevice::WriteOnly);
  picture.save(&buffer, "PNG");
  return bytes;
}

PictureHttpAnswer pictureAnswer(const QByteArray &png) {
  PictureHttpAnswer answer;
  answer.headers = {{"Content-Type", "image/png"}};
  answer.body = png;
  return answer;
}

PictureHttpAnswer redirectAnswer(int status, const QByteArray &location) {
  PictureHttpAnswer answer;
  answer.status = status;
  answer.reason = "Redirect";
  answer.headers = {{"Location", location}};
  return answer;
}

// QML's Image.status: Null, Ready, Loading, Error.
enum ImageStatus { ImageNull = 0, ImageReady = 1, ImageLoading = 2, ImageError = 3 };

// An Image made by an engine that has the factory, as the app makes its pages.
struct PictureScene {
  explicit PictureScene(ApiClient *auth) : factory(auth) {
    engine.setNetworkAccessManagerFactory(&factory);
    QQmlComponent component(&engine);
    component.setData("import QtQuick\nImage { cache: false }\n", QUrl());
    image.reset(component.create());
    if (!image) {
      qWarning().noquote() << component.errorString();
    }
  }
  void show(const QByteArray &url) {
    image->setProperty("source", QUrl(QString::fromUtf8(url)));
  }
  int status() const { return image->property("status").toInt(); }
  QSize size() const {
    return {qRound(image->property("implicitWidth").toReal()),
            qRound(image->property("implicitHeight").toReal())};
  }

  LiveQmlNetworkAccessManagerFactory factory;
  QQmlEngine engine;
  std::unique_ptr<QObject> image;
};

} // namespace

class LiveClientTests final : public QObject {
  Q_OBJECT

private slots:
  void frozenEnvelopesParseStrictlyAndPreserveUnknownExtensionFields();
  void malformedMetaAndNonUtcDatesFailClosed();
  void transportUsesBearerHeaderAndCancellationIsTerminal();
  void providerReadAllowanceKeepsControlDeadlinesAndCancellation();
  void catalogFilterQueryPreservesLiteralPlus();
  void modelSuppressesOldGenerationAndConvertsUtcForDisplay();
  void modelSurfacesStructuredErrorsAndItemStreams();
  void modelRefreshPreservesRowsAcrossTimeoutAndEmptyStalePage();
  void modelRefreshDropsSelectionRemovedByAuthoritativeCatalogIndex();
  void artworkAuthenticationPolicyIsExactOriginAndPath();
  void libraryArtworkPolicyIsExactOriginAndRoute();
  void libraryArtworkCarriesTheCurrentSignInOnlyToTheAppsServer();
  void libraryArtworkRedirectToAnotherServerCarriesNoSignIn();
  void libraryArtworkAsksWithTheSignInAndNothingElse();
  void libraryArtworkReplyAbortAndDeletionAreClean();
  void libraryPictureRedirectedElsewhereAppearsWithoutTheSignIn();
  void libraryPictureSignInIsJudgedAgainAtEveryHop();
  void libraryPictureRedirectLoopStopsWithAnError();
  void libraryPictureNotFoundOrDroppedIsAnError();
  void libraryPictureStoppedWhileUnderWayIsClean();
  void libraryPictureUsesTheRenewedSignIn();
  void libraryPictureClosedOnceFinishedLeavesNothingToRead();
  void libraryPictureEndsWithAnErrorWhenItsRequestIsDestroyed();
  void timezoneDstTransitionUsesSystemRules();
  void c31AdminTransportCoversEveryMutationAndCasBody();
  void c31AdminResponsesRejectSecretsAndMismatchedIdentity();
  void c31AdminInvalidInputNeverLeavesTheClient();
  void browseCallsSendExactlyTheModelsRequests();
  void browseAnswersCarryTheModelsNames();
  void browseAnswersNeverReachTheClassicModel();
  void browseBadInputFailsOneTurnLater();
  void browseCallsAreCancelledAsAnyOther();
  void browseFailuresCarryTheServersWords();
  void browseGenerationStartIsTwoToTheFortieth();
  void theThreeCodesTheServerSendsAreKnown();
  void anUnknownAnswerHasItsOwnFailureOnEveryCall();
  void aRefusalNotInLivesFormStaysANetworkFailure();
  void aLiveRefusalBeyondWhatTheClientTakesIsAnUnknownAnswer();
  void theServersCodeAndWordsAreCut();
  void realQtReportsAnErrorAndKeepsTheBodyOfARefusal();
  void theLiveClientTellsTheSignInEndingBeforeItCancels();
  void theLiveClientRelaysTheSignInEnding();
  void anEndOnItsWayOutlivesACancelOfEverything();
  void anEndIsNeverRenewedUnderAnotherSignIn();
  void anEndToldAtASignOutStartsNoRenewal();
  void anEndToldWhileTheSignInStillHoldsIsNotRenewed();
  void aFinishedAnswerIsReadOnlyWhileItIsOpen();
};

void LiveClientTests::
    frozenEnvelopesParseStrictlyAndPreserveUnknownExtensionFields() {
  QJsonObject providers = QJsonDocument::fromJson(providersEnvelope()).object();
  QJsonArray providerData = providers.value(QStringLiteral("data")).toArray();
  QJsonObject provider = providerData.first().toObject();
  provider.insert(QStringLiteral("futureField"), QStringLiteral("ignored"));
  providerData[0] = provider;
  providers.insert(QStringLiteral("data"), providerData);
  const auto parsedProviders = Live::parseProviders(QJsonDocument(providers));
  QVERIFY2(parsedProviders, qPrintable(parsedProviders.error));
  QCOMPARE(parsedProviders.value->data.first().name,
           QStringLiteral("Fixture Sports"));
  QCOMPARE(parsedProviders.value->data.first().instanceId, kInstanceId);
  QCOMPARE(parsedProviders.value->data.first().accountState,
           QStringLiteral("not_required"));

  provider.insert(QStringLiteral("readiness"),
                  QStringLiteral("needs_account"));
  provider.insert(QStringLiteral("accountState"),
                  QStringLiteral("needs_account"));
  providerData[0] = provider;
  providers.insert(QStringLiteral("data"), providerData);
  const auto needsAccount = Live::parseProviders(QJsonDocument(providers));
  QVERIFY2(needsAccount, qPrintable(needsAccount.error));
  QCOMPARE(needsAccount.value->data.first().accountState,
           QStringLiteral("needs_account"));

  const auto parsedCatalogs =
      Live::parseCatalogs(QJsonDocument::fromJson(catalogsEnvelope()));
  QVERIFY2(parsedCatalogs, qPrintable(parsedCatalogs.error));
  QCOMPARE(
      parsedCatalogs.value->data.first().filters.first().options.first().value,
      QStringLiteral("football"));

  const auto parsedItem =
      Live::parseItem(QJsonDocument::fromJson(itemEnvelope()));
  QVERIFY2(parsedItem, qPrintable(parsedItem.error));
  QCOMPARE(parsedItem.value->item.status, QStringLiteral("live"));
  QCOMPARE(parsedItem.value->streams.first().protocolHint,
           QStringLiteral("hls"));
}

void LiveClientTests::malformedMetaAndNonUtcDatesFailClosed() {
  QJsonObject envelope =
      QJsonDocument::fromJson(pageEnvelope(QStringLiteral("Old"))).object();
  QJsonObject metadata = envelope.value(QStringLiteral("meta")).toObject();
  metadata.insert(QStringLiteral("unexpected"), true);
  envelope.insert(QStringLiteral("meta"), metadata);
  auto parsed = Live::parseCatalogPage(QJsonDocument(envelope));
  QVERIFY(!parsed);
  QVERIFY(parsed.error.contains(QStringLiteral("unknown field")));

  envelope =
      QJsonDocument::fromJson(pageEnvelope(QStringLiteral("Old"))).object();
  QJsonObject data = envelope.value(QStringLiteral("data")).toObject();
  QJsonArray items = data.value(QStringLiteral("items")).toArray();
  QJsonObject first = items.first().toObject();
  first.insert(QStringLiteral("startsAt"),
               QStringLiteral("2026-07-10T15:00:00-05:00"));
  items[0] = first;
  data.insert(QStringLiteral("items"), items);
  envelope.insert(QStringLiteral("data"), data);
  parsed = Live::parseCatalogPage(QJsonDocument(envelope));
  QVERIFY(!parsed);
  QVERIFY(parsed.error.contains(QStringLiteral("ending in Z")));
}

void LiveClientTests::transportUsesBearerHeaderAndCancellationIsTerminal() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(providersEnvelope(), 200, 20));
  LiveApiClient live(&auth, &network);
  QSignalSpy received(&live, &LiveApiClient::providersReceived);
  QSignalSpy cancelled(&live, &LiveApiClient::requestCancelled);

  const quint64 requestId = live.listProviders(7);
  QCOMPARE(network.capturedRequests().size(), 1);
  const CapturedNetworkRequest &request = network.capturedRequests().first();
  QCOMPARE(request.url.path(), QStringLiteral("/api/v1/live/providers"));
  QVERIFY(!request.url.hasQuery());
  QCOMPARE(capturedHeader(request, QByteArrayLiteral("Authorization")),
           QByteArrayLiteral("Bearer test-access-token"));
  QCOMPARE(request.transferTimeoutMs, 15'000);
  live.cancel(requestId);
  QCOMPARE(cancelled.count(), 1);
  scheduler.advance(20);
  QCOMPARE(received.count(), 0);

  network.enqueue(jsonResponse(providersEnvelope()));
  const quint64 successId = live.listProviders(8);
  scheduler.runDue();
  QCOMPARE(received.count(), 1);
  QCOMPARE(received.first().at(0).toULongLong(), successId);
  QCOMPARE(received.first().at(1).toULongLong(), quint64{8});
}

void LiveClientTests::providerReadAllowanceKeepsControlDeadlinesAndCancellation() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  LiveApiClient live(&auth, &network);
  QSignalSpy cancelled(&live, &LiveApiClient::requestCancelled);
  QSignalSpy catalogs(&live, &LiveApiClient::catalogsReceived);
  for (int kind = 0; kind < 5; ++kind) {
    network.enqueue(jsonResponse(catalogsEnvelope(), 200, 20'000));
    quint64 id = 0;
    switch (kind) {
    case 0: id = live.listCatalogs(17); break;
    case 1: id = live.listCatalogItems(kProviderId, QStringLiteral("live_events"),
                                      {}, {}, 10, 17); break;
    case 2: id = live.getItem(kProviderId, QStringLiteral("lvk1.item.fixture-key-value"), 17); break;
    case 3: id = live.listProviders(17); break;
    case 4: id = live.getSession(kSessionId, 17); break;
    }
    QCOMPARE(network.capturedRequests().size(), kind + 1);
    QCOMPARE(network.capturedRequests().last().transferTimeoutMs,
             kind < 3 ? 135'000 : 15'000);
    live.cancel(id);
    QCOMPARE(cancelled.count(), kind + 1);
  }
  scheduler.advance(20'000);
  QCOMPARE(catalogs.count(), 0);
}

void LiveClientTests::catalogFilterQueryPreservesLiteralPlus() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(pageEnvelope(QStringLiteral("Nature"))));
  LiveApiClient live(&auth, &network);

  const quint64 requestId = live.listCatalogItems(
      kProviderId, QStringLiteral("live_events"),
      {{QStringLiteral("category"), QStringLiteral("Animals + Nature")}},
      QString(), 40, 1);

  QVERIFY(requestId > 0);
  QCOMPARE(network.capturedRequests().size(), 1);
  const QString query =
      network.capturedRequests().constFirst().url.query(QUrl::FullyEncoded);
  QVERIFY2(
      query.contains(QStringLiteral(
          "filters[category]=Animals%20%2B%20Nature")),
      qPrintable(query));
  QVERIFY(!query.contains(QStringLiteral("Animals%20+%20Nature")));
}

void LiveClientTests::modelSuppressesOldGenerationAndConvertsUtcForDisplay() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(
      jsonResponse(pageEnvelope(QStringLiteral("Old generation")), 200, 20));
  network.enqueue(
      jsonResponse(pageEnvelope(QStringLiteral("Current generation"),
                                QStringLiteral("lvk1.cursor.next-value"))));
  LiveApiClient live(&auth, &network);
  LiveCatalogModel model(&live);
  model.setTimeZoneId(QStringLiteral("America/Chicago"));

  model.selectCatalog(
      kProviderId, QStringLiteral("live_events"),
      {{QStringLiteral("category"), QStringList{QStringLiteral("football")}}});
  const quint64 firstGeneration = model.generation();
  model.selectCatalog(
      kProviderId, QStringLiteral("live_events"),
      {{QStringLiteral("category"), QStringList{QStringLiteral("football")}}});
  QVERIFY(model.generation() > firstGeneration);
  scheduler.runDue();

  QCOMPARE(model.rowCount(), 1);
  QCOMPARE(model.data(model.index(0), LiveCatalogModel::TitleRole).toString(),
           QStringLiteral("Current generation"));
  QVERIFY(model.hasMore());
  const QDateTime local =
      model.data(model.index(0), LiveCatalogModel::StartsAtLocalRole)
          .toDateTime();
  QCOMPARE(local.timeZone(), QTimeZone("America/Chicago"));
  QCOMPARE(local.time(), QTime(15, 0));
  QCOMPARE(local.offsetFromUtc(), -5 * 60 * 60);
  scheduler.advance(20);
  QCOMPARE(model.data(model.index(0), LiveCatalogModel::TitleRole).toString(),
           QStringLiteral("Current generation"));

  QCOMPARE(network.capturedRequests().size(), 2);
  const QString query =
      network.capturedRequests().last().url.query(QUrl::FullyDecoded);
  QVERIFY(query.contains(QStringLiteral("filters[category]=football")));
  QVERIFY(!query.contains(QStringLiteral("token"), Qt::CaseInsensitive));

  network.enqueue(jsonResponse(
      pageEnvelope(QStringLiteral("Second event"), QJsonValue::Null,
                   QStringLiteral("2026-07-10T21:00:00Z"),
                   QStringLiteral("lvk1.item.second-fixture-value"))));
  model.loadMoreItems();
  scheduler.runDue();
  QCOMPARE(model.rowCount(), 2);
  QVERIFY(network.capturedRequests()
              .last()
              .url.query(QUrl::FullyDecoded)
              .contains(QStringLiteral("cursor=lvk1.cursor.next-value")));

  auth.setBaseUrl(QStringLiteral("https://other.example"));
  QCOMPARE(model.rowCount(), 0);
  QVERIFY(model.selectedItem().isEmpty());
}

void LiveClientTests::modelSurfacesStructuredErrorsAndItemStreams() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(errorEnvelope(), 504));
  network.enqueue(jsonResponse(pageEnvelope(QStringLiteral("Current"))));
  network.enqueue(jsonResponse(itemEnvelope()));
  LiveApiClient live(&auth, &network);
  LiveCatalogModel model(&live);

  model.selectCatalog(kProviderId, QStringLiteral("live_events"));
  scheduler.runDue();
  QCOMPARE(model.lastError().value(QStringLiteral("code")).toString(),
           QStringLiteral("LIVE_PROVIDER_TIMEOUT"));
  QVERIFY(model.lastError().value(QStringLiteral("retryable")).toBool());
  QCOMPARE(model.lastError().value(QStringLiteral("retryAfterSeconds")).toInt(),
           15);

  model.refreshPage();
  scheduler.runDue();
  QCOMPARE(model.rowCount(), 1);
  model.loadItem(kProviderId, QStringLiteral("lvk1.item.fixture-key-value"));
  scheduler.runDue();
  QCOMPARE(model.selectedItem().value(QStringLiteral("title")).toString(),
           QStringLiteral("Home vs Away"));
  QCOMPARE(model.selectedStreams().size(), 1);
  QCOMPARE(model.selectedStreams()
               .first()
               .toMap()
               .value(QStringLiteral("streamOptionKey"))
               .toString(),
           QStringLiteral("lvk1.stream.primary-fixture"));
}

void LiveClientTests::
    modelRefreshPreservesRowsAcrossTimeoutAndEmptyStalePage() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(pageEnvelope(QStringLiteral("Current"))));
  LiveApiClient live(&auth, &network);
  LiveCatalogModel model(&live);

  model.selectCatalog(kProviderId, QStringLiteral("live_events"));
  scheduler.runDue();
  QCOMPARE(model.rowCount(), 1);

  network.enqueue(jsonResponse(providersEnvelope()));
  network.enqueue(jsonResponse(catalogsEnvelope()));
  network.enqueue(jsonResponse(errorEnvelope(), 504));
  model.refreshIndex();
  QVERIFY(model.catalogIndexLoading());
  QVERIFY(!model.pageLoading());
  QCOMPARE(model.rowCount(), 1);
  QCOMPARE(network.capturedRequests().size(), 3);
  scheduler.runDue();
  QCOMPARE(model.rowCount(), 1);
  QCOMPARE(model.lastError().value(QStringLiteral("code")).toString(),
           QStringLiteral("LIVE_PROVIDER_TIMEOUT"));

  network.enqueue(jsonResponse(emptyPageEnvelope(QStringLiteral("stale"))));
  model.refreshPage();
  scheduler.runDue();
  QCOMPARE(model.rowCount(), 1);
  QVERIFY(model.stale());

  network.enqueue(jsonResponse(emptyPageEnvelope(QStringLiteral("fresh"))));
  model.refreshPage();
  scheduler.runDue();
  QCOMPARE(model.rowCount(), 0);
  QVERIFY(!model.stale());
}

void LiveClientTests::
    modelRefreshDropsSelectionRemovedByAuthoritativeCatalogIndex() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(pageEnvelope(QStringLiteral("Pluto channel"))));
  LiveApiClient live(&auth, &network);
  LiveCatalogModel model(&live);

  model.selectCatalog(kProviderId, QStringLiteral("live_events"));
  scheduler.runDue();
  QCOMPARE(model.rowCount(), 1);

  network.enqueue(jsonResponse(providersEnvelope(kReplacementProviderId)));
  network.enqueue(jsonResponse(
      catalogsEnvelope(kReplacementProviderId, QStringLiteral("iptv_channels"),
                       QStringLiteral("IPTV Channels"))));
  model.refreshIndex();
  QCOMPARE(model.rowCount(), 1);
  scheduler.runDue();

  QCOMPARE(model.rowCount(), 0);
  QVERIFY(model.selectedProviderId().isEmpty());
  QVERIFY(model.selectedCatalogId().isEmpty());
  QCOMPARE(model.catalogs().size(), 1);
  QCOMPARE(model.catalogs()
               .constFirst()
               .toMap()
               .value(QStringLiteral("providerId"))
               .toString(),
           kReplacementProviderId);
  QCOMPARE(network.capturedRequests().size(), 3);
  QCOMPARE(network.capturedRequests().at(1).url.path(),
           QStringLiteral("/api/v1/live/providers"));
  QCOMPARE(network.capturedRequests().at(2).url.path(),
           QStringLiteral("/api/v1/live/catalogs"));
}

void LiveClientTests::artworkAuthenticationPolicyIsExactOriginAndPath() {
  const QUrl base(QStringLiteral("https://server.example:8443"));
  QVERIFY(LiveQmlNetworkAccessManagerFactory::isSameOriginArtwork(
      QUrl(QStringLiteral(
          "https://server.example:8443/api/v1/live/artwork/lvk1.fixture")),
      base));
  QVERIFY(!LiveQmlNetworkAccessManagerFactory::isSameOriginArtwork(
      QUrl(QStringLiteral(
          "http://server.example:8443/api/v1/live/artwork/lvk1.fixture")),
      base));
  QVERIFY(!LiveQmlNetworkAccessManagerFactory::isSameOriginArtwork(
      QUrl(QStringLiteral(
          "https://evil.example:8443/api/v1/live/artwork/lvk1.fixture")),
      base));
  QVERIFY(!LiveQmlNetworkAccessManagerFactory::isSameOriginArtwork(
      QUrl(QStringLiteral(
          "https://server.example/api/v1/live/artwork/lvk1.fixture")),
      base));
  QVERIFY(!LiveQmlNetworkAccessManagerFactory::isSameOriginArtwork(
      QUrl(QStringLiteral("https://server.example:8443/api/v1/live/artwork/"
                          "lvk1.fixture?token=no")),
      base));
  QVERIFY(!LiveQmlNetworkAccessManagerFactory::isSameOriginArtwork(
      QUrl(QStringLiteral(
          "https://user@server.example:8443/api/v1/live/artwork/lvk1.fixture")),
      base));
  QVERIFY(!LiveQmlNetworkAccessManagerFactory::isSameOriginArtwork(
      QUrl(QStringLiteral(
          "https://server.example:8443/api/v1/live/artworkish/lvk1.fixture")),
      base));
}

void LiveClientTests::libraryArtworkPolicyIsExactOriginAndRoute() {
  using Factory = LiveQmlNetworkAccessManagerFactory;
  const QUrl base(QStringLiteral("https://server.example:8443"));
  const auto accepts = [&base](const char *url) {
    return Factory::isSameOriginLibraryArtwork(QUrl(QString::fromLatin1(url)),
                                               base);
  };
  QVERIFY(accepts("https://server.example:8443/api/v1/artwork/42"));
  QVERIFY(accepts("https://server.example:8443/api/v1/artwork/42?w=400&h=600"));
  QVERIFY(accepts("https://SERVER.Example:8443/api/v1/artwork/42"));
  QVERIFY(Factory::isSameOriginLibraryArtwork(
      QUrl(QStringLiteral("https://server.example:443/api/v1/artwork/42")),
      QUrl(QStringLiteral("https://server.example"))));
  QVERIFY(Factory::isSameOriginLibraryArtwork(
      QUrl(QStringLiteral("http://server.example/api/v1/artwork/42")),
      QUrl(QStringLiteral("http://server.example:80"))));

  QVERIFY(!accepts("http://server.example:8443/api/v1/artwork/42"));
  QVERIFY(!accepts("https://evil.example:8443/api/v1/artwork/42"));
  QVERIFY(!accepts("https://server.example:9443/api/v1/artwork/42"));
  QVERIFY(!accepts("https://server.example/api/v1/artwork/42"));
  QVERIFY(!accepts("https://server.example:8443/x/api/v1/artwork/42"));
  QVERIFY(!accepts("https://server.example:8443/api/v1/artworks/42"));
  QVERIFY(!accepts("https://server.example:8443/api/v1/artwork"));
  QVERIFY(!accepts("https://server.example:8443/api/v1/artwork/"));
  QVERIFY(!accepts("https://server.example:8443/api/v1/artwork/42/more"));
  QVERIFY(!accepts("https://server.example:8443/api/v1/artwork/42#part"));
  QVERIFY(!accepts("https://user@server.example:8443/api/v1/artwork/42"));
  QVERIFY(!accepts("https://server.example:8443@evil.example/api/v1/artwork/42"));
  QVERIFY(!accepts("https://server.example@evil.example:8443/api/v1/artwork/42"));
  QVERIFY(!Factory::isSameOriginLibraryArtwork(
      QUrl(QStringLiteral("https://server.example:8443/api/v1/artwork/42")),
      QUrl()));
  // Live's pictures keep their own rule: no query.
  QVERIFY(!Factory::isSameOriginArtwork(
      QUrl(QStringLiteral(
          "https://server.example:8443/api/v1/artwork/42")),
      base));
}

void LiveClientTests::libraryArtworkCarriesTheCurrentSignInOnlyToTheAppsServer() {
  LocalHttpServer server;
  LocalHttpServer other;
  QVERIFY(server.start());
  QVERIFY(other.start());
  ApiClient auth;
  auth.setBaseUrl(server.baseUrl());
  auth.setAuthToken(QStringLiteral("first-token"));
  LiveQmlNetworkAccessManagerFactory factory(&auth);
  QObject owner;
  QNetworkAccessManager *manager = factory.create(&owner);
  const QString here = server.baseUrl();

  QVERIFY(fetch(manager, here + QStringLiteral("/api/v1/artwork/42?w=400&h=600")));
  QCOMPARE(server.requests().constLast().path,
           QByteArray("/api/v1/artwork/42?w=400&h=600"));
  QCOMPARE(lastAuthorization(server), QByteArray("Bearer first-token"));

  // A renewed sign-in is the one sent next.
  auth.setAuthToken(QStringLiteral("renewed-token"));
  QVERIFY(fetch(manager, here + QStringLiteral("/api/v1/artwork/42")));
  QCOMPARE(lastAuthorization(server), QByteArray("Bearer renewed-token"));

  // Live's pictures still carry it.
  QVERIFY(fetch(manager, here + QStringLiteral("/api/v1/live/artwork/lvk1.fixture")));
  QCOMPARE(lastAuthorization(server), QByteArray("Bearer renewed-token"));

  // Paths that only contain the words get nothing.
  for (const char *path : {"/x/api/v1/artwork/42", "/api/v1/artworks/42",
                           "/api/v1/artwork", "/api/v1/artwork/",
                           "/api/v1/artwork/42/more"}) {
    QVERIFY(fetch(manager, here + QString::fromLatin1(path)));
    QCOMPARE(server.requests().constLast().path, QByteArray(path));
    QVERIFY2(lastAuthorization(server).isEmpty(), path);
  }

  // Another port on this computer gets nothing.
  QVERIFY(fetch(manager, other.baseUrl() + QStringLiteral("/api/v1/artwork/42")));
  QVERIFY(lastAuthorization(other).isEmpty());

  // Another host name for the same listener gets nothing.
  const QString byName = QStringLiteral("http://localhost:%1").arg(server.serverPort());
  auth.setBaseUrl(byName);
  auth.setAuthToken(QStringLiteral("renewed-token"));
  QVERIFY(fetch(manager, here + QStringLiteral("/api/v1/artwork/42")));
  QVERIFY(lastAuthorization(server).isEmpty());

  // Another scheme gets nothing.
  auth.setBaseUrl(QStringLiteral("https://127.0.0.1:%1").arg(server.serverPort()));
  auth.setAuthToken(QStringLiteral("renewed-token"));
  QVERIFY(fetch(manager, here + QStringLiteral("/api/v1/artwork/42")));
  QVERIFY(lastAuthorization(server).isEmpty());

  // No sign-in: nothing is sent.
  auth.setBaseUrl(here);
  auth.setAuthToken(QString());
  QVERIFY(fetch(manager, here + QStringLiteral("/api/v1/artwork/42")));
  QVERIFY(lastAuthorization(server).isEmpty());

  // No server: nothing is sent.
  ApiClient noServer;
  noServer.setAuthToken(QStringLiteral("renewed-token"));
  LiveQmlNetworkAccessManagerFactory noServerFactory(&noServer);
  QNetworkAccessManager *noServerManager = noServerFactory.create(&owner);
  QVERIFY(fetch(noServerManager, here + QStringLiteral("/api/v1/artwork/42")));
  QVERIFY(lastAuthorization(server).isEmpty());
}

void LiveClientTests::libraryArtworkRedirectToAnotherServerCarriesNoSignIn() {
  LocalHttpServer elsewhere;
  QVERIFY(elsewhere.start());
  const QByteArray target =
      (elsewhere.baseUrl() + QStringLiteral("/api/v1/artwork/42")).toUtf8();
  RedirectingServer server(target);
  QVERIFY(server.start());
  const QString here =
      QStringLiteral("http://127.0.0.1:%1").arg(server.serverPort());
  ApiClient auth;
  auth.setBaseUrl(here);
  auth.setAuthToken(QStringLiteral("first-token"));
  LiveQmlNetworkAccessManagerFactory factory(&auth);
  QObject owner;
  QNetworkAccessManager *manager = factory.create(&owner);

  // Live's pictures: the redirect is handed back, as before, and not followed.
  QVariant redirect;
  QVERIFY(fetch(manager, here + QStringLiteral("/api/v1/live/artwork/lvk1.fixture"),
                &redirect));
  QCOMPARE(server.received().size(), 1);
  QVERIFY(server.received().constLast().toLower().contains(
      "\r\nauthorization: bearer first-token\r\n"));
  QCOMPARE(redirect.toUrl(), QUrl(QString::fromUtf8(target)));
  QVERIFY(elsewhere.requests().isEmpty());

  // The library's pictures: the redirect is followed by the reply itself, and the other
  // server is asked without the sign-in.
  QVERIFY(fetch(manager, here + QStringLiteral("/api/v1/artwork/42"), &redirect));
  QCOMPARE(server.received().size(), 2);
  QVERIFY(server.received().constLast().toLower().contains(
      "\r\nauthorization: bearer first-token\r\n"));
  QVERIFY(!redirect.isValid());
  QCOMPARE(elsewhere.requests().size(), 1);
  QCOMPARE(elsewhere.requests().constFirst().path, QByteArray("/api/v1/artwork/42"));
  QVERIFY(!elsewhere.requests().constFirst().headers.contains("authorization"));
}

void LiveClientTests::libraryArtworkAsksWithTheSignInAndNothingElse() {
  using Hop = LibraryArtworkReply;
  const Hop::SignIn signIn{QUrl(QStringLiteral("http://127.0.0.1:8080")),
                           QStringLiteral("first-token")};
  QNetworkRequest original(
      QUrl(QStringLiteral("http://127.0.0.1:8080/api/v1/artwork/42?w=10")));
  original.setAttribute(QNetworkRequest::HttpPipeliningAllowedAttribute, true);

  const QNetworkRequest own = Hop::hopRequest(original, original.url(), signIn);
  QCOMPARE(own.rawHeader("Authorization"), QByteArray("Bearer first-token"));
  QVERIFY(!own.hasRawHeader("Accept"));
  QCOMPARE(own.transferTimeout(), 0);
  QCOMPARE(own.attribute(QNetworkRequest::RedirectPolicyAttribute).toInt(),
           int(QNetworkRequest::ManualRedirectPolicy));
  QCOMPARE(own.attribute(QNetworkRequest::HttpPipeliningAllowedAttribute).toBool(),
           true);

  // A hop to anywhere but the app's own picture route asks without the sign-in.
  for (const char *url : {"http://127.0.0.1:9090/api/v1/artwork/42",
                          "http://127.0.0.1:8080/media/42.png",
                          "https://127.0.0.1:8080/api/v1/artwork/42",
                          "http://images.example/t/p/42.jpg"}) {
    QNetworkRequest withSignIn(original);
    withSignIn.setRawHeader("Authorization", "Bearer first-token");
    const QNetworkRequest hop =
        Hop::hopRequest(withSignIn, QUrl(QString::fromLatin1(url)), signIn);
    QVERIFY2(!hop.hasRawHeader("Authorization"), url);
    QVERIFY2(!hop.hasRawHeader("Accept"), url);
    QCOMPARE(hop.transferTimeout(), 0);
  }

  // On the wire: the library's pictures carry no Accept header, Live's keep theirs.
  PictureHttpServer app;
  QVERIFY(app.start());
  const QByteArray png = smallPng();
  app.setHandler([png](const PictureHttpRequest &) { return pictureAnswer(png); });
  ApiClient auth;
  auth.setBaseUrl(QString::fromUtf8(app.baseUrl()));
  auth.setAuthToken(QStringLiteral("first-token"));
  LiveQmlNetworkAccessManagerFactory factory(&auth);
  QObject owner;
  QNetworkAccessManager *manager = factory.create(&owner);
  QVERIFY(fetch(manager, QString::fromUtf8(app.baseUrl() + "/api/v1/artwork/42")));
  QCOMPARE(app.requests().size(), 1);
  QCOMPARE(app.requests().constLast().headers.value("authorization"),
           QByteArray("Bearer first-token"));
  QVERIFY(!app.requests().constLast().headers.contains("accept"));
  QVERIFY(fetch(manager,
                QString::fromUtf8(app.baseUrl() + "/api/v1/live/artwork/lvk1.fixture")));
  QCOMPARE(app.requests().size(), 2);
  QCOMPARE(app.requests().constLast().headers.value("authorization"),
           QByteArray("Bearer first-token"));
  QCOMPARE(app.requests().constLast().headers.value("accept"),
           QByteArray("image/avif,image/webp,image/png,image/jpeg"));
}

void LiveClientTests::libraryArtworkReplyAbortAndDeletionAreClean() {
  PictureHttpServer app;
  QVERIFY(app.start());
  app.setHandler([](const PictureHttpRequest &) {
    PictureHttpAnswer answer;
    answer.hold = true;
    return answer;
  });
  ApiClient auth;
  auth.setBaseUrl(QString::fromUtf8(app.baseUrl()));
  auth.setAuthToken(QStringLiteral("first-token"));
  LiveQmlNetworkAccessManagerFactory factory(&auth);
  QObject owner;
  QNetworkAccessManager *manager = factory.create(&owner);
  const QUrl url(QString::fromUtf8(app.baseUrl() + "/api/v1/artwork/42"));
  QCOMPARE(LibraryArtworkReply::living(), 0);

  // Stopped before it has even started.
  QNetworkReply *early = manager->get(QNetworkRequest(url));
  QCOMPARE(LibraryArtworkReply::living(), 1);
  QVERIFY(early->isRunning());
  QSignalSpy earlyFinished(early, &QNetworkReply::finished);
  early->abort();
  QCOMPARE(earlyFinished.count(), 1);
  QCOMPARE(early->error(), QNetworkReply::OperationCanceledError);
  QVERIFY(!early->isRunning());
  early->abort();
  QCOMPARE(earlyFinished.count(), 1);
  delete early;
  QCOMPARE(LibraryArtworkReply::living(), 0);

  // Stopped while the server is still answering.
  QNetworkReply *reply = manager->get(QNetworkRequest(url));
  QSignalSpy finished(reply, &QNetworkReply::finished);
  QSignalSpy failed(reply, &QNetworkReply::errorOccurred);
  QTRY_COMPARE(app.held(), 1);
  const int closedBefore = app.closed();
  reply->abort();
  QCOMPARE(failed.count(), 1);
  QCOMPARE(finished.count(), 1);
  QCOMPARE(reply->error(), QNetworkReply::OperationCanceledError);
  QVERIFY(!reply->isRunning());
  QTRY_VERIFY(app.closed() > closedBefore);
  app.release();
  reply->deleteLater();
  QTRY_COMPARE(LibraryArtworkReply::living(), 0);
  QCOMPARE(finished.count(), 1);

  // Deleted outright while the server is still answering.
  QNetworkReply *dropped = manager->get(QNetworkRequest(url));
  QTRY_COMPARE(app.held(), 1);
  const int closedThen = app.closed();
  delete dropped;
  QCOMPARE(LibraryArtworkReply::living(), 0);
  QTRY_VERIFY(app.closed() > closedThen);
  app.release();
}

void LiveClientTests::libraryPictureRedirectedElsewhereAppearsWithoutTheSignIn() {
  PictureHttpServer app;
  PictureHttpServer elsewhere;
  QVERIFY(app.start());
  QVERIFY(elsewhere.start());
  const QByteArray png = smallPng();
  elsewhere.setHandler(
      [png](const PictureHttpRequest &) { return pictureAnswer(png); });
  const QByteArray target = elsewhere.baseUrl() + "/t/p/poster.png";
  app.setHandler([target](const PictureHttpRequest &) {
    return redirectAnswer(307, target);
  });
  ApiClient auth;
  auth.setBaseUrl(QString::fromUtf8(app.baseUrl()));
  auth.setAuthToken(QStringLiteral("first-token"));
  PictureScene scene(&auth);
  QVERIFY(scene.image);

  scene.show(app.baseUrl() + "/api/v1/artwork/42?w=10&h=10");
  QTRY_COMPARE_WITH_TIMEOUT(scene.status(), int(ImageReady), 10'000);
  QCOMPARE(scene.size(), QSize(3, 2));
  QCOMPARE(app.requests().size(), 1);
  QCOMPARE(app.requests().constFirst().path, QByteArray("/api/v1/artwork/42?w=10&h=10"));
  QCOMPARE(app.requests().constFirst().headers.value("authorization"),
           QByteArray("Bearer first-token"));
  QCOMPARE(elsewhere.requests().size(), 1);
  QCOMPARE(elsewhere.requests().constFirst().path, QByteArray("/t/p/poster.png"));
  QVERIFY(!elsewhere.requests().constFirst().headers.contains("authorization"));
}

void LiveClientTests::libraryPictureSignInIsJudgedAgainAtEveryHop() {
  PictureHttpServer app;
  QVERIFY(app.start());
  const QByteArray png = smallPng();
  const QByteArray here = app.baseUrl();
  app.setHandler([png, here](const PictureHttpRequest &request) {
    if (request.path == "/api/v1/artwork/1") {
      return redirectAnswer(307, "/api/v1/artwork/2");
    }
    if (request.path == "/api/v1/artwork/2") {
      return redirectAnswer(302, here + "/media/poster.png");
    }
    return pictureAnswer(png);
  });
  ApiClient auth;
  auth.setBaseUrl(QString::fromUtf8(here));
  auth.setAuthToken(QStringLiteral("first-token"));
  PictureScene scene(&auth);
  QVERIFY(scene.image);

  scene.show(here + "/api/v1/artwork/1");
  QTRY_COMPARE_WITH_TIMEOUT(scene.status(), int(ImageReady), 10'000);
  QCOMPARE(scene.size(), QSize(3, 2));
  QCOMPARE(app.requests().size(), 3);
  // The app's own picture route again: the sign-in goes with it.
  QCOMPARE(app.requests().at(0).headers.value("authorization"),
           QByteArray("Bearer first-token"));
  QCOMPARE(app.requests().at(1).path, QByteArray("/api/v1/artwork/2"));
  QCOMPARE(app.requests().at(1).headers.value("authorization"),
           QByteArray("Bearer first-token"));
  // The same server, but not the picture route: no sign-in.
  QCOMPARE(app.requests().at(2).path, QByteArray("/media/poster.png"));
  QVERIFY(!app.requests().at(2).headers.contains("authorization"));
}

void LiveClientTests::libraryPictureRedirectLoopStopsWithAnError() {
  PictureHttpServer app;
  QVERIFY(app.start());
  app.setHandler([](const PictureHttpRequest &) {
    return redirectAnswer(307, "/api/v1/artwork/loop");
  });
  ApiClient auth;
  auth.setBaseUrl(QString::fromUtf8(app.baseUrl()));
  auth.setAuthToken(QStringLiteral("first-token"));
  PictureScene scene(&auth);
  QVERIFY(scene.image);

  scene.show(app.baseUrl() + "/api/v1/artwork/loop");
  QTRY_COMPARE_WITH_TIMEOUT(scene.status(), int(ImageError), 10'000);
  // The first request and five redirects followed; the sixth redirect is not.
  QCOMPARE(app.requests().size(), 1 + LibraryArtworkReply::kMaximumRedirects);
  QTRY_COMPARE(LibraryArtworkReply::living(), 0);
  QCOMPARE(app.requests().size(), 1 + LibraryArtworkReply::kMaximumRedirects);
}

void LiveClientTests::libraryPictureNotFoundOrDroppedIsAnError() {
  PictureHttpServer app;
  QVERIFY(app.start());
  const QByteArray png = smallPng();
  app.setHandler([png](const PictureHttpRequest &request) {
    PictureHttpAnswer answer = pictureAnswer(png);
    if (request.path == "/api/v1/artwork/missing") {
      // A body that is a picture: the answer is still an error.
      answer.status = 404;
      answer.reason = "Not Found";
    } else if (request.path == "/api/v1/artwork/dropped") {
      answer.drop = true;
    }
    return answer;
  });
  ApiClient auth;
  auth.setBaseUrl(QString::fromUtf8(app.baseUrl()));
  auth.setAuthToken(QStringLiteral("first-token"));
  PictureScene scene(&auth);
  QVERIFY(scene.image);

  scene.show(app.baseUrl() + "/api/v1/artwork/missing");
  QTRY_COMPARE_WITH_TIMEOUT(scene.status(), int(ImageError), 10'000);
  scene.show(app.baseUrl() + "/api/v1/artwork/dropped");
  QTRY_COMPARE_WITH_TIMEOUT(scene.status(), int(ImageError), 10'000);
  // Qt's network layer asks once more on its own when a connection is dropped.
  QVERIFY(app.requests().size() >= 2);
  QCOMPARE(app.requests().at(0).path, QByteArray("/api/v1/artwork/missing"));
  for (qsizetype i = 1; i < app.requests().size(); ++i) {
    QCOMPARE(app.requests().at(i).path, QByteArray("/api/v1/artwork/dropped"));
  }

  // The same server's good picture still appears afterwards.
  scene.show(app.baseUrl() + "/api/v1/artwork/42");
  QTRY_COMPARE_WITH_TIMEOUT(scene.status(), int(ImageReady), 10'000);

  // A 404 at the end of a redirect is an error too.
  PictureHttpServer elsewhere;
  QVERIFY(elsewhere.start());
  elsewhere.setHandler([](const PictureHttpRequest &) {
    PictureHttpAnswer answer;
    answer.status = 404;
    answer.reason = "Not Found";
    return answer;
  });
  const QByteArray target = elsewhere.baseUrl() + "/gone.png";
  app.setHandler([target](const PictureHttpRequest &) {
    return redirectAnswer(307, target);
  });
  scene.show(app.baseUrl() + "/api/v1/artwork/43");
  QTRY_COMPARE_WITH_TIMEOUT(scene.status(), int(ImageError), 10'000);
  QCOMPARE(elsewhere.requests().size(), 1);
}

void LiveClientTests::libraryPictureStoppedWhileUnderWayIsClean() {
  PictureHttpServer app;
  QVERIFY(app.start());
  const QByteArray png = smallPng();
  app.setHandler([png](const PictureHttpRequest &request) {
    PictureHttpAnswer answer = pictureAnswer(png);
    answer.hold = request.path == "/api/v1/artwork/slow";
    return answer;
  });
  ApiClient auth;
  auth.setBaseUrl(QString::fromUtf8(app.baseUrl()));
  auth.setAuthToken(QStringLiteral("first-token"));
  PictureScene scene(&auth);
  QVERIFY(scene.image);
  QTRY_COMPARE(LibraryArtworkReply::living(), 0);

  scene.show(app.baseUrl() + "/api/v1/artwork/slow");
  QTRY_COMPARE_WITH_TIMEOUT(app.held(), 1, 10'000);
  QCOMPARE(scene.status(), int(ImageLoading));
  QCOMPARE(LibraryArtworkReply::living(), 1);
  const int closedBefore = app.closed();

  // The page lets go of the picture while it is still on its way.
  scene.image->setProperty("source", QUrl());
  QCOMPARE(scene.status(), int(ImageNull));
  // The connection is closed by the app and the reply is gone.
  QTRY_VERIFY_WITH_TIMEOUT(app.closed() > closedBefore, 10'000);
  QTRY_COMPARE_WITH_TIMEOUT(LibraryArtworkReply::living(), 0, 10'000);
  app.release();
  QCOMPARE(scene.status(), int(ImageNull));

  // The next picture appears as usual.
  scene.show(app.baseUrl() + "/api/v1/artwork/42");
  QTRY_COMPARE_WITH_TIMEOUT(scene.status(), int(ImageReady), 10'000);
  QCOMPARE(scene.size(), QSize(3, 2));
}

void LiveClientTests::libraryPictureUsesTheRenewedSignIn() {
  PictureHttpServer app;
  QVERIFY(app.start());
  const QByteArray png = smallPng();
  app.setHandler([png](const PictureHttpRequest &) { return pictureAnswer(png); });
  ApiClient auth;
  auth.setBaseUrl(QString::fromUtf8(app.baseUrl()));
  auth.setAuthToken(QStringLiteral("first-token"));
  PictureScene scene(&auth);
  QVERIFY(scene.image);

  scene.show(app.baseUrl() + "/api/v1/artwork/1");
  QTRY_COMPARE_WITH_TIMEOUT(scene.status(), int(ImageReady), 10'000);
  QCOMPARE(app.requests().constLast().headers.value("authorization"),
           QByteArray("Bearer first-token"));

  auth.setAuthToken(QStringLiteral("renewed-token"));
  scene.show(app.baseUrl() + "/api/v1/artwork/2");
  QTRY_COMPARE_WITH_TIMEOUT(scene.status(), int(ImageReady), 10'000);
  QCOMPARE(app.requests().size(), 2);
  QCOMPARE(app.requests().constLast().headers.value("authorization"),
           QByteArray("Bearer renewed-token"));

  // Signed out: the next picture is asked for without a sign-in.
  auth.setAuthToken(QString());
  scene.show(app.baseUrl() + "/api/v1/artwork/3");
  QTRY_COMPARE_WITH_TIMEOUT(scene.status(), int(ImageReady), 10'000);
  QCOMPARE(app.requests().size(), 3);
  QVERIFY(!app.requests().constLast().headers.contains("authorization"));
}

// A finished picture closed before it is read: nothing is left to read, and closing ends
// nothing again.
void LiveClientTests::libraryPictureClosedOnceFinishedLeavesNothingToRead() {
  PictureHttpServer app;
  QVERIFY(app.start());
  const QByteArray png = smallPng();
  app.setHandler([png](const PictureHttpRequest &) { return pictureAnswer(png); });
  ApiClient auth;
  auth.setBaseUrl(QString::fromUtf8(app.baseUrl()));
  auth.setAuthToken(QStringLiteral("first-token"));
  LiveQmlNetworkAccessManagerFactory factory(&auth);
  QObject owner;
  QNetworkAccessManager *manager = factory.create(&owner);
  QNetworkReply *reply = manager->get(
      QNetworkRequest(QUrl(QString::fromUtf8(app.baseUrl() + "/api/v1/artwork/42"))));
  QVERIFY(dynamic_cast<LibraryArtworkReply *>(reply) != nullptr);
  QSignalSpy finished(reply, &QNetworkReply::finished);
  QSignalSpy failed(reply, &QNetworkReply::errorOccurred);
  QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 10'000);
  QCOMPARE(reply->error(), QNetworkReply::NoError);
  QCOMPARE(reply->bytesAvailable(), qint64(png.size()));

  reply->close();
  QVERIFY(!reply->isOpen());
  QCOMPARE(reply->bytesAvailable(), qint64(0));
  QVERIFY(reply->isFinished());
  QCOMPARE(reply->error(), QNetworkReply::NoError);
  QCOMPARE(finished.count(), 1);
  QCOMPARE(failed.count(), 0);
  delete reply;
  QCOMPARE(LibraryArtworkReply::living(), 0);
}

// The request a picture's reply made is destroyed under it, by someone else: the picture's
// reply ends with an error, once, instead of waiting for ever.
void LiveClientTests::libraryPictureEndsWithAnErrorWhenItsRequestIsDestroyed() {
  PictureHttpServer app;
  QVERIFY(app.start());
  app.setHandler([](const PictureHttpRequest &) {
    PictureHttpAnswer answer;
    answer.hold = true;
    return answer;
  });
  ApiClient auth;
  auth.setBaseUrl(QString::fromUtf8(app.baseUrl()));
  auth.setAuthToken(QStringLiteral("first-token"));
  LiveQmlNetworkAccessManagerFactory factory(&auth);
  QObject owner;
  QNetworkAccessManager *manager = factory.create(&owner);
  QNetworkReply *reply = manager->get(
      QNetworkRequest(QUrl(QString::fromUtf8(app.baseUrl() + "/api/v1/artwork/42"))));
  QVERIFY(dynamic_cast<LibraryArtworkReply *>(reply) != nullptr);
  QSignalSpy finished(reply, &QNetworkReply::finished);
  QSignalSpy failed(reply, &QNetworkReply::errorOccurred);
  QTRY_COMPARE_WITH_TIMEOUT(app.held(), 1, 10'000);
  QNetworkReply *inner = nullptr;
  for (QNetworkReply *one : manager->findChildren<QNetworkReply *>()) {
    if (one != reply) {
      QVERIFY2(inner == nullptr, "one request under way");
      inner = one;
    }
  }
  QVERIFY(inner != nullptr);

  delete inner;
  QCOMPARE(failed.count(), 1);
  QCOMPARE(finished.count(), 1);
  QVERIFY(reply->error() != QNetworkReply::NoError);
  QVERIFY(reply->isFinished());
  QVERIFY(!reply->isRunning());
  QCOMPARE(reply->bytesAvailable(), qint64(0));
  // Nothing more comes later.
  app.release();
  reply->deleteLater();
  QTRY_COMPARE_WITH_TIMEOUT(LibraryArtworkReply::living(), 0, 10'000);
  QCOMPARE(finished.count(), 1);
  QCOMPARE(failed.count(), 1);
}

void LiveClientTests::timezoneDstTransitionUsesSystemRules() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(
      jsonResponse(pageEnvelope(QStringLiteral("Before DST"), QJsonValue::Null,
                                QStringLiteral("2026-03-08T07:30:00Z"))));
  LiveApiClient live(&auth, &network);
  LiveCatalogModel model(&live);
  model.setTimeZoneId(QStringLiteral("America/Chicago"));
  model.selectCatalog(kProviderId, QStringLiteral("live_events"));
  scheduler.runDue();
  QDateTime local =
      model.data(model.index(0), LiveCatalogModel::StartsAtLocalRole)
          .toDateTime();
  QCOMPARE(local.time(), QTime(1, 30));
  QCOMPARE(local.offsetFromUtc(), -6 * 60 * 60);

  network.enqueue(
      jsonResponse(pageEnvelope(QStringLiteral("After DST"), QJsonValue::Null,
                                QStringLiteral("2026-03-08T08:30:00Z"))));
  model.refreshPage();
  scheduler.runDue();
  local = model.data(model.index(0), LiveCatalogModel::StartsAtLocalRole)
              .toDateTime();
  QCOMPARE(local.time(), QTime(3, 30));
  QCOMPARE(local.offsetFromUtc(), -5 * 60 * 60);
}

void LiveClientTests::c31AdminTransportCoversEveryMutationAndCasBody() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);

  const QJsonObject provider{
      {QStringLiteral("providerId"), kProviderId},
      {QStringLiteral("enabled"), true},
      {QStringLiteral("readiness"), QStringLiteral("ready")},
      {QStringLiteral("disabledReason"), QJsonValue::Null},
      {QStringLiteral("providerRevision"), 4},
      {QStringLiteral("grantRevision"), 7},
      {QStringLiteral("activeSessions"), 1},
      {QStringLiteral("effectiveProtocols"), QJsonArray{QStringLiteral("hls")}},
  };
  const QJsonObject session{
      {QStringLiteral("sessionId"), kSessionId},
      {QStringLiteral("profileId"), kProfileId},
      {QStringLiteral("providerId"), kProviderId},
      {QStringLiteral("deliveryMode"), QStringLiteral("server_relay")},
      {QStringLiteral("protocol"), QStringLiteral("hls")},
      {QStringLiteral("state"), QStringLiteral("playing")},
      {QStringLiteral("revision"), 9},
      {QStringLiteral("sourceIndex"), 0},
      {QStringLiteral("failoverCount"), 1},
      {QStringLiteral("refreshCount"), 2},
      {QStringLiteral("createdAt"), QStringLiteral("2026-07-13T19:00:00Z")},
      {QStringLiteral("lastHeartbeatAt"),
       QStringLiteral("2026-07-13T20:00:00Z")},
      {QStringLiteral("expiresAt"), QStringLiteral("2026-07-13T21:00:00Z")},
      {QStringLiteral("endedAt"), QJsonValue::Null},
      {QStringLiteral("errorCode"), QJsonValue::Null},
  };
  const QJsonObject keyState{
      {QStringLiteral("envelopePrimaryKeyId"), QStringLiteral("live-env-1")},
      {QStringLiteral("tokenHashPrimaryKeyId"), QStringLiteral("live-token-1")},
      {QStringLiteral("auditPrimaryKeyId"), QStringLiteral("live-audit-1")},
      {QStringLiteral("revision"), 11},
  };
  const QJsonObject disabled{
      {QStringLiteral("operationId"),
       QStringLiteral("96eb0c82-81f7-428e-8e20-a898d57358d7")},
      {QStringLiteral("status"), QStringLiteral("accepted")},
      {QStringLiteral("revision"), 5},
      {QStringLiteral("providerId"), kProviderId},
      {QStringLiteral("audit"), audit(QStringLiteral("provider_disable"),
                                      QStringLiteral("provider"), kProviderId)},
  };
  const auto grant = [](bool browse, bool play, int revision) {
    return QJsonObject{
        {QStringLiteral("providerId"), kProviderId},
        {QStringLiteral("profileId"), kProfileId},
        {QStringLiteral("canBrowse"), browse},
        {QStringLiteral("canPlay"), play},
        {QStringLiteral("revision"), revision},
        {QStringLiteral("audit"),
         audit(QStringLiteral("provider_grant_set"),
               QStringLiteral("provider_grant"), kProfileId)},
    };
  };
  const QJsonObject terminated{
      {QStringLiteral("status"), QStringLiteral("completed")},
      {QStringLiteral("revision"), 10},
      {QStringLiteral("sessionId"), kSessionId},
      {QStringLiteral("state"), QStringLiteral("ended")},
      {QStringLiteral("audit"), audit(QStringLiteral("session_terminate"),
                                      QStringLiteral("session"), kSessionId)},
  };
  const QJsonObject rotated{
      {QStringLiteral("status"), QStringLiteral("completed")},
      {QStringLiteral("revision"), 12},
      {QStringLiteral("keyDomain"), QStringLiteral("token_hash")},
      {QStringLiteral("primaryKeyId"), QStringLiteral("live-token-2")},
      {QStringLiteral("previousPrimaryKeyId"), QStringLiteral("live-token-1")},
      {QStringLiteral("reencryptedSessions"), 0},
      {QStringLiteral("reencryptedReplays"), 0},
      {QStringLiteral("terminatedSessions"), 1},
      {QStringLiteral("invalidatedCacheEntries"), 0},
      {QStringLiteral("audit"),
       audit(QStringLiteral("token_hash_key_rotate"),
             QStringLiteral("live_key"), QStringLiteral("token_hash"))},
  };

  for (const QByteArray &response :
       {adminEnvelope(QJsonArray{provider}), adminEnvelope(QJsonArray{session}),
        adminEnvelope(keyState), adminEnvelope(QJsonArray{destinationRule()}),
        adminEnvelope(destinationMutation(false, 1)),
        adminEnvelope(destinationMutation(false, 2)),
        adminEnvelope(destinationMutation(true, 3)), adminEnvelope(disabled),
        adminEnvelope(grant(true, true, 8)),
        adminEnvelope(grant(false, false, 9)), adminEnvelope(terminated),
        adminEnvelope(rotated)}) {
    network.enqueue(jsonResponse(response));
  }

  LiveApiClient live(&auth, &network);
  QSignalSpy received(&live, &LiveApiClient::adminResponseReceived);
  live.listAdminProviders(31);
  scheduler.runDue();
  live.listAdminSessions(31);
  scheduler.runDue();
  live.getAdminKeyState(31);
  scheduler.runDue();
  live.listAdminDestinationRules(kProviderId, 31);
  scheduler.runDue();
  live.createAdminDestinationRule(kProviderId, 4, destinationDraft(), 31);
  scheduler.runDue();
  live.updateAdminDestinationRule(kProviderId, kRuleId, 1, destinationDraft(),
                                  31);
  scheduler.runDue();
  live.deleteAdminDestinationRule(kProviderId, kRuleId, 2, 31);
  scheduler.runDue();
  live.disableAdminProvider(kProviderId, 4, 31);
  scheduler.runDue();
  live.setAdminProviderGrant(kProviderId, kProfileId, true, true, 7, 31);
  scheduler.runDue();
  live.revokeAdminProviderGrant(kProviderId, kProfileId, 8, 31);
  scheduler.runDue();
  live.terminateAdminSession(kSessionId, 9, 31);
  scheduler.runDue();
  live.rotateAdminKey(QStringLiteral("token_hash"),
                      QStringLiteral("live-token-2"), 11, 31);
  scheduler.runDue();

  QCOMPARE(received.count(), 12);
  QCOMPARE(network.capturedRequests().size(), 12);
  QCOMPARE(network.capturedRequests().at(0).url.path(),
           QStringLiteral("/api/v1/live/admin/providers"));
  QCOMPARE(network.capturedRequests().at(4).operation,
           QNetworkAccessManager::PostOperation);
  QCOMPARE(network.capturedRequests().at(5).operation,
           QNetworkAccessManager::PutOperation);
  QCOMPARE(network.capturedRequests().at(6).operation,
           QNetworkAccessManager::CustomOperation);
  QCOMPARE(network.capturedRequests().at(11).url.path(),
           QStringLiteral("/api/v1/live/admin/keys/token-hash/rotate"));
  for (const CapturedNetworkRequest &request : network.capturedRequests()) {
    QCOMPARE(capturedHeader(request, QByteArrayLiteral("Authorization")),
             QByteArrayLiteral("Bearer test-access-token"));
    QVERIFY(!request.url.query().contains(QStringLiteral("token"),
                                          Qt::CaseInsensitive));
  }
  const QJsonObject createBody =
      QJsonDocument::fromJson(network.capturedRequests().at(4).body).object();
  QCOMPARE(createBody.value(QStringLiteral("expectedProviderRevision")).toInt(),
           4);
  const QJsonObject deleteBody =
      QJsonDocument::fromJson(network.capturedRequests().at(6).body).object();
  QCOMPARE(deleteBody.value(QStringLiteral("expectedRevision")).toInt(), 2);
  const QJsonObject rotateBody =
      QJsonDocument::fromJson(network.capturedRequests().at(11).body).object();
  QCOMPARE(rotateBody.value(QStringLiteral("keyId")).toString(),
           QStringLiteral("live-token-2"));
  QCOMPARE(rotateBody.value(QStringLiteral("expectedRevision")).toInt(), 11);
}

void LiveClientTests::c31AdminResponsesRejectSecretsAndMismatchedIdentity() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  QJsonObject provider{
      {QStringLiteral("providerId"), kProviderId},
      {QStringLiteral("enabled"), true},
      {QStringLiteral("readiness"), QStringLiteral("ready")},
      {QStringLiteral("disabledReason"), QJsonValue::Null},
      {QStringLiteral("providerRevision"), 1},
      {QStringLiteral("grantRevision"), 1},
      {QStringLiteral("activeSessions"), 0},
      {QStringLiteral("effectiveProtocols"), QJsonArray{}},
      {QStringLiteral("sessionToken"), QStringLiteral("must-not-escape")},
  };
  QJsonObject mismatch = destinationMutation(false, 2);
  mismatch.insert(QStringLiteral("providerId"),
                  QStringLiteral("df8f3fa8-44c4-4202-86c0-9ea20be6debf"));
  network.enqueue(jsonResponse(adminEnvelope(QJsonArray{provider})));
  network.enqueue(jsonResponse(adminEnvelope(mismatch)));
  LiveApiClient live(&auth, &network);
  QSignalSpy received(&live, &LiveApiClient::adminResponseReceived);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);

  live.listAdminProviders(32);
  scheduler.runDue();
  live.updateAdminDestinationRule(kProviderId, kRuleId, 1, destinationDraft(),
                                  32);
  scheduler.runDue();

  QCOMPARE(received.count(), 0);
  QCOMPARE(failed.count(), 2);
  QCOMPARE(failed.at(0).at(3).toMap().value(QStringLiteral("code")).toString(),
           QStringLiteral("LIVE_CLIENT_CONTRACT_INVALID"));
  QCOMPARE(failed.at(1).at(3).toMap().value(QStringLiteral("code")).toString(),
           QStringLiteral("LIVE_CLIENT_CONTRACT_INVALID"));
}

void LiveClientTests::c31AdminInvalidInputNeverLeavesTheClient() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  LiveApiClient live(&auth, &network);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  QVariantMap unsafeDraft = destinationDraft();
  unsafeDraft.insert(QStringLiteral("scheme"), QStringLiteral("http"));
  unsafeDraft.insert(QStringLiteral("allowCredentials"), true);

  live.listAdminDestinationRules(QStringLiteral("not-a-uuid"), 33);
  live.createAdminDestinationRule(kProviderId, 1, unsafeDraft, 33);
  live.rotateAdminKey(QStringLiteral("unknown"), QStringLiteral("key-2"), 1,
                      33);

  QTRY_COMPARE(failed.count(), 3);
  QCOMPARE(network.capturedRequests().size(), 0);
  for (const QList<QVariant> &arguments : failed) {
    QCOMPARE(arguments.at(3).toMap().value(QStringLiteral("code")).toString(),
             QStringLiteral("LIVE_CLIENT_INVALID_REQUEST"));
  }
}

namespace {

QSet<QString> keysOf(const QVariantMap &map) {
  const QStringList keys = map.keys();
  return QSet<QString>(keys.cbegin(), keys.cend());
}

QSet<QString> nameSet(std::initializer_list<const char *> names) {
  QSet<QString> result;
  for (const char *name : names) {
    result.insert(QString::fromLatin1(name));
  }
  return result;
}

// One request as the server sees it: how it was sent, where, with which headers and how long
// it may take.
bool sameRequest(const CapturedNetworkRequest &left,
                 const CapturedNetworkRequest &right) {
  return left.operation == right.operation &&
         left.url.toString(QUrl::FullyEncoded) ==
             right.url.toString(QUrl::FullyEncoded) &&
         left.headers == right.headers && left.body == right.body &&
         left.transferTimeoutMs == right.transferTimeoutMs;
}

QByteArray liveRefusal(const QString &code, const QString &message,
                       bool retryable) {
  return QJsonDocument(
             QJsonObject{
                 {QStringLiteral("data"), QJsonValue::Null},
                 {QStringLiteral("meta"), meta(QStringLiteral("none"))},
                 {QStringLiteral("errors"),
                  QJsonArray{QJsonObject{
                      {QStringLiteral("code"), code},
                      {QStringLiteral("message"), message},
                      {QStringLiteral("retryable"), retryable},
                  }}},
             })
      .toJson(QJsonDocument::Compact);
}

} // namespace

void LiveClientTests::browseCallsSendExactlyTheModelsRequests() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  LiveApiClient live(&auth, &network);
  const quint64 start = quint64{1} << 40;
  const QVariantMap filters{
      {QStringLiteral("sport"), QStringLiteral("a+b")},
      {QStringLiteral("live_now"), true},
      {QStringLiteral("tags"),
       QVariantList{QStringLiteral("x"), QStringLiteral("y")}},
  };

  for (int kind = 0; kind < 4; ++kind) {
    quint64 classic = 0;
    quint64 browse = 0;
    switch (kind) {
    case 0:
      classic = live.listProviders(3);
      browse = live.browseProviders(start);
      break;
    case 1:
      classic = live.listCatalogs(3);
      browse = live.browseCatalogs(start);
      break;
    case 2:
      classic = live.listCatalogItems(kProviderId, QStringLiteral("live_events"),
                                      filters, QStringLiteral("c"), 40, 3);
      browse = live.browseCatalogItems(kProviderId,
                                       QStringLiteral("live_events"), filters,
                                       QStringLiteral("c"), 40, start);
      break;
    case 3:
      classic = live.getItem(kProviderId,
                             QStringLiteral("lvk1.item.fixture-key-value"), 3);
      browse = live.browseItem(kProviderId,
                               QStringLiteral("lvk1.item.fixture-key-value"),
                               start);
      break;
    }
    QVERIFY(classic > 0);
    QVERIFY2(browse > classic, qPrintable(QString::number(kind)));
    QCOMPARE(network.capturedRequests().size(), 2 * (kind + 1));
    const CapturedNetworkRequest &expected =
        network.capturedRequests().at(2 * kind);
    const CapturedNetworkRequest &sent =
        network.capturedRequests().at(2 * kind + 1);
    QVERIFY2(sameRequest(expected, sent),
             qPrintable(sent.url.toString(QUrl::FullyEncoded)));
    QCOMPARE(capturedHeader(sent, QByteArrayLiteral("Authorization")),
             QByteArrayLiteral("Bearer test-access-token"));
    QCOMPARE(capturedHeader(sent, QByteArrayLiteral("Accept")),
             QByteArrayLiteral("application/json"));
    QCOMPARE(sent.transferTimeoutMs, kind == 0 ? 15'000 : 135'000);
    live.cancel(classic);
    live.cancel(browse);
  }

  const QString query =
      network.capturedRequests().at(5).url.query(QUrl::FullyEncoded);
  QCOMPARE(query, QStringLiteral("limit=40&cursor=c&filters[live_now]=true&"
                                 "filters[sport]=a%2Bb&filters[tags]=x&"
                                 "filters[tags]=y"));
}

void LiveClientTests::browseAnswersCarryTheModelsNames() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);

  QJsonObject providers = QJsonDocument::fromJson(providersEnvelope()).object();
  providers.insert(QStringLiteral("meta"), meta(QStringLiteral("stale")));
  QJsonObject catalogs = QJsonDocument::fromJson(catalogsEnvelope()).object();
  catalogs.insert(QStringLiteral("meta"),
                  meta(QStringLiteral("fresh"), true));
  catalogs.insert(
      QStringLiteral("errors"),
      QJsonArray{QJsonObject{
          {QStringLiteral("code"), QStringLiteral("LIVE_PROVIDER_TIMEOUT")},
          {QStringLiteral("message"),
           QStringLiteral("The Live provider did not respond in time.")},
          {QStringLiteral("retryable"), true},
          {QStringLiteral("providerId"), kReplacementProviderId},
      }});
  QJsonObject page =
      QJsonDocument::fromJson(pageEnvelope(QStringLiteral("First"))).object();
  QJsonObject pageData = page.value(QStringLiteral("data")).toObject();
  QJsonArray pageItems = pageData.value(QStringLiteral("items")).toArray();
  QJsonObject open = item(QStringLiteral("Open ended"),
                          QStringLiteral("2026-07-10T21:00:00Z"),
                          QStringLiteral("lvk1.item.second-fixture-value"));
  open.remove(QStringLiteral("endsAt"));
  pageItems.append(open);
  pageData.insert(QStringLiteral("items"), pageItems);
  page.insert(QStringLiteral("data"), pageData);

  network.enqueue(jsonResponse(QJsonDocument(providers).toJson()));
  network.enqueue(jsonResponse(QJsonDocument(catalogs).toJson()));
  network.enqueue(jsonResponse(QJsonDocument(page).toJson()));
  network.enqueue(jsonResponse(itemEnvelope()));
  LiveApiClient live(&auth, &network);
  QSignalSpy answered(&live, &LiveApiClient::browseAnswered);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  const quint64 start = quint64{1} << 40;

  const quint64 providersId = live.browseProviders(start);
  const quint64 catalogsId = live.browseCatalogs(start + 1);
  const quint64 pageId = live.browseCatalogItems(
      kProviderId, QStringLiteral("live_events"), {}, {}, 40, start + 2);
  const quint64 itemId = live.browseItem(
      kProviderId, QStringLiteral("lvk1.item.fixture-key-value"), start + 3);
  scheduler.runDue();
  QCOMPARE(failed.count(), 0);
  QCOMPARE(answered.count(), 4);

  const QList<QVariant> first = answered.at(0);
  QCOMPARE(first.at(0).toULongLong(), providersId);
  QCOMPARE(first.at(1).toULongLong(), start);
  QCOMPARE(first.at(2).toString(), QStringLiteral("providers"));
  const QVariantMap providersData = first.at(3).toMap();
  QCOMPARE(keysOf(providersData),
           nameSet({"providers", "stale", "partial", "errors"}));
  QCOMPARE(providersData.value(QStringLiteral("stale")).toBool(), true);
  QCOMPARE(providersData.value(QStringLiteral("partial")).toBool(), false);
  QCOMPARE(providersData.value(QStringLiteral("errors")).toList().size(), 0);
  const QVariantList providerList =
      providersData.value(QStringLiteral("providers")).toList();
  QCOMPARE(providerList.size(), 1);
  const QVariantMap provider = providerList.first().toMap();
  QCOMPARE(keysOf(provider),
           nameSet({"providerId", "instanceId", "extensionId", "name",
                    "readiness", "disabledReason", "accountState",
                    "contractVersion", "itemTypes", "protocols"}));
  QCOMPARE(provider.value(QStringLiteral("instanceId")).toString(),
           kInstanceId);
  QCOMPARE(provider.value(QStringLiteral("disabledReason")).toString(),
           QString());

  const QList<QVariant> second = answered.at(1);
  QCOMPARE(second.at(0).toULongLong(), catalogsId);
  QCOMPARE(second.at(1).toULongLong(), start + 1);
  QCOMPARE(second.at(2).toString(), QStringLiteral("catalogs"));
  const QVariantMap catalogsData = second.at(3).toMap();
  QCOMPARE(keysOf(catalogsData),
           nameSet({"catalogs", "stale", "partial", "errors"}));
  QCOMPARE(catalogsData.value(QStringLiteral("stale")).toBool(), false);
  QCOMPARE(catalogsData.value(QStringLiteral("partial")).toBool(), true);
  const QVariantList catalogErrors =
      catalogsData.value(QStringLiteral("errors")).toList();
  QCOMPARE(catalogErrors.size(), 1);
  QCOMPARE(keysOf(catalogErrors.first().toMap()),
           nameSet({"code", "message", "retryable", "providerId"}));
  QCOMPARE(catalogErrors.first().toMap().value(QStringLiteral("providerId"))
               .toString(),
           kReplacementProviderId);
  const QVariantMap catalog =
      catalogsData.value(QStringLiteral("catalogs")).toList().first().toMap();
  QCOMPARE(keysOf(catalog),
           nameSet({"providerId", "catalogId", "name", "description",
                    "itemTypes", "presentation", "order", "filters"}));
  const QVariantMap filter =
      catalog.value(QStringLiteral("filters")).toList().first().toMap();
  QCOMPARE(keysOf(filter),
           nameSet({"id", "label", "type", "required", "default", "options"}));
  QCOMPARE(keysOf(filter.value(QStringLiteral("options")).toList().first()
                      .toMap()),
           nameSet({"value", "label"}));

  const QList<QVariant> third = answered.at(2);
  QCOMPARE(third.at(0).toULongLong(), pageId);
  QCOMPARE(third.at(1).toULongLong(), start + 2);
  QCOMPARE(third.at(2).toString(), QStringLiteral("page"));
  const QVariantMap pageAnswer = third.at(3).toMap();
  QCOMPARE(keysOf(pageAnswer),
           nameSet({"providerId", "catalogId", "items", "cursor", "hasMore",
                    "stale", "partial", "errors"}));
  QCOMPARE(pageAnswer.value(QStringLiteral("providerId")).toString(),
           kProviderId);
  QCOMPARE(pageAnswer.value(QStringLiteral("catalogId")).toString(),
           QStringLiteral("live_events"));
  QCOMPARE(pageAnswer.value(QStringLiteral("cursor")).toString(), QString());
  QCOMPARE(pageAnswer.value(QStringLiteral("hasMore")).toBool(), false);
  const QVariantList items = pageAnswer.value(QStringLiteral("items")).toList();
  QCOMPARE(items.size(), 2);
  const QSet<QString> itemNames =
      nameSet({"providerId", "itemKey", "itemType", "title", "subtitle",
               "description", "status", "startsAt", "endsAt", "poster",
               "background", "logo", "categories", "badges", "facts",
               "startsAtUtc", "endsAtUtc", "startsAtLocal", "endsAtLocal"});
  const QVariantMap firstItem = items.at(0).toMap();
  QCOMPARE(keysOf(firstItem), itemNames);
  const QDateTime startsAt =
      firstItem.value(QStringLiteral("startsAt")).toDateTime();
  QCOMPARE(startsAt, QDateTime(QDate(2026, 7, 10), QTime(20, 0), QTimeZone::UTC));
  QCOMPARE(firstItem.value(QStringLiteral("startsAtUtc")).toDateTime(),
           startsAt);
  const QDateTime local =
      firstItem.value(QStringLiteral("startsAtLocal")).toDateTime();
  QCOMPARE(local, startsAt);
  QCOMPARE(local.timeZone(), QTimeZone::systemTimeZone());
  QCOMPARE(firstItem.value(QStringLiteral("endsAtLocal")).toDateTime(),
           QDateTime(QDate(2026, 7, 10), QTime(22, 0), QTimeZone::UTC));
  const QVariantMap secondItem = items.at(1).toMap();
  QCOMPARE(keysOf(secondItem), itemNames);
  QVERIFY(!secondItem.value(QStringLiteral("endsAt")).isValid());
  QVERIFY(!secondItem.value(QStringLiteral("endsAtUtc")).isValid());
  QVERIFY(!secondItem.value(QStringLiteral("endsAtLocal")).isValid());
  QVERIFY(!secondItem.value(QStringLiteral("background")).isValid());

  const QList<QVariant> fourth = answered.at(3);
  QCOMPARE(fourth.at(0).toULongLong(), itemId);
  QCOMPARE(fourth.at(1).toULongLong(), start + 3);
  QCOMPARE(fourth.at(2).toString(), QStringLiteral("item"));
  const QVariantMap itemAnswer = fourth.at(3).toMap();
  QCOMPARE(keysOf(itemAnswer), nameSet({"item", "streams", "stale", "errors"}));
  QCOMPARE(keysOf(itemAnswer.value(QStringLiteral("item")).toMap()), itemNames);
  const QVariantList streams =
      itemAnswer.value(QStringLiteral("streams")).toList();
  QCOMPARE(streams.size(), 1);
  QCOMPARE(keysOf(streams.first().toMap()),
           nameSet({"streamOptionKey", "label", "quality", "language",
                    "protocolHint", "priority"}));

  // A page with a place for more says where it is.
  network.enqueue(jsonResponse(pageEnvelope(
      QStringLiteral("More"), QStringLiteral("lvk1.cursor.next-value"))));
  live.browseCatalogItems(kProviderId, QStringLiteral("live_events"), {}, {},
                          40, start + 4);
  scheduler.runDue();
  QCOMPARE(answered.count(), 5);
  const QVariantMap more = answered.at(4).at(3).toMap();
  QCOMPARE(more.value(QStringLiteral("cursor")).toString(),
           QStringLiteral("lvk1.cursor.next-value"));
  QCOMPARE(more.value(QStringLiteral("hasMore")).toBool(), true);
}

void LiveClientTests::browseAnswersNeverReachTheClassicModel() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(pageEnvelope(QStringLiteral("Classic"))));
  LiveApiClient live(&auth, &network);
  LiveCatalogModel model(&live);
  model.selectCatalog(kProviderId, QStringLiteral("live_events"));
  scheduler.runDue();
  QCOMPARE(model.rowCount(), 1);

  QSignalSpy providers(&live, &LiveApiClient::providersReceived);
  QSignalSpy catalogs(&live, &LiveApiClient::catalogsReceived);
  QSignalSpy pages(&live, &LiveApiClient::catalogPageReceived);
  QSignalSpy items(&live, &LiveApiClient::itemReceived);
  QSignalSpy answered(&live, &LiveApiClient::browseAnswered);
  QSignalSpy loading(&model, &LiveCatalogModel::loadingChanged);
  const QVariantMap lastError = model.lastError();
  const QVariantList errors = model.errors();
  const auto unchanged = [&]() {
    return model.rowCount() == 1 &&
           model.data(model.index(0), LiveCatalogModel::TitleRole).toString() ==
               QStringLiteral("Classic") &&
           model.lastError() == lastError && model.errors() == errors &&
           !model.pageLoading() && !model.loadingMore() &&
           !model.itemLoading() && loading.count() == 0;
  };
  const quint64 start = live.browseGenerationStart();

  network.enqueue(jsonResponse(pageEnvelope(QStringLiteral("Browsed"))));
  network.enqueue(jsonResponse(providersEnvelope()));
  network.enqueue(jsonResponse(catalogsEnvelope()));
  network.enqueue(jsonResponse(itemEnvelope()));
  live.browseCatalogItems(kProviderId, QStringLiteral("live_events"), {}, {},
                          40, start);
  live.browseProviders(start);
  live.browseCatalogs(start);
  live.browseItem(kProviderId, QStringLiteral("lvk1.item.fixture-key-value"),
                  start);
  scheduler.runDue();
  QCOMPARE(answered.count(), 4);
  QVERIFY(unchanged());

  network.enqueue(jsonResponse(errorEnvelope(), 504));
  live.browseCatalogItems(kProviderId, QStringLiteral("live_events"), {}, {},
                          40, start);
  scheduler.runDue();
  QVERIFY(unchanged());

  network.enqueue(jsonResponse(pageEnvelope(QStringLiteral("Late")), 200, 50));
  const quint64 cancelled = live.browseCatalogItems(
      kProviderId, QStringLiteral("live_events"), {}, {}, 40, start);
  live.cancel(cancelled);
  scheduler.advance(50);
  QVERIFY(unchanged());
  QCOMPARE(answered.count(), 4);

  QCOMPARE(providers.count(), 0);
  QCOMPARE(catalogs.count(), 0);
  QCOMPARE(pages.count(), 0);
  QCOMPARE(items.count(), 0);

  network.enqueue(jsonResponse(providersEnvelope()));
  network.enqueue(jsonResponse(catalogsEnvelope()));
  network.enqueue(jsonResponse(pageEnvelope(QStringLiteral("Classic"))));
  model.refreshIndex();
  scheduler.runDue();
  scheduler.runDue();
  QVERIFY(providers.count() == 1 && catalogs.count() == 1);
  QCOMPARE(answered.count(), 4);
}

void LiveClientTests::browseBadInputFailsOneTurnLater() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  LiveApiClient live(&auth, &network);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  QSignalSpy answered(&live, &LiveApiClient::browseAnswered);
  const quint64 start = quint64{1} << 40;
  QVariantMap many;
  for (int index = 0; index < 13; ++index) {
    many.insert(QStringLiteral("f%1").arg(index), QStringLiteral("x"));
  }

  QList<quint64> ids;
  ids << live.browseCatalogItems(QStringLiteral("x"),
                                 QStringLiteral("live_events"), {}, {}, 40,
                                 start);
  ids << live.browseCatalogItems(kProviderId, QStringLiteral("-x"), {}, {}, 40,
                                 start);
  ids << live.browseCatalogItems(kProviderId, QStringLiteral("live_events"),
                                 many, {}, 40, start);
  ids << live.browseCatalogItems(kProviderId, QStringLiteral("live_events"),
                                 {{QStringLiteral("sport"), 7}}, {}, 40, start);
  ids << live.browseItem(kProviderId, QStringLiteral("abc"), start);
  ids << live.browseCatalogItems(kProviderId, QStringLiteral("live_events"), {},
                                 {}, 0, start);
  for (const quint64 id : ids) {
    QVERIFY(id > 0);
  }
  QCOMPARE(QSet<quint64>(ids.cbegin(), ids.cend()).size(), ids.size());
  QCOMPARE(failed.count(), 0);
  QCOMPARE(network.capturedRequests().size(), 0);

  QCoreApplication::processEvents();
  QCOMPARE(failed.count(), 6);
  QCOMPARE(network.capturedRequests().size(), 0);
  QCOMPARE(answered.count(), 0);
  for (int index = 0; index < failed.count(); ++index) {
    const QList<QVariant> arguments = failed.at(index);
    QCOMPARE(arguments.at(0).toULongLong(), ids.at(index));
    QCOMPARE(arguments.at(1).toULongLong(), start);
    QCOMPARE(arguments.at(2).toString(),
             index == 4 ? QStringLiteral("/api/v1/live/items")
                        : QStringLiteral("/api/v1/live/catalogs"));
    QCOMPARE(arguments.at(3).toMap().value(QStringLiteral("code")).toString(),
             QStringLiteral("LIVE_CLIENT_INVALID_REQUEST"));
    QCOMPARE(arguments.at(3).toMap().value(QStringLiteral("retryable")).toBool(),
             false);
  }
}

void LiveClientTests::browseCallsAreCancelledAsAnyOther() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  LiveApiClient live(&auth, &network);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  QSignalSpy cancelled(&live, &LiveApiClient::requestCancelled);
  QSignalSpy answered(&live, &LiveApiClient::browseAnswered);
  const quint64 start = quint64{1} << 40;

  network.enqueue(jsonResponse(pageEnvelope(QStringLiteral("Late")), 200, 30));
  const quint64 running = live.browseCatalogItems(
      kProviderId, QStringLiteral("live_events"), {}, {}, 40, start + 5);
  QCOMPARE(network.capturedRequests().size(), 1);
  live.cancel(running);
  QCOMPARE(cancelled.count(), 1);
  QCOMPARE(cancelled.first().at(0).toULongLong(), running);
  QCOMPARE(cancelled.first().at(1).toULongLong(), start + 5);
  scheduler.advance(30);
  QCOMPARE(answered.count(), 0);

  const quint64 bad = live.browseItem(kProviderId, QStringLiteral("abc"), start);
  QVERIFY(bad > running);
  live.cancel(bad);
  QCOMPARE(cancelled.count(), 2);
  QCOMPARE(cancelled.at(1).at(0).toULongLong(), bad);
  QCoreApplication::processEvents();
  QCOMPARE(failed.count(), 0);

  network.enqueue(jsonResponse(providersEnvelope(), 200, 30));
  network.enqueue(jsonResponse(itemEnvelope(), 200, 30));
  const quint64 one = live.browseProviders(start);
  const quint64 two = live.browseItem(
      kProviderId, QStringLiteral("lvk1.item.fixture-key-value"), start);
  auth.setAuthToken(QString());
  QCOMPARE(cancelled.count(), 4);
  const QSet<quint64> both{cancelled.at(2).at(0).toULongLong(),
                           cancelled.at(3).at(0).toULongLong()};
  QCOMPARE(both, (QSet<quint64>{one, two}));
  scheduler.advance(30);
  QCOMPARE(answered.count(), 0);
  QCOMPARE(failed.count(), 0);
}

void LiveClientTests::browseFailuresCarryTheServersWords() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(errorEnvelope(), 504));
  network.enqueue(jsonResponse(errorEnvelope(), 504));
  LiveApiClient live(&auth, &network);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  QSignalSpy answered(&live, &LiveApiClient::browseAnswered);
  const quint64 start = quint64{1} << 40;

  const quint64 providersId = live.browseProviders(start);
  const quint64 pageId = live.browseCatalogItems(
      kProviderId, QStringLiteral("live_events"), {}, {}, 40, start + 1);
  scheduler.runDue();
  QCOMPARE(answered.count(), 0);
  QCOMPARE(failed.count(), 2);
  const QVariantMap expected{
      {QStringLiteral("code"), QStringLiteral("LIVE_PROVIDER_TIMEOUT")},
      {QStringLiteral("message"),
       QStringLiteral("Live provider did not respond in time")},
      {QStringLiteral("retryable"), true},
      {QStringLiteral("retryAfterSeconds"), 15},
      {QStringLiteral("providerId"), kProviderId},
  };
  QCOMPARE(failed.at(0).at(0).toULongLong(), providersId);
  QCOMPARE(failed.at(0).at(1).toULongLong(), start);
  QCOMPARE(failed.at(0).at(2).toString(),
           QStringLiteral("/api/v1/live/providers"));
  QCOMPARE(failed.at(0).at(3).toMap(), expected);
  QCOMPARE(failed.at(1).at(0).toULongLong(), pageId);
  QVERIFY(failed.at(1).at(2).toString().startsWith(
      QStringLiteral("/api/v1/live/catalogs/") + kProviderId +
      QStringLiteral("/live_events/items?")));
  QCOMPARE(failed.at(1).at(3).toMap(), expected);
}

void LiveClientTests::browseGenerationStartIsTwoToTheFortieth() {
  LiveApiClient live(nullptr);
  QCOMPARE(live.browseGenerationStart(), quint64{1099511627776ULL});
  QCOMPARE(live.property("browseGenerationStart").toULongLong(),
           quint64{1099511627776ULL});
}

void LiveClientTests::theThreeCodesTheServerSendsAreKnown() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(
      liveRefusal(QStringLiteral("LIVE_CLEANUP_INCOMPLETE"),
                  QStringLiteral("The Live session ended, but delivery cleanup "
                                 "is incomplete."),
                  true),
      503));
  network.enqueue(jsonResponse(
      liveRefusal(QStringLiteral("LIVE_KEY_NOT_CONFIGURED"),
                  QStringLiteral("The requested Live key ID is not configured."),
                  false),
      404));
  network.enqueue(jsonResponse(
      liveRefusal(QStringLiteral("LIVE_KEY_ROTATION_INCOMPLETE"),
                  QStringLiteral("The bounded Live key rotation could not "
                                 "complete."),
                  true),
      409));
  network.enqueue(jsonResponse(
      liveRefusal(QStringLiteral("LIVE_SOMETHING_NEW"),
                  QStringLiteral("Something new."), false),
      409));
  LiveApiClient live(&auth, &network);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);

  QVERIFY(live.endSession(kSessionId, 3, 9) > 0);
  live.rotateAdminKey(QStringLiteral("envelope"), QStringLiteral("key-2"), 1, 9);
  live.rotateAdminKey(QStringLiteral("audit"), QStringLiteral("key-3"), 1, 9);
  QVERIFY(live.listProviders(9) > 0);
  scheduler.runDue();
  QCOMPARE(failed.count(), 4);
  const auto errorAt = [&failed](int index) {
    return failed.at(index).at(3).toMap();
  };
  QCOMPARE(errorAt(0).value(QStringLiteral("code")).toString(),
           QStringLiteral("LIVE_CLEANUP_INCOMPLETE"));
  QCOMPARE(errorAt(0).value(QStringLiteral("message")).toString(),
           QStringLiteral("The Live session ended, but delivery cleanup is "
                          "incomplete."));
  QCOMPARE(errorAt(0).value(QStringLiteral("retryable")).toBool(), true);
  QCOMPARE(errorAt(1).value(QStringLiteral("code")).toString(),
           QStringLiteral("LIVE_KEY_NOT_CONFIGURED"));
  QCOMPARE(errorAt(1).value(QStringLiteral("message")).toString(),
           QStringLiteral("The requested Live key ID is not configured."));
  QCOMPARE(errorAt(1).value(QStringLiteral("retryable")).toBool(), false);
  QCOMPARE(errorAt(2).value(QStringLiteral("code")).toString(),
           QStringLiteral("LIVE_KEY_ROTATION_INCOMPLETE"));
  QCOMPARE(errorAt(2).value(QStringLiteral("message")).toString(),
           QStringLiteral("The bounded Live key rotation could not complete."));
  QCOMPARE(errorAt(2).value(QStringLiteral("retryable")).toBool(), true);
  // A code the client does not know is the client's own failure, marked as worth trying again
  // whatever the server said, with the server's own code and words kept beside it.
  QCOMPARE(errorAt(3),
           (QVariantMap{
               {QStringLiteral("code"),
                QStringLiteral("LIVE_CLIENT_UNKNOWN_ANSWER")},
               {QStringLiteral("message"),
                QStringLiteral(
                    "The server answered in a way Elixir doesn't understand.")},
               {QStringLiteral("retryable"), true},
               {QStringLiteral("status"), 409},
               {QStringLiteral("serverCode"),
                QStringLiteral("LIVE_SOMETHING_NEW")},
               {QStringLiteral("serverMessage"),
                QStringLiteral("Something new.")},
           }));
}

namespace {

QVariantMap unknownAnswer(int status, const QString &serverCode,
                          const QString &serverMessage) {
  return {
      {QStringLiteral("code"), QStringLiteral("LIVE_CLIENT_UNKNOWN_ANSWER")},
      {QStringLiteral("message"),
       QStringLiteral(
           "The server answered in a way Elixir doesn't understand.")},
      {QStringLiteral("retryable"), true},
      {QStringLiteral("status"), status},
      {QStringLiteral("serverCode"), serverCode},
      {QStringLiteral("serverMessage"), serverMessage},
  };
}

QVariantMap networkFailure() {
  return {
      {QStringLiteral("code"), QStringLiteral("LIVE_CLIENT_NETWORK")},
      {QStringLiteral("message"),
       QStringLiteral("The Live request could not be completed.")},
      {QStringLiteral("retryable"), true},
  };
}

// A refusal envelope built from its parts, for the shapes Live's own refusal can take and the
// ones it cannot.
QByteArray refusalEnvelope(const QJsonValue &errors,
                           const QJsonValue &data = QJsonValue::Null) {
  return QJsonDocument(QJsonObject{
                           {QStringLiteral("data"), data},
                           {QStringLiteral("meta"), meta(QStringLiteral("none"))},
                           {QStringLiteral("errors"), errors},
                       })
      .toJson(QJsonDocument::Compact);
}

ScriptedHttpResponse textResponse(const QByteArray &body, int status) {
  ScriptedHttpResponse response;
  response.statusCode = status;
  response.headers.append({QByteArrayLiteral("content-type"),
                           QByteArrayLiteral("text/html")});
  response.body = body;
  return response;
}

QVariantMap playingObservation() {
  return {{QStringLiteral("playerState"), QStringLiteral("playing")},
          {QStringLiteral("observedAt"),
           QStringLiteral("2026-07-10T20:00:00.000Z")}};
}

} // namespace

void LiveClientTests::anUnknownAnswerHasItsOwnFailureOnEveryCall() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  LiveApiClient live(&auth, &network);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  const QByteArray refusal = liveRefusal(QStringLiteral("LIVE_SOMETHING_NEW"),
                                         QStringLiteral("Something new."), false);
  const QList<QPair<int, std::function<quint64()>>> calls{
      {409, [&live]() { return live.browseProviders(quint64{1} << 40); }},
      {503, [&live]() { return live.listProviders(9); }},
      {503, [&live]() { return live.listAdminProviders(9); }},
      {409,
       [&live]() {
         return live.setAdminProviderGrant(kProviderId, kProfileId, true,
                                           false, 7, 9);
       }},
      {503,
       [&live]() {
         return live.createSession(
             kProviderId, QStringLiteral("lvk1.item.fixture-key-value"),
             QStringLiteral("lvk1.stream.fixture-key-value"), {},
             QStringLiteral("idempotency-key-0001"), 9);
       }},
      {409,
       [&live]() {
         return live.heartbeatSession(kSessionId, 4, playingObservation(), 9);
       }},
      {503,
       [&live]() {
         return live.refreshSession(kSessionId, 4,
                                    QStringLiteral("expiry_threshold"), 9);
       }},
      {409,
       [&live]() {
         return live.failoverSession(
             kSessionId, 4, QStringLiteral("manual_source_switch"),
             QStringLiteral("lvk1.source.fixture-backup"), 9);
       }},
      {409, [&live]() { return live.endSession(kSessionId, 4, 9); }},
  };
  for (const auto &[status, call] : calls) {
    network.enqueue(jsonResponse(refusal, status));
    failed.clear();
    const quint64 requestId = call();
    QVERIFY(requestId > 0);
    scheduler.runDue();
    QCOMPARE(failed.count(), 1);
    QCOMPARE(failed.at(0).at(0).toULongLong(), requestId);
    QCOMPARE(failed.at(0).at(3).toMap(),
             unknownAnswer(status, QStringLiteral("LIVE_SOMETHING_NEW"),
                           QStringLiteral("Something new.")));
  }
  QCOMPARE(network.capturedRequests().size(), calls.size());
}

void LiveClientTests::aRefusalNotInLivesFormStaysANetworkFailure() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  LiveApiClient live(&auth, &network);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  const QJsonObject unknown{
      {QStringLiteral("code"), QStringLiteral("LIVE_SOMETHING_NEW")},
      {QStringLiteral("message"), QStringLiteral("Something new.")},
      {QStringLiteral("retryable"), false},
  };
  QJsonObject numericCode = unknown;
  numericCode.insert(QStringLiteral("code"), 5);
  QJsonObject blankCode = unknown;
  blankCode.insert(QStringLiteral("code"), QStringLiteral("   "));
  const QList<ScriptedHttpResponse> answers{
      // A proxy's page: the server may not have been reached at all.
      textResponse(QByteArrayLiteral("<html>Bad gateway</html>"), 502),
      textResponse(QByteArray(), 502),
      jsonResponse(R"({"code":"unavailable","message":"x"})", 503),
      jsonResponse(refusalEnvelope(QJsonArray{numericCode}), 409),
      jsonResponse(refusalEnvelope(QJsonArray{blankCode}), 409),
      jsonResponse(refusalEnvelope(QJsonArray{unknown},
                                   QJsonObject{{QStringLiteral("x"), 1}}),
                   409),
      jsonResponse(refusalEnvelope(QJsonArray{}), 409),
      jsonResponse(refusalEnvelope(QJsonArray{QStringLiteral("x")}), 409),
      jsonResponse(QJsonDocument(QJsonObject{
                                     {QStringLiteral("data"), QJsonValue::Null},
                                     {QStringLiteral("meta"), QStringLiteral("x")},
                                     {QStringLiteral("errors"), QJsonArray{unknown}},
                                 })
                       .toJson(QJsonDocument::Compact),
                   409),
      jsonResponse(QJsonDocument(QJsonObject{
                                     {QStringLiteral("meta"), meta(QStringLiteral("none"))},
                                     {QStringLiteral("errors"), QJsonArray{unknown}},
                                 })
                       .toJson(QJsonDocument::Compact),
                   409),
  };
  for (const ScriptedHttpResponse &answer : answers) {
    network.enqueue(answer);
    failed.clear();
    QVERIFY(live.listProviders(9) > 0);
    scheduler.runDue();
    QCOMPARE(failed.count(), 1);
    QCOMPARE(failed.at(0).at(3).toMap(), networkFailure());
  }
}

void LiveClientTests::aLiveRefusalBeyondWhatTheClientTakesIsAnUnknownAnswer() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  LiveApiClient live(&auth, &network);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  const QString known = QStringLiteral("LIVE_PROVIDER_UNAVAILABLE");
  const QString longMessage(300, QLatin1Char('m'));
  const QList<QJsonObject> errors{
      {{QStringLiteral("code"), known},
       {QStringLiteral("message"), longMessage},
       {QStringLiteral("retryable"), true}},
      {{QStringLiteral("code"), known},
       {QStringLiteral("message"), QStringLiteral("No mark.")}},
      {{QStringLiteral("code"), known},
       {QStringLiteral("message"), QStringLiteral("Too soon.")},
       {QStringLiteral("retryable"), true},
       {QStringLiteral("retryAfterSeconds"), 0}},
  };
  const QStringList messages{longMessage, QStringLiteral("No mark."),
                             QStringLiteral("Too soon.")};
  for (qsizetype index = 0; index < errors.size(); ++index) {
    network.enqueue(jsonResponse(refusalEnvelope(QJsonArray{errors.at(index)}), 503));
    failed.clear();
    QVERIFY(live.listAdminSessions(9) > 0);
    scheduler.runDue();
    QCOMPARE(failed.count(), 1);
    QCOMPARE(failed.at(0).at(3).toMap(),
             unknownAnswer(503, known, messages.at(index)));
  }
}

void LiveClientTests::theServersCodeAndWordsAreCut() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  LiveApiClient live(&auth, &network);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  const QString longCode = QStringLiteral("LIVE_") + QString(195, QLatin1Char('X'));
  const QString longMessage = QString(600, QLatin1Char('w'));
  const QList<QPair<QJsonObject, QPair<QString, QString>>> cases{
      {{{QStringLiteral("code"), QStringLiteral("  ") + longCode + QStringLiteral("  ")},
        {QStringLiteral("message"), QStringLiteral("Long code.")},
        {QStringLiteral("retryable"), false}},
       {longCode.left(128), QStringLiteral("Long code.")}},
      {{{QStringLiteral("code"), QStringLiteral("LIVE_SOMETHING_NEW")},
        {QStringLiteral("message"), QStringLiteral(" ") + longMessage},
        {QStringLiteral("retryable"), false}},
       {QStringLiteral("LIVE_SOMETHING_NEW"), longMessage.left(512)}},
      {{{QStringLiteral("code"), QStringLiteral("LIVE_SOMETHING_NEW")},
        {QStringLiteral("retryable"), false}},
       {QStringLiteral("LIVE_SOMETHING_NEW"), QString()}},
      {{{QStringLiteral("code"), QStringLiteral("LIVE_SOMETHING_NEW")},
        {QStringLiteral("message"), 42},
        {QStringLiteral("retryable"), false}},
       {QStringLiteral("LIVE_SOMETHING_NEW"), QString()}},
  };
  QCOMPARE(longCode.size(), 200);
  for (const auto &[error, kept] : cases) {
    network.enqueue(jsonResponse(refusalEnvelope(QJsonArray{error}), 409));
    failed.clear();
    QVERIFY(live.getAdminKeyState(9) > 0);
    scheduler.runDue();
    QCOMPARE(failed.count(), 1);
    QCOMPARE(failed.at(0).at(3).toMap(),
             unknownAnswer(409, kept.first, kept.second));
  }
}

// The same three answers from a real server on this computer, through real Qt: the proof that
// the scripted network tells the truth about a refusal.
void LiveClientTests::realQtReportsAnErrorAndKeepsTheBodyOfARefusal() {
  LocalHttpServer server;
  QVERIFY(server.start());
  int answered = 0;
  server.setHandler([&answered](const LocalHttpRequest &) {
    LocalHttpResponse response;
    ++answered;
    if (answered == 1) {
      response.status = 409;
      response.body = liveRefusal(QStringLiteral("LIVE_SOMETHING_NEW"),
                                  QStringLiteral("Something new."), false);
    } else if (answered == 2) {
      response.status = 502;
      response.body = "<html>Bad gateway</html>";
    } else {
      response.status = 404;
      response.body = liveRefusal(QStringLiteral("LIVE_PROVIDER_NOT_FOUND"),
                                  QStringLiteral("Live provider not found."),
                                  false);
    }
    return response;
  });
  ApiClient auth;
  auth.setBaseUrl(server.baseUrl());
  auth.setAuthToken(QStringLiteral("test-access-token"));
  LiveApiClient live(&auth);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);

  QVERIFY(live.listProviders(9) > 0);
  QVERIFY(failed.wait(5'000));
  QCOMPARE(failed.at(0).at(3).toMap(),
           unknownAnswer(409, QStringLiteral("LIVE_SOMETHING_NEW"),
                         QStringLiteral("Something new.")));
  QVERIFY(live.listProviders(9) > 0);
  QVERIFY(failed.wait(5'000));
  QCOMPARE(failed.at(1).at(3).toMap(), networkFailure());
  QVERIFY(live.listProviders(9) > 0);
  QVERIFY(failed.wait(5'000));
  QCOMPARE(failed.at(2).at(3).toMap(),
           (QVariantMap{
               {QStringLiteral("code"), QStringLiteral("LIVE_PROVIDER_NOT_FOUND")},
               {QStringLiteral("message"),
                QStringLiteral("Live provider not found.")},
               {QStringLiteral("retryable"), false},
           }));
  QCOMPARE(answered, 3);
}

namespace {

QVariantMap signedInState(qint64 rightsNumber) {
  return {{QStringLiteral("session_id"),
           QStringLiteral("a1000000-0000-4000-8000-000000000001")},
          {QStringLiteral("home_id"),
           QStringLiteral("c1000000-0000-4000-8000-000000000001")},
          {QStringLiteral("active_profile_id"), kProfileId},
          {QStringLiteral("active_profile_name"), QStringLiteral("Someone")},
          {QStringLiteral("active_profile_type"), QStringLiteral("standard")},
          {QStringLiteral("role"), QStringLiteral("member")},
          {QStringLiteral("capabilities"),
           QStringList{QStringLiteral("live.play")}},
          {QStringLiteral("capability_revision"), rightsNumber}};
}

} // namespace

void LiveClientTests::theLiveClientTellsTheSignInEndingBeforeItCancels() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  auth.setSessionState(signedInState(4));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(pageEnvelope(QStringLiteral("One")), 200, 30));
  network.enqueue(jsonResponse(pageEnvelope(QStringLiteral("Two")), 200, 30));
  network.enqueue(jsonResponse(itemEnvelope(), 200, 30));
  LiveApiClient live(&auth, &network);
  QStringList order;
  QObject::connect(&live, &LiveApiClient::signInEnding, &live,
                   [&order]() { order.append(QStringLiteral("signInEnding")); });
  QObject::connect(&live, &LiveApiClient::requestCancelled, &live,
                   [&order](quint64, quint64) {
                     order.append(QStringLiteral("requestCancelled"));
                   });
  QObject::connect(&live, &LiveApiClient::authContextInvalidated, &live,
                   [&order]() {
                     order.append(QStringLiteral("authContextInvalidated"));
                   });
  const quint64 start = live.browseGenerationStart();

  live.browseCatalogItems(kProviderId, QStringLiteral("live_events"), {}, {},
                          40, start);
  live.browseCatalogItems(kProviderId, QStringLiteral("sports"), {}, {}, 40,
                          start + 1);
  QVERIFY(live.getSession(kSessionId, 7) > 0);
  QCOMPARE(network.capturedRequests().size(), 3);

  // New rights at a renewal: the sign-in is kept, the context changes.
  auth.setSessionState(signedInState(5));
  QCOMPARE(order, (QStringList{QStringLiteral("signInEnding"),
                               QStringLiteral("requestCancelled"),
                               QStringLiteral("requestCancelled"),
                               QStringLiteral("requestCancelled"),
                               QStringLiteral("authContextInvalidated")}));

  order.clear();
  auth.setSessionState(signedInState(5));
  QCOMPARE(order, QStringList());
  scheduler.advance(30);
}

void LiveClientTests::theLiveClientRelaysTheSignInEnding() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  LiveApiClient live(&auth);
  QSignalSpy ending(&live, &LiveApiClient::signInEnding);
  QString tokenThen;
  QObject::connect(&live, &LiveApiClient::signInEnding, &live,
                   [&auth, &tokenThen]() { tokenThen = auth.authToken(); });

  auth.setAuthToken(QString());
  QCOMPARE(ending.count(), 1);
  QCOMPARE(tokenThen, QStringLiteral("test-access-token"));
}

void LiveClientTests::anEndOnItsWayOutlivesACancelOfEverything() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  ScriptedHttpResponse ended;
  ended.statusCode = 204;
  ended.delayMs = 30;
  network.enqueue(ended);
  network.enqueue(jsonResponse(itemEnvelope(), 200, 30));
  network.enqueue(ended);
  LiveApiClient live(&auth, &network);
  QSignalSpy endedSpy(&live, &LiveApiClient::sessionEnded);
  QSignalSpy cancelled(&live, &LiveApiClient::requestCancelled);

  const quint64 end = live.endSession(kSessionId, 3, 9);
  const quint64 other = live.getSession(kSessionId, 9);
  live.cancelAll();
  QCOMPARE(cancelled.count(), 1);
  QCOMPARE(cancelled.first().at(0).toULongLong(), other);
  scheduler.advance(30);
  QCOMPARE(endedSpy.count(), 1);
  QCOMPARE(endedSpy.first().at(0).toULongLong(), end);

  // A cancel by hand still stops it.
  const quint64 second = live.endSession(kSessionId, 4, 9);
  live.cancel(second);
  QCOMPARE(cancelled.count(), 2);
  QCOMPARE(cancelled.at(1).at(0).toULongLong(), second);
  scheduler.advance(30);
  QCOMPARE(endedSpy.count(), 1);

  // The sign-in emptied cancels everything else but lets an end on its way finish.
  network.enqueue(ended);
  const quint64 third = live.endSession(kSessionId, 5, 9);
  auth.setAuthToken(QString());
  scheduler.advance(30);
  QCOMPARE(endedSpy.count(), 2);
  QCOMPARE(endedSpy.at(1).at(0).toULongLong(), third);
}

void LiveClientTests::anEndIsNeverRenewedUnderAnotherSignIn() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  auth.setRefreshToken(QStringLiteral("test-refresh-token"));
  auth.setSessionState(signedInState(4));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(
      liveRefusal(QStringLiteral("LIVE_AUTH_REQUIRED"),
                  QStringLiteral("Account authentication is required."),
                  false),
      401, 30));
  LiveApiClient live(&auth, &network);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  QSignalSpy refreshing(&auth, &ApiClient::refreshInFlightChanged);

  const quint64 end = live.endSession(kSessionId, 3, 9);
  auth.setSessionState(signedInState(5));
  scheduler.advance(30);

  QCOMPARE(failed.count(), 1);
  QCOMPARE(failed.first().at(0).toULongLong(), end);
  QCOMPARE(failed.first().at(3).toMap().value(QStringLiteral("code")).toString(),
           QStringLiteral("LIVE_AUTH_REQUIRED"));
  QCOMPARE(refreshing.count(), 0);
  QCOMPARE(network.capturedRequests().size(), 1);
}

void LiveClientTests::anEndToldAtASignOutStartsNoRenewal() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  auth.setRefreshToken(QStringLiteral("test-refresh-token"));
  // The sign-in is near its end, which would otherwise hold a request for a renewal.
  auth.setAccessTokenExpiresAt(
      QDateTime::currentDateTimeUtc().addSecs(-1).toString(Qt::ISODateWithMs));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(
      liveRefusal(QStringLiteral("LIVE_AUTH_REQUIRED"),
                  QStringLiteral("Account authentication is required."),
                  false),
      401, 30));
  LiveApiClient live(&auth, &network);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  QSignalSpy refreshing(&auth, &ApiClient::refreshInFlightChanged);
  quint64 end = 0;
  // What the player does when it is told.
  QObject::connect(&live, &LiveApiClient::signInEnding, &live, [&live, &end]() {
    end = live.endSession(kSessionId, 3, 9);
  });

  auth.setAuthToken(QString());
  QVERIFY(end > 0);
  QCOMPARE(network.capturedRequests().size(), 1);
  QCOMPARE(capturedHeader(network.capturedRequests().constFirst(),
                          QByteArrayLiteral("Authorization")),
           QByteArrayLiteral("Bearer test-access-token"));
  QVERIFY(!auth.refreshInFlight());
  scheduler.advance(30);
  // Refused, and not sent again after a renewal: nobody is signed in now.
  QCOMPARE(failed.count(), 1);
  QCOMPARE(failed.first().at(0).toULongLong(), end);
  QCOMPARE(refreshing.count(), 0);
  QCOMPARE(network.capturedRequests().size(), 1);
}

void LiveClientTests::anEndToldWhileTheSignInStillHoldsIsNotRenewed() {
  ApiClient auth;
  auth.setBaseUrl(QStringLiteral("https://server.example"));
  auth.setAuthToken(QStringLiteral("test-access-token"));
  auth.setRefreshToken(QStringLiteral("test-refresh-token"));
  auth.setSessionState(signedInState(4));
  DeterministicScheduler scheduler;
  ScriptedNetworkAccessManager network(scheduler);
  network.enqueue(jsonResponse(
      liveRefusal(QStringLiteral("LIVE_AUTH_REQUIRED"),
                  QStringLiteral("Account authentication is required."),
                  false),
      401, 30));
  LiveApiClient live(&auth, &network);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  QSignalSpy refreshing(&auth, &ApiClient::refreshInFlightChanged);
  quint64 end = 0;
  QObject::connect(&live, &LiveApiClient::signInEnding, &live, [&live, &end]() {
    if (end == 0) {
      end = live.endSession(kSessionId, 3, 9);
    }
  });

  // The sign-in, its context and the renewal key all still hold when the refusal comes back, as
  // when a sign-out's own answer has not come yet: the end is not sent again after a renewal.
  auth.setSessionState(signedInState(5));
  QVERIFY(end > 0);
  scheduler.advance(30);
  QCOMPARE(failed.count(), 1);
  QCOMPARE(failed.first().at(0).toULongLong(), end);
  QCOMPARE(refreshing.count(), 0);
  QCOMPARE(network.capturedRequests().size(), 1);
}

// Over a real connection: an answer that was given, one that was refused, a request cancelled
// while its answer is still held back, and a connection the server closed before any answer each
// end without Qt's warning about reading a closed reply.
void LiveClientTests::aFinishedAnswerIsReadOnlyWhileItIsOpen() {
  QTest::failOnWarning(QRegularExpression(QStringLiteral("device not open")));
  LocalHttpServer server;
  QVERIFY(server.start());
  server.setHandler([](const LocalHttpRequest &request) {
    LocalHttpResponse response;
    if (request.path == "/api/v1/live/providers") {
      response.body = providersEnvelope();
      return response;
    }
    response.status = 404;
    response.body = liveRefusal(QStringLiteral("LIVE_DISABLED"),
                                QStringLiteral("Live is not enabled."), false);
    return response;
  });
  ApiClient auth;
  auth.setBaseUrl(server.baseUrl());
  auth.setAuthToken(QStringLiteral("test-access-token"));
  LiveApiClient live(&auth);
  QSignalSpy failed(&live, &LiveApiClient::requestFailed);
  QSignalSpy answered(&live, &LiveApiClient::browseAnswered);
  const quint64 start = live.browseGenerationStart();

  live.browseProviders(start);
  QTRY_COMPARE_WITH_TIMEOUT(answered.count(), 1, 10'000);
  live.browseCatalogs(start + 1);
  QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, 10'000);

  // One cancelled while the server still holds its answer.
  QSignalSpy cancelled(&live, &LiveApiClient::requestCancelled);
  server.setHandler([](const LocalHttpRequest &) {
    LocalHttpResponse response;
    response.hold = true;
    return response;
  });
  const quint64 held = live.browseProviders(start + 3);
  QTRY_COMPARE_WITH_TIMEOUT(server.held(), 1, 10'000);
  live.cancel(held);
  QTRY_COMPARE_WITH_TIMEOUT(cancelled.count(), 1, 10'000);
  QCOMPARE(cancelled.first().at(0).toULongLong(), held);

  // A server that takes the connection and closes it at once.
  QTcpServer closing;
  QVERIFY(closing.listen(QHostAddress::LocalHost, 0));
  QObject::connect(&closing, &QTcpServer::newConnection, &closing, [&closing]() {
    while (QTcpSocket *socket = closing.nextPendingConnection()) {
      socket->close();
      socket->deleteLater();
    }
  });
  auth.setBaseUrl(QStringLiteral("http://127.0.0.1:%1").arg(closing.serverPort()));
  live.browseProviders(start + 2);
  QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 2, 10'000);
  QCOMPARE(answered.count(), 1);
}

// A main with a GUI application: the pictures' tests make QML Images.
QTEST_MAIN(LiveClientTests)

#include "LiveClientTests.moc"
