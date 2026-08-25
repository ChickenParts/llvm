# Vendored HFS writer

This directory contains `machfs` 1.3 from upstream commit
`4f554286e6f5276a5b4d6d76f64fcecce31f1c26`, distributed under its MIT
license. The source is unmodified.

The adjacent `macresources` package is an LLVM-owned import shim. The Mac68k
image tool uses only machfs's in-memory HFS reader/writer with `desktopdb=False`
and `bootable=False`; native-folder synchronization, alias resources, Desktop
files, and boot-block extraction are outside this vendored subset. LLVM's own
resource compiler and resource-fork serializer provide the application resource
workflow.
