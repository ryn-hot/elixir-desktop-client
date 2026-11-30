#include "LiveQmlNetworkAccessManagerFactory.h"

#include "backend/ApiClient.h"
#include "live/LibraryArtworkReply.h"

#include <QMutexLocker>
#include <QNetworkAccessManager>
#include <QNetworkRequest>
#include <QPointer>
#include <QUrl>

namespace {

int effectivePort(const QUrl &url) {
  if (url.port() >= 0) {
    return url.port();
  }
  return url.scheme().compare(QStringLiteral("https"), Qt::CaseInsensitive) == 0
             ? 443
             : 80;
}

using Shared = LiveQmlNetworkAccessManagerFactory::Shared;
using SignIn = LibraryArtworkReply::SignIn;

SignIn snapshot(Shared &shared) {
  const QMutexLocker locker(&shared.mutex);
  return SignIn{shared.baseUrl, shared.token};
}

class LiveQmlNetworkAccessManager final : public QNetworkAccessManager {
public:
  LiveQmlNetworkAccessManager(std::shared_ptr<Shared> shared, QObject *parent)
      : QNetworkAccessManager(parent), m_shared(std::move(shared)) {}

protected:
  QNetworkReply *createRequest(Operation operation,
                               const QNetworkRequest &original,
                               QIODevice *outgoingData) override {
    if (operation != GetOperation) {
      return QNetworkAccessManager::createRequest(operation, original,
                                                  outgoingData);
    }
    // One reading of the server and the sign-in for the whole of this request.
    const SignIn signIn = snapshot(*m_shared);
    if (signIn.token.isEmpty()) {
      return QNetworkAccessManager::createRequest(operation, original,
                                                  outgoingData);
    }
    if (LiveQmlNetworkAccessManagerFactory::isSameOriginArtwork(original.url(),
                                                                signIn.baseUrl)) {
      // Live's pictures, exactly as before.
      QNetworkRequest request(original);
      request.setRawHeader("Authorization",
                           QByteArrayLiteral("Bearer ") + signIn.token.toUtf8());
      request.setRawHeader("Accept",
                           "image/avif,image/webp,image/png,image/jpeg");
      request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                           QNetworkRequest::ManualRedirectPolicy);
      request.setTransferTimeout(15'000);
      return QNetworkAccessManager::createRequest(operation, request,
                                                  outgoingData);
    }
    if (LiveQmlNetworkAccessManagerFactory::isSameOriginLibraryArtwork(
            original.url(), signIn.baseUrl)) {
      // The library's pictures: a reply of its own that follows redirects itself and gives the
      // sign-in to no address but the app's own picture route.
      QPointer<LiveQmlNetworkAccessManager> self(this);
      return new LibraryArtworkReply(
          original, signIn,
          [self](const QNetworkRequest &hop) -> QNetworkReply * {
            if (!self) {
              return nullptr;
            }
            return self->QNetworkAccessManager::createRequest(GetOperation, hop,
                                                              nullptr);
          },
          this);
    }
    return QNetworkAccessManager::createRequest(operation, original,
                                                outgoingData);
  }

private:
  std::shared_ptr<Shared> m_shared;
};

} // namespace

LiveQmlNetworkAccessManagerFactory::LiveQmlNetworkAccessManagerFactory(
    ApiClient *authClient)
    : m_shared(std::make_shared<Shared>()) {
  if (!authClient) {
    return;
  }
  const std::shared_ptr<Shared> shared = m_shared;
  {
    const QMutexLocker locker(&shared->mutex);
    shared->baseUrl = QUrl(authClient->baseUrl());
    shared->token = authClient->authToken();
  }
  // Both run on the client's own thread, the main one, whenever it changes either value.
  m_baseUrlChanged = QObject::connect(
      authClient, &ApiClient::baseUrlChanged, authClient,
      [shared, authClient]() {
        const QUrl baseUrl(authClient->baseUrl());
        const QMutexLocker locker(&shared->mutex);
        shared->baseUrl = baseUrl;
      });
  m_tokenChanged = QObject::connect(
      authClient, &ApiClient::authTokenChanged, authClient,
      [shared, authClient]() {
        const QString token = authClient->authToken();
        const QMutexLocker locker(&shared->mutex);
        shared->token = token;
      });
}

LiveQmlNetworkAccessManagerFactory::~LiveQmlNetworkAccessManagerFactory() {
  QObject::disconnect(m_baseUrlChanged);
  QObject::disconnect(m_tokenChanged);
}

bool LiveQmlNetworkAccessManagerFactory::isSameOriginArtwork(
    const QUrl &url, const QUrl &baseUrl) {
  static const QString prefix = QStringLiteral("/api/v1/live/artwork/");
  return url.isValid() && baseUrl.isValid() && url.userInfo().isEmpty() &&
         !url.hasQuery() && url.fragment().isEmpty() &&
         url.path().startsWith(prefix) && url.path().size() > prefix.size() &&
         url.scheme().compare(baseUrl.scheme(), Qt::CaseInsensitive) == 0 &&
         url.host().compare(baseUrl.host(), Qt::CaseInsensitive) == 0 &&
         effectivePort(url) == effectivePort(baseUrl);
}

bool LiveQmlNetworkAccessManagerFactory::isSameOriginLibraryArtwork(
    const QUrl &url, const QUrl &baseUrl) {
  // The server's route is GET /api/v1/artwork/:id, so the rest must be one segment that is
  // not empty: "/api/v1/artwork", "/api/v1/artwork/" and "/api/v1/artwork/a/b" are not it.
  static const QString prefix = QStringLiteral("/api/v1/artwork/");
  if (!url.isValid() || !baseUrl.isValid() || !url.userInfo().isEmpty() ||
      url.hasFragment() || !url.path().startsWith(prefix)) {
    return false;
  }
  const QString id = url.path().mid(prefix.size());
  return !id.isEmpty() && !id.contains(QLatin1Char('/')) &&
         id != QStringLiteral(".") && id != QStringLiteral("..") &&
         url.scheme().compare(baseUrl.scheme(), Qt::CaseInsensitive) == 0 &&
         url.host().compare(baseUrl.host(), Qt::CaseInsensitive) == 0 &&
         effectivePort(url) == effectivePort(baseUrl);
}

QNetworkAccessManager *
LiveQmlNetworkAccessManagerFactory::create(QObject *parent) {
  return new LiveQmlNetworkAccessManager(m_shared, parent);
}
