#!/usr/bin/env python3
"""Run the client's registered tests on Windows, as close to the Mac runner's guard as Windows allows.

usage (from a plain Command Prompt or PowerShell, with the build already made):
  py tools\\run_tests_windows.py --build-dir BUILD            run every registered test in BUILD
  py tools\\run_tests_windows.py --build-dir BUILD -R live    pass any ctest options through (here: only
                                                             tests whose name matches "live")
  py tools\\run_tests_windows.py --build-dir BUILD --keep     do not delete the tests' scratch folder afterwards
  py tools\\run_tests_windows.py --build-dir BUILD --program elixir-client-qml-tests [ARGS]
                                                             run one test program directly, with the same
                                                             clean environment and without "warnings are
                                                             fatal", to see every test function's result

--build-dir defaults to build\\tests inside this checkout. Any folder made by CMake with
BUILD_TESTING=ON works. --output-on-failure is always passed to ctest.

This script does NOT build. Building on Windows needs the compiler's environment (the Visual Studio
developer prompt), which a test run must not inherit. Build first, then run this from a plain prompt.
ctest and the folders that hold Qt's and the player's DLLs are read from the build folder's
CMakeCache.txt (CMAKE_COMMAND, Qt6_DIR, MpvQt_DIR), not from PATH.

The tests registered with CTest never need a real Elixir server. The "real-server" test programs
that do need one are not registered and are never run by this script. One program with
"real-server" in its name, elixir-marketplace-real-server-tests, has three offline checks that
are registered; with --program only those three can be run.

What this runner does:
- The environment is built fresh, not inherited. No ELIXIR_* variable (capture folders, server
  addresses, credentials) and no proxy variable reaches a test. TEMP and TMP point at a new scratch
  folder, the QML disk cache goes there too, and Qt Quick's shader and pipeline disk caches are off.
- Every test runs without a window (QT_QPA_PLATFORM=offscreen). No input reaches a test.
- Three tests (marketplace-full-app-offline, full-app-starts-in-the-new-look and
  full-app-default-look-is-the-new-look) start the whole app. They are left out while something
  answers on the real server's port, 44301 (127.0.0.1 or ::1), exactly as on the Mac.
- Before and after the run it takes a picture of the everyday app's data on this computer: the
  registry key HKCU\\Software\\ElixirMedia with everything under it, and the folders
  %LOCALAPPDATA%\\ElixirMedia and %APPDATA%\\ElixirMedia. If anything differs, it names what
  differs (names only, never a value) and the exit code is non-zero even if every test passed.
- It tries to turn off crash dialogs for this process and its children, so a test that crashes
  does not sit waiting for a click until its time limit.
- ctest and every test it starts run inside a Windows job object. When the run ends, or is stopped
  with Ctrl+C, everything left in it is ended before the after-picture is taken.
- The real server's port is checked before the run and every 20 seconds during it. Only a refused
  connection counts as "nothing there": a timeout or any other answer counts as busy, and then the
  whole-app tests are left out. If the port begins to answer during a run that includes them, the
  run says so and its exit code is non-zero (4).
- --program runs only the client's own test programs, named exactly (case and a trailing .exe
  aside). It never runs the app itself, the preview, or any program not on its list.
- ctest options that would run another build, a dashboard or a script (--test-dir, --preset, -S,
  -SP, -D, -T, -M, -A, --build-and-test, --extra-submit and their long forms) are refused. Use
  --build-dir to name the build.

What this runner CANNOT do, which the Mac runner does with macOS's sandbox:
- It cannot keep the tests' network to this computer. Windows has no per-run network fence that
  needs no administrator. A test that tries to reach another computer or the internet will reach it.
- It cannot stop a write outside the build folder and the scratch folder.
- It cannot stop a test reading the everyday app's data (its registry key, its folders, or the
  Windows Credential Manager).
- It can only DETECT a change to the everyday app's registry key and folders afterwards. It does
  not prevent one, and it does not see a change that was undone before the run ended. If part of
  them cannot be read, the check is reported as incomplete and the exit code is non-zero.
- It cannot stop a test opening a web address or starting another program (the Mac sandbox
  refuses both). On Windows that would open a real browser or program.
- It cannot stop name lookups or local-network discovery, which the Mac sandbox also refuses.

Exit code: ctest's (or the program's with --program). If the everyday app's data changed during
the run, or could not be fully checked, 3 when the tests otherwise passed, else the tests' own
non-zero code. If the real server's port began to answer during a run that included the
whole-app tests, 4 when the tests otherwise passed.
"""
import hashlib
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time

