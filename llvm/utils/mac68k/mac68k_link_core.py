#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""GNU-linker-compatible frontend for classic Macintosh 68K applications.

Clang invokes this program as the linker for the experimental
``m68k-apple-classic`` target. The frontend keeps ELF32/M68k as the inspectable
link-time format, adds the freestanding runtime, retains static relocations,
and serializes the result as a classic Macintosh application.

A versioned segment manifest may additionally turn separately linked ELF
images into near-model ``CODE`` resources. In that mode this frontend creates
resident A5 jump-table veneers, keeps explicitly exported resident functions,
links the resident ``CODE 1`` image, repacks it with extension segments, and
verifies the complete application.
"""

from __future__ import annotations

import argparse
import locale
import os
import pathlib
import shlex
import shutil
import subprocess
import sys
import tempfile
from collections.abc import Sequence
from typing import Any

import llvm_mac68k_pack as pack
import mac68k_verify as verify


class LinkError(RuntimeError):
    """Raised when the classic Mac linker frontend cannot continue."""


_RUNTIME_FILES = (
    "crt0.s",
    "runtime.s",
    "cxxabi.c",
    "mac68k.ld",
    "mac68k-segment.ld",
    "mac68k_applesingle.py",
    "mac68k_resources.py",
    "llvm_mac68k_pack.py",
    "mac68k_verify.py",
    "mac68k_verify_dispatch.py",
    "mac68k_segment_manifest.py",
    "mac68k_segment_elf.py",
    "mac68k_segment_code.py",
    "mac68k_segment_container.py",
)
_PREBUILT_RUNTIME_OBJECTS = ("crt0.o", "runtime.o", "cxxabi.o")

_COMPILE_DEFAULTS = (
    "--target=m68k-unknown-elf",
    "-mcpu=M68000",
    "-mcmodel=small",
    "-ffreestanding",
    "-fno-builtin",
    "-ffunction-sections",
    "-fdata-sections",
    "-ffixed-a4",
    "-ffixed-a5",
    "-fno-pic",
    "-fvisibility=hidden",
    "-fno-asynchronous-unwind-tables",
    "-fno-unwind-tables",
    "-fno-exceptions",
    "-nostdlibinc",
)


def _runtime_dir(script: pathlib.Path) -> pathlib.Path:
    configured = os.environ.get("MAC68K_RUNTIME_DIR")
    result = (
        pathlib.Path(configured)
        if configured
        else script.resolve().parent
    )
    missing = [
        str(result / name)
        for name in _RUNTIME_FILES
        if not (result / name).is_file()
    ]
    include = result / "include"
    if not include.is_dir():
        missing.append(str(include))
    if missing:
        raise LinkError(
            "incomplete classic Mac runtime: missing " + ", ".join(missing)
        )
    return result


def _find_tool(
    explicit: str | None,
    env_name: str,
    names: Sequence[str],
) -> str:
    if explicit:
        return explicit
    configured = os.environ.get(env_name)
    if configured:
        return configured
    for name in names:
        resolved = shutil.which(name)
        if resolved:
            return resolved
    raise LinkError(
        f"unable to locate {' or '.join(repr(name) for name in names)}; "
        f"pass an explicit option or set {env_name}"
    )


def _run(command: Sequence[str], *, echo: bool) -> None:
    if echo:
        print("+ " + " ".join(command), file=sys.stderr)
    process = subprocess.run(command, check=False)
    if process.returncode:
        raise SystemExit(process.returncode)


def _split_windows_command_line(text: str) -> list[str]:
    """Tokenize a Windows response file using CommandLineToArgvW rules."""

    result: list[str] = []
    index = 0
    length = len(text)
    while index < length:
        while index < length and text[index] in " \t\r\n":
            index += 1
        if index == length:
            break

        argument: list[str] = []
        quoted = False
        while index < length:
            if text[index] in " \t\r\n" and not quoted:
                break

            backslashes = 0
            while index < length and text[index] == "\\":
                backslashes += 1
                index += 1

            if index < length and text[index] == '"':
                argument.extend("\\" * (backslashes // 2))
                if backslashes % 2:
                    argument.append('"')
                elif (
                    quoted
                    and index + 1 < length
                    and text[index + 1] == '"'
                ):
                    argument.append('"')
                    index += 1
                else:
                    quoted = not quoted
                index += 1
                continue

            argument.extend("\\" * backslashes)
            if index == length:
                break
            argument.append(text[index])
            index += 1

        if quoted:
            raise LinkError("unterminated quote in response file")
        result.append("".join(argument))
        while index < length and text[index] in " \t\r\n":
            index += 1
    return result


def _tokenize_response_file(text: str) -> list[str]:
    if os.name == "nt":
        return _split_windows_command_line(text)
    try:
        return shlex.split(text, comments=False, posix=True)
    except ValueError as error:
        raise LinkError(f"malformed response file: {error}") from error


def _expand_response_files(
    arguments: Sequence[str],
    *,
    cwd: pathlib.Path | None = None,
    active: frozenset[pathlib.Path] = frozenset(),
    depth: int = 0,
) -> list[str]:
    """Expand nested ``@file`` arguments with cycle and depth protection."""

    if depth > 32:
        raise LinkError("response-file nesting exceeds 32 levels")
    working_directory = (cwd or pathlib.Path.cwd()).resolve()
    expanded: list[str] = []
    for argument in arguments:
        if argument.startswith("@@"):
            expanded.append(argument[1:])
            continue
        if not argument.startswith("@") or len(argument) == 1:
            expanded.append(argument)
            continue

        response_path = pathlib.Path(argument[1:])
        if not response_path.is_absolute():
            response_path = working_directory / response_path
        response_path = response_path.resolve()
        if response_path in active:
            raise LinkError(f"recursive response file: {response_path}")
        try:
            text = response_path.read_text(
                encoding=locale.getpreferredencoding(False)
            )
        except (OSError, UnicodeError) as error:
            raise LinkError(
                f"cannot read response file {response_path}: {error}"
            ) from error

        expanded.extend(
            _expand_response_files(
                _tokenize_response_file(text),
                cwd=working_directory,
                active=active | {response_path},
                depth=depth + 1,
            )
        )
    return expanded


_FRONTEND_VALUE_OPTIONS = {
    "--mac68k-clang",
    "--mac68k-ld-lld",
    "--mac68k-runtime-dir",
    "--mac68k-name",
    "--mac68k-creator",
    "--mac68k-format",
    "--mac68k-input-resource-fork",
    "--mac68k-resource-fork",
    "--mac68k-emit-elf",
    "--mac68k-segment-manifest",
    "--mac68k-preferred-size",
    "--mac68k-minimum-size",
    "--mac68k-size-flags",
}
_FRONTEND_FLAG_OPTIONS = {
    "--mac68k-no-verify",
    "--mac68k-print-commands",
}


def _hoist_frontend_options(arguments: Sequence[str]) -> list[str]:
    """Move namespaced frontend options found after ``--`` before it."""

    values = list(arguments)
    try:
        delimiter = values.index("--")
    except ValueError:
        return values

    frontend = values[:delimiter]
    linker = values[delimiter + 1 :]
    remaining: list[str] = []
    index = 0
    while index < len(linker):
        argument = linker[index]
        spelling = argument.split("=", 1)[0]
        if spelling in _FRONTEND_FLAG_OPTIONS:
            if "=" in argument:
                raise LinkError(f"{spelling} does not accept a value")
            frontend.append(argument)
            index += 1
            continue
        if spelling in _FRONTEND_VALUE_OPTIONS:
            frontend.append(argument)
            if "=" not in argument:
                if index + 1 == len(linker):
                    raise LinkError(f"{spelling} requires an argument")
                frontend.append(linker[index + 1])
                index += 2
            else:
                index += 1
            continue
        remaining.append(argument)
        index += 1
    return [*frontend, "--", *remaining]


def _split_output(
    arguments: Sequence[str],
) -> tuple[pathlib.Path | None, list[str]]:
    """Remove GNU ``-o`` forms and return their last value plus other args."""

    output: pathlib.Path | None = None
    result: list[str] = []
    index = 0
    while index < len(arguments):
        argument = arguments[index]
        if argument == "-o":
            if index + 1 == len(arguments):
                raise LinkError("-o requires an argument")
            output = pathlib.Path(arguments[index + 1])
            index += 2
            continue
        if argument.startswith("-o") and len(argument) > 2:
            output = pathlib.Path(argument[2:])
            index += 1
            continue
        result.append(argument)
        index += 1
    return output, result


def _strip_driver_only(arguments: Sequence[str]) -> list[str]:
    """Drop flags understood by this frontend rather than by LLD."""

    return [
        argument
        for argument in arguments
        if not argument.startswith("--sysroot=")
    ]


def _compile_runtime(
    *,
    clang: str,
    runtime: pathlib.Path,
    temporary: pathlib.Path,
    echo: bool,
) -> list[pathlib.Path]:
    common = [
        clang,
        *_COMPILE_DEFAULTS,
        "-isystem",
        str(runtime / "include"),
    ]
    outputs: list[pathlib.Path] = []
    for source in ("crt0.s", "runtime.s", "cxxabi.c"):
        output = temporary / (pathlib.Path(source).stem + ".o")
        command = [*common]
        if source.endswith(".c"):
            command.extend(
                ("-std=c11", "-Wno-unused-command-line-argument")
            )
        command.extend(
            ("-c", str(runtime / source), "-o", str(output))
        )
        _run(command, echo=echo)
        outputs.append(output)
    return outputs


def _runtime_objects(
    *,
    clang: str,
    runtime: pathlib.Path,
    temporary: pathlib.Path,
    echo: bool,
) -> list[pathlib.Path]:
    objects = [runtime / name for name in _PREBUILT_RUNTIME_OBJECTS]
    existing = [path.is_file() for path in objects]
    if all(existing):
        if echo:
            print(
                "+ using prebuilt classic Macintosh runtime objects: "
                + " ".join(str(path) for path in objects),
                file=sys.stderr,
            )
        return objects
    if any(existing):
        missing = [
            str(path)
            for path, present in zip(objects, existing)
            if not present
        ]
        raise LinkError(
            "partial prebuilt classic Mac runtime; missing "
            + ", ".join(missing)
        )
    return _compile_runtime(
        clang=clang,
        runtime=runtime,
        temporary=temporary,
        echo=echo,
    )


def _load_segment_manifest(path: pathlib.Path) -> Any:
    from mac68k_segment_manifest import load_manifest

    return load_manifest(path)


def _compile_segment_stubs(
    *,
    clang: str,
    manifest: Any,
    temporary: pathlib.Path,
    echo: bool,
) -> pathlib.Path:
    """Generate and assemble resident A5 veneers for extension exports."""

    from mac68k_segment_manifest import generate_stub_assembly

    source = temporary / "mac68k-segment-stubs.s"
    output = temporary / "mac68k-segment-stubs.o"
    source.write_text(
        generate_stub_assembly(manifest),
        encoding="utf-8",
    )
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
    return output


def _link_elf(
    *,
    linker: str,
    runtime: pathlib.Path,
    runtime_objects: Sequence[pathlib.Path],
    user_arguments: Sequence[str],
    output: pathlib.Path,
    echo: bool,
) -> None:
    command = [
        linker,
        "--emit-relocs",
        "--gc-sections",
        "--no-warn-rwx-segments",
        "-T",
        str(runtime / "mac68k.ld"),
        *(str(path) for path in runtime_objects),
        *_strip_driver_only(user_arguments),
        "-o",
        str(output),
    ]
    _run(command, echo=echo)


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
    """Package one resident ELF, optionally adding manifest CODE segments."""

    timestamp = pack.source_date_epoch()
    elf = pack.ELF32M68k.read(elf_path)
    imported = tuple(
        path.read_bytes() for path in input_resource_forks
    )
    resource_fork, macbinary = pack.package_elf(
        elf,
        name=name,
        creator=creator,
        preferred_size=preferred_size,
        minimum_size=minimum_size,
        size_flags=size_flags,
        resource_forks=imported,
        timestamp=timestamp,
    )

    if segment_manifest is None:
        container = pack.build_container(
            resource_fork,
            macbinary,
            container_format=container_format,
            name=name,
            creator=creator,
            timestamp=timestamp,
        )
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_bytes(container)
        final_resource_fork = resource_fork
        result = None
    else:
        from mac68k_segment_code import (
            verify_segmented_resource_fork,
        )
        from mac68k_segment_container import (
            ContainerImage,
            repack_application,
            write_container,
        )
        from mac68k_segment_elf import resolve_resident_exports

        resident_exports = resolve_resident_exports(
            elf, segment_manifest
        )
        base = ContainerImage(
            resource_fork=resource_fork,
            name=name,
            creator=creator,
            container_format="resource-fork",
        )
        final_resource_fork, _linked = repack_application(
            base,
            segment_manifest,
            resident_exports=resident_exports,
        )
        result = verify_segmented_resource_fork(
            final_resource_fork
        )
        write_container(
            output,
            final_resource_fork,
            container_format=container_format,
            name=name,
            creator=creator,
        )

    if resource_fork_path is not None:
        resource_fork_path.parent.mkdir(
            parents=True, exist_ok=True
        )
        resource_fork_path.write_bytes(final_resource_fork)
    return result


def _int_argument(text: str) -> int:
    try:
        return int(text, 0)
    except ValueError as error:
        raise argparse.ArgumentTypeError(
            f"invalid integer: {text!r}"
        ) from error


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="mac68k-link",
        description=(
            "Link ELF32/M68k inputs and emit a classic Macintosh application"
        ),
        allow_abbrev=False,
    )
    parser.add_argument("--mac68k-clang", dest="clang")
    parser.add_argument("--mac68k-ld-lld", dest="linker")
    parser.add_argument(
        "--mac68k-runtime-dir", type=pathlib.Path
    )
    parser.add_argument("--mac68k-name")
    parser.add_argument("--mac68k-creator", default="LLVM")
    parser.add_argument(
        "--mac68k-format",
        choices=pack._CONTAINER_FORMATS,
        default="macbinary",
    )
    parser.add_argument(
        "--mac68k-input-resource-fork",
        action="append",
        default=[],
        type=pathlib.Path,
        metavar="PATH",
        help="merge all resources from PATH; may be repeated",
    )
    parser.add_argument(
        "--mac68k-resource-fork", type=pathlib.Path
    )
    parser.add_argument(
        "--mac68k-emit-elf", type=pathlib.Path
    )
    parser.add_argument(
        "--mac68k-segment-manifest", type=pathlib.Path
    )
    parser.add_argument(
        "--mac68k-preferred-size",
        type=_int_argument,
        default=512 * 1024,
    )
    parser.add_argument(
        "--mac68k-minimum-size",
        type=_int_argument,
        default=128 * 1024,
    )
    parser.add_argument(
        "--mac68k-size-flags",
        type=_int_argument,
        default=0,
    )
    parser.add_argument(
        "--mac68k-no-verify", action="store_true"
    )
    parser.add_argument(
        "--mac68k-print-commands", action="store_true"
    )
    parser.add_argument(
        "-o", dest="output", type=pathlib.Path
    )
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    raw_arguments = _hoist_frontend_options(
        _expand_response_files(
            list(argv if argv is not None else sys.argv[1:])
        )
    )
    options, linker_args = _parser().parse_known_args(
        raw_arguments
    )
    linker_args = list(linker_args)
    if linker_args[:1] == ["--"]:
        linker_args.pop(0)

    embedded_output, linker_args = _split_output(linker_args)
    output = (
        options.output
        or embedded_output
        or pathlib.Path("a.out")
    )

    clang = _find_tool(
        options.clang,
        "MAC68K_CLANG",
        ("clang",),
    )
    linker = _find_tool(
        options.linker,
        "MAC68K_LD_LLD",
        ("ld.lld", "lld"),
    )
    runtime = (
        options.mac68k_runtime_dir
        or _runtime_dir(pathlib.Path(__file__))
    ).resolve()

    manifest = None
    if options.mac68k_segment_manifest is not None:
        manifest = _load_segment_manifest(
            options.mac68k_segment_manifest
        )

    if "-r" in linker_args or "--relocatable" in linker_args:
        if manifest is not None:
            raise LinkError(
                "--mac68k-segment-manifest is incompatible with "
                "relocatable links"
            )
        _run(
            [linker, *linker_args, "-o", str(output)],
            echo=options.mac68k_print_commands,
        )
        return 0

    output = output.resolve()
    with tempfile.TemporaryDirectory(
        prefix="mac68k-link-"
    ) as temporary_name:
        temporary = pathlib.Path(temporary_name)
        elf_path = temporary / "application.elf"
        runtime_objects = _runtime_objects(
            clang=clang,
            runtime=runtime,
            temporary=temporary,
            echo=options.mac68k_print_commands,
        )

        resident_arguments = list(linker_args)
        if manifest is not None:
            resident_exports = getattr(
                manifest, "resident_exports", ()
            )
            resident_arguments[:0] = [
                item
                for export in resident_exports
                for item in ("--undefined", export.symbol)
            ]
            resident_arguments.append(
                str(
                    _compile_segment_stubs(
                        clang=clang,
                        manifest=manifest,
                        temporary=temporary,
                        echo=options.mac68k_print_commands,
                    )
                )
            )

        _link_elf(
            linker=linker,
            runtime=runtime,
            runtime_objects=runtime_objects,
            user_arguments=resident_arguments,
            output=elf_path,
            echo=options.mac68k_print_commands,
        )

        if options.mac68k_emit_elf is not None:
            options.mac68k_emit_elf.parent.mkdir(
                parents=True, exist_ok=True
            )
            shutil.copyfile(
                elf_path, options.mac68k_emit_elf
            )

        _package(
            elf_path=elf_path,
            output=output,
            container_format=options.mac68k_format,
            name=options.mac68k_name or output.stem,
            creator=options.mac68k_creator,
            preferred_size=options.mac68k_preferred_size,
            minimum_size=options.mac68k_minimum_size,
            size_flags=options.mac68k_size_flags,
            input_resource_forks=(
                options.mac68k_input_resource_fork
            ),
            resource_fork_path=(
                options.mac68k_resource_fork
            ),
            segment_manifest=manifest,
        )

    if not options.mac68k_no_verify:
        if manifest is None:
            message = verify.verify(output)
        else:
            from mac68k_verify_dispatch import (
                verify as verify_application,
            )

            message = verify_application(output)
        print(message)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (LinkError, pack.PackError, OSError) as error:
        print(
            f"mac68k-link: error: {error}",
            file=sys.stderr,
        )
        raise SystemExit(1)
