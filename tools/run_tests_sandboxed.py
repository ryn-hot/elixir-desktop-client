#!/usr/bin/env python3
"""Run the client's registered tests on this Mac without touching the everyday app.

usage:
  tools/run_tests_sandboxed.py                 configure and build build/tests if needed, then run every registered test
  tools/run_tests_sandboxed.py -R live         pass any ctest options through (here: only tests whose name matches "live")
  tools/run_tests_sandboxed.py --no-build      run what is already built
  tools/run_tests_sandboxed.py --keep          do not delete the tests' scratch folder afterwards
  tools/run_tests_sandboxed.py --program elixir-client-qml-tests [ARGS]
                                               run one test program directly, inside the same guard and
                                               without "warnings are fatal", to see every test function's
                                               result even when a QML warning would abort the run

The tests registered with CTest never need a real Elixir server. The "real-server" test programs
that do need one are not registered and are never run by this script. One program with
"real-server" in its name, elixir-marketplace-real-server-tests, has three offline checks that
are registered; with --program only those three can be run.

What keeps the run safe:
- ctest runs inside a macOS sandbox. It may use the network on this computer only. It may write
  only to the build folder, a scratch temp folder and the system's temp and cache folders. It
  cannot write any program's settings, and it can neither read nor write the everyday app's
  settings, data, cache or the keychain files.
- The environment is emptied first, so no ELIXIR_* variable (capture folders, server addresses,
  credentials) reaches a test.
- Every test runs without a window (QT_QPA_PLATFORM=offscreen).
- Three tests (marketplace-full-app-offline, full-app-starts-in-the-new-look and
  full-app-default-look-is-the-new-look) start the whole app. The sandbox cannot single out one
  port on this computer, so they are left out while something is listening on the real server's
  port, 44301.

A test that aborts (for example on a QML warning, which most registered runs treat as fatal)
makes macOS write a crash report to ~/Library/Logs/DiagnosticReports. That is the system's own
doing, outside the sandbox; the reports are small and safe to delete.

Exit code: ctest's.
"""
import os
import pwd
import re
import shutil
import socket
import subprocess
import sys
import tempfile

CLIENT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SANDBOX = "/usr/bin/sandbox-exec"
REAL_SERVER_PORT = 44301
QT_PREFIX = "/usr/local/opt/qt"
# The only parts of elixir-marketplace-real-server-tests that need no server (CMakeLists.txt).
MARKETPLACE_OFFLINE_CHECKS = {"store_page_has_no_authority_without_login",
                              "visual_lookup_does_not_depend_on_qobject_ownership",
                              "keyboard_input_replaces_existing_text"}
# The three tests that start the whole app. While the real server's port is busy they are left out.
WHOLE_APP_TESTS = "^(marketplace-full-app-offline|full-app-starts-in-the-new-look|full-app-default-look-is-the-new-look)$"


def quoted(path):
    return '"%s"' % path.replace("\\", "\\\\").replace('"', '\\"')


def home_folders():
    return sorted({os.path.realpath(pwd.getpwuid(os.getuid()).pw_dir), os.path.realpath(os.path.expanduser("~"))})


def temp_folders():
    folders = [os.path.realpath(tempfile.gettempdir())]
    try:
        cache = subprocess.run(["/usr/bin/getconf", "DARWIN_USER_CACHE_DIR"], capture_output=True, text=True, timeout=5).stdout.strip()
        if cache.startswith("/") and os.path.isdir(cache):
            folders.append(os.path.realpath(cache))
    except (OSError, subprocess.SubprocessError):
        pass
    return folders


def profile(build_dir, scratch):
    """Later file rules win over earlier ones. For network rules that is not so: an allow for
    every port on this computer beats a later deny for one port, which is why port 44301 is
    handled by leaving one test out instead (checked 2026-11-25)."""
    writable = [os.path.realpath(build_dir), os.path.realpath(scratch)] + temp_folders()
    everyday = []
    for home in home_folders():
        everyday += ['(literal %s)' % quoted(home + "/Library/Preferences/com.elixirmedia.Elixir.plist"),
                     '(regex #"^%s/Library/Preferences/ByHost/com\\.elixirmedia\\.Elixir\\.")' % re.escape(home),
                     '(subpath %s)' % quoted(home + "/Library/Application Support/ElixirMedia"),
                     '(subpath %s)' % quoted(home + "/Library/Caches/ElixirMedia"),
                     '(subpath %s)' % quoted(home + "/Library/Keychains")]
    return """(version 1)
(allow default)

; Network: this computer only.
(deny network*)
(allow network-bind (local ip "localhost:*"))
(allow network-inbound (local ip "localhost:*"))
(allow network-outbound (remote ip "localhost:*"))
(deny mach-lookup
    (global-name-regex #"^com\\.apple\\.(dnssd|mDNSResponder)")
    (global-name "com.apple.nsurlsessiond"))
(deny lsopen)
(deny appleevent-send)

; Files: writing only in the build folder, the scratch folder and the temp folders. Two tests
; save a picture straight into /tmp.
(deny file-write*)
(allow file-write*
    %(writable)s
    (regex #"^/private/tmp/elixir-marketplace-[a-z-]+\\.png$")
    (literal "/dev/null") (literal "/dev/zero") (literal "/dev/tty") (literal "/dev/dtracehelper")
    (regex #"^/dev/ttys[0-9]+$") (regex #"^/dev/fd/[0-9]+$"))
(deny user-preference-write)

; The everyday app's settings, data, cache and the keychain files: no reading, no writing.
(deny file-read* file-write*
    %(everyday)s)
(deny user-preference-read (preference-domain "com.elixirmedia.Elixir"))
""" % {"writable": "\n    ".join("(subpath %s)" % quoted(p) for p in writable), "everyday": "\n    ".join(everyday)}


