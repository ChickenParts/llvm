# Fixed NeXT calibrated-color source profile

Authorization: the user asked to implement #271, qualify login and reach
Workspace. Archived originals and default builds remain unchanged. This plan
implements the root-cause-based source profile already requested, not a guessed
alias or a generic Level2 interpreter.

## Evidence and scope

Stock nxsetgray/nxsetrgbcolor are packed procedures selecting a fixed
CIEBasedABC space. Its only explicit parameters are the D65 WhitePoint and
RGB-to-XYZ MatrixLMN. The active 2-bit window's rendering dictionary has the
same white point and the inverse XYZ-to-RGB MatrixLMN, with no explicit decode,
encode, range, black-point or render-table keys. Interpreter probes show raw
RGB currentcolor, zero legacy currentgray/currentrgb, and preserved alpha.

The matched framebuffer compares twelve neutral levels and four unobscured
RGB/yellow references byte-for-byte between native and calibrated drawing.
Do not replace calibration with an identity assumption: implement the actual
forward/inverse matrices, including float parameter rounding and clipping.
Qualify the fixed target through the existing device RGB converter. Arbitrary
CIE spaces, CRD changes, color hardware and calibrated dictionary-image input
are outside this bounded profile and must not be silently accepted.

## Implementation

1. Add a portable fixed-space matrix helper with test-first numeric checks.
   Store logical calibrated components in existing ColorRec.inputColor and a
   new logical colorspace tag. SetDevColor maps that tag to a temporary physical
   RGB input and delegates to the existing device converter. ColorRec layout,
   copy-on-write, graphics-state sharing and VM ABI stay unchanged. Native
   setters already replace the tag; native legacy getters already have the
   required fallback behavior for a non-device space.
2. Register private selection/setter helpers and public currentcolor and
   currentcolorspace through the existing registration path. A separate VM-init
   resource creates the exact fixed-space descriptor and packed public nx color
   procedures. Reject a different descriptor; do not claim general setcolor or
   setcolorspace support. Honor noColorAllowed, native operand/error behavior,
   clipping, alpha and transfer functions. Guard ImageDict before it can process
   the unsupported new logical space. Existing fast nextimage is independent.
3. Add a default-off main CMake source profile with pinned originals, patches,
   helper and derived identities. Record and reverify profile provenance at
   compile/link. Rebuild only the affected graphics archive with Ninja, relink
   against the unchanged qualified providers and product/image profile.
4. Compose an explicit derived native-VM bundle from a verified original-recipe
   bundle. Add the profile initializer before makevm and add guest semantic
   checks on restore. Keep original scripts/resources untouched and label the
   modified launcher/payload as a compatibility profile. Verify exact membership,
   hashes and producing recipe before importing a freshly generated VM.
5. Show missing-operator semantic checks fail on baseline, pass on candidate.
   Qualify clipped inputs, type/stack errors, alpha, transfer, gsave/grestore,
   native setters/initgraphics, ordinary/device color getters and device changes.
   Repeat matched pixel probes without treating occluded pixels as evidence.
6. Install candidate server/VM only into a fresh disposable account-image child,
   retry authenticated login and inspect Workspace/app interaction. Report new
   independent defects explicitly. Review, commit/push every commit, rebase
   integration, update issues and stop owned headless guests/exporters.

Evidence roots are /mnt/build/llvm/next271-stock-color-20261029/ and the new
candidate directory. Stock native probes reach completion then abort on quit;
that shutdown path is not a zero-exit control. The held real-client display
probe is separate. No compiler or shared-toolchain change is needed so far.
