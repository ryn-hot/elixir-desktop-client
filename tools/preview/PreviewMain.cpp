// elixir-client-preview: a development-only way to run the real client.
//
// It starts the same application code as the shipped client (runClientApplication), but:
//   - settings go to a fresh .ini file in a private folder, never to the user's preferences;
//   - sign-in secrets go to a store that lives only in this process, never to the keychain;
//   - the log and Qt's compiled-QML cache go to the private folder; shader caches are off.
//
// The network is fenced by the operating system, not by this program. The preview must be
// started by the runner that starts this program, which runs it inside a macOS
// sandbox that allows connections to the stand-in server's port on this computer and to
// nothing else: not the real Elixir server on port 44301, not any other address, not the
// video player's own connections, not a name lookup, not the browser. The same sandbox lets
// it write only to its private folder, the capture folder and the system's temporary
// folders. This program tests the network fence at start-up by trying to reach other ports
// and an outside address, and refuses to run unless the operating system stops every
// attempt. (Qt's own proxy hooks cannot do this job: Qt does not consult them for addresses
// on this computer.)
//
// On Windows the fence is a Windows Firewall rule that blocks every outgoing connection of
// this program file, named by its path. Windows Firewall does not filter connections to this
// computer itself, so there the fence keeps the program from other computers only: the
// program tests that the system refuses it an address outside this computer over TCP, IPv4
// and IPv6, reads from the firewall's settings that the rule covers every protocol, and
// refuses to run otherwise. The rule covers this one program file and
// nothing it might start, so on Windows the program also refuses to run while a helper the
// video player would start can be found, or while the video player's own settings file
// exists; it turns off the system's crash reporting for itself, keeps Qt off the system's
// proxy, and refuses to open any address in another program. Windows looks names up in a
// system service of its own, which the rule does not cover, so the program answers every
// lookup of a name itself, with "no such host", before the system is asked.
//
// It is built only with -DELIXIR_BUILD_PREVIEW=ON and is never packaged.
//
// usage: elixir-client-preview [--server http://127.0.0.1:44391] [--root DIR] [--signed-out]
//                             [--look glasshouse] [--kept-classic-look]
//                              [--capture-plan FILE --capture-dir DIR [--stay]] [--size WxH]
//
//   --server        the stand-in server. Must be http://127.0.0.1:<port>, and not port 44301.
//   --root          private folder for settings and the log (default: <temp>/elixir-client-preview).
//                   It must be new, or a folder an earlier preview run made.
//   --look          kept so that older command lines still run: glasshouse is the one look, and
//                   it changes nothing. classic is refused: the classic look was retired.
//   --kept-classic-look  start as an app that an earlier version left in the classic look:
//                   appearance/glasshouse=false is written to the private settings before the
//                   app starts, so the app says once that the classic look has been retired
//                   (and writes the new look back once its frame is built). Without it nothing
//                   is written under appearance, and the app starts in the new look.
//   --signed-out    start at the sign-in screen. Without it the app starts signed in as the
//                   stand-in's sample person.
//   --kept-sign-in  start with a kept sign-in and no access token, as the app starts on a
//                   computer where someone signed in on an earlier day: the given renewal key
//                   is put into this run's in-memory sign-in store for the stand-in's address,
//                   and the app brings the sign-in back itself. Not with --signed-out.
//   --email         the email the app keeps from an earlier sign-in, written to the private
//                   settings.
//   --home-server   NAME=127.0.0.1:PORT, up to four times: a row for the list of servers found
//                   at home. The fence shuts the system's discovery service, so the preview puts
//                   these rows into the app's home list itself, and again each time the app
//                   empties the list to look again. Not port 44301.
//   --home-servers-after MS  how long after each emptying the rows come back (default 0).
//   --capture-plan  a JSON list of steps to run once the window is up. Each step may have:
//                   "name", "eval" (a QML expression run in main.qml's scope), "wait_for"
//                   (a QML expression that must become true), "settle_ms", "timeout_ms",
//                   "capture" (false to skip the picture) and "frames" (false to skip the
//                   smoothness measurement, for a step that plays video). A picture of the
//                   window is saved to <capture-dir>/<name>.png, and timings to
//                   <capture-dir>/timings.json. A plan is trusted code: its expressions run
//                   inside the app. The program ends with code 7 when a step failed.
//                   A step may also have "do": a list of actions carried out in order, the way
//                   a person would. Each action is an object with one of: "activate" (give the
//                   window keyboard focus without bringing it to the front), "focus" (an item's
//                   objectName), "set" (objectName, with "property" and "value"), "hover",
//                   "press", "release", "click" (objectName; the pointer goes to its middle,
//                   or with "at", a number from 0 to 1, to that fraction of its width from its
//                   left edge at its middle height, for a scrubber),
//                   "away" and "release_away" (the pointer goes to, or lets go at, an empty
//                   corner of the window), "key" (Return, Enter, Tab, Backtab, Space, Escape,
//                   Left, Right, Up, Down, F, M),
//                   "eval", "wait_ms", and "shots"
//                   (a number of pictures, with "every_ms" and optionally "around": objectName
//                   and "pad"), saved as <name>.f000.png and so on for a short recording.
//                   Where an action takes an objectName, "text=Play" names the visible
//                   button whose words are "Play", for buttons that have no objectName.
//                   A step with "do" is not measured for smoothness unless it says
//                   "frames": true, because taking pictures stalls the drawing. Its wait_for
//                   is counted from the end of the actions, and "actions_ms" says how long
//                   they took. A step may take at most 400 pictures.
//                   A step may also have "record": an object of names and QML expressions.
//                   Each expression is worked out once the step has settled, just before its
//                   picture, and its value is saved under "recorded" in the step's result: a
//                   scroll position, a count, anything that turns into JSON.
//   --person-profile-id  the id (a UUID) of the sample person's active profile, kept with the
//                   sign-in for this server as the app keeps it at sign-in. Pages that act for
//                   one's own profile read it. Not with --signed-out.
//   --stay          keep the app open after the plan has run.
//   --size          window size for the plan, for example 1280x720.
//   --fence-check   Windows only: test the fence, say whether it holds, and end.

#include <QByteArray>
#include <QCoreApplication>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QJSValue>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QList>
#include <QMap>
#include <QNetworkAccessManager>
#include <QNetworkProxy>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QObject>
#include <QProcessEnvironment>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQmlExpression>
#include <QQuickItem>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QScreen>
#include <QSet>
#include <QSettings>
#include <QString>
#include <QStringList>
#include <QTcpSocket>
#include <QTimer>
#include <QUrl>
#include <QVariant>
#include <QWindow>
#include <QtTest/qtestkeyboard.h>
#include <QtTest/qtestmouse.h>

#include <algorithm>
#include <cerrno>
#include <cmath>
#include <cstdio>
#include <functional>
#include <initializer_list>
#include <memory>

#ifdef Q_OS_UNIX
#include <arpa/inet.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

#ifdef Q_OS_WIN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <netfw.h>
#include <objbase.h>
#include <oleauto.h>
#include <psapi.h>
#include <atomic>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <QStandardPaths>
#endif

#include "ClientApplication.h"
#include "backend/CredentialStore.h"
#include "backend/ServerDiscovery.h"
#include "backend/ServerListModel.h"

