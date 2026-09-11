#!/usr/bin/env python3
"""Run IA-16 acceptance gates and preserve commands, logs, hashes, and versions."""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import platform
import re
import shlex
import shutil
import subprocess
import sys
import tarfile
import time
import traceback
from dataclasses import asdict, dataclass
from pathlib import Path

# A strict external acceptance run requires independent toolchain consumers
# and three complementary runtime environments. 86Box is the full-system gate:
# it exercises a period BIOS, DOS loader, relocations, and generated IA-16 code.
REQUIRED_HOOKS = {
    "Open Watcom / WLINK": "IA16_WATCOM_TEST_CMD",
    "JWlink": "IA16_JWLINK_TEST_CMD",
    "MASM / Microsoft LINK": "IA16_MASM_TEST_CMD",
    "GNU IA-16 binutils": "IA16_GNU_BINUTILS_TEST_CMD",
    "DOSBox-X": "IA16_DOSBOX_TEST_CMD",
    "QEMU": "IA16_QEMU_TEST_CMD",
    "86Box": "IA16_86BOX_TEST_CMD",
}

# Physical hardware is valuable supplemental evidence, but it is not required
# when 86Box has completed the full-system gate. Once configured, however, a
# physical-hardware failure remains authoritative and release-blocking.
OPTIONAL_HOOKS = {
    "real hardware": "IA16_REAL_HW_TEST_CMD",
}

HOOKS = {**REQUIRED_HOOKS, **OPTIONAL_HOOKS}

REQUIRED_TOOLS = (
    "llc",
    "clang",
    "llvm-mc",
    "llvm-readobj",
    "llvm-objdump",
    "llvm-objcopy",
    "llvm-ar",
    "llvm-ranlib",
    "llvm-nm",
    "llvm-config",
    "ld.lld",
    "FileCheck",
)

BUILD_TARGETS = (
    "llvm-test-depends-no-unit-tests",
    "clang",
    "lld",
)

IA16_TEST_SUFFIXES = frozenset(
    {
        ".c",
        ".cc",
        ".cpp",
        ".ll",
        ".m",
        ".mir",
        ".mm",
        ".s",
        ".S",
        ".test",
        ".txt",
        ".yaml",
        ".yml",
    }
)

TRUE_CACHE_VALUES = frozenset({"1", "ON", "TRUE", "YES", "Y"})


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


def find_source_root() -> Path:
    here = Path(__file__).resolve()
    for candidate in (*here.parents, Path.cwd(), *Path.cwd().parents):
        if (candidate / "llvm/CMakeLists.txt").is_file():
            return candidate.resolve()
    return Path.cwd().resolve()


def file_sha256(path: Path, chunk_size: int = 1024 * 1024) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(chunk_size), b""):
            digest.update(chunk)
    return digest.hexdigest()


