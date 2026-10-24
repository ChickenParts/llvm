# Approved VC++ 2 exception mode implementation plan

> For agentic workers: execute the approved ABI design in independent Clang and LLVM units; root coordinates build, review and runtime acceptance. Follow subagent-driven-development for implementation.

Goal: explicit default-off -fmsvc2-eh produces exception code compatible with measured MSVCRT20 without changing modern default output.
Architecture: distinct scoped/funclet MSVC_CXX_V1 personality for __CxxFrameHandler, old eight-field metadata with magic0x19930520; Clang null exception TypeDescriptor pointers and no standard RTTI.
Tech stack: Clang/LLVM C++, TableGen, maintained Ninja/llvm-lit, Ruby receipts, isolated Wine with authentic Microsoft runtime assets kept external.

- [x] User approves measured design (2026-10-24 continuation); WSL restart removes stuck process.
- [x] Frontend: LangOpts/driver/cc1 target+RTTI diagnostics, personality and EH TypeDescriptor codegen, positive/negative/default controls.
- [x] Backend: classify V1 everywhere required, preserve registration and funclet state, selected handler thunk, old FuncInfo/map emission tests and modern controls.
- [x] Root replays authentic oracle baseline under scoped Wine prefix; verify native DLL/import-library hashes and loader receipt.
- [x] Combine coordinator-owned rebased copies of both branches; preserve all feature branches. Push each commit, no PR/merge/force-push.
- [x] Root incrementally builds isolated feature clang,llc,lld,llvm-readobj; no shared experiments.
- [x] Run new tests plus relevant modern Windows EH regressions. Review enum classification coverage and emitted tables before integration.
- [x] Build same scalar/class/rethrow/destructor fixture with candidate, link authentic MSVCRT20 import library without CRT startup, require process exit0 and native loader receipt. Check imports forbid Handler3/type_info dependencies.
- [x] Distinguish Wine host runtime evidence from Win95 guest/MFC acceptance; do not overclaim coverage.
- [x] Rebase accepted branch work onto canonical, push, then update shared source/build incrementally and rerun focused checks.
- [x] Update #230/#228 with exact source/tool hashes, configuration and remaining consumer acceptance.

Parallel NeXT #217: read-only closure audit followed by bounded unchanged-source builds as independent work allows. No consumer/source/assembly/AWK patches, aliases, initialization shims or adapters are authorized by this approval.

Completed validation at canonical/shared implementation revision `22edb4ce5899`: 7 focused tests pass; 71 modern EH tests pass and 1 is expected to fail; all 65 import tests pass. The strengthened native-runtime fixture passes at O0/O1 using the original import library and native DLL. Issues #230/#233/#234 are closed; #228 retains guest/MFC acceptance. Shared original NeXT allocator/stdio targets also pass for 42 unchanged C inputs. Full tool/fixture/runtime provenance is retained under `/mnt/build/llvm/issue230-acceptance-20261024/`.