namespace {

constexpr int kRealServerPort = 44301;
const char kSampleAccessToken[] = "standin-access-token-sam";
const char kMarkerFile[] = ".elixir-client-preview";
// The name SessionManager keeps the renewal key under (kRefreshTokenService in
// src/backend/SessionManager.cpp). The two must stay the same, or a kept sign-in is not found.
const char kRefreshTokenService[] = "com.elixir.media.auth.refresh-token.v1";

// Sign-in secrets for this run only. Nothing is written anywhere.
class MemoryCredentialStore final : public CredentialStore {
public:
  CredentialReadResult read(const QString &service,
                            const QString &account) override {
    const auto found = m_values.constFind(service + '\n' + account);
    if (found == m_values.cend()) {
      return {CredentialStoreStatus::NotFound, QString(), QString()};
    }
    return {CredentialStoreStatus::Success, found.value(), QString()};
  }
  CredentialStoreStatus write(const QString &service, const QString &account,
                              const QString &value, QString *) override {
    m_values.insert(service + '\n' + account, value);
    return CredentialStoreStatus::Success;
  }
  CredentialStoreStatus remove(const QString &service, const QString &account,
                               QString *) override {
    m_values.remove(service + '\n' + account);
    return CredentialStoreStatus::Success;
  }
  // Process-local storage for a development run. This says nothing about the OS vault.
  bool isSecure() const override { return true; }

private:
  QMap<QString, QString> m_values;
};

// The sandbox already stops the browser from being opened. This makes the refusal visible
// in the output instead of silent.
class UrlRefuser final : public QObject {
  Q_OBJECT
public:
  using QObject::QObject;
public slots:
  void refuse(const QUrl &url) {
    std::fprintf(stderr, "preview: did not open %s in the browser\n",
                 qPrintable(url.toString(QUrl::RemoveQuery | QUrl::RemoveUserInfo)));
  }
};

struct Step {
  QString name;
  QString eval;
  QString waitFor;
  int settleMs = 800;
  int timeoutMs = 8000;
  bool capture = true;
  bool frames = true;
  QJsonArray actions;
  QJsonObject record;
};

struct HomeServer {
  QString name;
  QString address;
};

struct Config {
  QUrl server;
  QString root;
  bool signedOut = false;
  QString keptSignIn;
  QString email;
  QList<HomeServer> homeServers;
  int homeServersAfterMs = 0;
  bool keptClassicLook = false;
  bool stay = false;
  QString captureDir;
  QList<Step> steps;
  int width = 0;
  int height = 0;
} g;

QElapsedTimer g_clock;
QJsonObject g_timings;
QJsonArray g_stepResults;
bool g_finished = false;
int g_failedSteps = 0;
QTimer *g_deadline = nullptr;
double g_frameIntervalMs = 1000.0 / 60.0;
const char kAfterThePlan[] = "after-the-plan";

// Smoothness. While a step runs, the window is asked to draw again as soon as each frame is
// shown, and the gap between one frame and the next is recorded on the app's main thread. A
// smooth app shows a gap of one screen refresh (16.7 ms at 60 Hz). A longer gap means the app
// was too busy to draw. Asking for a redraw after every frame is itself extra work, so these
// figures are for comparing one build with another on the same computer, not absolutes.
struct FrameMeter {
  bool running = false;
  qint64 started = 0;
  qint64 last = 0;
  QList<qint64> gaps; // nanoseconds
  QList<qint64> ends; // when each gap ended, nanoseconds since the meter started
} g_meter;

void startMeter(QQuickWindow *window) {
  g_meter.gaps.clear();
  g_meter.ends.clear();
  g_meter.last = g_clock.nsecsElapsed();
  g_meter.started = g_meter.last;
  g_meter.running = true;
  window->update();
}

void stopMeter(QJsonObject *result) {
  g_meter.running = false;
  const double interval = g_frameIntervalMs * 1000000.0;
  const qint64 tail = g_clock.nsecsElapsed() - g_meter.last;
  QList<qint64> gaps = g_meter.gaps;
  QList<qint64> ends = g_meter.ends;
  const int drawn = int(gaps.size());
  // The time since the last frame counts as a gap when it is already late, or when nothing
  // was drawn at all: a freeze that outlasts the step must show up as the worst result.
  if (gaps.isEmpty() || tail > 1.5 * interval) {
    gaps.append(tail);
    ends.append(g_clock.nsecsElapsed() - g_meter.started);
  }
  const auto milliseconds = [](qint64 nanoseconds) {
    return qRound(nanoseconds / 100000.0) / 10.0;
  };
  // The late gaps in the order they happened, with when each ended, counted from the start of
  // the step. Says what the app was doing when it was too busy to draw. The first twelve.
  QJsonArray lateGaps;
  for (int i = 0; i < gaps.size() && i < ends.size() && lateGaps.size() < 12; ++i) {
    if (gaps.at(i) > 1.5 * interval) {
      lateGaps.append(QJsonObject{{"ended_at_ms", milliseconds(ends.at(i))},
                                  {"gap_ms", milliseconds(gaps.at(i))}});
    }
  }
  std::sort(gaps.begin(), gaps.end());
  int late = 0;
  int over100 = 0;
  qint64 missed = 0;
  for (const qint64 gap : gaps) {
    if (gap > 1.5 * interval) {
      ++late;
      missed += qMax<qint64>(0, std::llround(gap / interval) - 1);
    }
    over100 += gap > 100000000 ? 1 : 0;
  }
  result->insert("frames",
                 QJsonObject{{"drawn", drawn},
                             {"median_ms", milliseconds(gaps.at(gaps.size() / 2))},
                             {"p95_ms", milliseconds(gaps.at(
                                            qMin(gaps.size() - 1, gaps.size() * 95 / 100)))},
                             {"longest_ms", milliseconds(gaps.last())},
                             {"late_gaps", late},
                             {"missed_frames", int(missed)},
                             {"over_100ms", over100},
                             {"late", lateGaps},
                             {"tail_ms", milliseconds(tail)}});
}

int fail(const char *message) {
  std::fprintf(stderr, "preview: %s\n", message);
  return 2;
}

#ifdef Q_OS_UNIX
bool denied(int error) { return error == EPERM || error == EACCES; }

// True when the operating system refuses to let a TCP connection to this address start.
// "Connection refused", "in progress" and success all mean the attempt was let out.
bool tcpIsDenied(int family, const sockaddr *address, socklen_t length) {
  const int fd = ::socket(family, SOCK_STREAM, 0);
  if (fd < 0) {
    // No such kind of address on this computer: nothing can leave that way either.
    return denied(errno) || errno == EAFNOSUPPORT || errno == EPROTONOSUPPORT;
  }
  ::fcntl(fd, F_SETFL, ::fcntl(fd, F_GETFL, 0) | O_NONBLOCK);
  const int result = ::connect(fd, address, length);
  const int error = errno;
  ::close(fd);
  return result != 0 && denied(error);
}

bool udpIsDenied(const sockaddr_in &address) {
  const int fd = ::socket(AF_INET, SOCK_DGRAM, 0);
  if (fd < 0) {
    return denied(errno);
  }
  const char byte = 0;
  const ssize_t sent = ::sendto(fd, &byte, 1, 0, reinterpret_cast<const sockaddr *>(&address),
                                sizeof address);
  const int error = errno;
  ::close(fd);
  return sent < 0 && denied(error);
}

bool listeningIsDenied() {
  const int fd = ::socket(AF_INET, SOCK_STREAM, 0);
  if (fd < 0) {
    return denied(errno);
  }
  sockaddr_in address{};
  address.sin_family = AF_INET;
  address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  address.sin_port = 0;
  const bool refused =
      (::bind(fd, reinterpret_cast<sockaddr *>(&address), sizeof address) != 0 ||
       ::listen(fd, 1) != 0) &&
      denied(errno);
  ::close(fd);
  return refused;
}
#endif

#ifdef Q_OS_WIN
// The answer Windows gives when a firewall rule blocks this program: "access denied". Only
// this counts. A timeout, a refusal by the other end, "unreachable" and success all mean the
// attempt was let out, or may have been.
bool deniedBySystem(int error) { return error == WSAEACCES; }

// True when the system refuses this program a TCP connection to the address. The answer may
// come at once or a moment after the attempt has begun, so it is waited for, up to two seconds.
// The socket error seen is put in *seen (0 when the connection was made).
bool tcpIsDeniedBySystem(int family, const sockaddr *address, int length, int *seen) {
  const SOCKET handle = ::socket(family, SOCK_STREAM, IPPROTO_TCP);
  if (handle == INVALID_SOCKET) {
    *seen = ::WSAGetLastError();
    // No such kind of address on this computer: nothing can leave that way either.
    return deniedBySystem(*seen) || *seen == WSAEAFNOSUPPORT || *seen == WSAEPROTONOSUPPORT;
  }
  u_long nonBlocking = 1;
  ::ioctlsocket(handle, FIONBIO, &nonBlocking);
  int error = 0;
  if (::connect(handle, address, length) != 0) {
    error = ::WSAGetLastError();
    if (error == WSAEWOULDBLOCK) {
      fd_set writable;
      fd_set failed;
      FD_ZERO(&writable);
      FD_ZERO(&failed);
      FD_SET(handle, &writable);
      FD_SET(handle, &failed);
      timeval wait{2, 0};
      const int ready = ::select(0, nullptr, &writable, &failed, &wait);
      if (ready > 0) {
        int value = 0;
        int size = int(sizeof value);
        ::getsockopt(handle, SOL_SOCKET, SO_ERROR, reinterpret_cast<char *>(&value), &size);
        error = value;
      } else {
        // Still on its way after two seconds: the system let it out.
        error = WSAETIMEDOUT;
      }
    }
  }
  ::closesocket(handle);
  *seen = error;
  return deniedBySystem(error);
}

// A blocked UDP send is dropped by Windows without a word, so the program cannot see the
// system refuse one. What it can read is the firewall's own settings: true when the firewall
// is on in every network profile in use, with no network left out, and holds an enabled rule
// that blocks this program file's outgoing traffic over every protocol, to every address, in
// every profile, for every user. Together with the TCP refusals the program does see, this
// shows that the rule is in force for this program and that it covers UDP as well.
QString bstrText(BSTR text) {
  return text ? QString::fromWCharArray(text, int(::SysStringLen(text))) : QString();
}

QString samePath(const QString &path) {
  wchar_t expanded[32768] = {};
  const DWORD length = ::ExpandEnvironmentStringsW(
      reinterpret_cast<const wchar_t *>(path.utf16()), expanded, 32768);
  const QString full = length > 0 && length <= 32768 ? QString::fromWCharArray(expanded) : path;
  return QDir::cleanPath(QDir::fromNativeSeparators(full.trimmed())).toLower();
}

bool ruleCoversEverything(INetFwRule *rule, const QString &self) {
  VARIANT_BOOL enabled = VARIANT_FALSE;
  NET_FW_RULE_DIRECTION direction = NET_FW_RULE_DIR_IN;
  NET_FW_ACTION action = NET_FW_ACTION_ALLOW;
  long protocol = 0;
  long profiles = 0;
  if (FAILED(rule->get_Enabled(&enabled)) || enabled != VARIANT_TRUE ||
      FAILED(rule->get_Direction(&direction)) || direction != NET_FW_RULE_DIR_OUT ||
      FAILED(rule->get_Action(&action)) || action != NET_FW_ACTION_BLOCK ||
      FAILED(rule->get_Protocol(&protocol)) || protocol != NET_FW_IP_PROTOCOL_ANY ||
      FAILED(rule->get_Profiles(&profiles)) || profiles != NET_FW_PROFILE2_ALL) {
    return false;
  }
  // Each text is read first and then looked at: the call must happen before its result is used.
  const auto text = [](const std::function<HRESULT(BSTR *)> &read) {
    BSTR value = nullptr;
    const HRESULT result = read(&value);
    const QString out = SUCCEEDED(result) ? bstrText(value) : QStringLiteral("(unreadable)");
    ::SysFreeString(value);
    return out;
  };
  if (samePath(text([rule](BSTR *v) { return rule->get_ApplicationName(v); })) != self ||
      text([rule](BSTR *v) { return rule->get_RemoteAddresses(v); }) != QLatin1String("*") ||
      text([rule](BSTR *v) { return rule->get_LocalAddresses(v); }) != QLatin1String("*") ||
      text([rule](BSTR *v) { return rule->get_InterfaceTypes(v); }) != QLatin1String("All") ||
      !text([rule](BSTR *v) { return rule->get_ServiceName(v); }).isEmpty()) {
    return false;
  }
  VARIANT interfaces;
  ::VariantInit(&interfaces);
  const bool everyInterface = SUCCEEDED(rule->get_Interfaces(&interfaces)) &&
                              (interfaces.vt == VT_EMPTY || interfaces.vt == VT_NULL);
  ::VariantClear(&interfaces);
  if (!everyInterface) {
    return false;
  }
  // A rule kept to some users or to an app package does not cover this program for everyone.
  INetFwRule3 *more = nullptr;
  if (SUCCEEDED(rule->QueryInterface(__uuidof(INetFwRule3), reinterpret_cast<void **>(&more)))) {
    const bool forEveryone =
        text([more](BSTR *v) { return more->get_LocalUserAuthorizedList(v); }).isEmpty();
    const bool noPackage =
        text([more](BSTR *v) { return more->get_LocalAppPackageId(v); }).isEmpty();
    more->Release();
    if (!forEveryone || !noPackage) {
      return false;
    }
  }
  return true;
}

bool firewallBlocksThisProgram() {
  wchar_t own[32768] = {};
  const DWORD length = ::GetModuleFileNameW(nullptr, own, 32768);
  if (length == 0 || length >= 32768) {
    return false;
  }
  const QString self = samePath(QString::fromWCharArray(own, int(length)));
  const HRESULT started = ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  bool covered = false;
  INetFwPolicy2 *policy = nullptr;
  if (SUCCEEDED(::CoCreateInstance(__uuidof(NetFwPolicy2), nullptr, CLSCTX_INPROC_SERVER,
                                   __uuidof(INetFwPolicy2), reinterpret_cast<void **>(&policy)))) {
    // The rules kept on this computer must be the ones in force: not overridden by a policy set
    // from elsewhere. (A block on incoming connections only leaves outgoing rules as they are.)
    NET_FW_MODIFY_STATE localRules = NET_FW_MODIFY_STATE_GP_OVERRIDE;
    long inUse = 0;
    bool on = SUCCEEDED(policy->get_LocalPolicyModifyState(&localRules)) &&
              (localRules == NET_FW_MODIFY_STATE_OK ||
               localRules == NET_FW_MODIFY_STATE_INBOUND_BLOCKED) &&
              SUCCEEDED(policy->get_CurrentProfileTypes(&inUse)) && inUse != 0;
    for (const NET_FW_PROFILE_TYPE2 profile :
         {NET_FW_PROFILE2_DOMAIN, NET_FW_PROFILE2_PRIVATE, NET_FW_PROFILE2_PUBLIC}) {
      if (!on || !(inUse & profile)) {
        continue;
      }
      VARIANT_BOOL enabled = VARIANT_FALSE;
      VARIANT leftOut;
      ::VariantInit(&leftOut);
      on = SUCCEEDED(policy->get_FirewallEnabled(profile, &enabled)) && enabled == VARIANT_TRUE &&
           SUCCEEDED(policy->get_ExcludedInterfaces(profile, &leftOut)) &&
           (leftOut.vt == VT_EMPTY || leftOut.vt == VT_NULL ||
            ((leftOut.vt & VT_ARRAY) && leftOut.parray && leftOut.parray->rgsabound[0].cElements == 0));
      ::VariantClear(&leftOut);
    }
    INetFwRules *rules = nullptr;
    if (on && SUCCEEDED(policy->get_Rules(&rules))) {
      IUnknown *listing = nullptr;
      if (SUCCEEDED(rules->get__NewEnum(&listing))) {
        IEnumVARIANT *items = nullptr;
        if (SUCCEEDED(listing->QueryInterface(__uuidof(IEnumVARIANT),
                                              reinterpret_cast<void **>(&items)))) {
          VARIANT item;
          ::VariantInit(&item);
          ULONG fetched = 0;
          while (!covered && items->Next(1, &item, &fetched) == S_OK && fetched == 1) {
            INetFwRule *rule = nullptr;
            if (item.vt == VT_DISPATCH && item.pdispVal &&
                SUCCEEDED(item.pdispVal->QueryInterface(__uuidof(INetFwRule),
                                                        reinterpret_cast<void **>(&rule)))) {
              covered = ruleCoversEverything(rule, self);
              rule->Release();
            }
            ::VariantClear(&item);
          }
          items->Release();
        }
        listing->Release();
      }
      rules->Release();
    }
    policy->Release();
  }
  if (SUCCEEDED(started)) {
    ::CoUninitialize();
  }
  return covered;
}

// The video player starts the first of these it finds when it is asked to play an address it
// cannot open itself. A program it starts is not covered by the firewall rule, which names
// this program file only. SearchPathW looks where starting it by name would look: this
// program's folder, the current folder, the system's folders and PATH.
QString videoHelperFound() {
  for (const wchar_t *name : {L"yt-dlp.exe", L"yt-dlp_x86.exe", L"youtube-dl.exe"}) {
    wchar_t found[MAX_PATH + 1] = {};
    if (::SearchPathW(nullptr, name, nullptr, MAX_PATH, found, nullptr) > 0) {
      return QString::fromWCharArray(found);
    }
  }
  return {};
}

// The video player's settings file that the player library reads each time a player starts
// (MpvQt: <the config folder>/mpvqt/mpvqt.conf, worked out once the app has named itself).
// It could point the player at a proxy or have it start another program, so the preview does
// not run while it exists. Both places Qt may give for the config folder are looked at.
QString videoSettingsFile() {
  QCoreApplication::setOrganizationName(QStringLiteral("ElixirMedia"));
  QCoreApplication::setApplicationName(QStringLiteral("Elixir"));
  const QStringList folders{QStandardPaths::writableLocation(QStandardPaths::ConfigLocation),
                            QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)};
  QCoreApplication::setOrganizationName(QString());
  QCoreApplication::setApplicationName(QString());
  for (const QString &folder : folders) {
    const QString file = folder + QStringLiteral("/mpvqt/mpvqt.conf");
    if (!folder.isEmpty() && QFileInfo::exists(file)) {
      return file;
    }
  }
  return {};
}

// A crash must not start the system's crash reporter, a program outside the fence that may
// send a report away: the process ends at once instead, and abort() neither reports nor shows
// a message box.
LONG WINAPI endWithoutReport(EXCEPTION_POINTERS *) {
  ::TerminateProcess(::GetCurrentProcess(), 9);
  return EXCEPTION_EXECUTE_HANDLER;
}

void noCrashReports() {
  ::SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX | SEM_NOOPENFILEERRORBOX);
  ::SetUnhandledExceptionFilter(endWithoutReport);
  _set_abort_behavior(0, _WRITE_ABORT_MSG | _CALL_REPORTFAULT);
}

