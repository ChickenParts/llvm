# DOS32 positioned I/O and stream reopening

`pread` and `pwrite` use DOS seek and handle I/O without yielding or dispatching
signals between saving and restoring the shared handle position. Their offsets
are physical byte positions. DOS text descriptors retain CR/LF and control-Z
translation. A positioned write updates overlapping raw read-ahead shared by
`dup` handles. Pending, partially emitted text newlines return `EBUSY` rather
than changing the outstanding operation. Pipes and character devices return
`ESPIPE`. The DOS seek interface exposed here limits offsets to `INT32_MAX`.
A positioned write uses its requested offset even when the descriptor is in
append mode.

`freopen` retains the stream object and descriptor number when replacing an
open stream, closes the old descriptor on failure, and resets the stream state.
With a null pathname it cannot clear an existing DOS descriptor's `O_APPEND`
flag; such a request returns `ENOTSUP`.
