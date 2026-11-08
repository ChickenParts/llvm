# IA16 auxiliary register contracts implementation plan

**Goal:** Implement issue #221 for direct C calls and definitions while retaining the existing diagnosed boundary for function pointers.

**Architecture:** Carry a validated complete contract from pragma parsing through serializable declaration attributes to LLVM call and function attributes. Apply identical locations and preservation rules when lowering callers and callees. Leave ordinary WatCall and the previously supported pragma forms unchanged. Contract fields must survive redeclarations, PCH and LTO and must participate in conflict and late-change checks.

## Stages and acceptance

1. Scalar arguments: assign each distinct AX/BX/CX/DX/SI/DI directly, including six arguments without allocating phantom stack slots. Validate the number and type of operands before lowering; cover both pragma positions and reject address escape and conflicts. The backend-only string attribute `watcom_parm_regs` currently represents a comma-separated list of 16-bit scalar registers; it is not a supported user-facing IR interface.
2. Two-word arguments and results: preserve bracket groups, require exact compatible source types, and assign least-significant word to the rightmost register (for example `[cx dx]` means CX:DX high:low). DS/ES halves need legal segment-register moves. A caller saves its own DS before argument setup and restores it only after capturing segment results. A C definition receiving DS explicitly supplies `[[clang::ia16_loadds(segment)]]` (or bare `ia16_loadds` for an intentional CS=DS layout); without this resident-data policy it is diagnosed. Extend the existing attribute only to these definitions, retain its current callback/interrupt rules, and save entry DS to a frame slot before the prologue installs resident DS; formal lowering reads the saved word. Do not infer DS from SS or add a hidden parameter. This all-model behavior is a deliberate extension beyond Watcom small-data restrictions. Exercise `[es di]`, `[ds si]`, `[es bx]`, `[cx dx]`, `[dx ax]`, and `[es bx]` results with real assembly callers and callees.
3. Exact clobbers and memory: `modify exact` must preserve every argument and value register omitted from the list, including the nominal result register, and may clobber the listed set. `modify nomemory` promises no caller-visible memory writes but permits reads; it must not be modeled as no memory access. The Open Watcom C guide describes these distinctions: https://open-watcom.github.io/open-watcom-v2-wikidocs/cguide.html (16-bit auxiliary pragmas). Test live values across real assembly calls and optimizations involving memory reads and writes.

   An omitted result register is valid when the definition returns its incoming
   value there, such as an identity result in AX or an unchanged ES segment
   with an updated BX offset. The definition must honor that preservation
   promise; a result requiring a different value in an omitted register
   contradicts the declared contract.
4. Carry result: use the custom, non-Watcom extension `value [cf]` on `_Bool` and `value [ax cf]` on a 32-bit unsigned integer: AX occupies bits 0–15, CF is bit 16, and the upper bits are zero. Validate types and redeclarations. Lower the caller's flag capture and callee's flag production as explicit flag dependencies, not ordinary integer copies, so scheduling and optimization cannot insert a flag-clobbering instruction between the call/return and CF use. Produce CF after epilogue stack adjustments; test both carry states and AX including 0xffff in both C/assembly directions, with the machine verifier and without 80186+ or SETcc instructions on 8086.
5. Run diagnostics, repeated/conflicting/late pragmas, PCH, ordinary ABI negative controls, and native/full/thin LTO where applicable. Test all five memory models and both directions of mixed C/assembly calls, using an isolated feature compiler before shared-toolchain promotion.

The source and backend stages cover these contracts, including the explicit
resident-DS policy. Isolated mixed C/assembly guests cover all five models at
O0, O1 and O2, and cross-translation-unit full and ThinLTO at O2. Integration
with the independently developed IA16 stack-protector work remains separate.