// Name lookups. Windows looks names up in a system service of its own, which the firewall
// rule does not cover, so a name this program were asked to reach would leave the computer as
// a lookup, though the connection after it is blocked. So the program answers every lookup of
// a name itself, with "no such host", before the system is asked. It replaces the lookup
// functions of the system's socket and name libraries twice over: in the import table of every
// library already loaded, and in the socket and name libraries' own lists of what they offer,
// which is where a library loaded later, or a function asked for by name, finds them. An
// address written as numbers is still made into an address, which needs no lookup.
namespace names {

using GetAddrInfoA = INT(WSAAPI *)(PCSTR, PCSTR, const ADDRINFOA *, PADDRINFOA *);
using GetAddrInfoW = INT(WSAAPI *)(PCWSTR, PCWSTR, const ADDRINFOW *, PADDRINFOW *);
using GetAddrInfoExA = INT(WSAAPI *)(PCSTR, PCSTR, DWORD, LPGUID, const ADDRINFOEXA *,
                                     PADDRINFOEXA *, timeval *, LPOVERLAPPED,
                                     LPLOOKUPSERVICE_COMPLETION_ROUTINE, LPHANDLE);
using GetAddrInfoExW = INT(WSAAPI *)(PCWSTR, PCWSTR, DWORD, LPGUID, const ADDRINFOEXW *,
                                     PADDRINFOEXW *, timeval *, LPOVERLAPPED,
                                     LPLOOKUPSERVICE_COMPLETION_ROUTINE, LPHANDLE);
using GetNameInfoA = INT(WSAAPI *)(const SOCKADDR *, socklen_t, PCHAR, DWORD, PCHAR, DWORD, INT);
using GetNameInfoW = INT(WSAAPI *)(const SOCKADDR *, socklen_t, PWCHAR, DWORD, PWCHAR, DWORD, INT);
using GetHostByName = hostent *(WSAAPI *)(const char *);
using LookupBeginA = INT(WSAAPI *)(LPWSAQUERYSETA, DWORD, LPHANDLE);
using LookupBeginW = INT(WSAAPI *)(LPWSAQUERYSETW, DWORD, LPHANDLE);

GetAddrInfoA realGetAddrInfoA = nullptr;
GetAddrInfoW realGetAddrInfoW = nullptr;
GetAddrInfoExA realGetAddrInfoExA = nullptr;
GetAddrInfoExW realGetAddrInfoExW = nullptr;
GetNameInfoA realGetNameInfoA = nullptr;
GetNameInfoW realGetNameInfoW = nullptr;
GetHostByName realGetHostByName = nullptr;
LookupBeginA realLookupBeginA = nullptr;
LookupBeginW realLookupBeginW = nullptr;

// How many lookups of a name were refused; the fence test sees its own refusal counted here.
std::atomic<int> refused{0};

// Whether the text is an address written as numbers: asked of the system with the flag that
// forbids a lookup, so the question itself never leaves the computer.
bool isAddressA(PCSTR text) {
  ADDRINFOA hints{};
  hints.ai_flags = AI_NUMERICHOST;
  PADDRINFOA found = nullptr;
  if (!realGetAddrInfoA || realGetAddrInfoA(text, nullptr, &hints, &found) != 0) {
    return false;
  }
  ::freeaddrinfo(found);
  return true;
}

bool isAddressW(PCWSTR text) {
  ADDRINFOW hints{};
  hints.ai_flags = AI_NUMERICHOST;
  PADDRINFOW found = nullptr;
  if (!realGetAddrInfoW || realGetAddrInfoW(text, nullptr, &hints, &found) != 0) {
    return false;
  }
  ::FreeAddrInfoW(found);
  return true;
}

int refuse() {
  refused.fetch_add(1);
  ::WSASetLastError(WSAHOST_NOT_FOUND);
  return WSAHOST_NOT_FOUND;
}

INT WSAAPI getAddrInfoA(PCSTR node, PCSTR service, const ADDRINFOA *hints, PADDRINFOA *out) {
  if (node && !isAddressA(node)) {
    if (out) *out = nullptr;
    return refuse();
  }
  return realGetAddrInfoA(node, service, hints, out);
}

INT WSAAPI getAddrInfoW(PCWSTR node, PCWSTR service, const ADDRINFOW *hints, PADDRINFOW *out) {
  if (node && !isAddressW(node)) {
    if (out) *out = nullptr;
    return refuse();
  }
  return realGetAddrInfoW(node, service, hints, out);
}

INT WSAAPI getAddrInfoExA(PCSTR node, PCSTR service, DWORD space, LPGUID provider,
                          const ADDRINFOEXA *hints, PADDRINFOEXA *out, timeval *wait,
                          LPOVERLAPPED overlapped, LPLOOKUPSERVICE_COMPLETION_ROUTINE done,
                          LPHANDLE cancel) {
  if (node && !isAddressA(node)) {
    if (out) *out = nullptr;
    return refuse();
  }
  return realGetAddrInfoExA(node, service, space, provider, hints, out, wait, overlapped, done,
                            cancel);
}

INT WSAAPI getAddrInfoExW(PCWSTR node, PCWSTR service, DWORD space, LPGUID provider,
                          const ADDRINFOEXW *hints, PADDRINFOEXW *out, timeval *wait,
                          LPOVERLAPPED overlapped, LPLOOKUPSERVICE_COMPLETION_ROUTINE done,
                          LPHANDLE cancel) {
  if (node && !isAddressW(node)) {
    if (out) *out = nullptr;
    return refuse();
  }
  return realGetAddrInfoExW(node, service, space, provider, hints, out, wait, overlapped, done,
                            cancel);
}

// Finding the name of an address is a lookup too: only the address written as numbers is given.
INT WSAAPI getNameInfoA(const SOCKADDR *address, socklen_t length, PCHAR host, DWORD hostSize,
                        PCHAR service, DWORD serviceSize, INT flags) {
  return realGetNameInfoA(address, length, host, hostSize, service, serviceSize,
                          flags | NI_NUMERICHOST);
}

INT WSAAPI getNameInfoW(const SOCKADDR *address, socklen_t length, PWCHAR host, DWORD hostSize,
                        PWCHAR service, DWORD serviceSize, INT flags) {
  return realGetNameInfoW(address, length, host, hostSize, service, serviceSize,
                          flags | NI_NUMERICHOST);
}

hostent *WSAAPI getHostByName(const char *name) {
  if (name && isAddressA(name)) {
    return realGetHostByName(name);
  }
  refuse();
  return nullptr;
}

hostent *WSAAPI getHostByAddr(const char *, int, int) {
  refuse();
  return nullptr;
}

HANDLE WSAAPI asyncGetHostByName(HWND, u_int, const char *, char *, int) {
  refuse();
  return nullptr;
}

HANDLE WSAAPI asyncGetHostByAddr(HWND, u_int, const char *, int, int, char *, int) {
  refuse();
  return nullptr;
}

// The older way into the system's name services. Only the network-location service (what kind
// of network this is, answered on this computer) is let through.
INT WSAAPI lookupBeginA(LPWSAQUERYSETA query, DWORD flags, LPHANDLE lookup) {
  if (query && query->dwNameSpace == NS_NLA) {
    return realLookupBeginA(query, flags, lookup);
  }
  refuse();
  ::WSASetLastError(WSASERVICE_NOT_FOUND);
  return SOCKET_ERROR;
}

INT WSAAPI lookupBeginW(LPWSAQUERYSETW query, DWORD flags, LPHANDLE lookup) {
  if (query && query->dwNameSpace == NS_NLA) {
    return realLookupBeginW(query, flags, lookup);
  }
  refuse();
  ::WSASetLastError(WSASERVICE_NOT_FOUND);
  return SOCKET_ERROR;
}

// The name library's own questions (by name, by service, and on the local network) are
// refused whole: the preview has no use for them.
LONG WINAPI dnsQuery(const void *, WORD, DWORD, void *, void **results, void **) {
  if (results) *results = nullptr;
  refuse();
  return DNS_ERROR_RCODE_NAME_ERROR;
}

LONG WINAPI dnsThree(void *, void *, void *) {
  refuse();
  return DNS_ERROR_RCODE_NAME_ERROR;
}

LONG WINAPI dnsTwo(void *, void *) {
  refuse();
  return DNS_ERROR_RCODE_NAME_ERROR;
}

struct Swap {
  const wchar_t *library;
  const char *name;
  void *replacement;
  void **real;        // where the system's own function is kept for the replacement, if it uses it
  void *original = nullptr;
  void *stub = nullptr;
};

Swap swaps[] = {
    {L"ws2_32.dll", "getaddrinfo", reinterpret_cast<void *>(&getAddrInfoA),
     reinterpret_cast<void **>(&realGetAddrInfoA)},
    {L"ws2_32.dll", "GetAddrInfoW", reinterpret_cast<void *>(&getAddrInfoW),
     reinterpret_cast<void **>(&realGetAddrInfoW)},
    {L"ws2_32.dll", "GetAddrInfoExA", reinterpret_cast<void *>(&getAddrInfoExA),
     reinterpret_cast<void **>(&realGetAddrInfoExA)},
    {L"ws2_32.dll", "GetAddrInfoExW", reinterpret_cast<void *>(&getAddrInfoExW),
     reinterpret_cast<void **>(&realGetAddrInfoExW)},
    {L"ws2_32.dll", "getnameinfo", reinterpret_cast<void *>(&getNameInfoA),
     reinterpret_cast<void **>(&realGetNameInfoA)},
    {L"ws2_32.dll", "GetNameInfoW", reinterpret_cast<void *>(&getNameInfoW),
     reinterpret_cast<void **>(&realGetNameInfoW)},
    {L"ws2_32.dll", "gethostbyname", reinterpret_cast<void *>(&getHostByName),
     reinterpret_cast<void **>(&realGetHostByName)},
    {L"ws2_32.dll", "gethostbyaddr", reinterpret_cast<void *>(&getHostByAddr), nullptr},
    {L"ws2_32.dll", "WSAAsyncGetHostByName", reinterpret_cast<void *>(&asyncGetHostByName),
     nullptr},
    {L"ws2_32.dll", "WSAAsyncGetHostByAddr", reinterpret_cast<void *>(&asyncGetHostByAddr),
     nullptr},
    {L"ws2_32.dll", "WSALookupServiceBeginA", reinterpret_cast<void *>(&lookupBeginA),
     reinterpret_cast<void **>(&realLookupBeginA)},
    {L"ws2_32.dll", "WSALookupServiceBeginW", reinterpret_cast<void *>(&lookupBeginW),
     reinterpret_cast<void **>(&realLookupBeginW)},
    {L"dnsapi.dll", "DnsQuery_A", reinterpret_cast<void *>(&dnsQuery), nullptr},
    {L"dnsapi.dll", "DnsQuery_W", reinterpret_cast<void *>(&dnsQuery), nullptr},
    {L"dnsapi.dll", "DnsQuery_UTF8", reinterpret_cast<void *>(&dnsQuery), nullptr},
    {L"dnsapi.dll", "DnsQueryEx", reinterpret_cast<void *>(&dnsThree), nullptr},
    {L"dnsapi.dll", "DnsQueryRaw", reinterpret_cast<void *>(&dnsTwo), nullptr},
    {L"dnsapi.dll", "DnsServiceBrowse", reinterpret_cast<void *>(&dnsTwo), nullptr},
    {L"dnsapi.dll", "DnsServiceResolve", reinterpret_cast<void *>(&dnsTwo), nullptr},
    {L"dnsapi.dll", "DnsServiceRegister", reinterpret_cast<void *>(&dnsTwo), nullptr},
    {L"dnsapi.dll", "DnsStartMulticastQuery", reinterpret_cast<void *>(&dnsTwo), nullptr},
};

// Why the replacement could not be made; empty when it was.
QString problem = QStringLiteral("the name lookups were never replaced");

const IMAGE_NT_HEADERS *headersOf(HMODULE module) {
  const auto base = reinterpret_cast<const unsigned char *>(module);
  const auto *dos = reinterpret_cast<const IMAGE_DOS_HEADER *>(base);
  if (!module || dos->e_magic != IMAGE_DOS_SIGNATURE) {
    return nullptr;
  }
  const auto *headers = reinterpret_cast<const IMAGE_NT_HEADERS *>(base + dos->e_lfanew);
  return headers->Signature == IMAGE_NT_SIGNATURE ? headers : nullptr;
}

// Writes into a page that is normally read only, and reads the value back.
template <typename T> bool writeInto(T *where, T value) {
  DWORD before = 0;
  if (!::VirtualProtect(where, sizeof(T), PAGE_READWRITE, &before)) {
    return false;
  }
  *where = value;
  DWORD unused = 0;
  ::VirtualProtect(where, sizeof(T), before, &unused);
  return *where == value;
}

#if defined(_M_X64)
// A jump to the replacement, placed above the library within reach of the library's own list
// (which holds distances from the library's start that must fit in 32 bits).
void *jumpNear(HMODULE module, void *target) {
  const IMAGE_NT_HEADERS *headers = headersOf(module);
  if (!headers) {
    return nullptr;
  }
  const auto base = reinterpret_cast<ULONG_PTR>(module);
  const ULONG_PTR grain = 0x10000;
  const ULONG_PTR last = base + 0xFFFF0000ULL;
  ULONG_PTR at = (base + headers->OptionalHeader.SizeOfImage + grain - 1) & ~(grain - 1);
  while (at < last) {
    MEMORY_BASIC_INFORMATION info{};
    if (::VirtualQuery(reinterpret_cast<void *>(at), &info, sizeof info) == 0) {
      return nullptr;
    }
    if (info.State == MEM_FREE) {
      auto *code = static_cast<unsigned char *>(::VirtualAlloc(
          reinterpret_cast<void *>(at), 4096, MEM_RESERVE | MEM_COMMIT, PAGE_EXECUTE_READWRITE));
      if (code) {
        // jmp qword ptr [rip+0], followed by the address.
        const unsigned char jump[6] = {0xFF, 0x25, 0x00, 0x00, 0x00, 0x00};
        std::memcpy(code, jump, sizeof jump);
        std::memcpy(code + sizeof jump, &target, sizeof target);
        DWORD unused = 0;
        ::VirtualProtect(code, 4096, PAGE_EXECUTE_READ, &unused);
        ::FlushInstructionCache(::GetCurrentProcess(), code, 4096);
        return code;
      }
    }
    at = (reinterpret_cast<ULONG_PTR>(info.BaseAddress) + info.RegionSize + grain - 1) &
         ~(grain - 1);
  }
  return nullptr;
}
#endif

// Points every entry of the library's list that names the function at the jump instead.
bool pointListAt(HMODULE module, void *function, void *jump) {
  const IMAGE_NT_HEADERS *headers = headersOf(module);
  if (!headers) {
    return false;
  }
  const IMAGE_DATA_DIRECTORY &directory =
      headers->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_EXPORT];
  if (directory.VirtualAddress == 0) {
    return false;
  }
  const auto base = reinterpret_cast<unsigned char *>(module);
  const auto *list = reinterpret_cast<const IMAGE_EXPORT_DIRECTORY *>(base + directory.VirtualAddress);
  auto *entries = reinterpret_cast<DWORD *>(base + list->AddressOfFunctions);
  const DWORD from = DWORD(static_cast<unsigned char *>(function) - base);
  const DWORD to = DWORD(static_cast<unsigned char *>(jump) - base);
  bool pointed = false;
  for (DWORD index = 0; index < list->NumberOfFunctions; ++index) {
    if (entries[index] == from) {
      if (!writeInto(&entries[index], to)) {
        return false;
      }
      pointed = true;
    }
  }
  return pointed;
}