def parse_cmake_cache(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    for raw_line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw_line.strip()
        if not line or line.startswith(("#", "//")) or "=" not in line:
            continue
        declaration, value = line.split("=", 1)
        key = declaration.split(":", 1)[0].strip()
        if key:
            values[key] = value.strip()
    return values


def _normalized_path(path: str | Path) -> str:
    return os.path.normcase(os.path.realpath(os.fspath(path)))


def cmake_cache_issues(
    values: dict[str, str], source: Path, build_type: str
) -> list[str]:
    issues: list[str] = []
    expected_source = source / "llvm"
    actual_source = values.get("CMAKE_HOME_DIRECTORY")
    if not actual_source:
        issues.append("CMAKE_HOME_DIRECTORY is missing")
    elif _normalized_path(actual_source) != _normalized_path(expected_source):
        issues.append(
            f"CMAKE_HOME_DIRECTORY={actual_source!r}, expected {str(expected_source)!r}"
        )

    expected_values = {
        "CMAKE_GENERATOR": "Ninja",
        "CMAKE_BUILD_TYPE": build_type,
    }
    for key, expected in expected_values.items():
        actual = values.get(key)
        if actual != expected:
            issues.append(f"{key}={actual!r}, expected {expected!r}")

    for key in ("LLVM_ENABLE_ASSERTIONS", "LLVM_INCLUDE_TESTS"):
        actual = values.get(key, "").upper()
        if actual not in TRUE_CACHE_VALUES:
            issues.append(f"{key}={values.get(key)!r}, expected ON")

    list_requirements = {
        "LLVM_ENABLE_PROJECTS": {"clang", "lld"},
        "LLVM_TARGETS_TO_BUILD": {"X86"},
    }
    for key, required in list_requirements.items():
        actual = {item for item in values.get(key, "").split(";") if item}
        missing = sorted(required - actual)
        if missing:
            issues.append(f"{key} is missing: {', '.join(missing)}")

    return issues


def discover_ia16_tests(*roots: Path) -> list[str]:
    found: list[str] = []
    for base in roots:
        if not base.exists():
            continue
        for path in base.rglob("*"):
            if not path.is_file() or path.suffix not in IA16_TEST_SUFFIXES:
                continue
            relative_path = path.relative_to(base)
            if any(part.lower() == "inputs" for part in relative_path.parts):
                continue
            try:
                text = path.read_text(encoding="utf-8", errors="replace")
            except OSError:
                continue
            if "RUN:" not in text:
                continue
            # A report's temporary parent may itself contain "ia16" (for
            # example /tmp/ia16-release-...); only the path below the scan
            # root identifies the test.  Otherwise an unrelated x86 fixture
            # is discovered whenever the harness runs from that report.
            if "ia16" in str(relative_path).lower() or "ia16" in text.lower():
                found.append(str(path))
    return sorted(set(found))


def directory_snapshot(path: Path, limit: int = 32) -> dict[str, object]:
    if not path.exists():
        return {"exists": False, "entries": []}
    if not path.is_dir():
        return {"exists": True, "entries": ["<not a directory>"]}
    try:
        entries = sorted(entry.name for entry in path.iterdir())
    except OSError as error:
        return {"exists": True, "entries": [f"<unreadable: {error}>"]}
    truncated = len(entries) > limit
    return {
        "exists": True,
        "entries": entries[:limit],
        "truncated": truncated,
        "entry_count": len(entries),
    }


def report_archive_paths(report_dir: Path) -> tuple[Path, Path]:
    archive = report_dir.parent / f"{report_dir.name}.tar.gz"
    return archive, archive.parent / f"{archive.name}.sha256"


def _existing_parent(path: Path) -> Path:
    candidate = path.resolve(strict=False)
    while not candidate.exists() and candidate != candidate.parent:
        candidate = candidate.parent
    return candidate


def disk_usage(path: Path) -> dict[str, int | str]:
    existing = _existing_parent(path)
    usage = shutil.disk_usage(existing)
    return {
        "path": str(existing),
        "total_bytes": usage.total,
        "used_bytes": usage.used,
        "free_bytes": usage.free,
    }


def physical_memory_bytes() -> int | None:
    if hasattr(os, "sysconf"):
        try:
            page_size = int(os.sysconf("SC_PAGE_SIZE"))
            page_count = int(os.sysconf("SC_PHYS_PAGES"))
            if page_size > 0 and page_count > 0:
                return page_size * page_count
        except (OSError, TypeError, ValueError):
            pass

    if sys.platform == "darwin":
        try:
            process = subprocess.run(
                ["sysctl", "-n", "hw.memsize"],
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                check=False,
            )
            if process.returncode == 0:
                return int(process.stdout.strip())
        except (OSError, ValueError):
            pass

    if os.name == "nt":
        try:
            import ctypes

            class MemoryStatusEx(ctypes.Structure):
                _fields_ = [
                    ("length", ctypes.c_ulong),
                    ("memory_load", ctypes.c_ulong),
                    ("total_physical", ctypes.c_ulonglong),
                    ("available_physical", ctypes.c_ulonglong),
                    ("total_page_file", ctypes.c_ulonglong),
                    ("available_page_file", ctypes.c_ulonglong),
                    ("total_virtual", ctypes.c_ulonglong),
                    ("available_virtual", ctypes.c_ulonglong),
                    ("available_extended_virtual", ctypes.c_ulonglong),
                ]

            status = MemoryStatusEx()
            status.length = ctypes.sizeof(status)
            if ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(status)):
                return int(status.total_physical)
        except (AttributeError, OSError, TypeError, ValueError):
            pass

    return None


