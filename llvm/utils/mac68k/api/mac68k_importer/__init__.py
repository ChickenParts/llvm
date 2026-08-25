# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Classic Macintosh C-header to normalized API/ABI importer."""

from .common import IMPORT_FORMAT, IMPORT_VERSION, ImportFailure

__all__ = ["IMPORT_FORMAT", "IMPORT_VERSION", "ImportFailure"]