// Puts the replacements into one table of addresses. Returns how many entries still hold one
// of the system's own lookup functions afterwards (none, when all went well).
int replaceInTable(ULONGLONG *entry) {
  int left = 0;
  for (; *entry != 0; ++entry) {
    for (const Swap &swap : swaps) {
      if (swap.original && *entry == reinterpret_cast<ULONGLONG>(swap.original) &&
          !writeInto(entry, reinterpret_cast<ULONGLONG>(swap.replacement))) {
        ++left;
      }
    }
  }
  return left;
}

// Every library loaded now: its import table and the table of what it loads only when first
// used. Returns how many entries still hold a system lookup function, or -1 when the loaded
// libraries could not be listed.
int replaceInLoadedLibraries() {
  std::vector<HMODULE> modules(1024);
  DWORD needed = 0;
  for (;;) {
    if (!::K32EnumProcessModules(::GetCurrentProcess(), modules.data(),
                                 DWORD(modules.size() * sizeof(HMODULE)), &needed)) {
      return -1;
    }
    if (needed <= modules.size() * sizeof(HMODULE)) {
      modules.resize(needed / sizeof(HMODULE));
      break;
    }
    modules.resize(needed / sizeof(HMODULE) + 64);
  }
  int left = 0;
  for (HMODULE module : modules) {
    const IMAGE_NT_HEADERS *headers = headersOf(module);
    if (!headers) {
      continue;
    }
    const auto base = reinterpret_cast<unsigned char *>(module);
    const IMAGE_DATA_DIRECTORY &imports =
        headers->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];
    if (imports.VirtualAddress != 0) {
      for (auto *item = reinterpret_cast<const IMAGE_IMPORT_DESCRIPTOR *>(base + imports.VirtualAddress);
           item->Name != 0; ++item) {
        left += replaceInTable(reinterpret_cast<ULONGLONG *>(base + item->FirstThunk));
      }
    }
    const IMAGE_DATA_DIRECTORY &later =
        headers->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_DELAY_IMPORT];
    if (later.VirtualAddress != 0) {
      for (auto *item = reinterpret_cast<const IMAGE_DELAYLOAD_DESCRIPTOR *>(base + later.VirtualAddress);
           item->DllNameRVA != 0; ++item) {
        if (item->Attributes.RvaBased && item->ImportAddressTableRVA != 0) {
          left += replaceInTable(reinterpret_cast<ULONGLONG *>(base + item->ImportAddressTableRVA));
        }
      }
    }
  }
  return left;
}

// Made once, first thing in main, before Qt loads anything of its own.
void replaceLookups() {
#if defined(_M_X64)
  for (Swap &swap : swaps) {
    const HMODULE library = ::LoadLibraryExW(swap.library, nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!library) {
      problem = QStringLiteral("the system's library %1 could not be loaded")
                    .arg(QString::fromWCharArray(swap.library));
      return;
    }
    void *function = reinterpret_cast<void *>(::GetProcAddress(library, swap.name));
    if (!function) {
      continue;   // This version of Windows has no such function, so nothing can call it.
    }
    HMODULE holder = nullptr;
    if (!::GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                                  GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                              static_cast<LPCWSTR>(function), &holder)) {
      problem = QStringLiteral("the library holding %1 was not found").arg(QLatin1String(swap.name));
      return;
    }
    swap.original = function;
    if (swap.real) {
      *swap.real = function;
    }
    swap.stub = jumpNear(holder, swap.replacement);
    if (!swap.stub || !pointListAt(holder, function, swap.stub)) {
      problem = QStringLiteral("%1 could not be replaced in its library's list")
                    .arg(QLatin1String(swap.name));
      return;
    }
  }
  if (replaceInLoadedLibraries() != 0) {
    problem = QStringLiteral("the name lookups could not be replaced in every loaded library");
    return;
  }
  problem.clear();
#else
  problem = QStringLiteral("name lookups can be refused on 64-bit x86 Windows only");
#endif
}

// The test, made with the fence test: every loaded library (those loaded since included) holds
// the replacements, the libraries' lists give them, and a lookup of a name that does not exist,
// made through the function the socket library's list now gives, comes to the refusal. When
// the first two hold, that lookup is refused here and never reaches the system.
bool lookupsRefused(QString *why) {
  if (!problem.isEmpty()) {
    *why = problem;
    return false;
  }
  if (replaceInLoadedLibraries() != 0) {
    *why = QStringLiteral("a loaded library still holds the system's own name lookup");
    return false;
  }
  for (const Swap &swap : swaps) {
    if (!swap.original) {
      continue;
    }
    const HMODULE library = ::GetModuleHandleW(swap.library);
    if (!library || reinterpret_cast<void *>(::GetProcAddress(library, swap.name)) != swap.stub) {
      *why = QStringLiteral("the system's list still gives its own %1").arg(QLatin1String(swap.name));
      return false;
    }
  }
  const HMODULE sockets = ::GetModuleHandleW(L"ws2_32.dll");
  const auto askA = reinterpret_cast<GetAddrInfoA>(::GetProcAddress(sockets, "getaddrinfo"));
  const auto askW = reinterpret_cast<GetAddrInfoW>(::GetProcAddress(sockets, "GetAddrInfoW"));
  const int before = refused.load();
  PADDRINFOA foundA = nullptr;
  PADDRINFOW foundW = nullptr;
  const bool refusedA = askA && askA("name-check.invalid", nullptr, nullptr, &foundA) == WSAHOST_NOT_FOUND;
  const bool refusedW = askW && askW(L"name-check.invalid", nullptr, nullptr, &foundW) == WSAHOST_NOT_FOUND;
  if (foundA) ::freeaddrinfo(foundA);
  if (foundW) ::FreeAddrInfoW(foundW);
  if (!refusedA || !refusedW || refused.load() - before != 2) {
    *why = QStringLiteral("a lookup of a name did not come to the program's refusal");
    return false;
  }
  return true;
}

}  // namespace names

// Every scheme an address may open another program with on this computer: each name under
// the system's classes that could be a scheme, and the drive letters (Windows reads "c:/..." as
// a file to start). Each gets the refusing handler, so no address reaches the shell.
QStringList schemesOfOtherPrograms() {
  QStringList schemes;
  for (char letter = 'a'; letter <= 'z'; ++letter) {
    schemes.append(QString(QLatin1Char(letter)));
  }
  schemes.append(QStringLiteral("qrc"));
  static const QRegularExpression scheme(QStringLiteral("^[A-Za-z][A-Za-z0-9+.-]*$"));
  // Room for the longest name the registry allows, so no name is passed over for its length.
  std::vector<wchar_t> name(32768);
  for (DWORD index = 0;; ++index) {
    DWORD length = DWORD(name.size());
    const LONG result = ::RegEnumKeyExW(HKEY_CLASSES_ROOT, index, name.data(), &length, nullptr,
                                        nullptr, nullptr, nullptr);
    if (result == ERROR_NO_MORE_ITEMS) {
      break;
    }
    if (result != ERROR_SUCCESS) {
      continue;
    }
    const QString key = QString::fromWCharArray(name.data(), int(length));
    if (scheme.match(key).hasMatch()) {
      schemes.append(key.toLower());
    }
  }
  return schemes;
}
#endif

// True only when the operating system stops this process from reaching anything but the
// stand-in. It tries two other ports on this computer (never the real server's), over both
// kinds of address and over UDP, then tries to listen, and last tries an address outside this
// computer. Every attempt must be refused by the system itself. Without the sandbox that
// preview.py sets up, the first attempt is let out, and the preview does not run.
bool networkIsFenced(int standinPort, QString *why) {
#ifdef Q_OS_UNIX
  QList<int> ports;
  for (const int candidate :
       {standinPort + 1, standinPort + 2, standinPort - 1, 47999, 47998}) {
    if (candidate > 1024 && candidate < 65536 && candidate != standinPort &&
        candidate != kRealServerPort && !ports.contains(candidate)) {
      ports.append(candidate);
    }
    if (ports.size() == 2) {
      break;
    }
  }
  for (const int port : ports) {
    sockaddr_in v4{};
    v4.sin_family = AF_INET;
    v4.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    v4.sin_port = htons(quint16(port));
    sockaddr_in6 v6{};
    v6.sin6_family = AF_INET6;
    v6.sin6_addr = in6addr_loopback;
    v6.sin6_port = htons(quint16(port));
    if (!tcpIsDenied(AF_INET, reinterpret_cast<sockaddr *>(&v4), sizeof v4) ||
        !tcpIsDenied(AF_INET6, reinterpret_cast<sockaddr *>(&v6), sizeof v6)) {
      *why = QStringLiteral("another port on this computer can be reached");
      return false;
    }
    if (!udpIsDenied(v4)) {
      *why = QStringLiteral("UDP can be sent");
      return false;
    }
  }
  if (!listeningIsDenied()) {
    *why = QStringLiteral("this process may listen for connections");
    return false;
  }
  // Only now, with this computer's own ports shown to be closed: one attempt at an outside
  // address. 192.0.2.1 is reserved for documentation and belongs to nobody.
  sockaddr_in outside{};
  outside.sin_family = AF_INET;
  outside.sin_port = htons(9);
  ::inet_pton(AF_INET, "192.0.2.1", &outside.sin_addr);
  if (!tcpIsDenied(AF_INET, reinterpret_cast<sockaddr *>(&outside), sizeof outside)) {
    *why = QStringLiteral("an address outside this computer can be reached");
    return false;
  }
  return true;
#elif defined(Q_OS_WIN)
  // Windows Firewall does not filter connections to this computer itself, so this computer's
  // own ports cannot be shown closed here. What is shown: the system refuses this program a TCP
  // connection to an address outside this computer, over IPv4 and over IPv6, and the
  // firewall's settings hold a rule that blocks this program file over every protocol (a
  // blocked UDP send cannot be seen: Windows drops it without a word). The addresses are
  // reserved for documentation and belong to nobody, and the test stops at the first attempt
  // that is let out, so without the rule one attempt leaves, as on other systems. Last, the
  // program's own refusal of name lookups must be in place everywhere (names::lookupsRefused).
  Q_UNUSED(standinPort);
  WSADATA started{};
  if (::WSAStartup(MAKEWORD(2, 2), &started) != 0) {
    *why = QStringLiteral("the network could not be tested");
    return false;
  }
  sockaddr_in outside4{};
  outside4.sin_family = AF_INET;
  outside4.sin_port = htons(9);
  ::inet_pton(AF_INET, "192.0.2.1", &outside4.sin_addr);
  sockaddr_in6 outside6{};
  outside6.sin6_family = AF_INET6;
  outside6.sin6_port = htons(9);
  ::inet_pton(AF_INET6, "2001:db8::1", &outside6.sin6_addr);
  const auto *v4 = reinterpret_cast<const sockaddr *>(&outside4);
  const auto *v6 = reinterpret_cast<const sockaddr *>(&outside6);
  struct Attempt {
    const char *what;
    int family;
    const sockaddr *address;
    int length;
  };
  const Attempt attempts[] = {
      {"over TCP and IPv4", AF_INET, v4, int(sizeof outside4)},
      {"over TCP and IPv6", AF_INET6, v6, int(sizeof outside6)},
  };
  bool fenced = true;
  for (const Attempt &attempt : attempts) {
    int seen = 0;
    if (!tcpIsDeniedBySystem(attempt.family, attempt.address, attempt.length, &seen)) {
      *why = QStringLiteral("an address outside this computer was not refused by the system %1 "
                            "(socket error %2)")
                 .arg(QLatin1String(attempt.what))
                 .arg(seen);
      fenced = false;
      break;
    }
  }
  ::WSACleanup();
  if (fenced && !firewallBlocksThisProgram()) {
    *why = QStringLiteral("the firewall's settings show no enabled rule that blocks this program "
                          "file over every protocol, to every address, in every network profile, "
                          "with the firewall on; without one, UDP is not shown to be fenced");
    fenced = false;
  }
  QString lookups;
  if (fenced && !names::lookupsRefused(&lookups)) {
    *why = QStringLiteral("a name could still be looked up through the system, which no firewall "
                          "rule covers (%1)")
               .arg(lookups);
    fenced = false;
  }
  return fenced;
#else
  Q_UNUSED(standinPort);
  *why = QStringLiteral("this system has no fence the preview knows how to test");
  return false;
#endif
}

