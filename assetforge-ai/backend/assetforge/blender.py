"""Blender の検出と、隔離した実行。"""
from __future__ import annotations

import glob
import os
import platform
import re
import shutil
import signal
import subprocess
import threading
from dataclasses import asdict, dataclass
from pathlib import Path

from . import config

MIN_VERSION = (4, 2)


@dataclass
class BlenderInfo:
    path: str
    version: str
    source: str
    supported: bool

    def dict(self):
        return asdict(self)


def candidates(system: str | None = None, home: Path | None = None) -> list[str]:
    system, home = system or platform.system(), home or Path.home()
    if system == "Darwin":
        pats = ["/Applications/Blender*.app/Contents/MacOS/Blender", "/Applications/Blender*/Blender.app/Contents/MacOS/Blender",
                f"{home}/Applications/Blender*.app/Contents/MacOS/Blender"]
    elif system == "Windows":
        pf = [os.environ.get("ProgramFiles", r"C:\Program Files"), os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)")]
        pats = [rf"{p}\Blender Foundation\Blender*\blender.exe" for p in pf] + [rf"{p}\Steam\steamapps\common\Blender\blender.exe" for p in pf]
    else:
        pats = ["/usr/bin/blender", "/usr/local/bin/blender", "/snap/bin/blender", "/opt/blender*/blender", f"{home}/blender*/blender",
                "/var/lib/flatpak/exports/bin/org.blender.Blender"]
    return [p for pat in pats for p in sorted(glob.glob(pat), reverse=True)]


def probe(path: str, source: str) -> BlenderInfo | None:
    """実際に起動して版を確かめる。起動できないものは候補から外す。"""
    try:
        out = subprocess.run([path, "--version"], capture_output=True, text=True, timeout=30).stdout
    except (OSError, subprocess.SubprocessError):
        return None
    m = re.search(r"Blender (\d+)\.(\d+)(?:\.(\d+))?", out)
    if not m:
        return None
    ver = tuple(int(x or 0) for x in m.groups())
    return BlenderInfo(path, ".".join(map(str, ver)), source, ver[:2] >= MIN_VERSION)


def locate(manual: str | None = None) -> BlenderInfo | None:
    """手動指定 → 環境変数 → PATH → よくある場所、の順。手動指定が使えないときは、黙って別のものに替えない。"""
    if manual:
        return probe(manual, "手動指定")
    env = os.environ.get("ASSETFORGE_BLENDER")
    if env:
        return probe(env, "環境変数 ASSETFORGE_BLENDER")
    seen, found = set(), []
    for path, source in [(shutil.which("blender"), "PATH")] + [(p, "自動検出") for p in candidates()]:
        if not path or os.path.realpath(path) in seen:
            continue
        seen.add(os.path.realpath(path))
        info = probe(path, source)
        if info:
            found.append(info)
    found.sort(key=lambda i: (i.supported, tuple(map(int, i.version.split(".")))), reverse=True)
    return found[0] if found else None


def sandbox_profile(job_dir: Path, home: Path, app: Path) -> str:
    """macOS の sandbox-exec の規則。通信なし、書き込みは作業フォルダだけ、個人フォルダは読めない。"""
    # GPU のシェーダーの置き場所だけは書けるようにする（ほかのアプリの一時ファイルは守る）
    q = lambda p: '"' + str(p).replace("\\", "\\\\").replace('"', '\\"') + '"'
    out = subprocess.run(["getconf", "DARWIN_USER_CACHE_DIR"], capture_output=True, text=True).stdout.strip()
    cache = f"(subpath {q(Path(out).resolve())})" if out else ""
    return "\n".join([
        "(version 1)", "(allow default)", "(deny network*)", "(deny file-write*)",
        f"(allow file-write* (subpath {q(job_dir)}) (subpath {q(home)}) {cache} (literal \"/dev/null\") (literal \"/dev/dtracehelper\"))",
        '(deny file-read* (subpath "/Users"))', '(allow file-read-metadata (subpath "/Users"))',
        f"(allow file-read* (subpath {q(config.ENGINE)}) (subpath {q(job_dir)}) (subpath {q(home)}) (subpath {q(app)}))",
    ])


def sandbox_kind() -> str:
    if platform.system() == "Darwin" and shutil.which("sandbox-exec"):
        return "sandbox-exec"
    if platform.system() == "Linux" and shutil.which("bwrap"):
        return "bubblewrap"
    return "none"


def command(blender: str, job_dir: Path) -> tuple[list[str], dict[str, str], str]:
    """起動の引数と環境。API キーなどの環境変数は子プロセスへ渡さない。"""
    job_dir = job_dir.resolve()
    home = (config.data_dir() / "blender_home").resolve()
    home.mkdir(parents=True, exist_ok=True)
    keep = ("PATH", "LANG", "LC_ALL", "SYSTEMROOT", "WINDIR", "DISPLAY")
    env = {k: os.environ[k] for k in keep if k in os.environ} | {"HOME": str(home), "TMPDIR": str(home), "TEMP": str(home), "TMP": str(home), "PYTHONDONTWRITEBYTECODE": "1", "BLENDER_USER_RESOURCES": str(home)}
    base = [blender, "--background", "--factory-startup", "--disable-autoexec", "--python-exit-code", "3",
            "--python", str(config.ENGINE / "run_job.py"), "--", str(job_dir / "job.json")]
    kind = sandbox_kind()
    if kind == "sandbox-exec":
        profile = job_dir / "sandbox.sb"
        app = next((p for p in Path(blender).resolve().parents if p.suffix == ".app"), Path(blender).resolve().parent)
        profile.write_text(sandbox_profile(job_dir, home, app))
        return ["sandbox-exec", "-f", str(profile), *base], env, kind
    if kind == "bubblewrap":
        return ["bwrap", "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc", "--tmpfs", "/home", "--ro-bind", str(config.ENGINE), str(config.ENGINE),
                "--bind", str(job_dir), str(job_dir), "--bind", str(home), str(home), "--unshare-net", "--die-with-parent", *base], env, kind
    return base, env, kind


class Run:
    """実行中の Blender。止めるときは、子プロセスごと止める。"""

    def __init__(self, blender: str, job_dir: Path, on_line, timeout: float, *, prepared=None):
        self.reason: str | None = None
        cmd, env, self.sandbox = prepared or command(blender, job_dir)
        extra = {"creationflags": subprocess.CREATE_NEW_PROCESS_GROUP} if os.name == "nt" else {"start_new_session": True}
        self.proc = subprocess.Popen(cmd, cwd=job_dir, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                     text=True, errors="replace", bufsize=1, **extra)
        self._on_line = on_line
        self._timer = threading.Timer(timeout, self.stop, args=("timeout",))
        self._timer.daemon = True
        self._timer.start()

    def wait(self) -> int:
        try:
            for line in self.proc.stdout:
                self._on_line(line.rstrip("\n"))
            return self.proc.wait()
        finally:
            self._timer.cancel()

    def stop(self, reason: str = "cancelled"):
        if self.proc.poll() is not None:
            return
        self.reason = reason
        try:
            if os.name == "nt":
                self.proc.terminate()
            else:
                os.killpg(self.proc.pid, signal.SIGTERM)
            self.proc.wait(5)
        except subprocess.TimeoutExpired:
            if os.name == "nt":
                self.proc.kill()
            else:
                os.killpg(self.proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass

