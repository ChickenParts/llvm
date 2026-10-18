# Issue #186: C/Objective-C argument-order compatibility design

## Recommendation

Add an explicit, default-off Clang option that selects right-to-left evaluation of source-level C and Objective-C call arguments. Proposed spelling: `-fnext-argument-evaluation-order`. Keep existing defaults unchanged; reject the option in C++ and Objective-C++ modes so their ordering rules cannot change. Do not change the calling convention, argument types, variadic promotions, or ABI slot/register layout.

This is a compatibility policy for the original NeXT build. The generator has an order-dependent shared-buffer defect, and C leaves the order of call arguments unspecified. The option chooses an order allowed by C that matches the archived NeXT compiler. It does not make otherwise undefined conflicting side effects defined, nor does it make the generator source portable.

## Evidence

The original generator call at `/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1/src/config/mkioconf.c:1407-1415` passes `dn(...)`, `qu(...)`, and another `qu(...)` to one `fprintf`. `dn` writes `&<driver>driver,` into global `errbuf` and returns that buffer (`:1446-1451`). For ordinary numeric arguments, NeXT `qu` formats through `errbuf` and then calls `ns` (`mkioconf.c:1464-1475`); `config.y:736-748` shows that `ns` returns a new allocated copy. The `QUES` and `UNKNOWN` branches return literals. Therefore, a `qu` evaluated after `dn` overwrites the string that the first argument points to. The order is unspecified in C. The recorded reduced control in `/mnt/build/llvm/next-kernel-release-20261017/repro-project/order.c` and `repros.log` prints `{   0   0 }` with shared Clang and `{ &scdriver,   0 }` with host GCC O0; both results are permitted C behavior.

The historical NeXT compiler's M68k order is established by the target chain, not inferred from the host GCC result. Archived `/home/blanham/projects/NeXT/references/original-source/NeXTSrc/cc-31.1/cc/config.gcc:122-125` selects `tm-next.h` for `next | NeXT` with `cpu_type=m68k`; `cc/config/tm-next.h:3` includes `tm-m68k.h`. `cc/config/tm-m68k.h` defines `STACK_GROWS_DOWNWARD` (`:480-482`) and `PUSH_ROUNDING` (`:496-499`). In `cc/expr.c:37-44`, both macros enable `PUSH_ARGS_REVERSED`; `:4054-4064` then walks actual arguments from `num_actuals - 1` down and says it computes and pushes the last argument first. This is the archived NeXT M68k compiler's right-to-left expression evaluation policy for calls.

The current Clang checkout has no `-fstrong-eval-order` or equivalent user-facing C compatibility option. It does already define `EvaluationOrder::ForceRightToLeft` in `clang/lib/CodeGen/CodeGenFunction.h:5597-5604`. `clang/lib/CodeGen/CGExpr.cpp:7839-7873` passes this internal order through `EmitCallArgs`; `clang/lib/CodeGen/CGCall.cpp:5178-5187,5216-5255` selects the evaluation direction and reverses the collected values back to function-parameter order before forming the call. `clang/lib/CodeGen/CGObjC.cpp:681-682` uses the same emitter for Objective-C message arguments.

## Proposed behavior and implementation boundary

Store the option as a default-false `LangOptions` bit, parse it in `CompilerInvocation`, and diagnose its use in C++/Objective-C++ mode. For C `CallExpr`s, pass the existing `ForceRightToLeft` value to `EmitCallArgs` when enabled. Do the same for Objective-C message arguments in `CGObjC.cpp`. Leave the function designator and Objective-C receiver handling as it is today; the option controls explicit call arguments only.

The existing `EmitCallArgs` path should emit each argument expression once, in reverse source order, for direct and indirect calls, nested calls, and variadic tails. It then restores argument values to parameter order. No new ABI lowering or argument packing logic should be needed. Keep C++ calls and all compilations without the option on their current paths.

Necessary implementation files, if approved:

- `clang/include/clang/Options/Options.td` — define and document the driver/cc1 flag.
- `clang/include/clang/Basic/LangOptions.def` — add a default-false language option.
- `clang/lib/Frontend/CompilerInvocation.cpp` — parse the bit and reject C++/Objective-C++ use.
- `clang/lib/CodeGen/CGExpr.cpp` — select RTL for C source call expressions.
- `clang/lib/CodeGen/CGObjC.cpp` — select RTL for Objective-C message arguments.
- Tests under `clang/test/CodeGen`, `clang/test/CodeGenObjC`, `clang/test/CodeGenCXX`, and `clang/test/Driver`; user-facing option documentation in `clang/docs/UsersManual.rst`.

`CGCall.cpp` already implements direction selection and restores ABI argument order, so it should need no change unless testing finds a concrete gap in that existing path.

## Alternative: repair the generator source

A source correction could evaluate and preserve the driver and numeric strings in distinct storage before `fprintf`, removing dependence on unspecified order while keeping compiler behavior untouched. That is more local and portable, but changes original generator source and its source-identity evidence. This task does not authorize that edit. The compiler option is the better match for qualifying unchanged NeXT sources against their archived M68k compilation behavior; it should remain opt-in because it affects every C/Objective-C call argument in a translation unit, not just this generator.

## Acceptance checks after design approval

1. Add C CodeGen checks for default behavior and the option at O0, O1, and O2. Use observable helper calls to check RTL side-effect order and exactly one emission per argument for direct, indirect, nested, and variadic calls. Check that LLVM call operands remain in declared parameter order.
2. Add Objective-C message-argument checks at O0, O1, and O2, plus C++/Objective-C++ checks proving the option is rejected or has no effect on C++ ordering (the recommendation is a diagnostic).
3. Check the option in driver/cc1 argument handling. Include an ABI-facing target check that confirms the option changes expression evaluation only and leaves calling-convention argument placement unchanged.
4. In the original NeXT guest, build/use Clang with the option for the unchanged original config generator, rerun the original configuration flow, compile the regenerated `ioconf.c`, and inspect representative bus-device entries for the correct driver, controller, and slave values. Confirm the staged generator inputs remain byte-identical and record generated-output provenance. Do not edit frozen generated text or receipts.

No implementation or tests were run for this design artifact. The supporting source inspection and existing reproduction log are the evidence above.
