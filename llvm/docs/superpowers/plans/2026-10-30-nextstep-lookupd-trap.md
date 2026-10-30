# NeXTSTEP lookupd-port Mach trap implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Restore the NeXTSTEP 3.1 lookupd-port ABI at Mach trap 35 in the maintained source-built mk-108.1 kernel and prove the actual loginwindow path no longer misroutes through port value 4.

**Architecture:** A default-off CMake option invokes a hash-pinned Ruby transformer that creates a corrected build-owned copy of `kern/syscall_sw.c` and a JSON receipt. Only `syscall_sw.o` consumes that copy; the archived source remains unchanged, and the final image receipt records the repair. Static tests establish the exact table/function change before a headless guest test exercises original libsys and loginwindow.

**Tech Stack:** Ruby, CMake, Ninja, Clang/LLVM M68k NeXTSTEP toolchain, Mach-O inspection tools, headless QEMU with QMP/RSP.

---

### Task 1: Add a failing transformer test and the minimal source transformer

**Files:**
- Create: `llvm/utils/nextstep/kernel/lookupd-port-fix-test.rb`
- Create: `llvm/utils/nextstep/kernel/lookupd-port-fix.rb`

- [ ] **Step 1: Write the failing transformer test**

Create `lookupd-port-fix-test.rb` with this complete test:

```ruby
#!/usr/bin/env ruby
require 'digest'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'

source = ARGV.fetch(0) do
  abort 'usage: lookupd-port-fix-test.rb ORIGINAL_SYSCALL_SW'
end
abort 'usage: lookupd-port-fix-test.rb ORIGINAL_SYSCALL_SW' unless ARGV.one?

def check(condition, message)
  raise message unless condition
end

helper = File.join(__dir__, 'lookupd-port-fix.rb')
original = File.binread(source)
original_digest = Digest::SHA256.hexdigest(original)
check(original_digest == 'd9057acb481a661aafc54e0a74848b53a6de2acd1ff5ca8c9343f1a0babf8e2e',
      'test input is not the pinned mk-108.1 syscall_sw.c')

Dir.mktmpdir('next-lookupd-port-fix-') do |root|
  output = File.join(root, 'syscall_sw.c')
  stdout, stderr, status = Open3.capture3(RbConfig.ruby, helper, source, output)
  check(status.success?, "transformer failed: #{stdout}#{stderr}")
  check(Digest::SHA256.hexdigest(File.binread(source)) == original_digest,
        'transformer changed the archived input')

  corrected = File.binread(output)
  check(corrected.scan("port_name_t\n_lookupd_port(name)").one?,
        'generated source does not contain exactly one lookupd trap')
  check(corrected.scan("FN(_lookupd_port, 1),\t\t\t/* 35 */").one?,
        'generated source does not contain exactly one trap-35 entry')
  check(corrected.scan("FN(kern_invalid, 0),\t\t\t/* 35 */").empty?,
        'generated source retained the invalid trap-35 entry')

  receipt = JSON.parse(File.read(output + '.receipt.json'))
  check(receipt.fetch('issue') == 'https://github.com/ChickenParts/llvm/issues/275',
        'receipt has the wrong issue')
  check(receipt.dig('original', 'sha256') == original_digest,
        'receipt has the wrong original digest')
  check(receipt.dig('corrected', 'sha256') == Digest::SHA256.hexdigest(corrected),
        'receipt has the wrong corrected digest')

  changed = File.join(root, 'changed.c')
  File.binwrite(changed, original + "\n")
  _bad_stdout, bad_stderr, bad_status =
    Open3.capture3(RbConfig.ruby, helper, changed, File.join(root, 'bad-output.c'))
  check(!bad_status.success? && bad_stderr.include?('unexpected original syscall_sw.c'),
        'transformer accepted a changed input')
end

puts 'lookupd-port source repair checks passed'
```

- [ ] **Step 2: Run the test and verify RED**

Run:

```bash
ruby llvm/utils/nextstep/kernel/lookupd-port-fix-test.rb \
  /home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1/kern/syscall_sw.c
```