// True only if the address is answered by the stand-in. Uses a plain blocking socket so it
// can run before the application object exists.
bool standinAnswers(const QUrl &server) {
  QTcpSocket socket;
  socket.setProxy(QNetworkProxy(QNetworkProxy::NoProxy));
  socket.connectToHost(server.host(), quint16(server.port()));
  if (!socket.waitForConnected(1500)) {
    return false;
  }
  const QByteArray request = "GET /__standin/state HTTP/1.0\r\nHost: " +
                             server.host().toUtf8() + ":" +
                             QByteArray::number(server.port()) +
                             "\r\nConnection: close\r\n\r\n";
  socket.write(request);
  if (!socket.waitForBytesWritten(1500)) {
    return false;
  }
  QByteArray answer;
  QElapsedTimer waited;
  waited.start();
  while (waited.elapsed() < 3000 && socket.state() != QAbstractSocket::UnconnectedState) {
    if (socket.waitForReadyRead(200)) {
      answer += socket.readAll();
    }
  }
  answer += socket.readAll();
  const QByteArray lower = answer.toLower();
  return lower.startsWith("http/1.") && lower.contains("x-elixir-standin: 1") &&
         answer.contains("\"scenario\"");
}

#ifdef Q_OS_UNIX
// True when the path is a real folder of this user, not a link to one, or does not exist.
bool realFolderOrAbsent(const QString &path) {
  struct stat status {};
  if (::lstat(QFile::encodeName(path).constData(), &status) != 0) {
    return errno == ENOENT;
  }
  return S_ISDIR(status.st_mode) && status.st_uid == ::getuid();
}

// True when the path is a real file of this user, not a link to one.
bool realFile(const QString &path) {
  struct stat status {};
  return ::lstat(QFile::encodeName(path).constData(), &status) == 0 &&
         S_ISREG(status.st_mode) && status.st_uid == ::getuid();
}
#else
bool realFolderOrAbsent(const QString &path) {
  const QFileInfo info(path);
  return !info.exists() || (info.isDir() && !info.isSymLink());
}
bool realFile(const QString &path) {
  const QFileInfo info(path);
  return info.isFile() && !info.isSymLink();
}
#endif

// The private folder is either new, or one an earlier preview run made (it holds a marker
// file and belongs to this user). An existing folder is never re-permissioned or adopted, and
// nothing in it may be a link that leads elsewhere.
bool preparePrivateRoot(QString *root, QString *why) {
  const QFileInfo info(*root);
  if (info.exists() || info.isSymLink()) {
#ifdef Q_OS_UNIX
    struct stat status {};
    if (::lstat(QFile::encodeName(*root).constData(), &status) != 0 ||
        !S_ISDIR(status.st_mode) || status.st_uid != ::getuid()) {
      *why = QStringLiteral("the private folder exists but is not a folder of this user");
      return false;
    }
#endif
    if (!realFile(*root + '/' + kMarkerFile)) {
      *why = QStringLiteral("the folder exists and was not made by the preview; name a new one");
      return false;
    }
  } else {
    if (!QDir().mkpath(*root)) {
      *why = QStringLiteral("the private folder could not be created");
      return false;
    }
#ifdef Q_OS_UNIX
    if (::chmod(QFile::encodeName(*root).constData(), 0700) != 0) {
      *why = QStringLiteral("the private folder could not be made private");
      return false;
    }
#endif
    QFile marker(*root + '/' + kMarkerFile);
    if (!marker.open(QIODevice::WriteOnly)) {
      *why = QStringLiteral("the private folder is not writable");
      return false;
    }
    marker.write("made by elixir-client-preview\n");
  }
  *root = QFileInfo(*root).canonicalFilePath();
  if (root->isEmpty()) {
    *why = QStringLiteral("the private folder could not be resolved");
    return false;
  }
  for (const char *name : {"settings", "log", "qmlcache"}) {
    if (!realFolderOrAbsent(*root + '/' + QLatin1String(name))) {
      *why = QStringLiteral("\"%1\" in the private folder is not a real folder")
                 .arg(QLatin1String(name));
      return false;
    }
  }
  return true;
}

// What is wrong with one action of a step's "do" list; empty when it is fine.
QString actionProblem(const QJsonValue &value) {
  if (!value.isObject()) {
    return QStringLiteral("an action is not an object");
  }
  const QJsonObject action = value.toObject();
  static const QStringList verbs{"activate", "focus", "set",   "hover",   "press",
                                 "release",  "click", "away",  "release_away",
                                 "key",      "eval",  "wait_ms", "shots"};
  static const QSet<QString> extras{"property", "value", "every_ms", "around", "pad", "at"};
  int found = 0;
  for (auto it = action.begin(); it != action.end(); ++it) {
    if (verbs.contains(it.key())) {
      ++found;
    } else if (!extras.contains(it.key())) {
      return QStringLiteral("an action has an unknown key \"%1\"").arg(it.key());
    }
  }
  if (found != 1) {
    return QStringLiteral("an action must have exactly one of: %1").arg(verbs.join(", "));
  }
  for (const char *text : {"focus", "set", "hover", "press", "release", "click", "key", "eval"}) {
    if (action.contains(QLatin1String(text)) && !action.value(QLatin1String(text)).isString()) {
      return QStringLiteral("\"%1\" must be text").arg(QLatin1String(text));
    }
  }
  if (action.contains("set") && !action.value("property").isString()) {
    return QStringLiteral("\"set\" needs a \"property\"");
  }
  for (const char *number : {"wait_ms", "shots", "every_ms", "pad"}) {
    const QJsonValue amount = action.value(QLatin1String(number));
    if (action.contains(QLatin1String(number)) &&
        (!amount.isDouble() || double(amount.toInt(-1)) != amount.toDouble())) {
      return QStringLiteral("\"%1\" must be a whole number").arg(QLatin1String(number));
    }
  }
  if (action.contains("around") && !action.value("around").isString()) {
    return QStringLiteral("\"around\" must be text");
  }
  if (action.contains("at")) {
    if (!action.contains("hover") && !action.contains("press") && !action.contains("release") &&
        !action.contains("click")) {
      return QStringLiteral("\"at\" goes only with hover, press, release or click");
    }
    const QJsonValue at = action.value("at");
    if (!at.isDouble() || at.toDouble() < 0 || at.toDouble() > 1) {
      return QStringLiteral("\"at\" must be a number from 0 to 1");
    }
  }
  const int waitMs = action.value("wait_ms").toInt(0);
  const int shots = action.value("shots").toInt(1);
  const int everyMs = action.value("every_ms").toInt(40);
  if (waitMs < 0 || waitMs > 20000 || shots < 1 || shots > 240 || everyMs < 10 || everyMs > 2000) {
    return QStringLiteral("an action's number is out of range");
  }
  static const QStringList keys{"Return", "Enter", "Tab",  "Backtab", "Space", "Escape",
                                "Left",   "Right", "Up",   "Down",    "F",     "M"};
  if (action.contains("key") && !keys.contains(action.value("key").toString())) {
    return QStringLiteral("\"key\" must be one of: %1").arg(keys.join(", "));
  }
  return {};
}

bool readPlan(const QString &path, QString *why) {
  QFile file(path);
  if (!file.open(QIODevice::ReadOnly)) {
    *why = QStringLiteral("the plan file could not be opened");
    return false;
  }
  QJsonParseError error;
  const QJsonDocument document = QJsonDocument::fromJson(file.readAll(), &error);
  if (error.error != QJsonParseError::NoError || !document.isArray()) {
    *why = QStringLiteral("the plan is not a JSON list");
    return false;
  }
  static const QRegularExpression safeName(
      QStringLiteral("^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$"));
  static const QSet<QString> known{"name",       "eval",    "wait_for", "settle_ms",
                                   "timeout_ms", "capture", "frames",   "do",
                                   "record"};
  QSet<QString> names;
  int number = 0;
  for (const QJsonValue &value : document.array()) {
    ++number;
    const QJsonObject object = value.toObject();
    const auto bad = [why, number](const QString &what) {
      *why = QStringLiteral("step %1: %2").arg(number).arg(what);
      return false;
    };
    if (!value.isObject()) {
      return bad(QStringLiteral("not an object"));
    }
    for (auto it = object.begin(); it != object.end(); ++it) {
      if (!known.contains(it.key())) {
        return bad(QStringLiteral("unknown key \"%1\"").arg(it.key()));
      }
    }
    for (const char *key : {"name", "eval", "wait_for"}) {
      if (object.contains(QLatin1String(key)) && !object.value(QLatin1String(key)).isString()) {
        return bad(QStringLiteral("\"%1\" must be text").arg(QLatin1String(key)));
      }
    }
    for (const char *key : {"settle_ms", "timeout_ms"}) {
      const QJsonValue amount = object.value(QLatin1String(key));
      if (object.contains(QLatin1String(key)) &&
          (!amount.isDouble() || double(amount.toInt(-1)) != amount.toDouble())) {
        return bad(QStringLiteral("\"%1\" must be a whole number").arg(QLatin1String(key)));
      }
    }
    for (const char *key : {"capture", "frames"}) {
      if (object.contains(QLatin1String(key)) && !object.value(QLatin1String(key)).isBool()) {
        return bad(QStringLiteral("\"%1\" must be true or false").arg(QLatin1String(key)));
      }
    }
    Step step;
    step.name = object.value("name").toString();
    step.eval = object.value("eval").toString();
    step.waitFor = object.value("wait_for").toString();
    step.settleMs = object.value("settle_ms").toInt(800);
    step.timeoutMs = object.value("timeout_ms").toInt(8000);
    step.capture = object.value("capture").toBool(true);
    // Taking pictures stalls the drawing, so a step with actions is measured only on request.
    step.frames = object.value("frames").toBool(!object.contains("do"));
    if (object.contains("do")) {
      if (!object.value("do").isArray()) {
        return bad(QStringLiteral("\"do\" must be a list of actions"));
      }
      step.actions = object.value("do").toArray();
      int pictures = 0;
      for (const QJsonValue &action : step.actions) {
        const QString problem = actionProblem(action);
        if (!problem.isEmpty()) {
          return bad(problem);
        }
        pictures += action.toObject().contains("shots") ? action.toObject().value("shots").toInt(1) : 0;
      }
      if (pictures > 400) {
        return bad(QStringLiteral("more than 400 pictures in one step"));
      }
    }
    if (object.contains("record")) {
      if (!object.value("record").isObject()) {
        return bad(QStringLiteral("\"record\" must be an object of names and expressions"));
      }
      step.record = object.value("record").toObject();
      for (auto it = step.record.begin(); it != step.record.end(); ++it) {
        if (!safeName.match(it.key()).hasMatch() || !it.value().isString()) {
          return bad(QStringLiteral("\"record\" needs plain names, each with an expression as text"));
        }
      }
    }
    if (!safeName.match(step.name).hasMatch() || step.name == QLatin1String(kAfterThePlan)) {
      return bad(QStringLiteral("the name is missing or not allowed"));
    }
    if (names.contains(step.name)) {
      return bad(QStringLiteral("the name \"%1\" is used twice").arg(step.name));
    }
    if (step.settleMs < 0 || step.settleMs > 60000 || step.timeoutMs < 0 ||
        step.timeoutMs > 120000) {
      return bad(QStringLiteral("a time is out of range"));
    }
    names.insert(step.name);
    g.steps.append(step);
  }
  if (g.steps.isEmpty()) {
    *why = QStringLiteral("the plan has no steps");
    return false;
  }
  return true;
}

void addError(QJsonObject *result, const QString &text) {
  QJsonArray errors = result->value("errors").toArray();
  errors.append(text);
  result->insert("errors", errors);
}

void writeTimings() {
  if (g.captureDir.isEmpty()) {
    return;
  }
  g_timings.insert("steps", g_stepResults);
  g_timings.insert("steps_planned", int(g.steps.size()));
  g_timings.insert("failed_steps", g_failedSteps);
  g_timings.insert("total_ms", g_clock.elapsed());
  QFile file(g.captureDir + "/timings.json");
  if (file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
    file.write(QJsonDocument(g_timings).toJson(QJsonDocument::Indented));
  }
}