CLIENT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REAL_SERVER_PORT = 44301
# The only parts of elixir-marketplace-real-server-tests that need no server (CMakeLists.txt).
MARKETPLACE_OFFLINE_CHECKS = {"store_page_has_no_authority_without_login",
                              "visual_lookup_does_not_depend_on_qobject_ownership",
                              "keyboard_input_replaces_existing_text"}
# The three tests that start the whole app. While the real server's port is busy they are left out.
WHOLE_APP_TESTS = "^(marketplace-full-app-offline|full-app-starts-in-the-new-look|full-app-default-look-is-the-new-look)$"
# The everyday app keeps its settings in the registry (QSettings' native format, organisation
# ElixirMedia) and its log and QML cache under %LOCALAPPDATA%\ElixirMedia.
EVERYDAY_REGISTRY_KEY = r"Software\ElixirMedia"
EVERYDAY_FOLDERS = (("LOCALAPPDATA", "ElixirMedia"), ("APPDATA", "ElixirMedia"))
# Exit code when the everyday app's data changed (or could not be fully read) but the tests passed.
CHANGED_EVERYDAY_DATA = 3
# Exit code when the real server's port began to answer during a run with the whole-app tests in it.
SERVER_CAME_UP = 4
# The only programs --program runs: the client's test programs, by their exact names. The app
# itself, the preview and the programs that need a real server are not here.
TEST_PROGRAMS = {"elixir-client-foundation-tests", "elixir-client-model-tests", "elixir-client-qml-tests",
                 "elixir-auth-tests", "elixir-client-ticket-tests", "elixir-client-player-tests",
                 "elixir-client-live-tests", "elixir-client-live-player-tests",
                 "elixir-marketplace-full-app-tests", "elixir-marketplace-real-server-tests"}
WHOLE_APP_PROGRAM = "elixir-marketplace-full-app-tests"
OFFLINE_CHECKS_PROGRAM = "elixir-marketplace-real-server-tests"
# ctest options that would run another build, a dashboard or a script. Short options are matched
# with anything glued on (-SPfoo); long ones also with "=value".
REFUSED_CTEST_SHORT = ("-S", "-D", "-T", "-M", "-A")
REFUSED_CTEST_LONG = ("--test-dir", "--preset", "--script", "--script-new-process", "--dashboard",
                      "--test-action", "--test-model", "--build-and-test", "--extra-submit",
                      "--add-notes", "--test-command", "--build-options")
# How often the real server's port is checked while the tests run, in seconds.
PORT_CHECK_EVERY = 20
# Only these variables are copied from this process's environment. Windows programs need the
# system ones (without SystemRoot, for one, Winsock does not start and every network test fails)
# and the user's folder variables. Everything else is left behind, ELIXIR_* and proxies included.
KEPT_VARIABLES = ("SystemRoot", "WINDIR", "SystemDrive", "ComSpec", "PATHEXT", "NUMBER_OF_PROCESSORS",
                  "PROCESSOR_ARCHITECTURE", "USERPROFILE", "APPDATA", "LOCALAPPDATA", "HOMEDRIVE",
                  "HOMEPATH", "ProgramData")


# ---------------------------------------------------------------- the build folder


def read_cmake_cache(build_dir):
    """The CMakeCache.txt entries as a dict (KEY:TYPE=VALUE lines)."""
    values = {}
    with open(os.path.join(build_dir, "CMakeCache.txt"), encoding="utf-8", errors="replace") as f:
        for line in f:
            line = line.rstrip("\r\n")
            if not line or line.startswith(("#", "//")) or "=" not in line:
                continue
            key, value = line.split("=", 1)
            values[key.split(":", 1)[0]] = value
    return values