Expected: failure containing `lookupd-port-fix.rb` and `transformer failed`, because the transformer does not yet exist.

- [ ] **Step 3: Implement the minimal hash-pinned transformer**

Create `lookupd-port-fix.rb` with this complete implementation:

```ruby
#!/usr/bin/env ruby
require 'digest'
require 'fileutils'
require 'json'

source, output = ARGV
abort 'usage: lookupd-port-fix.rb ORIGINAL_SYSCALL_SW OUTPUT' unless output && ARGV.size == 2
source = File.realpath(source)
output = File.expand_path(output)
abort 'output must not replace the archive' if output == source ||
  (File.exist?(output) && File.identical?(output, source))

original = File.binread(source)
original_digest = Digest::SHA256.hexdigest(original)
abort 'unexpected original syscall_sw.c' unless original_digest ==
  'd9057acb481a661aafc54e0a74848b53a6de2acd1ff5ca8c9343f1a0babf8e2e'

include_anchor = "#import <vm/vnode_pager.h>\n"
extra_includes = <<~'C'
  #import <kern/task.h>
  #import <kern/thread.h>
  #import <kern/kern_port.h>
  #import <kern/ipc_copyin.h>
  #import <kern/ipc_copyout.h>
C
table_anchor = "mach_trap_t\tmach_trap_table[] = {\n"
implementation = <<~'C'
  kern_port_t lookupd_port = KERN_PORT_NULL;

  port_name_t
  _lookupd_port(name)
  	port_name_t name;
  {
  	register task_t self = current_task();
  	register kern_port_t port;
  	port_name_t result;

  	if (name != PORT_NULL) {
  		if (!suser())
  			return PORT_NULL;
  		if (!object_copyin(self, name, MSG_TYPE_PORT, FALSE,
  		    (kern_obj_t *)&port))
  			return PORT_NULL;
  		port_reference(port);
  		if (lookupd_port != KERN_PORT_NULL)
  			port_release(lookupd_port);
  		lookupd_port = port;
  		return name;
  	}

  	port = lookupd_port;
  	if (port != KERN_PORT_NULL)
  		port_reference(port);
  	if (port == KERN_PORT_NULL)
  		return PORT_NULL;
  	if (self->kernel_ipc_space)
  		return (port_name_t)port;
  	object_copyout(self, &port->port_obj, MSG_TYPE_PORT, &result);
  	return result;
  }

C
old_entry = "\tFN(kern_invalid, 0),\t\t\t/* 35 */"
new_entry = "\tFN(_lookupd_port, 1),\t\t\t/* 35 */"

abort 'expected one vnode-pager include anchor' unless original.scan(include_anchor).one?
abort 'expected one Mach trap table anchor' unless original.scan(table_anchor).one?
abort 'expected one invalid trap-35 entry' unless original.scan(old_entry).one?

corrected = original.sub(include_anchor, include_anchor + extra_includes)
corrected = corrected.sub(table_anchor, implementation + table_anchor)
corrected = corrected.sub(old_entry, new_entry)

FileUtils.mkdir_p(File.dirname(output))
File.binwrite(output, corrected)
File.write(output + '.receipt.json', JSON.pretty_generate({
  issue: 'https://github.com/ChickenParts/llvm/issues/275',
  authorization: 'Bryce approved the trap-35 overlay design on 2026-10-30',
  change: 'Restore the NeXTSTEP 3.1 lookupd-port provider and one-argument Mach trap 35 entry',
  original: {path: source, sha256: original_digest},
  corrected: {path: output, sha256: Digest::SHA256.hexdigest(corrected)}
}) + "\n")
```

- [ ] **Step 4: Run the test and verify GREEN**

Run the Step 2 command again.

Expected: `lookupd-port source repair checks passed`.

- [ ] **Step 5: Run syntax and whitespace checks**

Run:

```bash
ruby -c llvm/utils/nextstep/kernel/lookupd-port-fix.rb
ruby -c llvm/utils/nextstep/kernel/lookupd-port-fix-test.rb
git -c core.fsmonitor=false diff --check
```

