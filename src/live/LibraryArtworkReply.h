#pragma once

#include <QByteArray>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QPointer>
#include <QString>
#include <QUrl>

#include <atomic>
#include <functional>

// The answer a library picture gets in QML. QML's picture loader asks for the picture once and
// does not follow a redirect handed back to it, while following one inside Qt would carry the
// sign-in to wherever the redirect points. So this reply asks the app's server itself, with the
// sign-in and with redirects handed back, and when the answer is a redirect it asks the new
// address itself: the sign-in goes with a hop only when that hop is again the app's own picture
// route. At most five redirects are followed; a sixth is an error. The last answer's status,
// headers, data and error are handed on as they came.
//
// It lives on the thread of the manager that made it (QML's picture loader has its own) and
// does all its work there.
class LibraryArtworkReply final : public QNetworkReply {
public:
  // What one request of a picture uses: the app's server and its sign-in, read once.
  struct SignIn {
    QUrl baseUrl;
    QString token;
  };
  // Asks for one hop. The request it is given is complete; it must not be changed.
  using Issue = std::function<QNetworkReply *(const QNetworkRequest &)>;

  static constexpr int kMaximumRedirects = 5;

  LibraryArtworkReply(const QNetworkRequest &original, SignIn signIn,
                      Issue issue, QObject *parent);
  ~LibraryArtworkReply() override;

  void abort() override;
  void close() override;
  [[nodiscard]] qint64 bytesAvailable() const override;
  [[nodiscard]] bool isSequential() const override;

  // The request one hop is asked with: the original one at another address, redirects handed
  // back, and the sign-in only when the address is the app's own picture route. Nothing else is
  // added: no time limit and no Accept header.
  [[nodiscard]] static QNetworkRequest hopRequest(const QNetworkRequest &original,
                                                  const QUrl &url,
                                                  const SignIn &signIn);
  // How many of these replies exist at this moment, on every thread (for tests).
  [[nodiscard]] static int living();

protected:
  qint64 readData(char *data, qint64 maxSize) override;

private:
  void startHop(const QUrl &url);
  void onMetaData();
  void onReadyRead();
  void onInnerFinished();
  void takeMetaData();
  void fail(NetworkError code, const QString &message);
  void end();
  void dropInner();
  [[nodiscard]] bool innerIsRedirect() const;

  QNetworkRequest m_original;
  SignIn m_signIn;
  Issue m_issue;
  QPointer<QNetworkReply> m_inner;
  QByteArray m_data;
  qsizetype m_offset = 0;
  int m_redirects = 0;
  bool m_metaDataTaken = false;
  bool m_done = false;

  static std::atomic<int> s_living;
};