def up(path, levels):
    for _ in range(levels):
        path = os.path.dirname(path)
    return path


def same_folder(a, b):
    return os.path.normcase(os.path.normpath(a)) == os.path.normcase(os.path.normpath(b))


def find_tools(cache):
    """ctest.exe and the folders that hold the DLLs the tests load, all from the cache.

    PATH is not used on purpose: the run's PATH is built from these folders only, so a stray Qt
    or libmpv elsewhere on this computer cannot be picked up instead."""
    problems = []
    cmake = cache.get("CMAKE_COMMAND", "")
    ctest = os.path.join(os.path.dirname(cmake), "ctest.exe") if cmake else ""
    if not ctest or not os.path.isfile(ctest):
        problems.append("ctest.exe was not found next to CMAKE_COMMAND in CMakeCache.txt.")
    dll_folders = []
    # Qt6_DIR is <Qt>\lib\cmake\Qt6; Qt's DLLs are in <Qt>\bin.
    qt_dir = cache.get("Qt6_DIR", "")
    qt_bin = os.path.join(up(qt_dir, 3), "bin") if qt_dir else ""
    if not qt_bin or not os.path.isfile(os.path.join(qt_bin, "Qt6Core.dll")):
        problems.append("Qt's bin folder (with Qt6Core.dll) was not found from Qt6_DIR in CMakeCache.txt.")
    else:
        dll_folders.append(qt_bin)
    # MpvQt_DIR is <prefix>\lib\cmake\MpvQt; MpvQt.dll (and usually libmpv-2.dll) are in <prefix>\bin.
    mpvqt_dir = cache.get("MpvQt_DIR", "")
    mpvqt_bin = os.path.join(up(mpvqt_dir, 3), "bin") if mpvqt_dir else ""
    if not mpvqt_bin or not os.path.isdir(mpvqt_bin):
        problems.append("MpvQt's bin folder was not found from MpvQt_DIR in CMakeCache.txt.")
    else:
        dll_folders.append(mpvqt_bin)
    # libmpv may live in another prefix when it was given by hand (Libmpv_LIBRARIES = <p>\lib\mpv.lib).
    libmpv = cache.get("Libmpv_LIBRARIES", "")
    if libmpv and not libmpv.endswith("-NOTFOUND"):
        libmpv_bin = os.path.join(up(libmpv, 2), "bin")
        if os.path.isdir(libmpv_bin) and not any(same_folder(libmpv_bin, d) for d in dll_folders):
            dll_folders.append(libmpv_bin)
    if dll_folders and not any(os.path.isfile(os.path.join(d, "libmpv-2.dll")) for d in dll_folders):
        problems.append("libmpv-2.dll is in none of these folders: " + "; ".join(dll_folders))
    return ctest, dll_folders, problems


def find_program(build_dir, cache, name):
    """The test program's .exe, for a name already checked against TEST_PROGRAMS. Ninja puts it in
    the build folder; a multi-config generator puts it in a folder named after the configuration."""
    file_name = name + ".exe"
    folders = [build_dir]
    if cache.get("CMAKE_CONFIGURATION_TYPES"):
        folders += [os.path.join(build_dir, c) for c in ("RelWithDebInfo", "Release", "Debug", "MinSizeRel")]
    for folder in folders:
        candidate = os.path.join(folder, file_name)
        # The file found must carry the listed name itself, not reach it through a short alias.
        if os.path.isfile(candidate) and os.path.basename(candidate).lower() == file_name:
            return candidate
    return None


def refused_ctest_option(argument):
    for option in REFUSED_CTEST_LONG:
        if argument == option or argument.startswith(option + "="):
            return True
    return any(argument.startswith(option) for option in REFUSED_CTEST_SHORT)


# ---------------------------------------------------------------- the real server's port