Expected: both Ruby files report `Syntax OK`; the diff check is silent.

- [ ] **Step 6: Commit and immediately push**

```bash
git -c core.fsmonitor=false add \
  llvm/utils/nextstep/kernel/lookupd-port-fix.rb \
  llvm/utils/nextstep/kernel/lookupd-port-fix-test.rb
git -c core.fsmonitor=false commit -m 'NeXT: generate lookupd port trap repair'
git -c core.fsmonitor=false push github work/issue275-next-lookupd-trap-20261030
```

### Task 2: Wire the opt-in repair into CMake, Ninja, receipts, and documentation

**Files:**
- Modify: `llvm/utils/nextstep/kernel/cmake/ReleaseObjects.cmake:85-110`
- Modify: `llvm/utils/nextstep/kernel/cmake/KernelLink.cmake:198-250`
- Modify: `llvm/utils/nextstep/kernel/README.md`

- [ ] **Step 1: Add the default-off option, generated source, and test target**

Immediately after the existing #212 source-fix block in `ReleaseObjects.cmake`, add:

```cmake
option(NEXT_KERNEL_LOOKUPD_PORT_FIX
  "Restore the NeXTSTEP 3.1 lookupd-port Mach trap 35 ABI (#275)" OFF)
set(kernel_lookupd_test "${CMAKE_CURRENT_LIST_DIR}/../lookupd-port-fix-test.rb")
set(kernel_lookupd_helper "${CMAKE_CURRENT_LIST_DIR}/../lookupd-port-fix.rb")
add_custom_target(kernel-lookupd-port-fix-test
  COMMAND "${RUBY}" "${kernel_lookupd_test}"
    "${NEXT_MACH_ROOT}/kern/syscall_sw.c"
  DEPENDS "${kernel_lookupd_test}" "${kernel_lookupd_helper}"
    "${NEXT_MACH_ROOT}/kern/syscall_sw.c"
  VERBATIM)
if(NEXT_KERNEL_LOOKUPD_PORT_FIX)
  set(kernel_lookupd_source "${CMAKE_BINARY_DIR}/source-fixes/syscall_sw.c")
  set(kernel_lookupd_receipt "${kernel_lookupd_source}.receipt.json")
  add_custom_command(OUTPUT "${kernel_lookupd_source}" "${kernel_lookupd_receipt}"
    COMMAND "${RUBY}" "${kernel_lookupd_helper}"
      "${NEXT_MACH_ROOT}/kern/syscall_sw.c" "${kernel_lookupd_source}"
    DEPENDS "${NEXT_MACH_ROOT}/kern/syscall_sw.c" "${kernel_lookupd_helper}"
    VERBATIM)
endif()
```

In the C-object selection block, after the `ipc_basics.o` override, add:

```cmake
if(NEXT_KERNEL_LOOKUPD_PORT_FIX AND object STREQUAL "syscall_sw.o")
  set(source "${kernel_lookupd_source}")
endif()
```

- [ ] **Step 2: Add the corrected source to final-image provenance**

After the existing `NEXT_KERNEL_KMSG_RETURN_FIX` identity block in
`KernelLink.cmake`, add:

```cmake
if(NEXT_KERNEL_LOOKUPD_PORT_FIX)
  list(APPEND kernel_image_identities
    --identity "approved-lookupd-source=${kernel_lookupd_source}"
    --identity "approved-lookupd-source-receipt=${kernel_lookupd_receipt}")
endif()
```

Add `${kernel_lookupd_receipt}` beside `${kernel_kmsg_receipt}` in the final
image custom command's `DEPENDS` list.

- [ ] **Step 3: Document the option and its scope**

Add this paragraph immediately after the existing #212 source-fix paragraph in
`README.md`:

```markdown
`NEXT_KERNEL_LOOKUPD_PORT_FIX=ON` enables the #275 source-kernel compatibility
repair for NeXTSTEP 3.1 Mach trap 35. A hash-pinned helper creates a corrected
build-owned `kern/syscall_sw.c` containing the retained 3.1 kernel's lookupd-port
registration/query behavior and one-argument trap-table entry. The archived
mk-108.1 source remains unchanged. `kernel-lookupd-port-fix-test` verifies the
transformer, exact bounded changes, input rejection, and receipt independently
of a complete kernel build. Images built with the option record the corrected
source and receipt. This option does not modify libsys, authentication data, or
QEMU and does not by itself close #272's later panic investigation.
```

- [ ] **Step 4: Configure a minimal Ninja build and verify default-off behavior**

Run:

```bash
cmake -G Ninja \
  -S llvm/utils/nextstep/kernel \
  -B /mnt/build/llvm/issue275-lookupd-trap-20261030/minimal \
  -DNEXT_MACH_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1 \
  -DNEXT_SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  -DNEXT_TOOLCHAIN_ROOT=/mnt/build/llvm/metachicken-llvm \
  -DNEXT_CONFIG_GENERATED_DIR=/mnt/build/llvm/next-kernel-generators-20261017/original-generated
ninja -C /mnt/build/llvm/issue275-lookupd-trap-20261030/minimal \
  kernel-lookupd-port-fix-test
rg -n 'NEXT_KERNEL_LOOKUPD_PORT_FIX:BOOL=OFF' \
  /mnt/build/llvm/issue275-lookupd-trap-20261030/minimal/CMakeCache.txt
```

Expected: the helper test passes and the cache reports the option OFF.

- [ ] **Step 5: Commit and immediately push**

```bash
git -c core.fsmonitor=false add \
  llvm/utils/nextstep/kernel/cmake/ReleaseObjects.cmake \
  llvm/utils/nextstep/kernel/cmake/KernelLink.cmake \
  llvm/utils/nextstep/kernel/README.md
git -c core.fsmonitor=false commit -m 'NeXT: wire lookupd trap repair into kernel build'
git -c core.fsmonitor=false push github work/issue275-next-lookupd-trap-20261030
```

### Task 3: Build and statically qualify the repaired kernel

**Files:**
- Generated only: `/mnt/build/llvm/issue275-lookupd-trap-20261030/kernel-build/`

- [ ] **Step 1: Configure the full isolated kernel build**

Run from the feature worktree:

```bash
cmake -G Ninja \
  -S llvm/utils/nextstep/kernel \
  -B /mnt/build/llvm/issue275-lookupd-trap-20261030/kernel-build \
  -DNEXT_MACH_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1 \
  -DNEXT_SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  -DNEXT_TOOLCHAIN_ROOT=/mnt/build/llvm/metachicken-llvm \
  -DNEXT_CONFIG_GENERATED_DIR=/mnt/build/llvm/next-kernel-generators-20261017/original-generated \
  -DNEXT_CONFIG_LEX_ARCHIVE=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libs-14.0.1/root/usr/lib/libl.a \
  -DNEXT_CONFIG_C_FLAGS=-fnext-argument-evaluation-order \
  -DNEXT_KERNEL_RELEASE_DIR=/mnt/build/llvm/kernel-closure-20261018/modes-qualification/generated-release \
  -DNEXT_KERNEL_RELEASE_RECEIPT=/mnt/build/llvm/kernel-closure-20261018/modes-qualification/RELEASE-RECEIPT.json \
  -DNEXT_KERNEL_MIG_DIR=/mnt/build/llvm/next-batch-20261020/issue212/mig-generated-6ff \
  -DNEXT_KERNEL_ASSYM_DIR=/mnt/build/llvm/next-batch-20261020/issue212/guest-output-6ff \
  -DNEXT_KERNEL_FPSP_DIR=/mnt/build/llvm/next-fpsp-regenerated-20261017 \
  -DNEXT_KERNEL_LIBC_HEADERS=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1/usr.include \
  -DNEXT_MIG_LIBC_HEADERS=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1/usr.include \
  -DNEXT_MIG_SOURCE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/sgcmds-18/usr.bin/mig \
  -DNEXT_KERNEL_KMSG_RETURN_FIX=ON \
  -DNEXT_KERNEL_LOOKUPD_PORT_FIX=ON \
  '-DNEXT_KERNEL_C_FLAGS=-fgnu-lvalue-casts -fgnu-incomplete-extern-arrays -fgnu-static-redecl -fnext-pointer-target-qualifier-compat -fgnu-escaped-hash -fgnu-knr-calls -mllvm -m68k-register-prefix-optional -fgnu-conditional-lvalues -fnext-argument-evaluation-order -fgnu-implicit-function-redeclarations -fgnu-register-asm-outputs' \
  '-DNEXT_KERNEL_ASM_FLAGS=-fgnu-escaped-hash -mllvm -m68k-register-prefix-optional'
```