def cpu_description() -> str:
    candidates = [
        platform.processor(),
        os.environ.get("PROCESSOR_IDENTIFIER", ""),
    ]
    if sys.platform.startswith("linux"):
        try:
            for line in Path("/proc/cpuinfo").read_text(
                encoding="utf-8", errors="replace"
            ).splitlines():
                key, separator, value = line.partition(":")
                if separator and key.strip().lower() in {
                    "model name",
                    "hardware",
                    "processor",
                }:
                    candidates.insert(0, value.strip())
                    break
        except OSError:
            pass
    elif sys.platform == "darwin":
        try:
            process = subprocess.run(
                ["sysctl", "-n", "machdep.cpu.brand_string"],
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                check=False,
            )
            if process.returncode == 0:
                candidates.insert(0, process.stdout.strip())
        except OSError:
            pass

    return next((candidate for candidate in candidates if candidate), "unknown")


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    source = find_source_root()
    stamp = dt.datetime.now().strftime("%Y%m%d-%H%M%S")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--source-dir", "--source", dest="source_dir", type=Path, default=source
    )
    parser.add_argument(
        "--build-dir",
        "--build",
        dest="build_dir",
        type=Path,
        default=source.parent / f"{source.name}-build-ia16-acceptance",
    )
    parser.add_argument(
        "--report-dir",
        "--out",
        dest="report_dir",
        type=Path,
        default=source.parent / "ia16-acceptance-results" / stamp,
    )
    parser.add_argument(
        "--jobs", type=int, default=max(1, min(os.cpu_count() or 1, 8))
    )
    parser.add_argument(
        "--build-type",
        choices=("Release", "RelWithDebInfo", "Debug"),
        default=os.environ.get("IA16_ACCEPTANCE_BUILD_TYPE", "Release"),
    )
    parser.add_argument(
        "--configure", action="store_true", help="force CMake configuration"
    )
    parser.add_argument(
        "--skip-configure",
        action="store_true",
        help="require, validate, and reuse an existing CMake cache",
    )
    parser.add_argument(
        "--skip-build",
        action="store_true",
        help="reuse an already-built acceptance toolchain",
    )
    parser.add_argument("--broad", action="store_true")
    parser.add_argument("--external", action="store_true")
    parser.add_argument(
        "--require-external",
        "--strict-external",
        dest="require_external",
        action="store_true",
        help=(
            "require every mandatory foreign-tool and emulator hook; "
            "physical hardware remains optional unless configured"
        ),
    )
    parser.add_argument("--allow-dirty", action="store_true")
    parser.add_argument(
        "--allow-existing-report",
        action="store_true",
        help="permit a non-empty report directory for development only",
    )
    parser.add_argument(
        "--require-cold-build",
        action="store_true",
        help="require the build directory to be absent or empty at startup",
    )
    parser.add_argument(
        "--allow-unpinned",
        action="store_true",
        help="permit a development run without --expected-head/--expected-branch",
    )
    parser.add_argument("--expected-head")
    parser.add_argument("--expected-branch")
    parser.add_argument("--property-cases", type=int, default=1_000_000)
    args = parser.parse_args(argv)

    if args.jobs < 1 or args.property_cases < 0:
        parser.error("--jobs must be positive and --property-cases non-negative")
    if args.configure and args.skip_configure:
        parser.error("--configure and --skip-configure are mutually exclusive")
    if args.require_cold_build and (args.skip_configure or args.skip_build):
        parser.error(
            "--require-cold-build is incompatible with "
            "--skip-configure/--skip-build"
        )
    if bool(args.expected_head) != bool(args.expected_branch):
        parser.error("--expected-head and --expected-branch must be supplied together")
    if not args.allow_unpinned and not args.expected_head:
        parser.error(
            "acceptance runs require --expected-head and --expected-branch; "
            "use --allow-unpinned only for development"
        )
    if args.expected_head:
        if not re.fullmatch(r"[0-9a-fA-F]{40}", args.expected_head):
            parser.error("--expected-head must be a full 40-digit hexadecimal SHA")
        args.expected_head = args.expected_head.lower()
    if args.require_external:
        args.external = True
    return args