# Only these answers mean "nothing is listening": a refused connection, or (for ::1) no IPv6 on
# this computer. Everything else, a timeout included, counts as busy: the check fails closed.
CLOSED_ANSWERS = {10061, 111, 61,             # connection refused (Windows, then Linux and macOS)
                  10047, 10049, 10051, 10065}  # no such address family, address, network or host
CLOSED_ANSWERS_IPV6_ONLY = {10047, 10049, 10051, 10065}


def port_answer(family, host, port):
    """'closed', or why the port counts as busy."""
    try:
        s = socket.socket(family, socket.SOCK_STREAM)
    except OSError:
        return "closed" if family == socket.AF_INET6 else "busy (no socket could be made)"
    # A refused connection to a closed port on Windows takes about two seconds, so the limit
    # must be well above that, or a closed port would look the same as no answer.
    s.settimeout(5)
    try:
        code = s.connect_ex((host, port))
    except socket.timeout:
        return "busy (no answer in time)"
    except OSError as error:
        code = getattr(error, "winerror", None) or error.errno
    finally:
        s.close()
    if code == 0:
        return "busy (it answers)"
    if code in CLOSED_ANSWERS and (family == socket.AF_INET6 or code not in CLOSED_ANSWERS_IPV6_ONLY):
        return "closed"
    return "busy (error %s)" % code


def port_in_use(port, say=False):
    answers = [(host, port_answer(family, host, port))
               for family, host in ((socket.AF_INET, "127.0.0.1"), (socket.AF_INET6, "::1"))]
    if say:
        print("Port %d: " % port + ", ".join("%s %s" % pair for pair in answers) + ".")
    return any(answer != "closed" for _, answer in answers)


# ---------------------------------------------------------------- the clean environment


def clean_environment(scratch, dll_folders):
    """A new environment, not a filtered copy, so nothing this shell carries reaches a test."""
    env = {}
    for name in KEPT_VARIABLES:
        value = os.environ.get(name)  # os.environ ignores case on Windows
        if value:
            env[name] = value
    system_root = env.get("SystemRoot") or env.get("WINDIR") or r"C:\Windows"
    # Qt's and the player's DLLs first, then System32 for Windows' own. Wbem and PowerShell are left
    # out: no test calls them.
    env["PATH"] = os.pathsep.join(dll_folders + [os.path.join(system_root, "System32"), system_root])
    env["TEMP"] = env["TMP"] = os.path.join(scratch, "tmp")
    # Without this the whole-app tests (organisation ElixirMedia) would write compiled QML into the
    # everyday app's own cache under %LOCALAPPDATA%\ElixirMedia.
    env["QML_DISK_CACHE_PATH"] = os.path.join(scratch, "qmlcache")
    env["QT_QPA_PLATFORM"] = "offscreen"
    # On Windows the offscreen platform reads font files from a folder, by default Qt's own
    # lib\fonts, which Qt does not ship. Without this the first font lookup warns, and in the
    # tests every warning is fatal. Point it at Windows' own fonts.
    env["QT_QPA_FONTDIR"] = os.path.join(system_root, "Fonts")
    # Qt Quick's shader and pipeline caches would otherwise be written under the user's own cache.
    env["QT_DISABLE_SHADER_DISK_CACHE"] = "1"
    env["QSG_RHI_DISABLE_DISK_CACHE"] = "1"
    # Belt and braces: none of these can be in a fresh dict, but say so in code, not only in words.
    for name in list(env):
        upper = name.upper()
        if upper.startswith("ELIXIR_") or upper.endswith("_PROXY") or upper == "NO_PROXY":
            del env[name]
    return env


def no_crash_dialogs():
    """A test that aborts (a fatal QML warning calls abort()) must not leave Windows' error box up
    until its time limit. The error mode is inherited by the processes started from here on,
    unless a program sets its own."""
    try:
        import ctypes
        SEM_FAILCRITICALERRORS = 0x0001
        SEM_NOGPFAULTERRORBOX = 0x0002
        ctypes.windll.kernel32.SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX)
    except (ImportError, AttributeError, OSError):
        print("Could not turn off crash dialogs; a crashing test may wait for its time limit.")