Expected: configuration succeeds and reports the original RELEASE image target enabled.

- [ ] **Step 2: Build the repair test and repaired object**

```bash
ninja -C /mnt/build/llvm/issue275-lookupd-trap-20261030/kernel-build \
  kernel-lookupd-port-fix-test kernel/syscall_sw.o
```

Expected: both targets succeed with no C diagnostics.

- [ ] **Step 3: Verify source, receipt, symbols, and table relocation**

```bash
ruby -rjson -rdigest -e '
  source, receipt = ARGV
  data = File.binread(source)
  meta = JSON.parse(File.read(receipt))
  abort "wrong corrected digest" unless meta.dig("corrected", "sha256") == Digest::SHA256.hexdigest(data)
  abort "wrong trap provider count" unless data.scan("port_name_t\n_lookupd_port(name)").one?
  abort "wrong trap-table count" unless data.scan("FN(_lookupd_port, 1),\t\t\t/* 35 */").one?
  puts "corrected source and receipt verified"
' \
  /mnt/build/llvm/issue275-lookupd-trap-20261030/kernel-build/source-fixes/syscall_sw.c \
  /mnt/build/llvm/issue275-lookupd-trap-20261030/kernel-build/source-fixes/syscall_sw.c.receipt.json
/mnt/build/llvm/metachicken-llvm/bin/llvm-nm \
  /mnt/build/llvm/issue275-lookupd-trap-20261030/kernel-build/kernel/syscall_sw.o \
  | rg ' (__lookupd_port|_lookupd_port)$'
/mnt/build/llvm/metachicken-llvm/bin/llvm-objdump -r \
  /mnt/build/llvm/issue275-lookupd-trap-20261030/kernel-build/kernel/syscall_sw.o \
  | rg '__lookupd_port'
```

Expected: the source/receipt check passes, both function/global symbols are present,
and the Mach trap table has a relocation to `__lookupd_port`.

- [ ] **Step 4: Build and validate the complete kernel image**

```bash
ninja -C /mnt/build/llvm/issue275-lookupd-trap-20261030/kernel-build \
  kernel-image-validation-test kernel-release-image
```

Expected: synthetic image validation passes, the full image links, and
`kernel/RELEASE/mach.sys.receipt.json` contains `approved-lookupd-source` and
`approved-lookupd-source-receipt` identities.

- [ ] **Step 5: Record build evidence in issue #275**

Comment with the feature commit, configure command, successful Ninja targets,
image and receipt SHA-256 digests, symbol/table evidence, and the explicit note
that static qualification is not guest acceptance.

### Task 4: Qualify real loginwindow behavior in a fresh headless guest

**Files:**
- Generated only: `/mnt/build/llvm/next275-lookupd-trap-20261030/`

- [ ] **Step 1: Prepare a hash-pinned disposable child and stage the candidate**

Create a fresh qcow2 child of
`/mnt/build/llvm/next271-native-qualification-20261029/guest/disk.qcow2`.
Copy the accepted launch/QMP/UI helpers, rewrite every root/name path to
`next275-lookupd-trap-20261030`, preserve `-display none`, and record these pins
in `guest/launch.json`:

