# DOS32 link-core interfaces

The standalone SDK provides the LLVM libc `wcslen`, `trunc`, and generic stack
check implementation. The generic stack guard is a fixed value: it detects
accidental stack corruption and is not randomized or a hardened security
boundary. Stack-check failure reports the error and terminates via `SIGABRT`.

The DOS32 time profile interprets local wall time as UTC. `tzset` therefore has
no effect and does not parse the `TZ` environment variable; timezone and DST
conversion are not implemented.
