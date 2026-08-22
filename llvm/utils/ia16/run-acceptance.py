#!/usr/bin/env python3
"""Run IA-16 acceptance gates and preserve commands, logs, hashes, and versions."""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import platform
import shlex
import subprocess
import sys
import tarfile
import time
import traceback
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


def parse_args() -> argparse.Namespace:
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
        help="require and reuse an existing CMake cache",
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
    )
    parser.add_argument("--allow-dirty", action="store_true")
    parser.add_argument("--expected-head")
    parser.add_argument("--expected-branch")
    parser.add_argument("--property-cases", type=int, default=1_000_000)
    args = parser.parse_args()
    if args.jobs < 1 or args.property_cases < 0:
        parser.error("--jobs must be positive and --property-cases non-negative")
    if args.configure and args.skip_configure:
        parser.error("--configure and --skip-configure are mutually exclusive")
    if args.require_external:
        args.external = True
    return args


class AcceptanceRun:
    def __init__(self, args: argparse.Namespace):
        self.args = args
        self.source = args.source_dir.resolve()
        self.build = args.build_dir.resolve()
        self.output = args.report_dir.resolve()
        self.logs = self.output / "logs"
        self.logs.mkdir(parents=True, exist_ok=True)
        self.results: list[Result] = []
        self.failed = False
        self.sequence = 0
        self.head = self.capture("git", "rev-parse", "HEAD")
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
        data = {
            "generated_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
            "platform": platform.platform(),
            "machine": platform.machine(),
            "source": str(self.source),
            "build": str(self.build),
            "report": str(self.output),
            "build_type": self.args.build_type,
            "commands": {},
        }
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
                data["commands"][key] = {
                    "returncode": process.returncode,
                    "output": process.stdout.strip(),
                }
            except OSError as error:
                data["commands"][key] = {"error": str(error)}
        (self.output / "provenance.json").write_text(
            json.dumps(data, indent=2) + "\n"
        )

    def validate_checkout(self) -> None:
        self.check(
            "expected branch",
            not self.args.expected_branch or self.branch == self.args.expected_branch,
            f"actual={self.branch or '<detached>'}; "
            f"expected={self.args.expected_branch or '<any>'}",
        )
        self.check(
            "expected commit",
            not self.args.expected_head or self.head == self.args.expected_head,
            f"actual={self.head or '<unknown>'}; "
            f"expected={self.args.expected_head or '<any>'}",
        )
        self.run("git diff check", ["git", "diff", "--check"])
        dirty = self.capture("git", "status", "--porcelain=v1")
        self.check(
            "clean checkout",
            not dirty,
            "clean" if not dirty else dirty,
            required=not self.args.allow_dirty,
        )

    def configure_and_build(self) -> bool:
        cache = self.build / "CMakeCache.txt"
        if self.args.skip_configure and not cache.exists():
            self.check(
                "existing CMake cache",
                False,
                f"missing {cache}; remove --skip-configure",
            )
            return False

        if not self.args.skip_configure and (
            self.args.configure or not cache.exists()
        ):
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

        if self.args.skip_build:
            missing = [
                name
                for name in REQUIRED_TOOLS
                if not (self.build / "bin" / name).is_file()
            ]
            self.check(
                "existing acceptance tools",
                not missing,
                "all present" if not missing else "missing: " + ", ".join(missing),
            )
            return not missing

        return (
            self.run(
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
            ).status
            == "passed"
        )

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
        suffixes = {
            ".c",
            ".cc",
            ".cpp",
            ".ll",
            ".m",
            ".mm",
            ".s",
            ".S",
            ".test",
        }
        found: list[str] = []
        for base in roots:
            if not base.exists():
                continue
            for path in base.rglob("*"):
                if not path.is_file() or path.suffix not in suffixes:
                    continue
                try:
                    relevant = (
                        "ia16" in str(path).lower()
                        or "ia16" in path.read_text(errors="replace").lower()
                    )
                except OSError:
                    relevant = False
                if relevant:
                    found.append(str(path))
        return sorted(set(found))

    def run_tests(self) -> None:
        lit = self.lit_command()
        if not lit:
            self.unavailable("locate llvm-lit", "llvm-lit was not found", True)
            return

        communal_test = (
            self.source
            / "llvm/test/tools/llvm-readobj/ia16-omf-maximum-communal.test"
        )
        if communal_test.is_file():
            self.run(
                "OMF maximum communal regression",
                [*lit, "-sv", str(communal_test)],
            )
        else:
            self.unavailable(
                "OMF maximum communal regression",
                f"missing {communal_test}",
                True,
            )

        self.run(
            "IA-16 CodeGen",
            [*lit, "-sv", str(self.source / "llvm/test/CodeGen/X86/ia16")],
        )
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
        for name, files, required in suites:
            if files:
                self.run(name, [*lit, "-sv", *files], required)
            else:
                self.unavailable(name, "no IA-16 tests discovered", required)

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
        rows = []
        for name in REQUIRED_TOOLS:
            path = self.build / "bin" / name
            if path.is_file():
                rows.append(
                    {
                        "path": str(path),
                        "size": path.stat().st_size,
                        "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                    }
                )
        (self.output / "tool-hashes.json").write_text(
            json.dumps(rows, indent=2) + "\n"
        )

    def run_external_hooks(self) -> None:
        for label, variable in HOOKS.items():
            command = os.environ.get(variable)
            if not command:
                self.unavailable(label, f"set {variable}", self.args.require_external)
                continue
            self.run(
                label,
                ["bash", "-lc", command],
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
        skipped_external = [
            result
            for result in self.results
            if result.name in HOOKS
            and result.status in {"skipped", "unavailable"}
        ]
        if self.failed:
            scope = "failed"
        elif self.args.external and not skipped_external:
            scope = "full"
        else:
            scope = "in-tree"

        manifest = {
            "schema": 2,
            "status": "failed" if self.failed else "passed",
            "scope": scope,
            "git_head": self.head,
            "git_branch": self.branch,
            "counts": counts,
            "steps": [asdict(result) for result in self.results],
        }
        (self.output / "manifest.json").write_text(
            json.dumps(manifest, indent=2) + "\n"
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
        (self.output / "ACCEPTANCE_SUMMARY.md").write_text(summary)
        (self.output / "summary.md").write_text(summary)

        archive = self.output.with_suffix(".tar.gz")
        with tarfile.open(archive, "w:gz") as output:
            output.add(self.output, arcname=self.output.name)
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        checksum = archive.with_suffix(".tar.gz.sha256")
        checksum.write_text(f"{digest}  {archive.name}\n")
        print(f"report={self.output}\narchive={archive}\nsha256={digest}")


def main() -> int:
    args = parse_args()
    run = AcceptanceRun(args)
    try:
        run.write_provenance()
        run.validate_checkout()
        property_test = run.source / "llvm/utils/ia16/validate-segmented-memmove.py"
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
                "segmented memmove properties", f"missing {property_test}", True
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
    except KeyboardInterrupt:
        run.check("acceptance completion", False, "interrupted")
    except Exception as error:
        path = run.logs / "harness-exception.log"
        path.write_text("".join(traceback.format_exception(error)))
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
