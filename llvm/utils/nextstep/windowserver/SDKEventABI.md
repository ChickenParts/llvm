# NeXTSTEP 3.1 event ABI compile gate

The manually requested `nextstep-windowserver-sdk-event-abi` Ninja target
compiles one C89 assertion translation unit against the pinned NeXTSTEP 3.1
SDK. It checks the `port_t` and `EvOffsets` sizes, both `EvOffsets` member
offsets, `EvGlobals.lleq == 74`, and the `EVIOSEP` and `EVIOST` ioctl values.
The target emits an object only; it does not link or execute a program and it
does not change the WindowServer's event code or staged source.

The assertion TU uses `-nostdinc` with only Clang's resource headers and the
SDK `usr/include/bsd` and `usr/include` roots. The target records the compiler
identity, target flags, pinned `evio.h` hash, source and object hashes, and the
raw Clang `-H` include trace in `generated/abi/sdk-event-abi-receipt.json` and
`generated/abi/sdk-event-abi-include-trace.log`. The SDK event header is pinned
to SHA-256
`334bd9aec4f408bd3fd9a1259c9f448a125e3857b86bcf8d815de5efcebe40ac`.

The earlier 76-byte `EvGlobals.lleq` expectation is retained only as rejected
qualification evidence in the external probe artifacts. It is not part of the
passing overlay target. This compile gate qualifies header layout and ioctl
constants only; it does not establish the behavior or version of the running
event driver.