void finish(int code) {
  if (g_finished) {
    return;
  }
  g_finished = true;
  if (g_deadline) {
    g_deadline->stop();
  }
  if (code == 0 && g_failedSteps > 0) {
    code = 7;
  }
  writeTimings();
  if (!g.stay || code != 0) {
    QCoreApplication::exit(code);
  }
}

QVariant evaluate(QQuickWindow *window, const QString &code, QString *error) {
  QQmlContext *context = qmlContext(window);
  if (!context) {
    *error = QStringLiteral("the window has no QML context");
    return {};
  }
  QQmlExpression expression(context, window, code);
  bool undefined = false;
  const QVariant value = expression.evaluate(&undefined);
  if (expression.hasError()) {
    *error = expression.error().toString();
  }
  return value;
}

void runStep(QQuickWindow *window, int index);
void runMarkedStep(QQuickWindow *window, int index, bool marked);

// Writes a named line into the stand-in's request log, then carries on. Waiting for the
// answer keeps the line ahead of the requests the step itself causes.
void markStep(QQuickWindow *window, const QString &name, std::function<void(bool)> then) {
  static QNetworkAccessManager *manager = nullptr;
  if (!manager) {
    manager = new QNetworkAccessManager(window);
  }
  QNetworkRequest request(
      QUrl(QStringLiteral("http://127.0.0.1:%1/__standin/mark").arg(g.server.port())));
  request.setHeader(QNetworkRequest::ContentTypeHeader, "application/json");
  request.setTransferTimeout(2000);
  QNetworkReply *reply = manager->post(
      request, QJsonDocument(QJsonObject{{"name", name}}).toJson(QJsonDocument::Compact));
  QObject::connect(reply, &QNetworkReply::finished, window, [reply, then]() {
    const bool marked = reply->error() == QNetworkReply::NoError;
    reply->deleteLater();
    then(marked);
  });
}

void settleAndCapture(QQuickWindow *window, int index, QJsonObject result) {
  const Step step = g.steps.at(index);
  QTimer::singleShot(step.settleMs, window, [window, index, step, result]() mutable {
    if (step.frames) {
      stopMeter(&result);
    }
    result.insert("window_shown_at_end", window->isExposed());
    if (!step.record.isEmpty()) {
      QJsonObject recorded;
      for (auto it = step.record.begin(); it != step.record.end(); ++it) {
        QString error;
        QVariant value = evaluate(window, it.value().toString(), &error);
        if (!error.isEmpty()) {
          addError(&result, QStringLiteral("record %1: %2").arg(it.key(), error));
        }
        if (value.userType() == qMetaTypeId<QJSValue>()) {
          value = value.value<QJSValue>().toVariant();
        }
        recorded.insert(it.key(), QJsonValue::fromVariant(value));
      }
      result.insert("recorded", recorded);
    }
    if (step.capture) {
      const QImage image = window->grabWindow();
      const QString path = g.captureDir + '/' + step.name + ".png";
      const bool saved = !image.isNull() && image.save(path);
      result.insert("picture", saved ? step.name + ".png" : QString());
      result.insert("picture_size",
                    QStringLiteral("%1x%2").arg(image.width()).arg(image.height()));
      if (!saved) {
        addError(&result, QStringLiteral("the picture could not be saved"));
      }
    }
    // A step failed when something went wrong in it, or its screen was never reached.
    const bool failed = !result.value("errors").toArray().isEmpty() ||
                        (result.contains("ready") && !result.value("ready").toBool());
    result.insert("ok", !failed);
    g_failedSteps += failed ? 1 : 0;
    g_stepResults.append(result);
    runStep(window, index + 1);
  });
}

void runStep(QQuickWindow *window, int index) {
  if (g_finished) {
    return;
  }
  // After the last step one more line goes into the log, so that requests the app sends
  // while it closes are not counted as the last screen's.
  const bool done = index >= g.steps.size();
  const QString name = done ? QString::fromLatin1(kAfterThePlan) : g.steps.at(index).name;
  markStep(window, name, [window, index, done](bool marked) {
    if (done) {
      finish(0);
      return;
    }
    runMarkedStep(window, index, marked);
  });
}

// True when the wait is over: the condition holds, or the time allowed has run out.
bool waitIsOver(QQuickWindow *window, const Step &step, const QElapsedTimer &started,
                QJsonObject *result) {
  QString error;
  const bool ready = evaluate(window, step.waitFor, &error).toBool();
  if (!ready && started.elapsed() < step.timeoutMs) {
    return false;
  }
  result->insert("ready", ready);
  result->insert("ready_after_ms", started.elapsed());
  if (!error.isEmpty()) {
    addError(result, "wait_for: " + error);
  }
  return true;
}

// ---- Acting on the app the way a person would, for a step's "do" list ----

// The visible item with this objectName, or, for "text=Words", the visible button showing
// those words. Walks what is on screen, not who owns what, because pages and popups are not
// always owned by the window. Later children are drawn on top, so they are looked at first.
QQuickItem *findItem(QQuickItem *root, const QString &name) {
  if (!root || !root->isVisible()) {
    return nullptr;
  }
  if (name.startsWith(QLatin1String("text="))) {
    if (root->inherits("QQuickAbstractButton") &&
        root->property("text").toString() == name.mid(5)) {
      return root;
    }
  } else if (root->objectName() == name) {
    return root;
  }
  const QList<QQuickItem *> children = root->childItems();
  for (auto child = children.crbegin(); child != children.crend(); ++child) {
    if (QQuickItem *found = findItem(*child, name)) {
      return found;
    }
  }
  return nullptr;
}

struct ActionRun {
  QQuickWindow *window = nullptr;
  Step step;
  QJsonObject result;
  int next = 0;
  QList<QImage> shots;
  QJsonArray shotTimes;
  std::shared_ptr<QElapsedTimer> started;
  bool held = false; // a press that has not been released yet
};

void runNextAction(const std::shared_ptr<ActionRun> &run,
                   const std::function<void(QJsonObject)> &then);

// Takes a number of pictures, one every few milliseconds, then carries on. They are kept in
// memory and written when the step's actions are done, so writing does not slow the recording.
void takeShots(const std::shared_ptr<ActionRun> &run, const QJsonObject &action, int left,
               const std::function<void(QJsonObject)> &then) {
  QQuickWindow *window = run->window;
  QImage image = window->grabWindow();
  const qreal ratio = image.width() / qMax<qreal>(1.0, window->width());
  QQuickItem *around = action.contains("around")
                           ? findItem(window->contentItem(), action.value("around").toString())
                           : nullptr;
  if (action.contains("around") && !around) {
    // The item to frame is not on screen (any more). A whole-window picture would not belong
    // in the same clip, so this one is left out and the step says so.
    addError(&run->result, QStringLiteral("shots: nothing on screen is named \"%1\"")
                               .arg(action.value("around").toString()));
    if (left <= 1) {
      runNextAction(run, then);
      return;
    }
    QTimer::singleShot(action.value("every_ms").toInt(40), Qt::PreciseTimer, window,
                       [run, action, left, then]() { takeShots(run, action, left - 1, then); });
    return;
  }
  if (around) {
    const int pad = action.value("pad").toInt(48);
    const QRectF area = around->mapRectToScene(QRectF(0, 0, around->width(), around->height()))
                            .adjusted(-pad, -pad, pad, pad);
    image = image.copy(QRectF(area.x() * ratio, area.y() * ratio, area.width() * ratio,
                              area.height() * ratio)
                           .toAlignedRect()
                           .intersected(image.rect()));
  } else if (image.width() > 1280) {
    image = image.scaledToWidth(1280, Qt::SmoothTransformation);
  }
  run->shots.append(image);
  run->shotTimes.append(run->started->elapsed());
  if (left <= 1) {
    runNextAction(run, then);
    return;
  }
  QTimer::singleShot(action.value("every_ms").toInt(40), Qt::PreciseTimer, window,
                     [run, action, left, then]() { takeShots(run, action, left - 1, then); });
}

void runNextAction(const std::shared_ptr<ActionRun> &run,
                   const std::function<void(QJsonObject)> &then) {
  QQuickWindow *window = run->window;
  if (g_finished) {
    return;
  }
  if (run->next >= run->step.actions.size()) {
    QJsonArray files;
    for (int i = 0; i < run->shots.size(); ++i) {
      const QString file =
          QStringLiteral("%1.f%2.png").arg(run->step.name).arg(i, 3, 10, QLatin1Char('0'));
      if (!run->shots.at(i).save(g.captureDir + '/' + file)) {
        addError(&run->result, QStringLiteral("a recording picture could not be saved"));
        break;
      }
      files.append(QJsonObject{{"file", file}, {"at_ms", run->shotTimes.at(i)}});
    }
    if (!files.isEmpty()) {
      run->result.insert("shots", files);
    }
    if (run->held) {
      QTest::mouseRelease(window, Qt::LeftButton, Qt::NoModifier,
                          QPoint(3, window->height() - 3), 0);
      addError(&run->result, QStringLiteral("a press was never released; it was let go at the "
                                            "end of the step"));
    }
    run->result.insert("actions_ms", run->started->elapsed());
    then(run->result);
    return;
  }
  const QJsonObject action = run->step.actions.at(run->next++).toObject();
  const auto item = [&](const char *verb) -> QQuickItem * {
    QQuickItem *found = findItem(window->contentItem(), action.value(QLatin1String(verb)).toString());
    if (!found) {
      addError(&run->result, QStringLiteral("%1: nothing on screen is named \"%2\"")
                                 .arg(QLatin1String(verb),
                                      action.value(QLatin1String(verb)).toString()));
    }
    return found;
  };
  // The middle of an item, or with "at" that fraction of its width from its left edge, so that a
  // plan can press and drag along a scrubber.
  const double across = action.contains("at") ? action.value("at").toDouble() : 0.5;
  const auto middle = [across](QQuickItem *of) {
    return of->mapToScene(QPointF(of->width() * across, of->height() / 2)).toPoint();
  };
  int pause = 30; // long enough for the app to react and draw before the next action
  if (action.contains("activate")) {
    // Keyboard focus without bringing the window to the front: the app is told it has the
    // focus, the system is not asked for it.
    QFocusEvent focusIn(QEvent::FocusIn, Qt::ActiveWindowFocusReason);
    QCoreApplication::sendEvent(window, &focusIn);
  } else if (action.contains("focus")) {
    if (QQuickItem *target = item("focus")) {
      target->forceActiveFocus(Qt::TabFocusReason);
    }
  } else if (action.contains("set")) {
    if (QQuickItem *target = item("set")) {
      if (!target->setProperty(action.value("property").toString().toUtf8().constData(),
                               action.value("value").toVariant())) {
        addError(&run->result, QStringLiteral("set: \"%1\" has no property \"%2\"")
                                   .arg(action.value("set").toString(),
                                        action.value("property").toString()));
      }
    }
  } else if (action.contains("hover")) {
    if (QQuickItem *target = item("hover")) {
      QTest::mouseMove(window, middle(target), 0);
    }
  } else if (action.contains("press")) {
    if (QQuickItem *target = item("press")) {
      QTest::mouseMove(window, middle(target), 0);
      QTest::mousePress(window, Qt::LeftButton, Qt::NoModifier, middle(target), 0);
      run->held = true;
    }
  } else if (action.contains("release")) {
    if (QQuickItem *target = item("release")) {
      QTest::mouseRelease(window, Qt::LeftButton, Qt::NoModifier, middle(target), 0);
      run->held = false;
    }
  } else if (action.contains("click")) {
    if (QQuickItem *target = item("click")) {
      QTest::mouseMove(window, middle(target), 0);
      QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, middle(target), 0);
    }
  } else if (action.contains("away")) {
    QTest::mouseMove(window, QPoint(3, window->height() - 3), 0);
  } else if (action.contains("release_away")) {
    QTest::mouseMove(window, QPoint(3, window->height() - 3), 0);
    QTest::mouseRelease(window, Qt::LeftButton, Qt::NoModifier,
                        QPoint(3, window->height() - 3), 0);
    run->held = false;
  } else if (action.contains("key")) {
    static const QMap<QString, Qt::Key> keys{{"Return", Qt::Key_Return}, {"Enter", Qt::Key_Enter},
                                             {"Tab", Qt::Key_Tab},       {"Backtab", Qt::Key_Backtab},
                                             {"Space", Qt::Key_Space},   {"Escape", Qt::Key_Escape},
                                             {"Left", Qt::Key_Left},     {"Right", Qt::Key_Right},
                                             {"Up", Qt::Key_Up},         {"Down", Qt::Key_Down},
                                             {"F", Qt::Key_F},           {"M", Qt::Key_M}};
    QTest::keyClick(window, keys.value(action.value("key").toString()), Qt::NoModifier, 0);
  } else if (action.contains("eval")) {
    QString error;
    evaluate(window, action.value("eval").toString(), &error);
    if (!error.isEmpty()) {
      addError(&run->result, "eval: " + error);
    }
  } else if (action.contains("wait_ms")) {
    pause = action.value("wait_ms").toInt(0);
  } else if (action.contains("shots")) {
    takeShots(run, action, action.value("shots").toInt(1), then);
    return;
  }
  QTimer::singleShot(pause, window, [run, then]() { runNextAction(run, then); });
}

