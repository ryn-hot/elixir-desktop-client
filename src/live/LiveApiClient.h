#pragma once

#include "LiveTypes.h"

#include <QHash>
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QVariantMap>

#include <functional>

class ApiClient;
class QNetworkReply;

class LiveApiClient final : public QObject {
  Q_OBJECT
  Q_PROPERTY(quint64 browseGenerationStart READ browseGenerationStart CONSTANT)

public:
  explicit LiveApiClient(ApiClient *authClient, QObject *parent = nullptr);
  LiveApiClient(ApiClient *authClient, QNetworkAccessManager *networkManager,
                QObject *parent = nullptr);

  [[nodiscard]] QString serverBaseUrl() const;
  [[nodiscard]] QString accountSessionId() const;

  [[nodiscard]] quint64 listProviders(quint64 generation);
  [[nodiscard]] quint64 listCatalogs(quint64 generation);
  [[nodiscard]] quint64 listCatalogItems(const QString &providerId,
                                         const QString &catalogId,
                                         const QVariantMap &filters,
                                         const QString &cursor, int limit,
                                         quint64 generation);
  [[nodiscard]] quint64 getItem(const QString &providerId,
                                const QString &itemKey, quint64 generation);
  // The calls the new Live pages read, each tied to its own answer. Each sends exactly the
  // request of the call above it, parsed as strictly, and answers on browseAnswered only.
  // Failures come on requestFailed, cancellations on requestCancelled, and cancel() works on
  // them. A page passes generations from browseGenerationStart upward, so that no answer or
  // cancellation of these calls can ever carry the classic model's generation.
  Q_INVOKABLE quint64 browseProviders(quint64 generation);
  Q_INVOKABLE quint64 browseCatalogs(quint64 generation);
  Q_INVOKABLE quint64 browseCatalogItems(const QString &providerId,
                                         const QString &catalogId,
                                         const QVariantMap &filters,
                                         const QString &cursor, int limit,
                                         quint64 generation);
  Q_INVOKABLE quint64 browseItem(const QString &providerId,
                                 const QString &itemKey, quint64 generation);
  [[nodiscard]] quint64 browseGenerationStart() const;
  [[nodiscard]] quint64 createSession(const QString &providerId,
                                      const QString &itemKey,
                                      const QString &streamOptionKey,
                                      const QVariantMap &clientCapabilities,
                                      const QString &idempotencyKey,
                                      quint64 generation);
  [[nodiscard]] quint64 getSession(const QString &sessionId,
                                   quint64 generation);
  [[nodiscard]] quint64 heartbeatSession(const QString &sessionId,
                                         qint64 expectedRevision,
                                         const QVariantMap &observation,
                                         quint64 generation);
  [[nodiscard]] quint64 refreshSession(const QString &sessionId,
                                       qint64 expectedRevision,
                                       const QString &reason,
                                       quint64 generation);
  [[nodiscard]] quint64 failoverSession(const QString &sessionId,
                                        qint64 expectedRevision,
                                        const QString &reason,
                                        const QString &requestedSourceKey,
                                        quint64 generation);
  [[nodiscard]] quint64 endSession(const QString &sessionId,
                                   qint64 expectedRevision, quint64 generation);

  Q_INVOKABLE quint64 listAdminProviders(quint64 generation);
  Q_INVOKABLE quint64 listAdminSessions(quint64 generation);
  Q_INVOKABLE quint64 getAdminKeyState(quint64 generation);
  Q_INVOKABLE quint64 listAdminDestinationRules(const QString &providerId,
                                                quint64 generation);
  Q_INVOKABLE quint64 createAdminDestinationRule(
      const QString &providerId, qint64 expectedProviderRevision,
      const QVariantMap &rule, quint64 generation);
  Q_INVOKABLE quint64 updateAdminDestinationRule(const QString &providerId,
                                                 const QString &ruleId,
                                                 qint64 expectedRevision,
                                                 const QVariantMap &rule,
                                                 quint64 generation);
  Q_INVOKABLE quint64 deleteAdminDestinationRule(const QString &providerId,
                                                 const QString &ruleId,
                                                 qint64 expectedRevision,
                                                 quint64 generation);
  Q_INVOKABLE quint64 disableAdminProvider(const QString &providerId,
                                           qint64 expectedRevision,
                                           quint64 generation);
  Q_INVOKABLE quint64 setAdminProviderGrant(const QString &providerId,
                                            const QString &profileId,
                                            bool canBrowse, bool canPlay,
                                            qint64 expectedRevision,
                                            quint64 generation);
  Q_INVOKABLE quint64 revokeAdminProviderGrant(const QString &providerId,
                                               const QString &profileId,
                                               qint64 expectedRevision,
                                               quint64 generation);
  Q_INVOKABLE quint64 terminateAdminSession(const QString &sessionId,
                                            qint64 expectedRevision,
                                            quint64 generation);
  Q_INVOKABLE quint64 rotateAdminKey(const QString &keyDomain,
                                     const QString &keyId,
                                     qint64 expectedRevision,
                                     quint64 generation);

  Q_INVOKABLE void cancel(quint64 requestId);
  Q_INVOKABLE void cancelAll();

