# DOS32 link-core interfaces

The standalone SDK provides LLVM libc `wcslen`, `trunc`, `sqrtf`, `floorf`,
`sprintf`, `vsprintf`, and the generic stack check implementation. The generic
stack guard is a fixed value. It detects
accidental stack corruption and is not randomized or a hardened security
boundary. Stack-check failure reports the error and terminates via `SIGABRT`.

The DOS32 time profile interprets local wall time as UTC. `timezone` and
`daylight` are zero, and both entries in `tzname` are `UTC`. `tzset` leaves
these values unchanged regardless of the `TZ` environment variable.