class AcceptanceRun:
    def __init__(self, args: argparse.Namespace):
        self.args = args
        self.source = args.source_dir.resolve()
        self.build = args.build_dir.resolve()
        self.output = args.report_dir.resolve()
        self.initial_build = directory_snapshot(self.build)
        self.initial_report = directory_snapshot(self.output)
        self.logs = self.output / "logs"
        self.logs.mkdir(parents=True, exist_ok=True)
        self.results: list[Result] = []
        self.failed = False
        self.sequence = 0
        self.head = self.capture("git", "rev-parse", "HEAD").lower()
        self.branch = self.capture("git", "branch", "--show-current")

    def capture(self, *command: str) -> str:
        try:
            result = subprocess.run(
                command,
                cwd=self.source,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                check=False,
            )
            return result.stdout.strip() if result.returncode == 0 else ""
        except OSError:
            return ""

    def add(self, result: Result) -> Result:
        self.results.append(result)
        if result.required and result.status != "passed":
            self.failed = True
        suffix = f": {result.note}" if result.note else ""
        print(f"{result.status.upper():11} {result.name}{suffix}")
        return result

    def check(
        self, name: str, condition: bool, note: str, required: bool = True
    ) -> Result:
        return self.add(
            Result(
                name,
                required,
                "passed" if condition else "failed",
                [],
                None,
                returncode=0 if condition else 1,
                note=note,
            )
        )

    def skip(self, name: str, note: str, required: bool = False) -> Result:
        return self.add(Result(name, required, "skipped", [], None, note=note))

    def unavailable(self, name: str, note: str, required: bool = False) -> Result:
        return self.add(
            Result(name, required, "unavailable", [], None, note=note)
        )

    def run(
        self,
        name: str,
        command: list[str],
        required: bool = True,
        env: dict[str, str] | None = None,
    ) -> Result:
        self.sequence += 1
        safe_name = "-".join(name.lower().replace("/", " ").split())
        log = self.logs / f"{self.sequence:02d}-{safe_name}.log"
        started = time.monotonic()
        merged_env = os.environ.copy()
        merged_env.update(env or {})
        with log.open("w", encoding="utf-8", errors="replace") as stream:
            stream.write(f"cwd: {self.source}\ncommand: {shlex.join(command)}\n\n")
            stream.flush()
            try:
                process = subprocess.run(
                    command,
                    cwd=self.source,
                    env=merged_env,
                    text=True,
                    stdout=stream,
                    stderr=subprocess.STDOUT,
                    check=False,
                )
                returncode = process.returncode
                status = "passed" if returncode == 0 else "failed"
                note = ""
            except OSError as error:
                returncode = None
                status = "failed"
                note = str(error)
                stream.write(f"\n{error}\n")
        return self.add(
            Result(
                name,
                required,
                status,
                command,
                str(log.relative_to(self.output)),
                round(time.monotonic() - started, 3),
                returncode,
                note,
            )
        )

    def write_provenance(self) -> None:
        commands = {
            "git_head": ["git", "rev-parse", "HEAD"],
            "git_branch": ["git", "branch", "--show-current"],
            "git_status": ["git", "status", "--porcelain=v1", "--branch"],
            "git_remotes": ["git", "remote", "-v"],
            "git_submodules": ["git", "submodule", "status", "--recursive"],
            "python": [sys.executable, "--version"],
            "cmake": ["cmake", "--version"],
            "ninja": ["ninja", "--version"],
            "cc": [os.environ.get("CC", "cc"), "--version"],
            "cxx": [os.environ.get("CXX", "c++"), "--version"],
        }
        script_path = Path(__file__).resolve()
        data: dict[str, object] = {
            "schema": 2,
            "generated_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
            "argv": sys.argv,
            "platform": platform.platform(),
            "machine": platform.machine(),
            "cpu": cpu_description(),
            "logical_cpu_count": os.cpu_count(),
            "physical_memory_bytes": physical_memory_bytes(),
            "source": str(self.source),
            "build": str(self.build),
            "report": str(self.output),
            "initial_build_directory": self.initial_build,
            "initial_report_directory": self.initial_report,
            "source_disk": disk_usage(self.source),
            "build_disk": disk_usage(self.build),
            "report_disk": disk_usage(self.output),
            "build_type": self.args.build_type,
            "expected_head": self.args.expected_head,
            "expected_branch": self.args.expected_branch,
            "allow_unpinned": self.args.allow_unpinned,
            "allow_dirty": self.args.allow_dirty,
            "allow_existing_report": self.args.allow_existing_report,
            "require_cold_build": self.args.require_cold_build,
            "harness": {
                "path": str(script_path),
                "sha256": file_sha256(script_path),
            },
            "commands": {},
        }
        command_results = data["commands"]
        assert isinstance(command_results, dict)
        for key, command in commands.items():
            try:
                process = subprocess.run(
                    command,
                    cwd=self.source,
                    text=True,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT,
                    check=False,
                )
                command_results[key] = {
                    "command": command,
                    "returncode": process.returncode,
                    "output": process.stdout.strip(),
                }
            except OSError as error:
                command_results[key] = {
                    "command": command,
                    "error": str(error),
                }
        (self.output / "provenance.json").write_text(
            json.dumps(data, indent=2) + "\n", encoding="utf-8"
        )

    def validate_checkout(self) -> bool:
        first_result = len(self.results)
        report_entries = self.initial_report.get("entries", [])
        self.check(
            "fresh report directory",
            not report_entries,
            "new or empty at startup"
            if not report_entries
            else "pre-existing entries: " + ", ".join(str(x) for x in report_entries),
            required=not self.args.allow_existing_report,
        )
        self.check(
            "Git checkout",
            bool(self.head),
            f"head={self.head or '<unknown>'}",
        )
        if self.args.expected_branch:
            self.check(
                "expected branch",
                self.branch == self.args.expected_branch,
                f"actual={self.branch or '<detached>'}; "
                f"expected={self.args.expected_branch}",
            )
            self.check(
                "expected commit",
                self.head == self.args.expected_head,
                f"actual={self.head or '<unknown>'}; "
                f"expected={self.args.expected_head}",
            )
        else:
            self.skip(
                "pinned checkout",
                "development run explicitly allowed by --allow-unpinned",
            )

        self.run("git diff check", ["git", "diff", "--check"])
        self.run("git cached diff check", ["git", "diff", "--cached", "--check"])
        dirty = self.capture("git", "status", "--porcelain=v1")
        self.check(
            "clean checkout",
            not dirty,
            "clean" if not dirty else dirty,
            required=not self.args.allow_dirty,
        )
        return all(
            result.status == "passed"
            for result in self.results[first_result:]
            if result.required
        )

    def validate_cmake_cache(self, cache: Path) -> bool:
        try:
            values = parse_cmake_cache(cache)
            issues = cmake_cache_issues(values, self.source, self.args.build_type)
        except OSError as error:
            issues = [str(error)]
        self.check(
            "CMake cache configuration",
            not issues,
            "valid" if not issues else "; ".join(issues),
        )
        return not issues

    def resolve_tool(self, name: str) -> Path | None:
        candidates = [self.build / "bin" / name]
        if os.name == "nt":
            candidates.insert(0, self.build / "bin" / f"{name}.exe")
        for path in candidates:
            if not path.is_file():
                continue
            if os.name == "nt" or os.access(path, os.X_OK):
                return path
        return None

    def verify_required_tools(self) -> bool:
        missing = [name for name in REQUIRED_TOOLS if not self.resolve_tool(name)]
        self.check(
            "acceptance tools",
            not missing,
            "all present and executable"
            if not missing
            else "missing or non-executable: " + ", ".join(missing),
        )
        return not missing

    def configure_and_build(self) -> bool:
        if self.args.require_cold_build:
            entries = self.initial_build.get("entries", [])
            if entries:
                self.check(
                    "cold build directory",
                    False,
                    "pre-existing entries: "
                    + ", ".join(str(entry) for entry in entries),
                )
                return False
            self.check(
                "cold build directory",
                True,
                "absent or empty at startup",
            )

        cache = self.build / "CMakeCache.txt"
        cache_exists = cache.is_file()

        if cache_exists and not (self.args.configure or self.args.skip_configure):
            self.check(
                "CMake cache selection",
                False,
                f"{cache} already exists; pass --configure to refresh it or "
                "--skip-configure to reuse and validate it",
            )
            return False

        if self.args.skip_configure and not cache_exists:
            self.check(
                "existing CMake cache",
                False,
                f"missing {cache}; remove --skip-configure or pass --configure",
            )
            return False

        should_configure = self.args.configure or not cache_exists
        if should_configure:
            self.build.mkdir(parents=True, exist_ok=True)
            result = self.run(
                "configure assertions build",
                [
                    "cmake",
                    "-S",
                    str(self.source / "llvm"),
                    "-B",
                    str(self.build),
                    "-G",
                    "Ninja",
                    "-DLLVM_ENABLE_PROJECTS=clang;lld",
                    "-DLLVM_TARGETS_TO_BUILD=X86",
                    "-DLLVM_ENABLE_ASSERTIONS=ON",
                    "-DLLVM_INCLUDE_TESTS=ON",
                    f"-DCMAKE_BUILD_TYPE={self.args.build_type}",
                ],
            )
            if result.status != "passed":
                return False

        if not self.validate_cmake_cache(cache):
            return False

        if self.args.skip_build:
            return self.verify_required_tools()

        result = self.run(
            "build IA-16 toolchain",
            [
                "cmake",
                "--build",
                str(self.build),
                "--parallel",
                str(self.args.jobs),
                "--target",
                *BUILD_TARGETS,
            ],
        )
        if result.status != "passed":
            return False
        return self.verify_required_tools()

    def lit_command(self) -> list[str] | None:
        candidates = (
            self.build / "bin/llvm-lit",
            self.build / "bin/llvm-lit.py",
            self.source / "llvm/utils/lit/lit.py",
        )
        for path in candidates:
            if not path.is_file():
                continue
            if os.access(path, os.X_OK) and path.suffix != ".py":
                return [str(path)]
            return [sys.executable, str(path)]
        return None

    def discover_ia16_tests(self, *roots: Path) -> list[str]:
        return discover_ia16_tests(*roots)

    def run_tests(self) -> None:
        lit = self.lit_command()
        if not lit:
            self.unavailable("locate llvm-lit", "llvm-lit was not found", True)
            return

        explicit_tests = (
            (
                "acceptance harness self-tests",
                self.source / "llvm/test/Other/ia16-acceptance-harness.test",
            ),
            (
                "OMF maximum communal regression",
                self.source
                / "llvm/test/tools/llvm-readobj/ia16-omf-maximum-communal.test",
            ),
        )
        for name, path in explicit_tests:
            if path.is_file():
                self.run(name, [*lit, "-sv", str(path)])
            else:
                self.unavailable(name, f"missing {path}", True)

        codegen = self.source / "llvm/test/CodeGen/X86/ia16"
        if codegen.is_dir():
            self.run("IA-16 CodeGen", [*lit, "-sv", str(codegen)])
        else:
            self.unavailable("IA-16 CodeGen", f"missing {codegen}", True)

        suites = (
            (
                "IA-16 MC/object",
                self.discover_ia16_tests(self.source / "llvm/test/MC/X86"),
                True,
            ),
            (
                "IA-16 Clang",
                self.discover_ia16_tests(
                    self.source / "clang/test/CodeGen",
                    self.source / "clang/test/Driver",
                    self.source / "clang/test/Preprocessor",
                    self.source / "clang/test/Sema",
                    self.source / "clang/test/SemaCXX",
                ),
                True,
            ),
            (
                "IA-16 linker/archive",
                self.discover_ia16_tests(
                    self.source / "lld/test",
                    self.source / "llvm/test/tools/llvm-ar",
                    self.source / "llvm/test/tools/llvm-objcopy",
                    self.source / "llvm/test/tools/llvm-readobj",
                ),
                True,
            ),
        )
        discovered: dict[str, list[str]] = {}
        for name, files, required in suites:
            discovered[name] = files
            if files:
                self.run(name, [*lit, "-sv", *files], required)
            else:
                self.unavailable(name, "no IA-16 tests discovered", required)

        (self.output / "discovered-tests.json").write_text(
            json.dumps(discovered, indent=2) + "\n", encoding="utf-8"
        )

        if self.args.broad:
            self.run(
                "broad X86 CodeGen",
                [*lit, "-sv", str(self.source / "llvm/test/CodeGen/X86")],
            )
            self.run(
                "broad X86 MC",
                [*lit, "-sv", str(self.source / "llvm/test/MC/X86")],
            )

    def write_tool_hashes(self) -> None:
        rows: list[dict[str, object]] = []
        missing: list[str] = []
        version_failures: list[str] = []
        for name in REQUIRED_TOOLS:
            path = self.resolve_tool(name)
            if not path:
                missing.append(name)
                continue
            try:
                process = subprocess.run(
                    [str(path), "--version"],
                    cwd=self.source,
                    text=True,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT,
                    check=False,
                )
                version: dict[str, object] = {
                    "returncode": process.returncode,
                    "output": process.stdout.strip(),
                }
                if process.returncode != 0:
                    version_failures.append(
                        f"{name} exited {process.returncode}"
                    )
            except OSError as error:
                version = {"error": str(error)}
                version_failures.append(f"{name}: {error}")
            stat = path.stat()
            rows.append(
                {
                    "name": name,
                    "path": str(path),
                    "size": stat.st_size,
                    "mode": oct(stat.st_mode & 0o777),
                    "sha256": file_sha256(path),
                    "version": version,
                }
            )

        self.check(
            "hash acceptance tools",
            not missing,
            "all hashed" if not missing else "missing: " + ", ".join(missing),
        )
        self.check(
            "acceptance tool versions",
            not version_failures,
            "all version commands passed"
            if not version_failures
            else "; ".join(version_failures),
        )
        (self.output / "tool-hashes.json").write_text(
            json.dumps(rows, indent=2) + "\n", encoding="utf-8"
        )

    def external_hook_command(self, command: str) -> list[str]:
        if os.name == "nt":
            return ["cmd.exe", "/d", "/s", "/c", command]
        shell = shutil.which("bash") or "/bin/sh"
        return [shell, "-lc", command]

    def run_external_hooks(self) -> None:
        for label, variable in HOOKS.items():
            command = os.environ.get(variable)
            required_when_missing = (
                self.args.require_external and label in REQUIRED_HOOKS
            )
            if not command:
                self.unavailable(label, f"set {variable}", required_when_missing)
                continue

            # Every configured hook is authoritative. This deliberately makes a
            # failing optional physical-hardware run release-blocking rather than
            # allowing the harness to ignore contrary evidence.
            self.run(
                label,
                self.external_hook_command(command),
                True,
                {
                    "IA16_ACCEPTANCE_SOURCE_DIR": str(self.source),
                    "IA16_ACCEPTANCE_BUILD_DIR": str(self.build),
                    "IA16_ACCEPTANCE_REPORT_DIR": str(self.output),
                    "IA16_ACCEPTANCE_GIT_HEAD": self.head,
                },
            )

    def write_report(self) -> None:
        counts = {
            status: sum(result.status == status for result in self.results)
            for status in ("passed", "failed", "skipped", "unavailable")
        }
        external_results = {
            result.name: result
            for result in self.results
            if result.name in HOOKS
        }
        external_passed = sum(
            result.status == "passed" for result in external_results.values()
        )
        external_complete = self.args.external and all(
            label in external_results
            and external_results[label].status == "passed"
            for label in REQUIRED_HOOKS
        )
        if self.failed:
            scope = "failed"
        elif external_complete:
            scope = "full"
        elif external_passed:
            scope = "partial-external"
        else:
            scope = "in-tree"

        manifest = {
            "schema": 3,
            "status": "failed" if self.failed else "passed",
            "scope": scope,
            "git_head": self.head,
            "git_branch": self.branch,
            "expected_head": self.args.expected_head,
            "expected_branch": self.args.expected_branch,
            "counts": counts,
            "external_hook_policy": {
                "required": REQUIRED_HOOKS,
                "optional": OPTIONAL_HOOKS,
            },
            "steps": [asdict(result) for result in self.results],
        }
        (self.output / "manifest.json").write_text(
            json.dumps(manifest, indent=2) + "\n", encoding="utf-8"
        )

        rows = [
            "| Gate | Required | Status | Log or note |",
            "|---|:---:|:---:|---|",
        ]
        for result in self.results:
            evidence = (result.log or result.note).replace("|", "\\|")
            rows.append(
                f"| {result.name} | {'yes' if result.required else 'no'} | "
                f"{result.status} | {evidence} |"
            )

        summary = "\n".join(
            [
                "# IA-16 acceptance result",
                "",
                f"Required gates: **{'FAIL' if self.failed else 'PASS'}**",
                f"Scope: **{scope}**",
                f"Commit: `{self.head or 'unknown'}`",
                "",
                f"PASS {counts['passed']} · FAIL {counts['failed']} · "
                f"SKIPPED {counts['skipped']} · "
                f"UNAVAILABLE {counts['unavailable']}",
                "",
                *rows,
                "",
                "Return the archive and checksum plus exact expected/actual "
                "behavior for every failure.",
                "",
            ]
        )
        (self.output / "ACCEPTANCE_SUMMARY.md").write_text(
            summary, encoding="utf-8"
        )
        (self.output / "summary.md").write_text(summary, encoding="utf-8")

        archive, checksum = report_archive_paths(self.output)
        with tarfile.open(archive, "w:gz") as output:
            output.add(self.output, arcname=self.output.name)
        digest = file_sha256(archive)
        checksum.write_text(f"{digest}  {archive.name}\n", encoding="utf-8")
        print(
            f"report={self.output}\narchive={archive}\n"
            f"checksum={checksum}\nsha256={digest}"
        )


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    run = AcceptanceRun(args)
    try:
        run.write_provenance()
        checkout_valid = run.validate_checkout()
        if checkout_valid:
            property_test = (
                run.source / "llvm/utils/ia16/validate-segmented-memmove.py"
            )
            if property_test.is_file():
                run.run(
                    "segmented memmove properties",
                    [
                        sys.executable,
                        str(property_test),
                        "--random-cases",
                        str(args.property_cases),
                        "--json",
                        str(run.output / "segmented-memmove-property.json"),
                    ],
                )
            else:
                run.unavailable(
                    "segmented memmove properties",
                    f"missing {property_test}",
                    True,
                )

            if run.configure_and_build():
                run.write_tool_hashes()
                run.run_tests()
            else:
                run.skip("in-tree LIT gates", "toolchain preparation failed", True)

            if args.external:
                run.run_external_hooks()
            else:
                for label, variable in HOOKS.items():
                    run.skip(label, f"pass --external and set {variable}")
        else:
            run.skip(
                "acceptance execution",
                "checkout provenance validation failed",
                True,
            )
    except KeyboardInterrupt:
        run.check("acceptance completion", False, "interrupted")
    except Exception as error:
        path = run.logs / "harness-exception.log"
        path.write_text(
            "".join(traceback.format_exception(error)), encoding="utf-8"
        )
        run.add(
            Result(
                "acceptance harness",
                True,
                "failed",
                [],
                str(path.relative_to(run.output)),
                note=str(error),
            )
        )
    finally:
        run.write_report()
    return int(run.failed)


if __name__ == "__main__":
    raise SystemExit(main())
