#!/usr/bin/env python3
"""Run IA-16 acceptance gates and preserve commands, logs, hashes, and versions."""
from __future__ import annotations

import argparse, datetime as dt, hashlib, json, os, platform, shlex
import subprocess, sys, tarfile, time, traceback
from dataclasses import asdict, dataclass
from pathlib import Path

HOOKS = {
    "Open Watcom / WLINK": "IA16_WATCOM_TEST_CMD",
    "JWlink": "IA16_JWLINK_TEST_CMD",
    "MASM / Microsoft LINK": "IA16_MASM_TEST_CMD",
    "GNU IA-16 binutils": "IA16_GNU_BINUTILS_TEST_CMD",
    "DOSBox-X": "IA16_DOSBOX_TEST_CMD",
    "QEMU": "IA16_QEMU_TEST_CMD",
    "86Box": "IA16_86BOX_TEST_CMD",
    "real hardware": "IA16_REAL_HW_TEST_CMD",
}

@dataclass
class Result:
    name: str
    required: bool
    status: str
    command: list[str]
    log: str | None
    seconds: float = 0.0
    returncode: int | None = None
    note: str = ""


def root() -> Path:
    here = Path(__file__).resolve()
    for p in (*here.parents, Path.cwd(), *Path.cwd().parents):
        if (p / "llvm/CMakeLists.txt").is_file():
            return p.resolve()
    return Path.cwd().resolve()


def args() -> argparse.Namespace:
    src = root(); stamp = dt.datetime.now().strftime("%Y%m%d-%H%M%S")
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--source-dir", type=Path, default=src)
    p.add_argument("--build-dir", type=Path,
                   default=src.parent / f"{src.name}-build-ia16-acceptance")
    p.add_argument("--report-dir", type=Path,
                   default=src.parent / "ia16-acceptance-results" / stamp)
    p.add_argument("--jobs", type=int, default=max(1, min(os.cpu_count() or 1, 8)))
    p.add_argument("--configure", action="store_true")
    p.add_argument("--broad", action="store_true")
    p.add_argument("--external", action="store_true")
    p.add_argument("--require-external", action="store_true")
    p.add_argument("--allow-dirty", action="store_true")
    p.add_argument("--expected-head")
    p.add_argument("--expected-branch")
    p.add_argument("--property-cases", type=int, default=1_000_000)
    a = p.parse_args()
    if a.jobs < 1 or a.property_cases < 0:
        p.error("--jobs must be positive and --property-cases non-negative")
    if a.require_external: a.external = True
    return a


