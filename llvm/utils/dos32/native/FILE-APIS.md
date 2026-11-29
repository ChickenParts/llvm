# Native DOS32 file timestamp and rename behavior

`utime` accepts equal access and modification times at FAT's two-second
precision, or a null times argument to use the DOS clock. DOS32 `stat` exposes
that modification time in both fields. Distinct requested values fail with
`ENOTSUP` before changing the file. The implementation does not currently
set or expose a separate LFN access date. Dates outside 1980–2107 fail with
`EOVERFLOW`; character devices are rejected.

`rename` uses DOS rename services. If the destination exists and the provider
cannot atomically replace it, the call fails and preserves both names and
contents; it does not emulate replacement by deleting the destination.
