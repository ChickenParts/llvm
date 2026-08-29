#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Build, stage, and verify LLVM-libc for classic Macintosh M68k."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import pathlib
import shlex
import shutil
import subprocess
import sys
import tempfile
from collections.abc import Iterable, Sequence
from dataclasses import dataclass
from typing import Any

TARGET_TRIPLE = "m68k-apple-classic"
MANIFEST_FORMAT = "llvm-mac68k-libc-manifest"
MANIFEST_VERSION = 1
ARCHIVE_MAGICS = (b"!<arch>\n", b"!<thin>\n")
EXPECTED_PUBLIC_HEADERS = (
    "ctype.h",
    "errno.h",
    "limits.h",
    "stdint.h",
    "stdlib.h",
    "string.h",
)


class LibcToolError(RuntimeError):
    """A user-facing LLVM-libc build or installation failure."""


@dataclass(frozen=True)
class BuildPlan:
    source_root: pathlib.Path
    build_dir: pathlib.Path
    install_prefix: pathlib.Path
    runtime_dir: pathlib.Path
    configure_command: tuple[str, ...]
    build_command: tuple[str, ...]


def _sha256(path: pathlib.Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def _safe_relative_path(value: str) -> pathlib.PurePosixPath:
    path = pathlib.PurePosixPath(value)
    if path.is_absolute() or not path.parts or any(
        part in {"", ".", ".."} for part in path.parts
    ):
        raise LibcToolError(f"unsafe manifest path: {value!r}")
    return path


def _program(value: pathlib.Path | None, default: str) -> pathlib.Path:
    text = os.fspath(value) if value is not None else default
    candidate = pathlib.Path(text).expanduser()
    if candidate.is_absolute() or candidate.parent != pathlib.Path("."):
        result = candidate.resolve()
        if not result.is_file():
            raise LibcToolError(f"executable does not exist: {result}")
        return result
    found = shutil.which(text)
    if found is None:
        raise LibcToolError(f"cannot find executable: {text}")
    return pathlib.Path(found).resolve()


def _clangxx(clang: pathlib.Path, explicit: pathlib.Path | None) -> pathlib.Path:
    if explicit is not None:
        return _program(explicit, "clang++")
    for candidate in (
        clang.with_name(clang.name.replace("clang", "clang++", 1)),
        clang.with_name("clang++"),
    ):
        if candidate.is_file():
            return candidate.resolve()
    return _program(None, "clang++")


def _source_root(explicit: pathlib.Path | None) -> pathlib.Path:
    configured = explicit or (
        pathlib.Path(os.environ["LLVM_PROJECT_SOURCE_DIR"])
        if "LLVM_PROJECT_SOURCE_DIR" in os.environ
        else None
    )
    starts = [configured] if configured is not None else [pathlib.Path.cwd()]
    starts.append(pathlib.Path(__file__).resolve().parent)
    for start in starts:
        for candidate in (start.resolve(), *start.resolve().parents):
            if (candidate / "runtimes" / "CMakeLists.txt").is_file() and (
                candidate / "libc" / "CMakeLists.txt"
            ).is_file():
                return candidate
    raise LibcToolError(
        "cannot locate llvm-project source root; pass --source-root or set "
        "LLVM_PROJECT_SOURCE_DIR"
    )


def _runtime_dir(explicit: pathlib.Path | None, clang: pathlib.Path) -> pathlib.Path:
    if explicit is not None:
        return explicit.expanduser().resolve()
    if "MAC68K_RUNTIME_DIR" in os.environ:
        return pathlib.Path(os.environ["MAC68K_RUNTIME_DIR"]).expanduser().resolve()
    try:
        result = subprocess.run(
            [str(clang), "--print-resource-dir"],
            check=True,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
    except (OSError, subprocess.CalledProcessError) as error:
        detail = getattr(error, "stderr", "") or str(error)
        raise LibcToolError(
            f"cannot query Clang resource directory: {detail.strip()}"
        ) from error
    resource = result.stdout.strip()
    if not resource:
        raise LibcToolError(f"{clang} returned an empty resource directory")
    return pathlib.Path(resource).expanduser().resolve() / "mac68k"


def _validate_archive(path: pathlib.Path) -> None:
    if not path.is_file():
        raise LibcToolError(f"LLVM-libc archive does not exist: {path}")
    with path.open("rb") as stream:
        if stream.read(8) not in ARCHIVE_MAGICS:
            raise LibcToolError(f"not an ar archive: {path}")


def _find_archive(prefix: pathlib.Path) -> pathlib.Path:
    candidates = (
        prefix / "lib" / TARGET_TRIPLE / "libc.a",
        prefix / "lib64" / TARGET_TRIPLE / "libc.a",
        prefix / "lib" / "libc.a",
        prefix / "lib64" / "libc.a",
    )
    for candidate in candidates:
        if candidate.is_file():
            _validate_archive(candidate)
            return candidate
    matches = sorted(prefix.glob(f"lib*/**/{TARGET_TRIPLE}/libc.a"))
    if len(matches) != 1:
        if not matches:
            raise LibcToolError(
                f"cannot find installed {TARGET_TRIPLE} libc.a under {prefix}"
            )
        raise LibcToolError(
            "multiple classic Macintosh libc archives found: "
            + ", ".join(str(path) for path in matches)
        )
    _validate_archive(matches[0])
    return matches[0]


def _find_include_root(prefix: pathlib.Path) -> pathlib.Path:
    for candidate in (prefix / "include" / TARGET_TRIPLE, prefix / "include"):
        if candidate.is_dir() and any(path.is_file() for path in candidate.rglob("*")):
            return candidate
    raise LibcToolError(f"cannot find installed LLVM-libc headers under {prefix}")


def _headers(include_root: pathlib.Path) -> list[pathlib.Path]:
    files = sorted(path for path in include_root.rglob("*") if path.is_file())
    names = {path.relative_to(include_root).as_posix() for path in files}
    missing = [name for name in EXPECTED_PUBLIC_HEADERS if name not in names]
    if missing:
        raise LibcToolError(
            "installed LLVM-libc headers are incomplete; missing " + ", ".join(missing)
        )
    return files


def _atomic_copy(source: pathlib.Path, destination: pathlib.Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    descriptor, temporary_name = tempfile.mkstemp(
        prefix=f".{destination.name}.", dir=destination.parent
    )
    temporary = pathlib.Path(temporary_name)
    try:
        with os.fdopen(descriptor, "wb") as output, source.open("rb") as input_stream:
            shutil.copyfileobj(input_stream, output, length=1024 * 1024)
            output.flush()
            os.fsync(output.fileno())
        os.chmod(temporary, source.stat().st_mode & 0o777)
        os.replace(temporary, destination)
    finally:
        temporary.unlink(missing_ok=True)


def _atomic_json(path: pathlib.Path, document: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    descriptor, temporary_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    temporary = pathlib.Path(temporary_name)
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8", newline="\n") as stream:
            json.dump(document, stream, indent=2, sort_keys=True)
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())
        os.chmod(temporary, 0o644)
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def stage_install(
    install_prefix: str | pathlib.Path, runtime_dir: str | pathlib.Path
) -> dict[str, Any]:
    prefix = pathlib.Path(install_prefix).expanduser().resolve()
    runtime = pathlib.Path(runtime_dir).expanduser().resolve()
    archive = _find_archive(prefix)
    include_root = _find_include_root(prefix)
    headers = _headers(include_root)

    destination_archive = runtime / "lib" / "libc.a"
    _atomic_copy(archive, destination_archive)
    header_records: list[dict[str, Any]] = []
    for source in headers:
        relative = source.relative_to(include_root)
        destination = runtime / "include" / relative
        if source.resolve() != destination.resolve():
            _atomic_copy(source, destination)
        header_records.append(
            {
                "path": (pathlib.PurePosixPath("include") / relative).as_posix(),
                "bytes": destination.stat().st_size,
                "sha256": _sha256(destination),
            }
        )

    manifest: dict[str, Any] = {
        "format": MANIFEST_FORMAT,
        "version": MANIFEST_VERSION,
        "target": TARGET_TRIPLE,
        "source": {
            "archive": archive.relative_to(prefix).as_posix(),
            "include_root": include_root.relative_to(prefix).as_posix(),
        },
        "archive": {
            "path": "lib/libc.a",
            "bytes": destination_archive.stat().st_size,
            "sha256": _sha256(destination_archive),
        },
        "headers": header_records,
    }
    _atomic_json(runtime / "lib" / "libc.manifest.json", manifest)
    verify_runtime(runtime)
    return manifest


def _manifest(runtime: pathlib.Path) -> dict[str, Any]:
    path = runtime / "lib" / "libc.manifest.json"
    try:
        document = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError as error:
        raise LibcToolError(f"LLVM-libc manifest does not exist: {path}") from error
    except (OSError, json.JSONDecodeError) as error:
        raise LibcToolError(f"cannot read LLVM-libc manifest {path}: {error}") from error
    if not isinstance(document, dict):
        raise LibcToolError("LLVM-libc manifest root must be an object")
    return document


def _verify_file(runtime: pathlib.Path, entry: dict[str, Any]) -> pathlib.Path:
    value = entry.get("path")
    if not isinstance(value, str):
        raise LibcToolError("LLVM-libc manifest file entry has no path")
    relative = _safe_relative_path(value)
    path = runtime.joinpath(*relative.parts)
    expected_bytes = entry.get("bytes")
    expected_hash = entry.get("sha256")
    if not path.is_file():
        raise LibcToolError(f"installed LLVM-libc file is missing: {path}")
    if not isinstance(expected_bytes, int) or expected_bytes < 0:
        raise LibcToolError(f"invalid byte count for {value}")
    if not isinstance(expected_hash, str) or len(expected_hash) != 64:
        raise LibcToolError(f"invalid SHA-256 for {value}")
    if path.stat().st_size != expected_bytes:
        raise LibcToolError(f"installed LLVM-libc size mismatch: {path}")
    if _sha256(path) != expected_hash:
        raise LibcToolError(f"installed LLVM-libc checksum mismatch: {path}")
    return path


def verify_runtime(runtime_dir: str | pathlib.Path) -> dict[str, Any]:
    runtime = pathlib.Path(runtime_dir).expanduser().resolve()
    document = _manifest(runtime)
    if document.get("format") != MANIFEST_FORMAT:
        raise LibcToolError("unknown LLVM-libc manifest format")
    if document.get("version") != MANIFEST_VERSION:
        raise LibcToolError("unsupported LLVM-libc manifest version")
    if document.get("target") != TARGET_TRIPLE:
        raise LibcToolError("LLVM-libc manifest target does not match")

    archive_entry = document.get("archive")
    header_entries = document.get("headers")
    if not isinstance(archive_entry, dict) or not isinstance(header_entries, list):
        raise LibcToolError("LLVM-libc manifest is missing archive or header records")
    archive = _verify_file(runtime, archive_entry)
    _validate_archive(archive)

    observed: set[str] = set()
    for entry in header_entries:
        if not isinstance(entry, dict):
            raise LibcToolError("LLVM-libc header record must be an object")
        path = _verify_file(runtime, entry)
        observed.add(path.relative_to(runtime / "include").as_posix())
    missing = [name for name in EXPECTED_PUBLIC_HEADERS if name not in observed]
    if missing:
        raise LibcToolError(
            "LLVM-libc manifest omits required headers: " + ", ".join(missing)
        )
    return document


def _probe(clang: pathlib.Path) -> None:
    with tempfile.TemporaryDirectory(prefix="mac68k-libc-probe-") as directory:
        output = pathlib.Path(directory) / "probe.o"
        try:
            subprocess.run(
                [
                    str(clang),
                    f"--target={TARGET_TRIPLE}",
                    "-mcpu=M68000",
                    "-ffreestanding",
                    "-x",
                    "c",
                    "-c",
                    "-",
                    "-o",
                    str(output),
                ],
                input="int mac68k_libc_probe(void) { return 0; }\n",
                check=True,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )
        except (OSError, subprocess.CalledProcessError) as error:
            detail = getattr(error, "stderr", "") or str(error)
            raise LibcToolError(
                f"Clang cannot compile for {TARGET_TRIPLE}: {detail.strip()}"
            ) from error


def make_build_plan(
    *,
    source_root: pathlib.Path,
    build_dir: pathlib.Path,
    install_prefix: pathlib.Path,
    runtime_dir: pathlib.Path,
    clang: pathlib.Path,
    clangxx: pathlib.Path,
    cmake: pathlib.Path,
    generator: str,
    build_type: str,
    jobs: int | None,
    cmake_arguments: Iterable[str] = (),
) -> BuildPlan:
    configure = (
        str(cmake),
        "-G",
        generator,
        "-S",
        str(source_root / "runtimes"),
        "-B",
        str(build_dir),
        f"-DCMAKE_BUILD_TYPE={build_type}",
        "-DLLVM_ENABLE_RUNTIMES=libc",
        "-DLLVM_LIBC_FULL_BUILD=ON",
        f"-DLIBC_TARGET_TRIPLE={TARGET_TRIPLE}",
        f"-DCMAKE_C_COMPILER={clang}",
        f"-DCMAKE_CXX_COMPILER={clangxx}",
        "-DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY",
        "-DLLVM_INCLUDE_TESTS=OFF",
        "-DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=OFF",
        "-DLIBC_ENABLE_USE_BY_CLANG=OFF",
        "-DLLVM_LIBC_ENABLE_LINTING=OFF",
        f"-DCMAKE_INSTALL_PREFIX={install_prefix}",
        *cmake_arguments,
    )
    build = [str(cmake), "--build", str(build_dir), "--target", "install-libc"]
    if jobs is not None:
        if jobs <= 0:
            raise LibcToolError("--jobs must be greater than zero")
        build.extend(("--parallel", str(jobs)))
    return BuildPlan(
        source_root,
        build_dir,
        install_prefix,
        runtime_dir,
        configure,
        tuple(build),
    )


def _run(command: Sequence[str]) -> None:
    print("+ " + shlex.join(command), file=sys.stderr)
    try:
        subprocess.run(command, check=True)
    except OSError as error:
        raise LibcToolError(f"cannot execute {command[0]}: {error}") from error
    except subprocess.CalledProcessError as error:
        raise LibcToolError(
            f"command failed with exit status {error.returncode}: {shlex.join(command)}"
        ) from error


def _build(args: argparse.Namespace) -> pathlib.Path:
    source = _source_root(args.source_root)
    clang = _program(args.clang, "clang")
    clangxx = _clangxx(clang, args.clangxx)
    cmake = _program(args.cmake, "cmake")
    runtime = _runtime_dir(args.runtime_dir, clang)
    build = (args.build_dir or source / "build-mac68k-libc").expanduser().resolve()
    prefix = (args.install_prefix or build / "install").expanduser().resolve()
    if prefix == runtime or prefix in runtime.parents or runtime in prefix.parents:
        raise LibcToolError("install prefix and Mac68k runtime must not overlap")
    if prefix.exists():
        try:
            prefix.relative_to(build)
        except ValueError:
            if any(prefix.iterdir()):
                raise LibcToolError(
                    f"refusing to clean nonempty external install prefix: {prefix}"
                )
            prefix.rmdir()
        else:
            shutil.rmtree(prefix)
    if not args.skip_compiler_probe:
        _probe(clang)
    plan = make_build_plan(
        source_root=source,
        build_dir=build,
        install_prefix=prefix,
        runtime_dir=runtime,
        clang=clang,
        clangxx=clangxx,
        cmake=cmake,
        generator=args.generator,
        build_type=args.build_type,
        jobs=args.jobs,
        cmake_arguments=args.cmake_arg,
    )
    _run(plan.configure_command)
    _run(plan.build_command)
    stage_install(prefix, runtime)
    return runtime


def _add_runtime_options(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--runtime-dir", type=pathlib.Path)
    parser.add_argument("--clang", type=pathlib.Path)


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="llvm-mac68k-libc")
    commands = parser.add_subparsers(dest="command", required=True)

    build = commands.add_parser("build", help="build, install, and stage LLVM-libc")
    build.add_argument("--source-root", type=pathlib.Path)
    build.add_argument("--build-dir", type=pathlib.Path)
    build.add_argument("--install-prefix", type=pathlib.Path)
    _add_runtime_options(build)
    build.add_argument("--clangxx", type=pathlib.Path)
    build.add_argument("--cmake", type=pathlib.Path)
    build.add_argument("--generator", default="Ninja")
    build.add_argument("--build-type", default="Release")
    build.add_argument("--jobs", type=int)
    build.add_argument("--cmake-arg", action="append", default=[])
    build.add_argument("--skip-compiler-probe", action="store_true")

    stage = commands.add_parser("stage", help="stage an install-libc prefix")
    stage.add_argument("--install-prefix", type=pathlib.Path, required=True)
    _add_runtime_options(stage)

    verify = commands.add_parser("verify", help="verify a staged LLVM-libc")
    _add_runtime_options(verify)
    verify.add_argument("--json", action="store_true")
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    args = _parser().parse_args(argv)
    try:
        if args.command == "build":
            runtime = _build(args)
            print(f"installed {TARGET_TRIPLE} LLVM-libc into {runtime}")
        else:
            clang = _program(args.clang, "clang")
            runtime = _runtime_dir(args.runtime_dir, clang)
            if args.command == "stage":
                stage_install(args.install_prefix, runtime)
                print(f"installed {TARGET_TRIPLE} LLVM-libc into {runtime}")
            else:
                document = verify_runtime(runtime)
                if args.json:
                    json.dump(document, sys.stdout, indent=2, sort_keys=True)
                    sys.stdout.write("\n")
                else:
                    print(
                        f"verified {document['archive']['bytes']} byte libc.a and "
                        f"{len(document['headers'])} headers in {runtime}"
                    )
        return 0
    except (LibcToolError, OSError) as error:
        print(f"llvm-mac68k-libc: error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