class Job:
    """A Windows job object that ends every process in it when it is closed. ctest is started
    suspended, put in the job, then let go, so every test it starts is in the job too."""

    def __init__(self):
        import ctypes
        from ctypes import wintypes
        self.ctypes = ctypes
        self.kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        self.kernel32.CreateJobObjectW.restype = wintypes.HANDLE
        self.kernel32.CreateJobObjectW.argtypes = (wintypes.LPVOID, wintypes.LPCWSTR)
        self.kernel32.SetInformationJobObject.argtypes = (wintypes.HANDLE, ctypes.c_int, wintypes.LPVOID, wintypes.DWORD)
        self.kernel32.AssignProcessToJobObject.argtypes = (wintypes.HANDLE, wintypes.HANDLE)
        self.kernel32.TerminateJobObject.argtypes = (wintypes.HANDLE, wintypes.UINT)
        self.kernel32.QueryInformationJobObject.argtypes = (wintypes.HANDLE, ctypes.c_int, wintypes.LPVOID,
                                                            wintypes.DWORD, wintypes.LPVOID)
        self.kernel32.CloseHandle.argtypes = (wintypes.HANDLE,)
        self.handle = self.kernel32.CreateJobObjectW(None, None)
        if not self.handle:
            raise OSError("CreateJobObjectW failed: %d" % ctypes.get_last_error())

        class IoCounters(ctypes.Structure):
            _fields_ = [(n, ctypes.c_ulonglong) for n in ("r", "w", "o", "rb", "wb", "ob")]

        class BasicLimits(ctypes.Structure):
            _fields_ = [("PerProcessUserTimeLimit", ctypes.c_longlong), ("PerJobUserTimeLimit", ctypes.c_longlong),
                        ("LimitFlags", wintypes.DWORD), ("MinimumWorkingSetSize", ctypes.c_size_t),
                        ("MaximumWorkingSetSize", ctypes.c_size_t), ("ActiveProcessLimit", wintypes.DWORD),
                        ("Affinity", ctypes.c_size_t), ("PriorityClass", wintypes.DWORD),
                        ("SchedulingClass", wintypes.DWORD)]

        class ExtendedLimits(ctypes.Structure):
            _fields_ = [("BasicLimitInformation", BasicLimits), ("IoInfo", IoCounters),
                        ("ProcessMemoryLimit", ctypes.c_size_t), ("JobMemoryLimit", ctypes.c_size_t),
                        ("PeakProcessMemoryUsed", ctypes.c_size_t), ("PeakJobMemoryUsed", ctypes.c_size_t)]

        limits = ExtendedLimits()
        limits.BasicLimitInformation.LimitFlags = 0x2000  # JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        if not self.kernel32.SetInformationJobObject(self.handle, 9, ctypes.byref(limits), ctypes.sizeof(limits)):
            error = ctypes.get_last_error()
            self.kernel32.CloseHandle(self.handle)
            raise OSError("SetInformationJobObject failed: %d" % error)

    def start(self, command, **options):
        """Popen, suspended until the process is in the job."""
        CREATE_SUSPENDED = 0x00000004
        process = subprocess.Popen(command, creationflags=CREATE_SUSPENDED, **options)
        ntdll = self.ctypes.WinDLL("ntdll")
        ntdll.NtResumeProcess.argtypes = (self.ctypes.c_void_p,)
        assigned = self.kernel32.AssignProcessToJobObject(self.handle, int(process._handle))
        ntdll.NtResumeProcess(int(process._handle))
        if not assigned:
            print("Could not put the run in a job object (error %d); a test left running after the run "
                  "would not be ended." % self.ctypes.get_last_error())
        return process

    def still_running(self):
        """How many processes are still in the job."""
        class Accounting(self.ctypes.Structure):
            _fields_ = [("times", self.ctypes.c_longlong * 4), ("TotalPageFaultCount", self.ctypes.c_ulong),
                        ("TotalProcesses", self.ctypes.c_ulong), ("ActiveProcesses", self.ctypes.c_ulong),
                        ("TotalTerminatedProcesses", self.ctypes.c_ulong)]
        info = Accounting()
        if self.kernel32.QueryInformationJobObject(self.handle, 1, self.ctypes.byref(info),
                                                   self.ctypes.sizeof(info), None):
            return info.ActiveProcesses
        return None

    def close(self):
        """End everything still in the job."""
        if self.handle:
            self.kernel32.TerminateJobObject(self.handle, 1)
            self.kernel32.CloseHandle(self.handle)
            self.handle = None


