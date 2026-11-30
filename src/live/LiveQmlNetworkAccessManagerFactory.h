#pragma once

#include <QMetaObject>
#include <QMutex>
#include <QQmlNetworkAccessManagerFactory>
#include <QString>
#include <QUrl>

#include <memory>

class ApiClient;

class LiveQmlNetworkAccessManagerFactory final
    : public QQmlNetworkAccessManagerFactory {
public:
  explicit LiveQmlNetworkAccessManagerFactory(ApiClient *authClient);
  ~LiveQmlNetworkAccessManagerFactory() override;
  LiveQmlNetworkAccessManagerFactory(const LiveQmlNetworkAccessManagerFactory &) = delete;
  LiveQmlNetworkAccessManagerFactory &
  operator=(const LiveQmlNetworkAccessManagerFactory &) = delete;

  [[nodiscard]] QNetworkAccessManager *create(QObject *parent) override;
  [[nodiscard]] static bool isSameOriginArtwork(const QUrl &url,
                                                const QUrl &baseUrl);
  // A library picture on the app's own server: GET /api/v1/artwork/:id, where :id is one
  // segment that is not empty, at the same scheme, host and port as the server. A query is
  // allowed (the pages ask for a size).
  [[nodiscard]] static bool isSameOriginLibraryArtwork(const QUrl &url,
                                                       const QUrl &baseUrl);

  // The factory's own copy of the app's server and sign-in. QML asks for pictures on threads
  // of its own while the main thread changes both, so the copy is kept behind a lock, set from
  // the main thread when the client says either changed, and each request reads it once.
  struct Shared {
    QMutex mutex;
    QUrl baseUrl;
    QString token;
  };

private:
  std::shared_ptr<Shared> m_shared;
  QMetaObject::Connection m_baseUrlChanged;
  QMetaObject::Connection m_tokenChanged;
};