- parent qcow2 path and SHA-256;
- QEMU binary path and SHA-256;
- candidate `mach.sys` path and SHA-256;
- feature commit;
- purpose `#275 lookupd-port trap and login acceptance`.

Stage the candidate image in the guest TFTP directory as `mach.lookupd275`.
Boot the existing `/mach.fix` single-user, fetch the staged candidate with the
guest's original TFTP client, preserve `/mach.fix` as `/mach.fix.pre275`, install
the candidate as `/mach.fix`, run `sync`, and stop the owned guest through QMP.

- [ ] **Step 2: Boot the installed candidate and verify its identity**

Relaunch the same disposable child headless. At the ROM prompt type exactly:

```text
bsd mach.fix -s
```

Capture a screenshot proving the source-kernel banner and the candidate's Git
suffix. At the single-user prompt type `exit` and capture the login panel. Stop
if the identity differs from the feature commit.

- [ ] **Step 3: Trace the actual lookup path before submitting credentials**

Attach QEMU's Unix RSP endpoint and arm read-only breakpoints at the retained
libsys boundaries used by #272:

- `_getpwnam` entry `0x0501dfba`, filtered to loginwindow caller `0x00008b94`;
- `__lu_running` return `0x0501dfca`;
- `__old_getpwnam` entry `0x0506531e`;
- wrapper return `0x0501dfe0`.

Use Return to move from the focused name field to the password field. Submit
`llvmguest` and the retained password fixture. Record the name, `__lu_running`
result, cached `__lu_port`, chosen lookup path, and final pointer. Do not write
guest memory or bypass authentication.

Expected: the previous `__lu_port == 4` false-positive route is absent. A valid
lookupd port may select lookupd; no registered lookupd port must select the
flat-file path.

- [ ] **Step 4: Capture desktop acceptance or the next independent boundary**

If authentication succeeds, capture the visible desktop and guest messages.
If it fails, capture the first new boundary and preserve it without calling the
desktop accepted. In either case, quit only the owned guest through QMP and
verify no `next275-lookupd-trap-20261030` QEMU remains.

- [ ] **Step 5: Re-run the #272 abnormal-trap probe**

After authentication advances, repeat the existing read-only first-abnormal-
supervisor-trap capture against the candidate. Keep #272 open unless the
original panic is either reproduced and fixed or a matched control proves it
absent under the accepted interaction sequence.

### Task 5: Rebase, revalidate, integrate, and close only proven scope

**Files:**
- Modify only if evidence requires corrections from Tasks 3-4.

- [ ] **Step 1: Rebase the feature branch onto current canonical**

```bash
git -c core.fsmonitor=false fetch github metachicken
git -c core.fsmonitor=false rebase github/metachicken
git -c core.fsmonitor=false push --force-with-lease github \
  work/issue275-next-lookupd-trap-20261030
```

Expected: linear feature history on the latest `github/metachicken`; no merge commit.

- [ ] **Step 2: Repeat the focused and full static validation**

Re-run Tasks 1 Step 4, 2 Step 4, and all Task 3 checks against the rebased
commit. Re-run guest acceptance if the rebase changes any kernel overlay,
compiler, linker, runtime, or generated-image input.

- [ ] **Step 3: Advance canonical by rebase/fast-forward only and push**

Use the dedicated integration checkout, verify it is clean, rebase its local
`metachicken` onto the tested feature tip, and push `metachicken` to `github`.
Do not merge and do not open a pull request.

- [ ] **Step 4: Update issues with exact closure boundaries**

Close #275 only after the integrated candidate proves trap registration/query
semantics and removes the port-4 login misroute. Comment on #272 with the new
authentication and abnormal-trap evidence; close #272 only if its separate
panic acceptance criteria are met.

- [ ] **Step 5: Preserve evidence and thin only safe generated intermediates**

Keep the feature branch, final image/receipt, source-repair receipt, guest trace,
screenshots, launch manifest, and issue comments. Use Ninja's `clean` target for
discardable object intermediates only after integration; do not delete the
shared compiler, archived inputs, qcow2 parent, or unique acceptance evidence.