# ---------------------------------------------------------------- the everyday app's data


def value_fingerprint(kind, data):
    """A SHA-256 of a registry value's type and data. The data itself is never kept or shown."""
    digest = hashlib.sha256(str(kind).encode() + b"\0")
    if data is None:
        digest.update(b"none")
    elif isinstance(data, bytes):
        digest.update(b"bytes\0" + data)
    elif isinstance(data, list):
        digest.update(b"list\0" + "\0".join(data).encode("utf-8", "surrogatepass"))
    else:
        digest.update(b"text\0" + str(data).encode("utf-8", "surrogatepass"))
    return digest.hexdigest()


def registry_picture():
    """{name: fingerprint} for HKCU\\Software\\ElixirMedia and everything under it."""
    import winreg
    label = "HKCU\\" + EVERYDAY_REGISTRY_KEY
    picture = {}

    def walk(path, shown):
        try:
            key = winreg.OpenKey(winreg.HKEY_CURRENT_USER, path, 0, winreg.KEY_READ)
        except FileNotFoundError:
            return
        except OSError as error:
            picture[shown] = "unreadable:%s" % error.winerror
            return
        with key:
            subkeys, values, last_written = winreg.QueryInfoKey(key)
            # The key's last-written time catches a write that put back the same data.
            picture[shown] = "key:%d" % last_written
            for i in range(values):
                try:
                    name, data, kind = winreg.EnumValue(key, i)
                except OSError:
                    break
                picture[shown + " : value " + (name or "(default)")] = value_fingerprint(kind, data)
            children = []
            for i in range(subkeys):
                try:
                    children.append(winreg.EnumKey(key, i))
                except OSError:
                    break
        for child in children:
            walk(path + "\\" + child, shown + "\\" + child)

    walk(EVERYDAY_REGISTRY_KEY, label)
    return picture


def folder_picture():
    """{name: fingerprint} for every file and folder under the everyday app's two folders:
    each file's path, size and time of last change. Nothing is opened or read."""
    picture = {}
    for variable, leaf in EVERYDAY_FOLDERS:
        base = os.environ.get(variable)
        if not base:
            continue
        root = os.path.join(base, leaf)
        label = "%" + variable + "%\\" + leaf
        if not os.path.lexists(root):
            continue

        def unreadable(error, root=root, label=label):
            where = os.path.relpath(error.filename, root) if error.filename else "."
            picture[label + "\\" + where] = "unreadable"

        for folder, dirs, files in os.walk(root, onerror=unreadable, followlinks=False):
            relative = os.path.relpath(folder, root)
            shown = label if relative == "." else label + "\\" + relative
            picture[shown] = "folder"
            for name in files:
                try:
                    info = os.lstat(os.path.join(folder, name))
                    picture[shown + "\\" + name] = "file:%d:%d" % (info.st_size, info.st_mtime_ns)
                except OSError:
                    picture[shown + "\\" + name] = "unreadable"
    return picture


def everyday_picture():
    picture = registry_picture()
    picture.update(folder_picture())
    return picture


def unreadable_parts(picture):
    return sorted(name for name, value in picture.items() if value.startswith("unreadable"))


def differences(before, after):
    """What differs, by name only."""
    lines = []
    for name in sorted(set(before) | set(after)):
        if name not in before:
            lines.append("  appeared: " + name)
        elif name not in after:
            lines.append("  vanished: " + name)
        elif before[name] != after[name]:
            lines.append("  changed:  " + name)
    return lines


# ---------------------------------------------------------------- the run