// Waits for the step's condition, then settles and takes the picture.
void waitThenCapture(QQuickWindow *window, int index, QJsonObject result,
                     const std::shared_ptr<QElapsedTimer> &started) {
  const Step step = g.steps.at(index);
  if (step.waitFor.isEmpty() || waitIsOver(window, step, *started, &result)) {
    settleAndCapture(window, index, result);
    return;
  }
  // "ready" says the condition held, which for the built-in tour means the screen was
  // reached. It is checked every 20 ms and says nothing about the screen's data.
  auto *poll = new QTimer(window);
  poll->setInterval(20);
  QObject::connect(poll, &QTimer::timeout, window,
                   [window, index, step, result, started, poll]() mutable {
                     if (!waitIsOver(window, step, *started, &result)) {
                       return;
                     }
                     poll->stop();
                     poll->deleteLater();
                     settleAndCapture(window, index, result);
                   });
  poll->start();
}

void runMarkedStep(QQuickWindow *window, int index, bool marked) {
  if (g_finished) {
    return;
  }
  const Step step = g.steps.at(index);
  QJsonObject result;
  result.insert("name", step.name);
  result.insert("window_shown", window->isExposed());
  if (!marked) {
    addError(&result, QStringLiteral("the stand-in did not take this step's mark, so its "
                                     "requests are filed under the step before"));
  }
  auto started = std::make_shared<QElapsedTimer>();
  started->start();
  if (step.frames) {
    startMeter(window);
  }
  if (!step.eval.isEmpty()) {
    QString error;
    evaluate(window, step.eval, &error);
    if (!error.isEmpty()) {
      addError(&result, "eval: " + error);
    }
    // How long the app was busy inside the action itself, before it could draw again.
    result.insert("action_ms", started->elapsed());
  }
  if (step.actions.isEmpty()) {
    waitThenCapture(window, index, result, started);
    return;
  }
  auto run = std::make_shared<ActionRun>();
  run->window = window;
  run->step = step;
  run->result = result;
  run->started = started;
  runNextAction(run, [window, index, started](QJsonObject after) {
    started->restart();
    waitThenCapture(window, index, after, started);
  });
}

void attach(QQuickWindow *window) {
  // Measured from the first line of main(): it leaves out the time the system takes to load
  // the program and includes the preview's own start-up checks. preview.py adds a figure
  // measured from the moment it started the program.
  g_timings.insert("main_to_window_object_ms", g_clock.elapsed());
  g_timings.insert("device_pixel_ratio", window->devicePixelRatio());
  g_timings.insert("qt_version", QString::fromLatin1(qVersion()));
  if (g.width > 0 && g.height > 0) {
    window->resize(g.width, g.height);
  }
  g_timings.insert("window_size",
                   QStringLiteral("%1x%2").arg(window->width()).arg(window->height()));
  if (window->screen() && window->screen()->refreshRate() > 1.0) {
    g_frameIntervalMs = 1000.0 / window->screen()->refreshRate();
    g_timings.insert("screen_refresh_hz", window->screen()->refreshRate());
  }
  g_timings.insert("frame_interval_ms", qRound(g_frameIntervalMs * 10.0) / 10.0);
  auto seen = std::make_shared<bool>(false);
  QObject::connect(window, &QQuickWindow::frameSwapped, window, [window, seen]() {
    if (!*seen) {
      *seen = true;
      // The first frame after the window was found; an earlier one may have been missed.
      g_timings.insert("main_to_first_frame_seen_ms", g_clock.elapsed());
      g_timings.insert("first_frame_seen_epoch_ms", QDateTime::currentMSecsSinceEpoch());
    }
    if (g_meter.running) {
      const qint64 now = g_clock.nsecsElapsed();
      g_meter.gaps.append(now - g_meter.last);
      g_meter.ends.append(now - g_meter.started);
      g_meter.last = now;
      window->update();
    }
  });
  runStep(window, 0);
}

// Puts the --home-server rows into the app's home list, as the discovery puts a server it has
// found. The discovery would also check a found row once (GET /health); these rows are not
// checked here, so the old reachability roles stay false.
void putHomeServers(ServerDiscovery *discovery) {
  ServerListModel *model = discovery->mdnsModel();
  for (const HomeServer &server : g.homeServers) {
    ServerEntry entry;
    entry.key = QStringLiteral("mdns:%1|_elixir-media._tcp.|local.").arg(server.name);
    entry.name = server.name;
    entry.source = QStringLiteral("mdns");
    entry.status = QStringLiteral("discovered");
    entry.lanAddresses = QStringList{server.address};
    model->upsertEntry(entry);
  }
}

// Finds the app's server discovery once the window exists, puts the rows in, and puts them
// back after every emptying of the list (refreshMdns() empties it before it looks again).
void startHomeServers() {
  if (g.homeServers.isEmpty()) {
    return;
  }
  auto *watch = new QTimer(QCoreApplication::instance());
  watch->setInterval(20);
  QObject::connect(watch, &QTimer::timeout, QCoreApplication::instance(), [watch]() {
    for (QWindow *candidate : QGuiApplication::topLevelWindows()) {
      auto *window = qobject_cast<QQuickWindow *>(candidate);
      if (!window || window->objectName() != QLatin1String("elixirApplication")) {
        continue;
      }
      watch->stop();
      watch->deleteLater();
      QQmlEngine *engine = qmlEngine(window);
      auto *discovery = engine ? qobject_cast<ServerDiscovery *>(
                                     engine->rootContext()
                                         ->contextProperty(QStringLiteral("serverDiscovery"))
                                         .value<QObject *>())
                               : nullptr;
      if (!discovery) {
        std::fprintf(stderr, "preview: the app has no server discovery; no home rows\n");
        return;
      }
      const auto putLater = [discovery]() {
        QTimer::singleShot(g.homeServersAfterMs, discovery,
                           [discovery]() { putHomeServers(discovery); });
      };
      QObject::connect(discovery->mdnsModel(), &QAbstractItemModel::modelReset, discovery,
                       putLater);
      putLater();
      return;
    }
    if (g_clock.elapsed() > 30000) {
      watch->stop();
      watch->deleteLater();
      std::fprintf(stderr, "preview: the app window did not appear; no home rows\n");
    }
  });
  watch->start();
}

// Runs once the application object exists.
void startDriver() {
  auto *refuser = new UrlRefuser(QCoreApplication::instance());
  for (const char *scheme : {"http", "https", "ftp", "file", "mailto"}) {
    QDesktopServices::setUrlHandler(QString::fromLatin1(scheme), refuser, "refuse");
  }
#ifdef Q_OS_WIN
  // No sandbox stops the shell here: every scheme that could open another program is refused.
  for (const QString &scheme : schemesOfOtherPrograms()) {
    QDesktopServices::setUrlHandler(scheme, refuser, "refuse");
  }
  // The system's proxy is never used: a proxy on this computer would carry traffic past the
  // firewall rule, which does not filter connections to this computer.
  QNetworkProxyFactory::setUseSystemConfiguration(false);
  QNetworkProxy::setApplicationProxy(QNetworkProxy(QNetworkProxy::NoProxy));
#endif
  // Once the app has set itself up, its settings must be the private .ini file.
  QTimer::singleShot(0, QCoreApplication::instance(), []() {
    const QSettings settings;
    if (settings.format() != QSettings::IniFormat ||
        !QFileInfo(settings.fileName()).absoluteFilePath().startsWith(g.root + "/settings/")) {
      std::fprintf(stderr, "preview: the app's settings are not the private file; stopping\n");
      g_timings.insert("error", "the app's settings are not the private file");
      finish(8);
      QCoreApplication::exit(8);
    }
  });
  startHomeServers();
  if (g.steps.isEmpty()) {
    return;
  }
  // If the app closes before the plan has finished, say so in timings.json.
  QObject::connect(QCoreApplication::instance(), &QCoreApplication::aboutToQuit, []() {
    if (!g_finished) {
      g_finished = true;
      g_timings.insert("error", "the app closed before the plan finished");
      writeTimings();
    }
  });
  int budget = 30000;
  for (const Step &step : g.steps) {
    budget += step.settleMs + step.timeoutMs + 3000;
    for (const QJsonValue &value : step.actions) {
      const QJsonObject action = value.toObject();
      // a picture takes up to a fifth of a second on top of its interval
      budget += 100 + action.value("wait_ms").toInt(0) +
                (action.contains("shots")
                     ? action.value("shots").toInt(1) * (action.value("every_ms").toInt(40) + 200)
                     : 0);
    }
  }
  g_deadline = new QTimer(QCoreApplication::instance());
  g_deadline->setSingleShot(true);
  QObject::connect(g_deadline, &QTimer::timeout, QCoreApplication::instance(), []() {
    std::fprintf(stderr, "preview: the capture plan ran out of time\n");
    g_timings.insert("error", "the capture plan ran out of time");
    finish(6);
  });
  g_deadline->start(budget);
  auto *watch = new QTimer(QCoreApplication::instance());
  watch->setInterval(20);
  QObject::connect(watch, &QTimer::timeout, QCoreApplication::instance(), [watch]() {
    for (QWindow *candidate : QGuiApplication::topLevelWindows()) {
      auto *window = qobject_cast<QQuickWindow *>(candidate);
      if (window && window->objectName() == QLatin1String("elixirApplication")) {
        watch->stop();
        watch->deleteLater();
        attach(window);
        return;
      }
    }
    if (g_clock.elapsed() > 30000) {
      watch->stop();
      std::fprintf(stderr, "preview: the app window did not appear\n");
      g_timings.insert("error", "the app window did not appear");
      finish(4);
    }
  });
  watch->start();
}

} // namespace
Q_COREAPP_STARTUP_FUNCTION(startDriver)

