# Original provider qualification and linker follow-ups

Shared Clang/LLD code b9f30b61ae19 contains the reviewed #259 native indirect-chain
and #262 sixteen-byte literal fixes. Incremental Ninja completed without config
changes. Root shared checks passed 47 chain, 39 literal16, 19 direct-alias,
51 four/eight-byte literal and 26 text-attribute RUN commands. Private chain
stress also retained 300 original indirect edges and resolved a real provider.
Evidence: /mnt/build/llvm/next217-shared-rollout2-20261027/ACCEPTANCE.json.

Thirty original libm C files compile at O0 with matching archived libc headers,
native FPU and explicit emulation on M68040. The historical PROF math archive
uses rewritten SDK headers and profiling; it is excluded as source-clean proof.
The bounded provider archive omits the historical version object and processing
steps and must not be represented as complete libm or installed runtime.

Thirteen selected gen/next-gen/compat C providers likewise compile unchanged.
The historical gen archive contains a derived qsort and is excluded as complete
source-clean evidence. A separate original qsort diagnostic avoids selecting
that derived member. Maintained feature targets are being independently reviewed
for source, recipe, actual compile and dependency identities, archive bytes,
receipt failures and incremental evidence recovery before canonical acceptance.

The static layout audit compares 27 sizes/offsets in direct, DIR, stat, rusage,
timeval, tms and group types using SDK versus matching archived kernel headers.
All compared values agree. Exact commands, dependencies and hashes are under
/mnt/build/llvm/next217-layout-audit-20261027. This does not qualify functions,
callbacks, syscalls, arithmetic or real M68020 hardware.

The current diagnostic syscall archive is explicitly unqualified: its historical
Ninja graph creates .translated.s and the source integrity inventory identifies
its old assembly translator. The 39/32/31 remaining-symbol replay counts are
therefore diagnostic results, not full source-clean runtime acceptance. #263
tracks replacement of the twelve selected wrappers with original CPP and native
MC, followed by real extraction and source-kernel guest qualification. New C
providers may require further syscalls; actual combined extraction must decide.

No original or staged source/header/assembly edits are authorized by this plan.
Existing exact approved repair profiles remain separate. No new fake providers,
indirection passes over processed libc, ignored undefineds, SDK header adapters
or assembly translators may be introduced. Static server, PS.VM, graphics,
input, client and full OS acceptance remain open under #217/#98/#82/#97.

## Maintained C provider checkpoint

The original math target has final independent approval. The direct C review
findings on failed-prerequisite receipts and exact archive identity are fixed;
the remaining pre-module/graph-failure limitation is explicitly documented as
an as-built receipt contract in original/README.md. Consumers must requalify
live inputs and must not treat an old receipt file as current acceptance.

Root's full parent overlay builds 30 math plus 13 direct C objects and four
archives at O0 with unchanged original inputs. Math tests pass six runs and
73 assertions. Direct unit tests pass three runs and ten assertions; independent
object, preserved-mtime compiler provenance, archive newline and receipt-failure
controls also pass. Both profiles remain default off. Configuration, commands,
receipts and logs are under next217-maintained-providers-20261027/ACCEPTANCE.json.
The shared compiler remains tested code b9f30b61ae19; these are utility targets,
not a replacement installed libc. Native twelve-wrapper and actual combined
server/guest qualification remain separate under #263/#217.

## Native syscall checkpoint and combined graph

The twelve-wrapper native target has independent review approval and passes the
full parent overlay: ten tests and 34 assertions, plus real object, archive and
receipt tampering controls. All three provider profiles are default off. The
combined O0 graph builds 55 objects/five archives; direct C also compiles and
archives successfully at O1 in a separate profile. No guest execution is claimed.

Root's actual server replay uses the fresh maintained math, direct C and native
syscall archives, retains original product roots/aliases/archive order, and
contains no historical translated syscall archive. Partial linking succeeds;
final linking fails with 26 undefined names. All math alias bases now resolve.
Remaining ownership groups are fourteen NetInfo client APIs plus three group
APIs, three dynamic-loader APIs/two stream APIs, sound, and execv/setreuid/setregid
newly selected by the C providers. Original execv.s also references execve and
environ, so adding wrappers requires an actual dependency/indirection replay,
not invented aliases. The partial object has 27 undefined names; the extra
__mh_execute_header is synthesized in the final link.

Exact arguments, input/receipt hashes, maps and complete failure logs are in
/mnt/build/llvm/next217-native-server-replay-20261027/{INPUTS.json,RESULT.json}.
Full target/configuration/test evidence is under
/mnt/build/llvm/next217-maintained-providers-20261027/ACCEPTANCE.json. #263 remains
open for additional wrappers and source-kernel syscall acceptance. #217, #98,
#82 and full OS acceptance remain open. Source and runtime ABI execution,
PS.VM/graphics/input/client qualification are not implied by successful builds.
