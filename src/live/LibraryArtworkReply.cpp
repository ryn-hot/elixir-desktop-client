#include "LibraryArtworkReply.h"

#include "LiveQmlNetworkAccessManagerFactory.h"

#include <QMetaObject>
#include <QNetworkAccessManager>

#include <algorithm>
#include <cstring>

std::atomic<int> LibraryArtworkReply::s_living{0};

namespace {

bool isRedirectStatus(int status) {
  return status == 301 || status == 302 || status == 303 || status == 305 ||
         status == 307 || status == 308;
}

bool isWebScheme(const QUrl &url) {
  return url.scheme().compare(QStringLiteral("http"), Qt::CaseInsensitive) == 0 ||
         url.scheme().compare(QStringLiteral("https"), Qt::CaseInsensitive) == 0;
}

} // namespace

LibraryArtworkReply::LibraryArtworkReply(const QNetworkRequest &original,
                                         SignIn signIn, Issue issue,
                                         QObject *parent)
    : QNetworkReply(parent), m_original(original),
      m_signIn(std::move(signIn)), m_issue(std::move(issue)) {
  ++s_living;
  setRequest(original);
  setUrl(original.url());
  setOperation(QNetworkAccessManager::GetOperation);
  QNetworkReply::open(QIODevice::ReadOnly);
  // The first hop starts once the caller holds this reply and has connected to it, so that no
  // signal is ever sent from here.
  QMetaObject::invokeMethod(
      this,
      [this]() {
        if (!m_done) {
          startHop(m_original.url());
        }
      },
      Qt::QueuedConnection);
}

LibraryArtworkReply::~LibraryArtworkReply() {
  dropInner();
  --s_living;
}

int LibraryArtworkReply::living() { return s_living.load(); }

QNetworkRequest LibraryArtworkReply::hopRequest(const QNetworkRequest &original,
                                                const QUrl &url,
                                                const SignIn &signIn) {
  QNetworkRequest request(original);
  request.setUrl(url);
  request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                       QNetworkRequest::ManualRedirectPolicy);
  // A null value takes the header away.
  request.setRawHeader("Authorization", QByteArray());
  if (!signIn.token.isEmpty() &&
      LiveQmlNetworkAccessManagerFactory::isSameOriginLibraryArtwork(
          url, signIn.baseUrl)) {
    request.setRawHeader("Authorization",
                         QByteArrayLiteral("Bearer ") + signIn.token.toUtf8());
  }
  return request;
}

void LibraryArtworkReply::startHop(const QUrl &url) {
  setUrl(url);
  m_metaDataTaken = false;
  QNetworkReply *inner =
      m_issue ? m_issue(hopRequest(m_original, url, m_signIn)) : nullptr;
  if (!inner) {
    fail(UnknownNetworkError,
         QStringLiteral("The picture could not be asked for."));
    return;
  }
  m_inner = inner;
  connect(inner, &QNetworkReply::metaDataChanged, this,
          &LibraryArtworkReply::onMetaData);
  connect(inner, &QIODevice::readyRead, this,
          &LibraryArtworkReply::onReadyRead);
  connect(inner, &QNetworkReply::downloadProgress, this,
          [this](qint64 received, qint64 total) {
            if (!m_done && m_metaDataTaken) {
              emit downloadProgress(received, total);
            }
          });
  connect(inner, &QNetworkReply::finished, this,
          &LibraryArtworkReply::onInnerFinished);
  // Destroyed under this reply by someone else: no answer will come, so this one ends with an
  // error instead of waiting for ever. (dropInner disconnects first, so its own deletion does
  // not count.)
  connect(inner, &QObject::destroyed, this, [this]() {
    if (!m_done) {
      fail(OperationCanceledError,
           QStringLiteral("The picture's request was ended before it was answered."));
    }
  });
}

bool LibraryArtworkReply::innerIsRedirect() const {
  return m_inner &&
         isRedirectStatus(
             m_inner->attribute(QNetworkRequest::HttpStatusCodeAttribute)
                 .toInt()) &&
         m_inner->hasRawHeader("Location");
}

void LibraryArtworkReply::takeMetaData() {
  m_metaDataTaken = true;
  for (const QNetworkRequest::Attribute attribute :
       {QNetworkRequest::HttpStatusCodeAttribute,
        QNetworkRequest::HttpReasonPhraseAttribute,
        QNetworkRequest::SourceIsFromCacheAttribute}) {
    setAttribute(attribute, m_inner->attribute(attribute));
  }
  for (const QNetworkReply::RawHeaderPair &header : m_inner->rawHeaderPairs()) {
    setRawHeader(header.first, header.second);
  }
}

void LibraryArtworkReply::onMetaData() {
  if (m_done || !m_inner || innerIsRedirect()) {
    return;
  }
  takeMetaData();
  emit metaDataChanged();
}