  // Runs work with every request it makes sent as the last word under the sign-in in hand: at
  // once, with no renewal of the sign-in started before it and none after a refusal. The ends
  // of playbacks sent as the app quits go this way, since a renewal begun then may never be
  // stored.
  void sendAsLastWordOfSignIn(const std::function<void()> &work);

signals:
  void providersReceived(quint64 requestId, quint64 generation,
                         const Live::ProvidersEnvelope &envelope);
  void catalogsReceived(quint64 requestId, quint64 generation,
                        const Live::CatalogsEnvelope &envelope);
  void catalogPageReceived(quint64 requestId, quint64 generation,
                           const Live::CatalogPageEnvelope &envelope);
  void itemReceived(quint64 requestId, quint64 generation,
                    const Live::ItemEnvelope &envelope);
  // One answer to a browse call: kind is "providers", "catalogs", "page" or "item"; data is the
  // parsed answer under the names the classic model uses for the same things.
  void browseAnswered(quint64 requestId, quint64 generation,
                      const QString &kind, const QVariantMap &data);
  void sessionCreated(quint64 requestId, quint64 generation,
                      const Live::SessionCreated &session);
  void sessionDetailReceived(quint64 requestId, quint64 generation,
                             const Live::SessionDetailEnvelope &envelope);
  void sessionRecovered(quint64 requestId, quint64 generation,
                        const Live::SessionCreated &session);
  void sessionEnded(quint64 requestId, quint64 generation,
                    const QString &sessionId);
  void adminResponseReceived(quint64 requestId, quint64 generation,
                             const QString &operation, const QVariant &data);
  // error is { code, message, retryable } and, when the server sent them, retryAfterSeconds and
  // providerId. An answer in Live's own form that the client could not read comes as
  // LIVE_CLIENT_UNKNOWN_ANSWER, marked as worth trying again as a network fault is, with status,
  // serverCode and serverMessage as well.
  void requestFailed(quint64 requestId, quint64 generation,
                     const QString &endpoint, const QVariantMap &error);
  void requestCancelled(quint64 requestId, quint64 generation);
  void authContextInvalidated();
  // Told while the sign-in that is ending can still be used: relayed from the app's client, and
  // told here too at a change of server, sign-in, profile or rights, before anything of that
  // change is cancelled.
  void signInEnding();

private:
  enum class RequestKind {
    Providers,
    Catalogs,
    CatalogPage,
    Item,
    SessionCreate,
    SessionGet,
    SessionHeartbeat,
    SessionRecovery,
    SessionEnd,
    Admin
  };

  struct Request {
    quint64 id{0};
    quint64 generation{0};
    RequestKind kind{RequestKind::Providers};
    QString endpoint;
    int authRetryCount{0};
    QByteArray method{QByteArrayLiteral("GET")};
    QByteArray body;
    QByteArray idempotencyKey;
    QString sessionId;
    QString adminOperation;
    QString adminSubjectId;
    QString adminSecondaryId;
    bool browse{false};
    // The sign-in context the request was sent under, so that an end of a playback is never
    // sent again under another one.
    QString contextKey;
    // Sent while a sign-in's end was told: its last word under that sign-in, never sent again
    // after a renewal, which could sign the person back in during a sign-out.
    bool atSignInEnding{false};
  };

  [[nodiscard]] static Request requestShell(quint64 id, quint64 generation,
                                            RequestKind kind,
                                            const QString &endpoint);

  [[nodiscard]] quint64
  enqueue(RequestKind kind, const QString &endpoint, quint64 generation,
          QByteArray method = QByteArrayLiteral("GET"), QByteArray body = {},
          QByteArray idempotencyKey = {}, QString sessionId = {},
          QString adminOperation = {}, QString adminSubjectId = {},
          QString adminSecondaryId = {}, bool browse = false);
  [[nodiscard]] quint64 catalogItemsRequest(const QString &providerId,
                                            const QString &catalogId,
                                            const QVariantMap &filters,
                                            const QString &cursor, int limit,
                                            quint64 generation, bool browse);
  [[nodiscard]] quint64 itemRequest(const QString &providerId,
                                    const QString &itemKey, quint64 generation,
                                    bool browse);
  [[nodiscard]] quint64
  enqueueAdmin(const QString &operation, const QString &endpoint,
               quint64 generation, QByteArray method = QByteArrayLiteral("GET"),
               QByteArray body = {}, QString subjectId = {},
               QString secondaryId = {});
  [[nodiscard]] quint64 invalidAdminRequest(const QString &operation,
                                            const QString &endpoint,
                                            quint64 generation,
                                            const QString &message);
  [[nodiscard]] quint64 recoverSession(const QString &sessionId,
                                       qint64 expectedRevision,
                                       const QString &reason,
                                       const QString &requestedSourceKey,
                                       bool failover, quint64 generation);
  void dispatch(Request request);
  void queueForAuthRefresh(Request request);
  void drainAuthQueue();
  void complete(QNetworkReply *reply, const Request &request,
                const QByteArray &payload, bool oversize);
  void fail(const Request &request, const QString &code, const QString &message,
            bool retryable = false, int retryAfterSeconds = 0);
  void authContextChanged();
  void tellSignInEnding();
  [[nodiscard]] QString authContextKey() const;
  [[nodiscard]] QString endpointForCatalogPage(const QString &providerId,
                                               const QString &catalogId,
                                               const QVariantMap &filters,
                                               const QString &cursor, int limit,
                                               QString *error) const;
  [[nodiscard]] static QString encodePathSegment(const QString &value);

  ApiClient *m_authClient{nullptr};
  QNetworkAccessManager m_ownedNetworkManager;
  QNetworkAccessManager *m_networkManager{nullptr};
  quint64 m_nextRequestId{1};
  QString m_authContextKey;
  QList<Request> m_authQueue;
  QHash<quint64, QPointer<QNetworkReply>> m_replies;
  QHash<quint64, quint64> m_generations;
  QSet<quint64> m_cancelled;
  // Ends of playbacks handed to the network, let finish when everything else is cancelled.
  QSet<quint64> m_endsOnTheWay;
  // True while signInEnding is told, or while the last word under the sign-in is sent: what is
  // asked for then goes at once with the sign-in in hand, and never waits for, or starts, a
  // renewal of it.
  bool m_tellingSignInEnding{false};
};