def port_in_use(port):
    for family, host in ((socket.AF_INET, "127.0.0.1"), (socket.AF_INET6, "::1")):
        s = socket.socket(family, socket.SOCK_STREAM)
        s.settimeout(0.5)
        try:
            if s.connect_ex((host, port)) == 0:
                return True
        except OSError:
            pass
        finally:
            s.close()
    return False


def main():
    args = sys.argv[1:]
    build = True
    build_dir = os.path.join(CLIENT, "build", "tests")
    passthrough = []
    program = None
    keep = False
    i = 0
    while i < len(args):
        if args[i] == "--no-build":
            build = False
        elif args[i] == "--keep":
            keep = True
        elif args[i] == "--build-dir" and i + 1 < len(args):
            i += 1
            build_dir = os.path.abspath(args[i])
        elif args[i] == "--program" and i + 1 < len(args):
            i += 1
            program = args[i]
            if "real-server" in program and program != "elixir-marketplace-real-server-tests":
                print("That program needs a real Elixir server. It is never run here.")
                return 2
        elif args[i] in ("-h", "--help"):
            print(__doc__)
            return 0
        else:
            passthrough.append(args[i])
        i += 1
    if not os.path.isfile(SANDBOX):
        print("This needs macOS's sandbox-exec. It was not found, so nothing was run.")
        return 2
    if program == "elixir-marketplace-real-server-tests" and (
            not passthrough or any(a not in MARKETPLACE_OFFLINE_CHECKS for a in passthrough)):
        print("Of that program only these checks run without a server; name one or more of them:\n  " +
              "\n  ".join(sorted(MARKETPLACE_OFFLINE_CHECKS)))
        return 2
    if not build and not os.path.isdir(build_dir):
        print("Nothing is built in %s yet. Run this without --no-build first." % os.path.relpath(build_dir))
        return 2
    if build:
        if not os.path.isfile(os.path.join(build_dir, "CMakeCache.txt")):
            code = subprocess.call(["cmake", "-S", CLIENT, "-B", build_dir, "-DBUILD_TESTING=ON",
                                    "-DCMAKE_PREFIX_PATH=" + QT_PREFIX, "-DCMAKE_BUILD_TYPE=RelWithDebInfo"])
            if code:
                return code
        code = subprocess.call(["cmake", "--build", build_dir, "-j", "8"], stdout=subprocess.DEVNULL)
        if code:
            print("The build failed; run `cmake --build %s` to see why." % os.path.relpath(build_dir))
            return code
    scratch = tempfile.mkdtemp(prefix="elixir-client-tests-")
    code = 1
    try:
        os.makedirs(os.path.join(scratch, "tmp"))
        os.makedirs(os.path.join(scratch, "qmlcache"))
        with open(os.path.join(scratch, "tests.sb"), "w") as f:
            f.write(profile(build_dir, scratch))
        if port_in_use(REAL_SERVER_PORT):
            print("Something is listening on port %d (the real server). Leaving out the three tests that start the whole app." % REAL_SERVER_PORT)
            passthrough += ["-E", WHOLE_APP_TESTS]
        env = {"PATH": "/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin", "HOME": os.path.expanduser("~"),
               "TMPDIR": os.path.join(scratch, "tmp") + "/", "QML_DISK_CACHE_PATH": os.path.join(scratch, "qmlcache"),
               "QT_QPA_PLATFORM": "offscreen", "LANG": os.environ.get("LANG", "en_US.UTF-8")}
        if program:
            if os.path.basename(program) != program or not os.path.isfile(os.path.join(build_dir, program)):
                print("No test program named %s in %s." % (program, os.path.relpath(build_dir)))
                return 2
            if port_in_use(REAL_SERVER_PORT) and "full-app" in program:
                print("Something is listening on port %d (the real server). This program is not run while it is." % REAL_SERVER_PORT)
                return 2
            env["QSG_RHI_BACKEND"] = "software"
            command = [os.path.join(build_dir, program)] + [a for a in passthrough if a != WHOLE_APP_TESTS and a != "-E"]
        else:
            command = ["ctest", "--test-dir", build_dir, "--output-on-failure"] + passthrough
        # No input reaches a test: one program would read a server description from it.
        code = subprocess.call([SANDBOX, "-f", os.path.join(scratch, "tests.sb")] + command, env=env, cwd=build_dir,
                               stdin=subprocess.DEVNULL)
        return code
    finally:
        if keep:
            # some tests leave their working files there for a look after a failure
            print("The tests' scratch folder was kept: %s" % scratch)
        else:
            shutil.rmtree(scratch, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
