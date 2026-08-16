#!/usr/bin/env python3
from __future__ import annotations

import re
from pathlib import Path

ROOT = Path.cwd()


def read(rel: str) -> str:
    return (ROOT / rel).read_text()


def write(rel: str, text: str) -> None:
    # Folding a wrapper changes the full-file diff identity. Normalize trailing
    # whitespace in only those merged outputs so git diff --check does not
    # report unrelated legacy whitespace as newly introduced by the fold.
    text = "\n".join(line.rstrip() for line in text.splitlines()) + "\n"
    (ROOT / rel).write_text(text)


def remove(rel: str) -> None:
    p = ROOT / rel
    if p.exists():
        p.unlink()


def require_once(text: str, needle: str, where: str) -> None:
    count = text.count(needle)
    if count != 1:
        raise RuntimeError(f"{where}: expected one {needle!r}, found {count}")


def merge_release_notes() -> None:
    wrapper = read("clang/docs/ReleaseNotes.rst")
    base = read("clang/docs/ReleaseNotesBase.rst")
    match = re.search(
        r"(C Language Changes\n-+\n\n)(.*?)(?=C2y Feature Support\n)",
        wrapper,
        re.S,
    )
    if not match:
        raise RuntimeError("ReleaseNotes: scalar C language block not found")
    scalar_entry = match.group(2)
    marker = "C Language Changes\n------------------\n\n"
    require_once(base, marker, "ReleaseNotesBase.rst")
    write("clang/docs/ReleaseNotes.rst", base.replace(marker, marker + scalar_entry, 1))
    remove("clang/docs/ReleaseNotesBase.rst")


def merge_append(wrapper_rel: str, base_rel: str, start_pattern: str) -> None:
    wrapper = read(wrapper_rel)
    base = read(base_rel)
    match = re.search(start_pattern, wrapper, re.S | re.M)
    if not match:
        raise RuntimeError(f"{wrapper_rel}: custom block not found")
    custom = wrapper[match.start():].strip() + "\n"
    write(wrapper_rel, base.rstrip() + "\n\n" + custom)
    remove(base_rel)


def merge_langoptions_def() -> None:
    wrapper_rel = "clang/include/clang/Basic/LangOptions.def"
    base_rel = "clang/include/clang/Basic/LangOptionsBase.def"
    wrapper = read(wrapper_rel)
    base = read(base_rel)
    match = re.search(
        r"ENUM_LANGOPT\(ScalarStorageOrder,.*?\n\s*\"default scalar storage order for structures and unions\"\)\n",
        wrapper,
        re.S,
    )
    if not match:
        raise RuntimeError("LangOptions.def: scalar option not found")
    marker = "// FIXME: A lot of the Benign options should be Compatible instead.\n"
    require_once(base, marker, base_rel)
    write(wrapper_rel, base.replace(marker, match.group(0) + "\n" + marker, 1))
    remove(base_rel)


def merge_langoptions_h() -> None:
    wrapper_rel = "clang/include/clang/Basic/LangOptions.h"
    base_rel = "clang/include/clang/Basic/LangOptionsBase.h"
    wrapper = read(wrapper_rel)
    base = read(base_rel)
    match = re.search(
        r"enum class ScalarStorageOrderKind : unsigned \{.*?\n\};\n",
        wrapper,
        re.S,
    )
    if not match:
        raise RuntimeError("LangOptions.h: enum not found")
    marker = "namespace clang {\n\n"
    require_once(base, marker, base_rel)
    write(wrapper_rel, base.replace(marker, marker + match.group(0) + "\n", 1))
    remove(base_rel)


def main() -> None:
    merge_release_notes()
    merge_append(
        "clang/include/clang/Basic/AttrDocs.td",
        "clang/include/clang/Basic/AttrDocsBase.td",
        r"^def ScalarStorageOrderDocs\b",
    )
    merge_append(
        "clang/include/clang/Basic/DiagnosticDriverKinds.td",
        "clang/include/clang/Basic/DiagnosticDriverKindsBase.td",
        r"^let Component = \"Driver\" in \{",
    )
    merge_append(
        "clang/include/clang/Basic/DiagnosticSemaKinds.td",
        "clang/include/clang/Basic/DiagnosticSemaKindsBase.td",
        r"^def warn_typecheck_address_of_scalar_storage_order_array\b",
    )
    merge_langoptions_def()
    merge_langoptions_h()
    merge_append(
        "clang/include/clang/Options/Options.td",
        "clang/include/clang/Options/OptionsBase.td",
        r"^// GCC exposes -fsso-struct through the driver\.",
    )


if __name__ == "__main__":
    main()
