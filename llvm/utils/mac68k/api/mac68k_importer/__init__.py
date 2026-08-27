# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Classic Macintosh C-header to normalized API/ABI importer."""

from .common import IMPORT_FORMAT, IMPORT_VERSION, ImportFailure
from .sdkgen_floating import install as _install_floating_result_bridges

# Register bridge extensions once, before any generator entry point is used.
_install_floating_result_bridges()
del _install_floating_result_bridges

__all__ = ["IMPORT_FORMAT", "IMPORT_VERSION", "ImportFailure"]
