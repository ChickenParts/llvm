#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Classic Macintosh linker frontend with target integration overlays.

The stable linker implementation lives in ``mac68k_link_core.py``. Executing it
in this module's namespace preserves the established import, monkeypatch, and
command-line surface while allowing small target-specific extensions without
copying the whole linker frontend for each feature tranche.
"""

from __future__ import annotations

import pathlib as _bootstrap_pathlib
import json as _bootstrap_json

_CORE_PATH = _bootstrap_pathlib.Path(__file__).with_name(
    "mac68k_link_core.py"
)
try:
    _CORE_SOURCE = _CORE_PATH.read_text(encoding="utf-8")
except OSError as _error:
    raise RuntimeError(
        f"cannot read classic Mac linker core {_CORE_PATH}: {_error}"
    ) from _error

_CORE_MAIN_MARKER = '\nif __name__ == "__main__":\n'
if _CORE_MAIN_MARKER not in _CORE_SOURCE:
    raise RuntimeError(
        f"classic Mac linker core {_CORE_PATH} has no main guard"
    )

exec(
    compile(
        _CORE_SOURCE.split(_CORE_MAIN_MARKER, 1)[0],
        str(_CORE_PATH),
        "exec",
    ),
    globals(),
    globals(),
)

del _CORE_SOURCE

_BASE_PARSER = _parser
_BASE_PACKAGE = _package
_BASE_RUN = _run
_BASE_COMPILE_RUNTIME = _compile_runtime
_BASE_RUNTIME_OBJECTS = _runtime_objects
_BASE_MAIN = main
_RESOURCE_SOURCES: list[pathlib.Path] = []
_SDK_ROOT: pathlib.Path | None = None
_LIBC_ARCHIVE: pathlib.Path | None = None
_LIBC_ARCHIVE_SOURCE: str | None = None
_NO_DEFAULT_LIBC = False

_RUNTIME_FILES = tuple(
    dict.fromkeys(
        (
            *_RUNTIME_FILES,
            "int64.c",
            "bitops.c",
            "fpconv.c",
            "fpcompare.c",
            "softfloat.c",
            "softdouble.c",
            "overflow.c",
            "mac68k_link_core.py",
            "mac68k_rez.py",
            "mac68k_binhex.py",
        )
    )
)
_PREBUILT_RUNTIME_OBJECTS = (
    *_PREBUILT_RUNTIME_OBJECTS,
    "softfloat.o",
    "softdouble.o",
)
_FRONTEND_VALUE_OPTIONS.update(
    {
        "--mac68k-input-resource-source",
        "--mac68k-sdk-root",
        "--mac68k-libc",
    }
)
_FRONTEND_FLAG_OPTIONS.update(
    {
        "--mac68k-no-default-libc",
    }
)


class _ResourceSourceAction(argparse.Action):
    """Record a source resource path for the later packaging stage."""

    def __call__(
        self,
        parser: argparse.ArgumentParser,
        namespace: argparse.Namespace,
        values: pathlib.Path,
        option_string: str | None = None,
    ) -> None:
        path = pathlib.Path(values)
        current = list(getattr(namespace, self.dest, ()) or ())
        current.append(path)
        setattr(namespace, self.dest, current)
        _RESOURCE_SOURCES.append(path)


def _validate_sdk_root(value: str | pathlib.Path) -> pathlib.Path:
    """Return a complete generated SDK root or raise a linker diagnostic."""

    root = pathlib.Path(value).expanduser().resolve()
    required = (
        root / "include" / "MacToolbox.h",
        root / "runtime" / "toolbox_stubs.s",
        root / "generation.json",
    )
    missing = [str(path) for path in required if not path.is_file()]
    if missing:
        raise LinkError(
            "incomplete generated classic Mac SDK: missing "
            + ", ".join(missing)
        )
    try:
        manifest = _bootstrap_json.loads(
            (root / "generation.json").read_text(encoding="utf-8")
        )
    except (OSError, UnicodeError, _bootstrap_json.JSONDecodeError) as error:
        raise LinkError(
            f"cannot read generated classic Mac SDK manifest: {error}"
        ) from error
    if (
        not isinstance(manifest, dict)
        or manifest.get("format") != "llvm-mac68k-sdk-generation"
        or manifest.get("version") != 1
    ):
        raise LinkError(
            "generated classic Mac SDK has an unsupported generation manifest"
        )
    return root


class _SDKRootAction(argparse.Action):
    """Validate and record the generated SDK overlay selected by the caller."""

    def __call__(
        self,
        parser: argparse.ArgumentParser,
        namespace: argparse.Namespace,
        values: pathlib.Path,
        option_string: str | None = None,
    ) -> None:
        global _SDK_ROOT
        _SDK_ROOT = _validate_sdk_root(values)
        setattr(namespace, self.dest, _SDK_ROOT)


def _validate_libc_archive(value: str | pathlib.Path) -> pathlib.Path:
    """Return a readable LLVM-libc archive or raise a linker diagnostic."""

    archive = pathlib.Path(value).expanduser().resolve()
    if not archive.is_file():
        raise LinkError(
            f"classic Macintosh LLVM-libc archive does not exist: {archive}"
        )
    return archive


class _LibcArchiveAction(argparse.Action):
    """Validate and record an explicit LLVM-libc archive."""

    def __call__(
        self,
        parser: argparse.ArgumentParser,
        namespace: argparse.Namespace,
        values: pathlib.Path,
        option_string: str | None = None,
    ) -> None:
        global _LIBC_ARCHIVE, _LIBC_ARCHIVE_SOURCE
        _LIBC_ARCHIVE = _validate_libc_archive(values)
        _LIBC_ARCHIVE_SOURCE = "option"
        setattr(namespace, self.dest, _LIBC_ARCHIVE)


class _NoDefaultLibcAction(argparse.Action):
    """Record that the driver requested no default C library."""

    def __init__(self, option_strings: Sequence[str], dest: str, **kwargs: Any):
        super().__init__(option_strings, dest, nargs=0, **kwargs)

    def __call__(
        self,
        parser: argparse.ArgumentParser,
        namespace: argparse.Namespace,
        values: None,
        option_string: str | None = None,
    ) -> None:
        global _NO_DEFAULT_LIBC
        _NO_DEFAULT_LIBC = True
        setattr(namespace, self.dest, True)


def _parser() -> argparse.ArgumentParser:
    global _SDK_ROOT
    global _LIBC_ARCHIVE, _LIBC_ARCHIVE_SOURCE, _NO_DEFAULT_LIBC

    parser = _BASE_PARSER()
    parser.add_argument(
        "--mac68k-input-resource-source",
        action=_ResourceSourceAction,
        default=[],
        type=pathlib.Path,
        metavar="PATH",
        help=(
            "compile and merge raw-data resource source from PATH; "
            "may be repeated"
        ),
    )

    default_sdk: pathlib.Path | None = None
    configured_sdk = os.environ.get("MAC68K_SDK_ROOT")
    if configured_sdk:
        default_sdk = _validate_sdk_root(configured_sdk)
        _SDK_ROOT = default_sdk
    parser.add_argument(
        "--mac68k-sdk-root",
        action=_SDKRootAction,
        default=default_sdk,
        type=pathlib.Path,
        metavar="PATH",
        help=(
            "link generated Toolbox bridges from PATH/runtime and pair them "
            "with headers from PATH/include"
        ),
    )

    default_libc: pathlib.Path | None = None
    configured_libc = os.environ.get("MAC68K_LIBC")
    if configured_libc:
        default_libc = _validate_libc_archive(configured_libc)
        _LIBC_ARCHIVE = default_libc
        _LIBC_ARCHIVE_SOURCE = "environment"
    parser.add_argument(
        "--mac68k-libc",
        action=_LibcArchiveAction,
        default=default_libc,
        type=pathlib.Path,
        metavar="PATH",
        help=(
            "use PATH as the classic Macintosh LLVM-libc archive instead of "
            "runtime-relative discovery"
        ),
    )
    parser.add_argument(
        "--mac68k-no-default-libc",
        action=_NoDefaultLibcAction,
        default=False,
        help=(
            "do not discover or link a default LLVM-libc archive; explicit "
            "archives in the linker input list remain untouched"
        ),
    )
    return parser


def _compile_runtime(
    *,
    clang: str,
    runtime: pathlib.Path,
    temporary: pathlib.Path,
    echo: bool,
) -> list[pathlib.Path]:
    outputs = _BASE_COMPILE_RUNTIME(
        clang=clang,
        runtime=runtime,
        temporary=temporary,
        echo=echo,
    )
    arithmetic: list[pathlib.Path] = []
    for source_name in ("softfloat.c", "softdouble.c"):
        source = runtime / source_name
        output = temporary / (source.stem + ".o")
        _run(
            [
                clang,
                *_COMPILE_DEFAULTS,
                "-isystem",
                str(runtime / "include"),
                "-std=c11",
                "-Wno-unused-command-line-argument",
                "-c",
                str(source),
                "-o",
                str(output),
            ],
            echo=echo,
        )
        arithmetic.append(output)
    return [*outputs, *arithmetic]


def _runtime_objects(
    *,
    clang: str,
    runtime: pathlib.Path,
    temporary: pathlib.Path,
    echo: bool,
) -> list[pathlib.Path]:
    outputs = _BASE_RUNTIME_OBJECTS(
        clang=clang,
        runtime=runtime,
        temporary=temporary,
        echo=echo,
    )
    if _SDK_ROOT is None:
        return outputs

    source = _SDK_ROOT / "runtime" / "toolbox_stubs.s"
    output = temporary / "mac68k-sdk-toolbox.o"
    _run(
        [
            clang,
            *_COMPILE_DEFAULTS,
            "-c",
            str(source),
            "-o",
            str(output),
        ],
        echo=echo,
    )
    return [*outputs, output]


def _find_libc_archive(runtime: pathlib.Path) -> pathlib.Path | None:
    """Resolve the default C library selected for a final link."""

    if _NO_DEFAULT_LIBC:
        if _LIBC_ARCHIVE_SOURCE == "option":
            raise LinkError(
                "--mac68k-libc cannot be combined with "
                "--mac68k-no-default-libc"
            )
        return None
    if _LIBC_ARCHIVE is not None:
        return _LIBC_ARCHIVE

    candidates = (
        runtime / "lib" / "libc.a",
        runtime / "libc.a",
        runtime / "lib" / "m68k-apple-classic" / "libc.a",
    )
    for candidate in candidates:
        if candidate.is_file():
            return candidate
    return None


def _link_elf(
    *,
    linker: str,
    runtime: pathlib.Path,
    runtime_objects: Sequence[pathlib.Path],
    user_arguments: Sequence[str],
    output: pathlib.Path,
    echo: bool,
) -> None:
    libc_archive = _find_libc_archive(runtime)
    command = [
        linker,
        "--emit-relocs",
        "--gc-sections",
        "--no-warn-rwx-segments",
        "-T",
        str(runtime / "mac68k.ld"),
        *(str(path) for path in runtime_objects),
        *_strip_driver_only(user_arguments),
    ]
    if libc_archive is not None:
        # Static libraries must follow the objects and explicit user inputs
        # whose unresolved references they satisfy.
        command.append(str(libc_archive))
    command.extend(("-o", str(output)))
    _run(command, echo=echo)


def _run(command: Sequence[str], *, echo: bool) -> None:
    is_relocatable = any(
        argument in ("-r", "--relocatable")
        for argument in command[1:]
    )
    if _RESOURCE_SOURCES and is_relocatable:
        raise LinkError(
            "--mac68k-input-resource-source is incompatible with "
            "relocatable links"
        )
    if _SDK_ROOT is not None and is_relocatable:
        raise LinkError(
            "--mac68k-sdk-root is a final-link option and is incompatible "
            "with relocatable links"
        )
    if _LIBC_ARCHIVE_SOURCE == "option" and is_relocatable:
        raise LinkError(
            "--mac68k-libc is a final-link option and is incompatible "
            "with relocatable links"
        )
    _BASE_RUN(command, echo=echo)


def _package(
    *,
    elf_path: pathlib.Path,
    output: pathlib.Path,
    container_format: str,
    name: str,
    creator: str,
    preferred_size: int,
    minimum_size: int,
    size_flags: int,
    input_resource_forks: Sequence[pathlib.Path],
    resource_fork_path: pathlib.Path | None,
    segment_manifest: Any | None = None,
) -> tuple[int, int] | None:
    if not _RESOURCE_SOURCES:
        return _BASE_PACKAGE(
            elf_path=elf_path,
            output=output,
            container_format=container_format,
            name=name,
            creator=creator,
            preferred_size=preferred_size,
            minimum_size=minimum_size,
            size_flags=size_flags,
            input_resource_forks=input_resource_forks,
            resource_fork_path=resource_fork_path,
            segment_manifest=segment_manifest,
        )

    from mac68k_rez import compile_sources

    with tempfile.TemporaryDirectory(
        prefix="mac68k-link-resources-"
    ) as temporary_name:
        compiled = pathlib.Path(temporary_name) / "Sources.rsrc"
        compiled.write_bytes(compile_sources(tuple(_RESOURCE_SOURCES)))
        return _BASE_PACKAGE(
            elf_path=elf_path,
            output=output,
            container_format=container_format,
            name=name,
            creator=creator,
            preferred_size=preferred_size,
            minimum_size=minimum_size,
            size_flags=size_flags,
            input_resource_forks=(*input_resource_forks, compiled),
            resource_fork_path=resource_fork_path,
            segment_manifest=segment_manifest,
        )


def _reset_overlay_state() -> None:
    global _SDK_ROOT
    global _LIBC_ARCHIVE, _LIBC_ARCHIVE_SOURCE, _NO_DEFAULT_LIBC

    _RESOURCE_SOURCES.clear()
    _SDK_ROOT = None
    _LIBC_ARCHIVE = None
    _LIBC_ARCHIVE_SOURCE = None
    _NO_DEFAULT_LIBC = False


def main(argv: Sequence[str] | None = None) -> int:
    _reset_overlay_state()
    try:
        return _BASE_MAIN(argv)
    finally:
        _reset_overlay_state()


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (LinkError, pack.PackError, OSError) as error:
        print(
            f"mac68k-link: error: {error}",
            file=sys.stderr,
        )
        raise SystemExit(1)
