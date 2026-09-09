# IA-16 self-hosted validation runner

The repository includes `.github/workflows/ia16-self-hosted-validation.yml`
and `llvm/utils/ia16/run-self-hosted-validation.sh` for validating trusted
revisions on a locally hosted Linux x86-64 machine. The workflow is deliberately
manual (`workflow_dispatch`) and read-only. It must not be changed to run for
arbitrary pull requests, especially after this repository becomes public.

## Registration

1. Open **Settings → Actions → Runners** for this repository.
2. Select **New self-hosted runner**, choose Linux and x64, and follow the
   generated download and configuration commands. The registration token is
   short-lived; never commit it or paste it into an issue.
3. Give the runner a custom label named `ia16`. The workflow requires
   `self-hosted`, `linux`, `x64`, and `ia16`.
4. Install the runner as a service using the generated commands and confirm that
   GitHub reports it as **Idle**.

The runner initiates its connection to GitHub. No inbound firewall opening or
router port-forward is required. Outbound HTTPS access to GitHub's Actions and
artifact endpoints is required.

## Host dependencies

The validation job fails closed unless these commands are installed:

- `cmake`
- `ninja`
- `python3`
- a working host `c++` compiler
- `git`
- the standard utilities `cat`, `find`, `grep`, `rm`, `sort`, `tar`, `sha256sum`,
  `tee`, `realpath`, `dirname`, `basename`, and `uname`

On openSUSE Tumbleweed, install the corresponding distribution packages before
starting the service. Keep the runner account unprivileged; the workflow never
uses `sudo` and does not require root access. This workflow does not invoke
QEMU, NASM, DOSBox, or DOSBox-X; those tools belong to separate external
runtime acceptance gates.

## Running validation

Open **Actions → IA-16 self-hosted validation → Run workflow**. The default
revision is `metachicken`; supply an exact feature branch, tag, or commit when
validating another trusted revision. Parallelism defaults to four jobs.

The workflow and standalone script perform an assertions-enabled X86-only LLVM,
Clang, and LLD build; the IA-16 lit selection; compiler-rt builtins archive and
link smoke testing; small, medium, compact, and large model far-call emission
and 8086 reassembly; and the complete 1,800-cell compiler matrix. Matrix cells
retain their objects, disassembly, emitted assembly, compiler logs, and CPU-floor
audit logs. The validation fails if the matrix summary or its recorded release
dimensions do not report all 1,800 cells passing.

The shell script is also directly usable outside Actions:

```sh
IA16_PARALLELISM=8 llvm/utils/ia16/run-self-hosted-validation.sh
```

The build, compiler-rt, and matrix output directories must be absent before a
run. The script refuses existing paths so a mistaken environment override
cannot delete a shared build or report directory. The workflow's clean
checkout removes untracked output from the dedicated Actions workspace before
each run.

## Security boundary

Treat a self-hosted runner as a machine on which workflow code executes with
the runner account's authority. Use a dedicated account or disposable VM, do
not expose unrelated credentials, and never enable this workflow for untrusted
fork pull requests. `persist-credentials` is disabled and repository
permissions are read-only, but those controls do not make arbitrary code safe to
execute on a personal workstation.