int main(int argc, char *argv[]) {
  g_clock.start();
  g_timings.insert("main_started_epoch_ms", QDateTime::currentMSecsSinceEpoch());
  QString server = QStringLiteral("http://127.0.0.1:44391");
  QString planPath;
  // Who the sample person is: their role in the home and what they may do. A real sign-in
  // learns these from the server and keeps them with the sign-in; the preview is handed a
  // sign-in ready made, so it is handed these too. Without them the app would treat the person
  // as someone who may do nothing, which no signed-in person is.
  QString personRole;
  QString personName;
  QString personType;
  QStringList personCapabilities;
  QString personProfileId;
#ifdef Q_OS_WIN
  noCrashReports();
  // Before Qt loads anything of its own: every lookup of a name is answered here.
  names::replaceLookups();
  // --fence-check: test the fence, say whether it holds, and end, reaching nothing else.
  bool fenceCheckOnly = false;
#endif
  for (int i = 1; i < argc; ++i) {
    const QByteArray argument(argv[i]);
    const bool hasValue = i + 1 < argc;
#ifdef Q_OS_WIN
    if (argument == "--fence-check") {
      fenceCheckOnly = true;
      continue;
    }
#endif
    if (argument == "--server" && hasValue) {
      server = QString::fromLocal8Bit(argv[++i]);
    } else if (argument == "--root" && hasValue) {
      g.root = QString::fromLocal8Bit(argv[++i]);
    } else if (argument == "--capture-plan" && hasValue) {
      planPath = QString::fromLocal8Bit(argv[++i]);
    } else if (argument == "--capture-dir" && hasValue) {
      g.captureDir = QString::fromLocal8Bit(argv[++i]);
    } else if (argument == "--size" && hasValue) {
      const QStringList parts = QString::fromLocal8Bit(argv[++i]).split('x');
      if (parts.size() != 2 || parts.at(0).toInt() < 320 || parts.at(1).toInt() < 240) {
        return fail("--size must look like 1280x720");
      }
      g.width = parts.at(0).toInt();
      g.height = parts.at(1).toInt();
    } else if (argument == "--signed-out") {
      g.signedOut = true;
    } else if (argument == "--kept-sign-in" && hasValue) {
      // The characters SessionManager accepts in a kept key (isSafeCredentialToken).
      static const QRegularExpression key(QStringLiteral("^[A-Za-z0-9._~-]{1,512}$"));
      g.keptSignIn = QString::fromLatin1(argv[++i]);
      if (!key.match(g.keptSignIn).hasMatch()) {
        return fail("--kept-sign-in must be a renewal key of letters, digits and . _ ~ -");
      }
    } else if (argument == "--email" && hasValue) {
      static const QRegularExpression address(QStringLiteral("^[^\\s@]{1,64}@[^\\s@]{1,120}$"));
      g.email = QString::fromUtf8(argv[++i]);
      if (!address.match(g.email).hasMatch()) {
        return fail("--email must look like someone@example.test");
      }
    } else if (argument == "--home-server" && hasValue) {
      const QString value = QString::fromUtf8(argv[++i]);
      const int split = value.lastIndexOf('=');
      const QString name = split > 0 ? value.left(split).trimmed() : QString();
      const QUrl address(QStringLiteral("http://") + value.mid(split + 1));
      if (name.isEmpty() || name.size() > 60 || address.host() != QLatin1String("127.0.0.1") ||
          address.port() <= 0 || address.port() == kRealServerPort ||
          !(address.path().isEmpty()) || g.homeServers.size() >= 4) {
        return fail("--home-server must be NAME=127.0.0.1:PORT (not port 44301), at most four times");
      }
      g.homeServers.append(HomeServer{name, QStringLiteral("127.0.0.1:%1").arg(address.port())});
    } else if (argument == "--home-servers-after" && hasValue) {
      bool number = false;
      g.homeServersAfterMs = QString::fromLatin1(argv[++i]).toInt(&number);
      if (!number || g.homeServersAfterMs < 0 || g.homeServersAfterMs > 20000) {
        return fail("--home-servers-after must be a number of milliseconds from 0 to 20000");
      }
    } else if (argument == "--look" && hasValue) {
      const QByteArray look = argv[++i];
      if (look != "glasshouse") {
        return fail("the classic look was retired; --look takes only glasshouse, the one look there is");
      }
    } else if (argument == "--kept-classic-look") {
      g.keptClassicLook = true;
    } else if (argument == "--stay") {
      g.stay = true;
    } else if (argument == "--person-role" && hasValue) {
      personRole = QString::fromLatin1(argv[++i]);
      static const QRegularExpression word(QStringLiteral("^[a-z_]{1,40}$"));
      if (!word.match(personRole).hasMatch()) {
        return fail("--person-role must be a word such as owner or viewer");
      }
    } else if (argument == "--person-name" && hasValue) {
      personName = QString::fromUtf8(argv[++i]).left(80);
    } else if (argument == "--person-type" && hasValue) {
      personType = QString::fromLatin1(argv[++i]).left(40);
    } else if (argument == "--person-capabilities" && hasValue) {
      static const QRegularExpression words(QStringLiteral("^[a-z_]{1,60}(,[a-z_]{1,60})*$"));
      const QString list = QString::fromLatin1(argv[++i]);
      if (!list.isEmpty() && !words.match(list).hasMatch()) {
        return fail("--person-capabilities must be words joined by commas");
      }
      personCapabilities = list.split(',', Qt::SkipEmptyParts);
    } else if (argument == "--person-profile-id" && hasValue) {
      static const QRegularExpression uuid(QStringLiteral(
          "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"));
      personProfileId = QString::fromLatin1(argv[++i]);
      if (!uuid.match(personProfileId).hasMatch()) {
        return fail("--person-profile-id must be a UUID, written as 8-4-4-4-12 hexadecimal digits");
      }
    } else {
      std::fprintf(stderr,
                   "usage: elixir-client-preview [--server http://127.0.0.1:44391] [--root DIR] "
                   "[--signed-out | --kept-sign-in KEY] [--email EMAIL] [--look glasshouse] [--kept-classic-look] "
                   "[--person-role ROLE --person-capabilities A,B --person-name NAME --person-type TYPE] "
                   "[--person-profile-id UUID] "
                   "[--home-server NAME=127.0.0.1:PORT ... [--home-servers-after MS]] "
                   "[--capture-plan FILE --capture-dir DIR [--stay]] [--size WxH]\n"
                   "Start it through the runner that starts this program.\n");
      return 2;
    }
  }
  if (g.signedOut && !g.keptSignIn.isEmpty()) {
    return fail("--kept-sign-in and --signed-out cannot go together");
  }

  // The client reads these to be driven by automation. None may leak in from the caller:
  // this program sets the ones it needs itself, after checking where they point.
  const auto environment = QProcessEnvironment::systemEnvironment();
  for (const QString &key : environment.keys()) {
    if ((key.startsWith("ELIXIR_CLIENT_") || key.startsWith("ELIXIR_PLAYBACK_")) &&
        !environment.value(key).isEmpty()) {
      return fail("ELIXIR_CLIENT_* and ELIXIR_PLAYBACK_* variables must not be set");
    }
  }
  // Nothing inherited may point Qt or the video player at a proxy, a cache file or foreign QML.
  for (const char *name :
       {"http_proxy", "https_proxy", "all_proxy", "no_proxy", "HTTP_PROXY", "HTTPS_PROXY",
        "ALL_PROXY", "NO_PROXY", "QSG_RHI_PIPELINE_CACHE_SAVE", "QSG_RHI_PIPELINE_CACHE_LOAD",
        "QML_IMPORT_PATH", "QML2_IMPORT_PATH"}) {
    qunsetenv(name);
  }

  g.server = QUrl(server);
  if (!g.server.isValid() || g.server.scheme() != QLatin1String("http") ||
      g.server.host() != QLatin1String("127.0.0.1") || g.server.port() <= 0 ||
      !(g.server.path().isEmpty() || g.server.path() == QLatin1String("/")) ||
      g.server.hasQuery() || !g.server.userInfo().isEmpty()) {
    return fail("--server must be http://127.0.0.1:<port>, the stand-in on this computer");
  }
  if (g.server.port() == kRealServerPort) {
    return fail("port 44301 is the real Elixir server's port; the preview never uses it");
  }
  QString unfenced;
  if (!networkIsFenced(g.server.port(), &unfenced)) {
#ifdef Q_OS_WIN
    std::fprintf(stderr,
                 "preview: the network is not fenced (%s). On Windows the fence is a Windows "
                 "Firewall rule that blocks every outgoing connection of this program file, "
                 "named by its full path, for every network profile. No such rule covers this "
                 "copy of the program: run the program at the path the rule names, through the "
                 "runner that starts this program\n",
                 qPrintable(unfenced));
#else
    std::fprintf(stderr,
                 "preview: the network is not fenced (%s). The preview only runs inside the "
                 "sandbox that the runner that starts this program sets up; start it "
                 "through that runner\n",
                 qPrintable(unfenced));
#endif
    return 2;
  }
#ifdef Q_OS_WIN
  if (fenceCheckOnly) {
    std::fprintf(stdout, "preview: the network is fenced: the system refused this program TCP to "
                         "an address outside this computer over IPv4 and IPv6, a firewall "
                         "rule blocks this program file over every protocol, and names are "
                         "not looked up\n");
    return 0;
  }
  const QString helper = videoHelperFound();
  if (!helper.isEmpty()) {
    std::fprintf(stderr,
                 "preview: the video player would start %s, which no fence covers. The preview "
                 "does not run while such a helper can be found from here; start it with a PATH "
                 "that does not reach one, from a folder that holds none\n",
                 qPrintable(QDir::toNativeSeparators(helper)));
    return 2;
  }
  const QString playerSettings = videoSettingsFile();
  if (!playerSettings.isEmpty()) {
    std::fprintf(stderr,
                 "preview: the video player would read its settings from %s, which could send "
                 "it past the fence. The preview does not run while that file exists\n",
                 qPrintable(QDir::toNativeSeparators(playerSettings)));
    return 2;
  }
#endif
  const QString serverText =
      QStringLiteral("http://127.0.0.1:%1").arg(g.server.port());
  if (!standinAnswers(g.server)) {
    std::fprintf(stderr, "preview: no stand-in server answers at %s\n", qPrintable(serverText));
    return 3;
  }

#ifdef Q_OS_UNIX
  ::umask(0077);
#endif
  if (g.root.isEmpty()) {
    g.root = QDir::tempPath() + "/elixir-client-preview";
  }
  QString why;
  if (!preparePrivateRoot(&g.root, &why)) {
    std::fprintf(stderr, "preview: %s\n", qPrintable(why));
    return 2;
  }
  const QString settingsRoot = g.root + "/settings";
  const QString logRoot = g.root + "/log";
  // Every run starts from fresh settings, so nothing an earlier run saved carries over.
  QDir(settingsRoot).removeRecursively();
  if (!QDir().mkpath(settingsRoot + "/system") || !QDir().mkpath(logRoot) ||
      !QDir().mkpath(g.root + "/qmlcache")) {
    return fail("the private folder could not be prepared");
  }
  if (!planPath.isEmpty()) {
    if (g.captureDir.isEmpty()) {
      return fail("--capture-plan needs --capture-dir");
    }
    QString planProblem;
    if (!QDir().mkpath(g.captureDir)) {
      return fail("the capture folder could not be made");
    }
    if (!readPlan(planPath, &planProblem)) {
      std::fprintf(stderr, "preview: the capture plan is not valid: %s\n",
                   qPrintable(planProblem));
      return 2;
    }
    g.captureDir = QFileInfo(g.captureDir).canonicalFilePath();
    // Stay a background process while taking pictures, so the user's work keeps the focus.
    qputenv("QT_MAC_DISABLE_FOREGROUND_APPLICATION_TRANSFORM", "1");
  }

  // Settings: an .ini file under the private folder, for every QSettings the app creates.
  QSettings::setDefaultFormat(QSettings::IniFormat);
  QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, settingsRoot);
  QSettings::setPath(QSettings::IniFormat, QSettings::SystemScope, settingsRoot + "/system");
  {
    QSettings preferences(QSettings::IniFormat, QSettings::UserScope, "ElixirMedia", "Elixir");
    preferences.setFallbacksEnabled(false);
    // Checked before anything is written.
    if (!QFileInfo(preferences.fileName()).absoluteFilePath().startsWith(settingsRoot + '/')) {
      return fail("the settings file would not be inside the private folder");
    }
    preferences.setValue("session/baseUrl", serverText);
    preferences.setValue("session/registryUrl", serverText);
    // Only a run that asks for it keeps a look: the classic one, as an earlier version left it.
    if (g.keptClassicLook) preferences.setValue("appearance/glasshouse", false);
    if (!g.email.isEmpty()) {
      // Where the app keeps the email of the last sign-in (kEmailKey in SessionManager.cpp).
      preferences.setValue("session/email", g.email);
    }
    // Where the app keeps what it learned at sign-in, for this server.
    const QString account = credentialAccountForServer(serverText);
    const auto key = [&account](const char *name) {
      return QStringLiteral("session/accounts/%1/%2").arg(account, QLatin1String(name));
    };
    if (!g.signedOut && !personRole.isEmpty()) {
      preferences.setValue(key("homeRole"), personRole);
      preferences.setValue(key("capabilities"), personCapabilities);
      preferences.setValue(key("capabilityRevision"), 1);
      preferences.setValue(key("activeProfileName"), personName);
      preferences.setValue(key("activeProfileType"), personType);
    }
    if (!g.signedOut && !personProfileId.isEmpty()) {
      // Only the profile's id. The account's own sign-in id and the home's id are left out: the
      // app refuses a renewal whose ids differ from the kept ones, and the stand-in answers one
      // person's ids whoever is signed in, so keeping them could sign another person out.
      preferences.setValue(key("activeProfileId"), personProfileId);
    }
    preferences.sync();
    if (preferences.status() != QSettings::NoError) {
      return fail("the private settings file could not be written");
    }
  }

  // Qt's own on-disk caches would otherwise land in the cache folder the everyday app uses.
  qputenv("QML_DISK_CACHE_PATH", QFile::encodeName(g.root + "/qmlcache"));
  qputenv("QSG_RHI_DISABLE_DISK_CACHE", "1");
  qputenv("QT_DISABLE_SHADER_DISK_CACHE", "1");

  // Point the app at the stand-in for this run. These are run-time overrides; the app does
  // not save them.
  qputenv("ELIXIR_CLIENT_BASE_URL", serverText.toUtf8());
  // A kept sign-in has no access token: the app must bring the sign-in back itself.
  if (!g.signedOut && g.keptSignIn.isEmpty()) {
    qputenv("ELIXIR_CLIENT_AUTH_TOKEN", kSampleAccessToken);
    qputenv("ELIXIR_CLIENT_ACCESS_TOKEN_EXPIRES_AT",
            QDateTime::currentDateTimeUtc().addSecs(12 * 3600).toString(Qt::ISODate).toUtf8());
  }

  // The sign-in store of this run, in memory only. A kept sign-in is put where the app looks
  // for the stand-in's renewal key.
  auto credentials = std::make_shared<MemoryCredentialStore>();
  if (!g.keptSignIn.isEmpty()) {
    credentials->write(QString::fromLatin1(kRefreshTokenService),
                       credentialAccountForServer(serverText), g.keptSignIn, nullptr);
  }

  const QString who =
      g.signedOut ? QStringLiteral("signed out")
      : !g.keptSignIn.isEmpty() ? QStringLiteral("with a kept sign-in and no access token")
      : personRole.isEmpty() ? QStringLiteral("signed in as the sample person")
                             : QStringLiteral("signed in as %1 (%2)").arg(personName, personRole);
  std::fprintf(stdout, "preview: server %s, private folder %s, %s%s\n", qPrintable(serverText),
               qPrintable(g.root), qPrintable(who),
               g.homeServers.isEmpty()
                   ? ""
                   : qPrintable(QStringLiteral(", %1 home row(s)").arg(g.homeServers.size())));
  std::fflush(stdout);

  int applicationArgc = 1;
  char *applicationArgv[] = {argv[0], nullptr};
#ifdef Q_OS_WIN
  // How many lookups of a name the app asked for while it ran, all answered here.
  const int refusedBefore = names::refused.load();
  const int finished =
      runClientApplication(applicationArgc, applicationArgv, {credentials, logRoot});
  std::fprintf(stdout, "preview: %d lookup(s) of a name refused while the app ran\n",
               names::refused.load() - refusedBefore);
  return finished;
#else
  return runClientApplication(applicationArgc, applicationArgv, {credentials, logRoot});
#endif
}

#include "PreviewMain.moc"