def wait_watching_the_port(process, watch_port):
    """Wait for the run to end. If watch_port, check the real server's port now and then and
    return True if it began to answer."""
    came_up = False
    while True:
        try:
            process.wait(timeout=PORT_CHECK_EVERY)
            return came_up
        except subprocess.TimeoutExpired:
            pass
        if watch_port and not came_up and port_in_use(REAL_SERVER_PORT):
            came_up = True
            print("Note: something began listening on port %d (the real server) during the run, while "
                  "the whole-app tests were in it." % REAL_SERVER_PORT, flush=True)


def main():
    # Names of keys, files and folders may not fit the console's code page when output goes to a
    # pipe; never let printing one stop the after-run report.
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(errors="backslashreplace")
        except (AttributeError, ValueError):
            pass
    args = sys.argv[1:]
    if any(a in ("-h", "--help") for a in args):
        print(__doc__)
        return 0
    if sys.platform != "win32":
        print("This runner is for Windows only, and nothing was run. On a Mac use tools/run_tests_sandboxed.py.")
        return 2
    build_dir = os.path.join(CLIENT, "build", "tests")
    passthrough = []
    program = None
    keep = False
    i = 0
    while i < len(args):
        if args[i] == "--keep":
            keep = True
        elif args[i] == "--no-build":
            pass  # accepted for the Mac runner's sake; this runner never builds
        elif args[i] == "--build-dir" and i + 1 < len(args):
            i += 1
            build_dir = os.path.abspath(args[i])
        elif args[i] == "--program" and i + 1 < len(args):
            i += 1
            # Windows file names ignore case, so the name is compared in lower case, without .exe.
            program = args[i].lower()
            program = program[:-4] if program.endswith(".exe") else program
            if "real-server" in program and program != OFFLINE_CHECKS_PROGRAM:
                print("That program needs a real Elixir server. It is never run here.")
                return 2
            if program not in TEST_PROGRAMS:
                print("--program runs only the client's test programs, named exactly:\n  " +
                      "\n  ".join(sorted(TEST_PROGRAMS)) +
                      "\nNot the app itself, not the preview, not a path.")
                return 2
        else:
            passthrough.append(args[i])
        i += 1
    if program == OFFLINE_CHECKS_PROGRAM and (
            not passthrough or any(a not in MARKETPLACE_OFFLINE_CHECKS for a in passthrough)):
        print("Of that program only these checks run without a server; name one or more of them:\n  " +
              "\n  ".join(sorted(MARKETPLACE_OFFLINE_CHECKS)))
        return 2
    if program is None:
        refused = [a for a in passthrough if refused_ctest_option(a)]
        if refused:
            print("These ctest options are not passed on: %s. They would run another build, a dashboard\n"
                  "or a script. Name the build with --build-dir." % " ".join(refused))
            return 2

    if not os.path.isfile(os.path.join(build_dir, "CMakeCache.txt")):
        print("No CMake build in %s. This runner does not build: configure and build with\n"
              "BUILD_TESTING=ON from the Visual Studio developer prompt, then pass that folder\n"
              "with --build-dir." % build_dir)
        return 2
    if not os.path.isfile(os.path.join(build_dir, "CTestTestfile.cmake")):
        print("The build in %s has no registered tests (no CTestTestfile.cmake). Configure it with\n"
              "BUILD_TESTING=ON and build it; this runner does not build." % build_dir)
        return 2
    cache = read_cmake_cache(build_dir)
    source = cache.get("CMAKE_HOME_DIRECTORY", "")
    if source and not same_folder(source, CLIENT):
        print("Note: this build was made from %s, not from the checkout this runner is in." % source)
    ctest, dll_folders, problems = find_tools(cache)
    if problems:
        print("Nothing was run:\n  " + "\n  ".join(problems))
        return 2
    print("ctest: %s\nDLL folders: %s" % (ctest, "; ".join(dll_folders)))

    real_server_answers = port_in_use(REAL_SERVER_PORT, say=True)
    whole_app_in_run = False
    if program:
        executable = find_program(build_dir, cache, program)
        if not executable:
            print("No test program named %s in %s." % (program, build_dir))
            return 2
        if real_server_answers and program == WHOLE_APP_PROGRAM:
            print("Something is listening on port %d (the real server), or the check could not tell. "
                  "This program is not run while it is." % REAL_SERVER_PORT)
            return 2
        whole_app_in_run = program == WHOLE_APP_PROGRAM
        command = [executable] + passthrough
    else:
        if real_server_answers:
            print("Something is listening on port %d (the real server), or the check could not tell. "
                  "Leaving out the three tests that start the whole app." % REAL_SERVER_PORT)
            passthrough += ["-E", WHOLE_APP_TESTS]
        else:
            whole_app_in_run = True
        # A multi-config generator (Visual Studio) needs a configuration named; Ninja does not.
        if cache.get("CMAKE_CONFIGURATION_TYPES") and not any(a in ("-C", "--build-config") for a in passthrough):
            passthrough = ["-C", "RelWithDebInfo"] + passthrough
        command = [ctest, "--test-dir", build_dir, "--output-on-failure"] + passthrough

    print("The everyday app's data (HKCU\\%s, %%LOCALAPPDATA%%\\ElixirMedia, %%APPDATA%%\\ElixirMedia) is\n"
          "compared before and after this run. That DETECTS a change; it does not prevent one. The\n"
          "tests' network is NOT kept to this computer on Windows." % EVERYDAY_REGISTRY_KEY)
    before = everyday_picture()
    print("Before the run: %d entries in the picture%s." % (
        len(before), "" if before else " (no key and no folders: the everyday app's data is not on this computer)"),
        flush=True)

    scratch = tempfile.mkdtemp(prefix="elixir-client-tests-")
    code = 1
    came_up = False
    job = None
    try:
        try:
            os.makedirs(os.path.join(scratch, "tmp"))
            os.makedirs(os.path.join(scratch, "qmlcache"))
            env = clean_environment(scratch, dll_folders)
            if program:
                # Run directly, Qt Quick draws in software as the registered whole-app runs do.
                env["QSG_RHI_BACKEND"] = "software"
            no_crash_dialogs()
            try:
                job = Job()
            except OSError as error:
                print("No job object (%s); a test left running after the run would not be ended." % error)
            # No input reaches a test: one program would read a server description from it.
            options = dict(env=env, cwd=build_dir, stdin=subprocess.DEVNULL)
            process = job.start(command, **options) if job else subprocess.Popen(command, **options)
            try:
                came_up = wait_watching_the_port(process, whole_app_in_run)
                code = process.returncode
            except KeyboardInterrupt:
                print("Stopped by hand. Ending every process of the run before the after-picture.")
                if not job:
                    print("Without a job object only ctest itself can be ended; a test it started may "
                          "still be running, so the after-picture may come too early.")
                    process.kill()
                code = 130
        finally:
            if job:
                left = job.still_running()
                if left:
                    print("Note: %d process(es) of the run were still running at its end; they are ended now." % left)
                job.close()
            if keep:
                # some tests leave their working files there for a look after a failure
                print("The tests' scratch folder was kept: %s" % scratch)
            else:
                shutil.rmtree(scratch, ignore_errors=True)
    finally:
        # Taken even after Ctrl+C, once nothing of the run is left.
        after = everyday_picture()
        changed = differences(before, after)
        unreadable = unreadable_parts(before) + [n for n in unreadable_parts(after) if n not in before]
    if came_up:
        print("The real server's port began to answer during a run that included the whole-app tests.")
    if changed:
        print("The everyday app's data CHANGED during this run (names only):\n" + "\n".join(changed))
        print("This runner only detects such a change; it did not stop it. Find out which test did it.")
        return code if code else CHANGED_EVERYDAY_DATA
    if unreadable:
        print("The check of the everyday app's data is INCOMPLETE; these could not be read:\n  " +
              "\n  ".join(unreadable))
        return code if code else CHANGED_EVERYDAY_DATA
    print("The everyday app's data is unchanged (detected afterwards, not prevented).")
    if came_up:
        return code if code else SERVER_CAME_UP
    return code


if __name__ == "__main__":
    sys.exit(main())