void LibraryArtworkReply::onReadyRead() {
  if (m_done || !m_inner) {
    return;
  }
  if (innerIsRedirect()) {
    // A redirect's own body is not the picture.
    m_inner->readAll();
    return;
  }
  if (!m_metaDataTaken) {
    QPointer<LibraryArtworkReply> self(this);
    takeMetaData();
    emit metaDataChanged();
    if (!self || m_done || !m_inner) {
      return;
    }
  }
  const QByteArray chunk = m_inner->readAll();
  if (chunk.isEmpty()) {
    return;
  }
  m_data.append(chunk);
  emit readyRead();
}

void LibraryArtworkReply::onInnerFinished() {
  if (m_done || !m_inner) {
    return;
  }
  QPointer<LibraryArtworkReply> self(this);
  if (m_inner->error() == NoError && innerIsRedirect()) {
    QUrl target =
        m_inner->attribute(QNetworkRequest::RedirectionTargetAttribute).toUrl();
    if (!target.isValid()) {
      target = QUrl::fromEncoded(m_inner->rawHeader("Location"));
    }
    const QUrl from = m_inner->url();
    target = from.resolved(target);
    dropInner();
    if (m_redirects >= kMaximumRedirects) {
      fail(TooManyRedirectsError,
           QStringLiteral("The picture was sent on too many times."));
      return;
    }
    if (!target.isValid() || !isWebScheme(target)) {
      fail(ProtocolUnknownError,
           QStringLiteral("The picture was sent on to an address that is not "
                          "a web address."));
      return;
    }
    if (from.scheme().compare(QStringLiteral("https"), Qt::CaseInsensitive) == 0 &&
        target.scheme().compare(QStringLiteral("http"), Qt::CaseInsensitive) == 0) {
      fail(InsecureRedirectError,
           QStringLiteral("The picture was sent on from a safe address to one "
                          "that is not."));
      return;
    }
    ++m_redirects;
    startHop(target);
    return;
  }
  if (!m_metaDataTaken &&
      m_inner->attribute(QNetworkRequest::HttpStatusCodeAttribute).isValid()) {
    takeMetaData();
    emit metaDataChanged();
    if (!self || m_done || !m_inner) {
      return;
    }
  }
  const QByteArray rest = m_inner->readAll();
  if (!rest.isEmpty()) {
    m_data.append(rest);
    emit readyRead();
    if (!self || m_done || !m_inner) {
      return;
    }
  }
  const NetworkError code = m_inner->error();
  const QString message = m_inner->errorString();
  dropInner();
  if (code != NoError) {
    fail(code, message);
    return;
  }
  end();
}

void LibraryArtworkReply::fail(NetworkError code, const QString &message) {
  if (m_done) {
    return;
  }
  m_done = true;
  QPointer<LibraryArtworkReply> self(this);
  setError(code, message);
  emit errorOccurred(code);
  if (!self) {
    return;
  }
  setFinished(true);
  emit finished();
}

void LibraryArtworkReply::end() {
  if (m_done) {
    return;
  }
  m_done = true;
  setFinished(true);
  emit finished();
}

void LibraryArtworkReply::dropInner() {
  if (!m_inner) {
    return;
  }
  QNetworkReply *inner = m_inner;
  m_inner = nullptr;
  disconnect(inner, nullptr, this, nullptr);
  if (inner->isRunning()) {
    inner->abort();
  }
  inner->deleteLater();
}

void LibraryArtworkReply::abort() {
  if (m_done) {
    return;
  }
  dropInner();
  QNetworkReply::close();
  m_data.clear();
  m_offset = 0;
  fail(OperationCanceledError, QStringLiteral("Operation canceled"));
}

void LibraryArtworkReply::close() {
  if (m_done) {
    // Closed once finished: nothing is left to read.
    m_data.clear();
    m_offset = 0;
    QNetworkReply::close();
    return;
  }
  // As Qt's own replies do: closing one still under way stops it.
  abort();
}

qint64 LibraryArtworkReply::bytesAvailable() const {
  return static_cast<qint64>(m_data.size() - m_offset) +
         QNetworkReply::bytesAvailable();
}

bool LibraryArtworkReply::isSequential() const { return true; }

qint64 LibraryArtworkReply::readData(char *data, qint64 maxSize) {
  const qint64 waiting = static_cast<qint64>(m_data.size() - m_offset);
  if (waiting <= 0) {
    return m_done ? -1 : 0;
  }
  const qint64 count = std::min(maxSize, waiting);
  std::memcpy(data, m_data.constData() + m_offset, static_cast<size_t>(count));
  m_offset += static_cast<qsizetype>(count);
  if (m_offset == m_data.size()) {
    m_data.clear();
    m_offset = 0;
  }
  return count;
}
