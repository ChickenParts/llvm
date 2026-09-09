"""Minimal import shim for the vendored machfs deployment-image subset.

The LLVM toolchain uses machfs only for its in-memory HFS reader/writer. Native
folder synchronization, Rez conversion, aliases, Desktop files, and boot block
extraction are deliberately disabled; LLVM's own resource tools cover the
relevant application-resource workflow.
"""

from __future__ import annotations


class Resource:
    def __init__(self, *args, **kwargs):
        raise RuntimeError(
            "the vendored machfs subset does not provide macresources aliases"
        )


def _unsupported(*args, **kwargs):
    raise RuntimeError(
        "the vendored machfs subset does not provide native-folder resource "
        "conversion"
    )


make_file = _unsupported
parse_file = _unsupported
make_rez_code = _unsupported
parse_rez_code = _unsupported
