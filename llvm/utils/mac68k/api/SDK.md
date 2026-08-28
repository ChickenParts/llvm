# Using a generated classic Macintosh SDK

`llvm-mac68k-sdk` imports user-supplied Universal Interfaces or MPW headers,
normalizes the API/ABI facts, and generates a redistributable SDK overlay. The
output is intentionally separate from both the historical SDK and the compiler
runtime:

```text
GeneratedSDK/
├── include/
│   ├── MacToolbox.h
│   └── historical forwarding headers
├── runtime/
│   └── toolbox_stubs.s
├── API_REFERENCE.md
├── UNSUPPORTED.md
├── unsupported.json
└── generation.json
```

A typical whole-SDK flow is:

```sh
llvm-mac68k-sdk import \
  --sdk-root "$HOME/SDKs/UniversalInterfaces" \
  --profile system7-m68000 \
  -o imported-sdk

llvm-mac68k-sdk validate imported-sdk
llvm-mac68k-sdk coverage imported-sdk
llvm-mac68k-sdk generate imported-sdk -o GeneratedSDK
```

The one-command form retains both the imported semantic database and generated
SDK:

```sh
llvm-mac68k-sdk build \
  --sdk-root "$HOME/SDKs/UniversalInterfaces" \
  --profile system7-m68000 \
  -o System7SDK
```

## Compile and link with the compatibility wrapper

`mac68k-clang` consumes the generated overlay directly:

```sh
mac68k-clang \
  --mac68k-sdk-root "$PWD/GeneratedSDK" \
  Application.c \
  -o Application.bin
```

The generated include directory precedes the built-in bootstrap headers. At a
final link the wrapper assembles `runtime/toolbox_stubs.s` using the same
M68000, A4-reserved, A5-reserved target settings as the application, then links
that object before the user's inputs. Each generated routine occupies its own
section, so normal LLD garbage collection removes unused Toolbox bridges.

Generated stack-based Pascal bridges cover integer and pointer interfaces,
supported by-value records and arrays, caller-owned record results, and
`Real`/`Double` parameters and results. A native Pascal `Real` result is
transferred from its four-byte stack item into D0. A native Pascal `Double`
result is written through the pointer in its four-byte result item and returned
to C in D0/D1.

For each floating parameter, the bridge reserves a distinct ten-byte local SANE
`Extended`, widens the incoming C `float` or `double` bit pattern exactly with
integer-only runtime code, and pushes the temporary's address as the native
four-byte Pascal parameter. The temporaries live in the bridge's A6 frame, so
they remain valid through the trap without interrupting the contiguous Pascal
parameter area. Imported `comp`, source `extended`, and register-dispatched
floating interfaces remain explicit gaps.

Register-dispatched bridges support scalar and pointer interfaces plus a fixed
four-byte record carried in one explicitly named register. Multi-register,
ambiguously packed, and floating register interfaces remain in the unsupported
ledger until their register metadata is sufficient to generate them without
guessing.

Set `MAC68K_SDK_ROOT` to make the selection persistent:

```sh
export MAC68K_SDK_ROOT="$PWD/GeneratedSDK"
mac68k-clang Application.c -o Application.bin
```

The selected root must contain `include/MacToolbox.h`,
`runtime/toolbox_stubs.s`, and a version-1 `generation.json` with format
`llvm-mac68k-sdk-generation`. An incomplete, malformed, or incompatible output
is rejected rather than silently compiling declarations without matching ABI
bridges.

## Use the native Clang target

The native target accepts the generated SDK as its standard sysroot:

```sh
clang --target=m68k-apple-classic \
  --sysroot="$PWD/GeneratedSDK" \
  Application.c \
  -o Application.bin
```

For persistent selection, the native driver also honors the same environment
variable as the compatibility wrapper:

```sh
export MAC68K_SDK_ROOT="$PWD/GeneratedSDK"
clang --target=m68k-apple-classic Application.c -o Application.bin
```

An explicit `--sysroot` takes precedence over `MAC68K_SDK_ROOT`. In either
case, native Clang places the generated include directory before the bootstrap
runtime headers and forwards the exact SDK root to `mac68k-link`, which validates
and assembles the matching generated bridge runtime. No manual `-isystem` or
linker spelling is required.

A direct linker invocation can still use the explicit spelling:

```sh
mac68k-link \
  --mac68k-sdk-root "$PWD/GeneratedSDK" \
  -o Application.bin \
  -- Application.o
```

SDK headers participate in ordinary compilation. The generated Toolbox bridge
object is a final-link input: relocatable `-r` links reject
`--mac68k-sdk-root`, because that bridge object belongs in the finished resident
application and is section-garbage-collected there.

## Machine-readable gap tracking

`UNSUPPORTED.md` is the human-readable queue. `unsupported.json` contains the
same normalized declarations plus stable counts by declaration category and
exact reason. It is intended for automation, release comparisons, dashboards,
and deciding which ABI rule removes the largest class of gaps.

Compare two generated SDKs or two explicit ledger files:

```sh
llvm-mac68k-sdk diff PreviousSDK CurrentSDK

llvm-mac68k-sdk diff \
  PreviousSDK/generated/unsupported.json \
  CurrentSDK/generated/unsupported.json \
  --format json \
  -o sdk-gap-diff.json
```

The comparator verifies the ledger format, source counts, canonical ordering,
category totals, and reason totals before comparing anything. It reports exact
added, resolved, and unchanged declaration/reason records and separately calls
out declarations whose reason changed.

A local or self-hosted validation job can reject regressions without requiring
an API search service:

```sh
llvm-mac68k-sdk diff \
  BaselineSDK CurrentSDK \
  --fail-on-regression
```

Profiles must match by default. Use `--allow-profile-mismatch` only for an
intentional cross-profile comparison such as System 6 versus System 7.

## Reproducibility and provenance

The whole-SDK import document records the profile, source identities, content
hashes, and normalized declarations. `generation.json` identifies that import,
records declaration and bridge counts, lists the deterministic generated
outputs, and repeats unsupported counts by category and exact reason.
`UNSUPPORTED.md` and `unsupported.json` name every declaration that still needs
a manual ABI rule; nothing is silently discarded.

Original comments, formatting, header guards, include topology, and helper-macro
implementations are not emitted. Detailed behavioral guidance in generated docs
cites the corresponding historical reference rather than copying its prose.