class Run:
    def __init__(self, a: argparse.Namespace):
        self.a = a; self.src = a.source_dir.resolve(); self.build = a.build_dir.resolve()
        self.out = a.report_dir.resolve(); self.logs = self.out / "logs"
        self.logs.mkdir(parents=True, exist_ok=True)
        self.results: list[Result] = []; self.failed = False; self.n = 0
        self.head = self.capture("git", "rev-parse", "HEAD")
        self.branch = self.capture("git", "branch", "--show-current")

    def capture(self, *cmd: str) -> str:
        try:
            r = subprocess.run(cmd, cwd=self.src, text=True, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, check=False)
            return r.stdout.strip() if r.returncode == 0 else ""
        except OSError: return ""

    def add(self, r: Result) -> Result:
        self.results.append(r)
        if r.required and r.status != "passed": self.failed = True
        print(f"{r.status.upper():7} {r.name}{': ' + r.note if r.note else ''}")
        return r

    def check(self, name: str, ok: bool, note: str, required: bool = True) -> Result:
        return self.add(Result(name, required, "passed" if ok else "failed", [], None,
                               returncode=0 if ok else 1, note=note))

    def skip(self, name: str, note: str, required: bool = False) -> Result:
        return self.add(Result(name, required, "skipped", [], None, note=note))

    def run(self, name: str, cmd: list[str], required: bool = True,
            env: dict[str, str] | None = None) -> Result:
        self.n += 1; safe = "-".join(name.lower().replace("/", " ").split())
        log = self.logs / f"{self.n:02d}-{safe}.log"; start = time.monotonic()
        merged = os.environ.copy(); merged.update(env or {})
        with log.open("w", encoding="utf-8", errors="replace") as f:
            f.write(f"cwd: {self.src}\ncommand: {shlex.join(cmd)}\n\n"); f.flush()
            try:
                p = subprocess.run(cmd, cwd=self.src, env=merged, text=True,
                                   stdout=f, stderr=subprocess.STDOUT, check=False)
                rc = p.returncode; status = "passed" if rc == 0 else "failed"; note = ""
            except OSError as e:
                rc = None; status = "failed"; note = str(e); f.write(f"\n{e}\n")
        return self.add(Result(name, required, status, cmd,
                               str(log.relative_to(self.out)),
                               round(time.monotonic() - start, 3), rc, note))

    def provenance(self) -> None:
        cmds = {
            "git_head": ["git", "rev-parse", "HEAD"],
            "git_branch": ["git", "branch", "--show-current"],
            "git_status": ["git", "status", "--porcelain=v1", "--branch"],
            "git_submodules": ["git", "submodule", "status", "--recursive"],
            "python": [sys.executable, "--version"], "cmake": ["cmake", "--version"],
            "ninja": ["ninja", "--version"],
            "cc": [os.environ.get("CC", "cc"), "--version"],
            "cxx": [os.environ.get("CXX", "c++"), "--version"],
        }
        data = {"generated_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
                "platform": platform.platform(), "machine": platform.machine(),
                "source": str(self.src), "build": str(self.build),
                "report": str(self.out), "commands": {}}
        for k, cmd in cmds.items():
            try:
                p = subprocess.run(cmd, cwd=self.src, text=True, stdout=subprocess.PIPE,
                                   stderr=subprocess.STDOUT, check=False)
                data["commands"][k] = {"returncode": p.returncode,
                                       "output": p.stdout.strip()}
            except OSError as e: data["commands"][k] = {"error": str(e)}
        (self.out / "provenance.json").write_text(json.dumps(data, indent=2) + "\n")

    def checkout(self) -> None:
        self.check("expected branch", not self.a.expected_branch or
                   self.branch == self.a.expected_branch,
                   f"actual={self.branch or '<detached>'}; expected={self.a.expected_branch or '<any>'}")
        self.check("expected commit", not self.a.expected_head or self.head == self.a.expected_head,
                   f"actual={self.head or '<unknown>'}; expected={self.a.expected_head or '<any>'}")
        self.run("git diff check", ["git", "diff", "--check"])
        dirty = self.capture("git", "status", "--porcelain=v1")
        self.check("clean checkout", not dirty, "clean" if not dirty else dirty,
                   required=not self.a.allow_dirty)

    def build_tools(self) -> bool:
        cache = self.build / "CMakeCache.txt"
        if self.a.configure or not cache.exists():
            self.build.mkdir(parents=True, exist_ok=True)
            if self.run("configure assertions build", ["cmake", "-S", str(self.src / "llvm"),
                    "-B", str(self.build), "-G", "Ninja", "-DLLVM_ENABLE_PROJECTS=clang;lld",
                    "-DLLVM_TARGETS_TO_BUILD=X86", "-DLLVM_ENABLE_ASSERTIONS=ON",
                    "-DLLVM_INCLUDE_TESTS=ON", "-DCMAKE_BUILD_TYPE=RelWithDebInfo"]).status != "passed":
                return False
        targets = ["llc", "clang", "llvm-mc", "llvm-readobj", "llvm-objdump",
                   "llvm-objcopy", "llvm-ar", "llvm-ranlib", "llvm-nm", "lld", "FileCheck"]
        return self.run("build IA-16 toolchain", ["cmake", "--build", str(self.build),
                        "--parallel", str(self.a.jobs), "--target", *targets]).status == "passed"

    def lit(self) -> list[str] | None:
        for p in (self.build / "bin/llvm-lit", self.build / "bin/llvm-lit.py",
                  self.src / "llvm/utils/lit/lit.py"):
            if p.is_file(): return [str(p)] if os.access(p, os.X_OK) and p.suffix != ".py" else [sys.executable, str(p)]
        return None

    def discover(self, *roots: Path) -> list[str]:
        suffixes = {".c", ".cc", ".cpp", ".ll", ".m", ".mm", ".s", ".S", ".test"}
        found = []
        for base in roots:
            if not base.exists(): continue
            for p in base.rglob("*"):
                if not p.is_file() or p.suffix not in suffixes: continue
                try: target = "ia16" in str(p).lower() or "ia16" in p.read_text(errors="replace").lower()
                except OSError: target = False
                if target: found.append(str(p))
        return sorted(set(found))

    def tests(self) -> None:
        lit = self.lit()
        if not lit: self.skip("locate llvm-lit", "not found", True); return
        self.run("IA-16 CodeGen", [*lit, "-sv", str(self.src / "llvm/test/CodeGen/X86/ia16")])
        suites = [
            ("IA-16 MC/object", self.discover(self.src / "llvm/test/MC/X86"), True),
            ("IA-16 Clang", self.discover(self.src / "clang/test/CodeGen", self.src / "clang/test/Driver",
                    self.src / "clang/test/Preprocessor", self.src / "clang/test/Sema",
                    self.src / "clang/test/SemaCXX"), True),
            ("IA-16 linker/archive", self.discover(self.src / "lld/test",
                    self.src / "llvm/test/tools/llvm-ar", self.src / "llvm/test/tools/llvm-objcopy",
                    self.src / "llvm/test/tools/llvm-readobj"), False),
        ]
        for name, files, required in suites:
            self.run(name, [*lit, "-sv", *files], required) if files else self.skip(name, "no tests discovered", required)
        if self.a.broad:
            self.run("broad X86 CodeGen", [*lit, "-sv", str(self.src / "llvm/test/CodeGen/X86")])
            self.run("broad X86 MC", [*lit, "-sv", str(self.src / "llvm/test/MC/X86")])

    def hashes(self) -> None:
        rows = []
        for name in ("llc", "clang", "llvm-mc", "llvm-readobj", "llvm-objdump",
                     "llvm-objcopy", "llvm-ar", "llvm-ranlib", "llvm-nm", "ld.lld", "FileCheck"):
            p = self.build / "bin" / name
            if p.is_file(): rows.append({"path": str(p), "size": p.stat().st_size,
                "sha256": hashlib.sha256(p.read_bytes()).hexdigest()})
        (self.out / "tool-hashes.json").write_text(json.dumps(rows, indent=2) + "\n")

    def external(self) -> None:
        for label, var in HOOKS.items():
            command = os.environ.get(var)
            if not command: self.skip(label, f"set {var}", self.a.require_external); continue
            self.run(label, ["bash", "-lc", command], True, {
                "IA16_ACCEPTANCE_SOURCE_DIR": str(self.src),
                "IA16_ACCEPTANCE_BUILD_DIR": str(self.build),
                "IA16_ACCEPTANCE_REPORT_DIR": str(self.out),
                "IA16_ACCEPTANCE_GIT_HEAD": self.head,
            })

    def report(self) -> None:
        skipped_hooks = [r for r in self.results if r.name in HOOKS and r.status == "skipped"]
        scope = "failed" if self.failed else "full" if self.a.external and not skipped_hooks else "in-tree"
        manifest = {"schema": 1, "status": "failed" if self.failed else "passed",
                    "scope": scope, "git_head": self.head, "git_branch": self.branch,
                    "steps": [asdict(r) for r in self.results]}
        (self.out / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
        rows = ["| Gate | Required | Status | Log/note |", "|---|:---:|:---:|---|"]
        for r in self.results: rows.append(f"| {r.name} | {'yes' if r.required else 'no'} | {r.status} | {(r.log or r.note).replace('|', '\\|')} |")
        (self.out / "summary.md").write_text("\n".join(["# IA-16 acceptance result", "",
            f"Required gates: **{'FAIL' if self.failed else 'PASS'}**", f"Scope: **{scope}**",
            f"Commit: `{self.head or 'unknown'}`", "", *rows, "",
            "Return the archive and checksum plus exact expected/actual behavior for each failure.", ""]))
        archive = self.out.with_suffix(".tar.gz")
        with tarfile.open(archive, "w:gz") as t: t.add(self.out, arcname=self.out.name)
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        archive.with_suffix(".tar.gz.sha256").write_text(f"{digest}  {archive.name}\n")
        print(f"report={self.out}\narchive={archive}\nsha256={digest}")


def main() -> int:
    a = args(); r = Run(a)
    try:
        r.provenance(); r.checkout()
        r.run("segmented memmove properties", [sys.executable,
              str(r.src / "llvm/utils/ia16/validate-segmented-memmove.py"),
              "--random-cases", str(a.property_cases), "--json",
              str(r.out / "segmented-memmove-property.json")])
        if r.build_tools(): r.hashes(); r.tests()
        else: r.skip("in-tree LIT gates", "toolchain build failed", True)
        if a.external: r.external()
        else:
            for label, var in HOOKS.items(): r.skip(label, f"pass --external and set {var}")
    except KeyboardInterrupt: r.check("acceptance completion", False, "interrupted")
    except Exception as e:
        p = r.logs / "harness-exception.log"; p.write_text("".join(traceback.format_exception(e)))
        r.add(Result("acceptance harness", True, "failed", [], str(p.relative_to(r.out)), note=str(e)))
    finally: r.report()
    return int(r.failed)

if __name__ == "__main__": raise SystemExit(main())
