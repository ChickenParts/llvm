"""One-shot, exact-base repair. Not retained in the candidate source tree."""
from pathlib import Path
import hashlib
import json
import os
import subprocess

BASE = '324d408065c8b15ad5e5ed2b26c6e6a2f10e443f'
ROOT = Path.cwd()
changes = {}


def git(*args):
    return subprocess.check_output(['git', *args], text=True).strip()


def edit(path, transform):
    p = Path(path)
    data = p.read_bytes()
    expected = git('rev-parse', BASE + ':' + path)
    if git('hash-object', path) != expected:
        raise RuntimeError(f'{path}: not the pinned branch-59 input')
    before = data.decode('utf-8')
    after = transform(before)
    if after == before:
        raise RuntimeError(f'{path}: repair made no change')
    changes[path] = (before, after)


def once(s, old, new):
    if s.count(old) != 1:
        raise RuntimeError(f'expected one anchor, found {s.count(old)}: {old!r}')
    return s.replace(old, new, 1)


def clang_runs(s):
    lines = s.splitlines(keepends=True)
    count = 0
    for i, line in enumerate(lines):
        if '-mcpu=' not in line:
            continue
        if not line.lstrip().startswith('// RUN:') or '%clang ' not in line:
            raise RuntimeError(f'not a Clang driver RUN line: {line}')
        lines[i] = line.replace('-mcpu=', '-march=')
        count += 1
    if not count:
        raise RuntimeError('no Clang CPU option to repair')
    return ''.join(lines)


edit('ia16-tests/run-matrix.py', lambda s: once(once(s,
    '                f"-mcpu={cpu}",\n                f"-mmemory-model={model}",',
    '                f"-march={cpu}",\n                f"-mmemory-model={model}",'),
    '"elf": ("ia16-none-elf", "elf", "elf32-ia16"),',
    '"elf": ("ia16-none-elf", "elf", "elf32-i386"),'))
edit('ia16-tests/run-retro-matrix.py', lambda s: once(s,
    'if not argument.startswith("-mcpu="):',
    'if not argument.startswith("-march="):'))
edit('llvm/utils/ia16/_ia16_release_acceptance.py', lambda s: once(s,
    'OBJECT_FORMATS = {"elf": "elf32-ia16", "omf": "omf-i86"}',
    'OBJECT_FORMATS = {"elf": "elf32-i386", "omf": "omf-i86"}'))

for path in (
    'clang/test/CodeGen/X86/ia16-mmintrin.c',
    'clang/test/CodeGen/X86/ia16-mmx-emms.c',
    'clang/test/CodeGen/X86/ia16-mmx-register-allocation.c',
    'clang/test/CodeGen/X86/ia16-pentium-mmx.c',
    'clang/test/CodeGen/X86/ia16-system-intrin-compat.c',
    'clang/test/CodeGen/X86/ia16-system-intrin.c',
    'clang/test/CodeGen/X86/ia16-x86intrin-mmx.c',
    'clang/test/Driver/ia16-datalayout-backend.c',
    'clang/test/Driver/ia16-numeric-cpu-aliases.c',
):
    edit(path, clang_runs)

edit('.github/workflows/ia16-full-matrix.yml', lambda s: once(s,
    'build/bin/clang -target ia16-none-elf -mcpu=8086',
    'build/bin/clang -target ia16-none-elf -march=8086'))
edit('.github/workflows/ia16-far-call-completion.yml', lambda s: once(s,
    '-target ia16-none-elf -mcpu=8086 -mmemory-model="$model"',
    '-target ia16-none-elf -march=8086 -mmemory-model="$model"'))


def retro_tests(s):
    if '-mcpu=' not in s:
        raise RuntimeError('retro test anchors missing')
    s = s.replace('-mcpu=', '-march=')
    anchor = '["llvm-mc", "-march=pentium-mmx", "x.s"]'
    if s.count(anchor) != 2:
        raise RuntimeError('expected two unchanged assembler command examples')
    return s.replace(anchor, '["llvm-mc", "-mcpu=pentium-mmx", "x.s"]')


edit('llvm/utils/ia16/tests/test_retro_matrix.py', retro_tests)


def evidence_tests(s):
    s = once(s, "echo 'file format elf32-ia16'", "echo 'file format elf32-i386'")
    s = once(s, '            self.assertIn("assembly emission", audit_log)\n',
             '            self.assertIn("assembly emission", audit_log)\n'
             '            self.assertIn("-march=8086", audit_log)\n')
    # The fake tools must reject the incorrect interface too. Previously the
    # fake Clang silently accepted any unknown option, hiding the real failure.
    s = once(s, 'output=\nemit_assembly=0\nwhile (($#)); do\n',
        'output=\ncpu=\nemit_assembly=0\nwhile (($#)); do\n'
        '  case $1 in\n'
        '    -mcpu=*) echo "error: Clang requires -march" >&2; exit 2 ;;\n'
        '    -march=*) cpu=${{1#-march=}} ;;\n'
        '  esac\n')
    s = once(s, '[[ -n $output ]] || exit 2\n',
             '[[ -n $output && $cpu == 8086 ]] || exit 2\n')
    s = once(s, '    -mcpu=*) cpu=${argument#-mcpu=} ;;\n',
        '    -mcpu=*) cpu=${argument#-mcpu=} ;;\n'
        '    -march=*) echo "error: llvm-mc requires -mcpu" >&2; exit 2 ;;\n')
    return once(s, '[[ -n $input && -f $input ]] || exit 2\n',
                '[[ -n $cpu && -n $input && -f $input ]] || exit 2\n')


edit('llvm/utils/ia16/tests/test_matrix_artifact_evidence.py', evidence_tests)

# Positive fixtures must match the current writer, not historical EM_IA16.
edit('llvm/utils/ia16/tests/test_run_matrix.py', lambda s: once(s,
    "echo 'file format elf32-ia16'", "echo 'file format elf32-i386'"))
edit('llvm/utils/ia16/tests/test_run_release_acceptance.py', lambda s: once(s,
    '"object_format": "elf32-ia16" if object_format == "elf" else "omf-i86",',
    '"object_format": "elf32-i386" if object_format == "elf" else "omf-i86",'))



def cpu_doc(s):
    start = s.index('Clang, LLVM CodeGen, and MC accept ')
    end = s.index('##', start)
    replacement = '''Clang, LLVM CodeGen, and MC accept `i586`, `pentium`, `80586`,
`pentium-mmx`, and `pentium_mmx`. CPU selection uses the option of each tool:

```text
clang -march=pentium-mmx
llc -mcpu=pentium-mmx
llvm-mc -mcpu=pentium-mmx
```

For Clang, scalar Pentium is selected with `-march=80586` or
`-march=pentium`. The matrix passes the declared CPU through `-march` for
compilation and assembly emission, and through `-mcpu` for the independent
`llvm-mc` CPU-floor audit. These option spellings are not interchangeable.
This interface correction does not by itself certify the supplemental MMX
features or resolve outstanding MMX ABI tests.

'''
    return s[:start] + replacement + s[end:]


edit('llvm/docs/IA16PentiumMMX.md', cpu_doc)

# The llc option is registered by MCTargetOptionsCommandFlags, not the Clang
# driver's -mabi spelling. Keep the test bodies and expectations unchanged.
for path in ('llvm/test/CodeGen/X86/ia16/data-layout-alignment.ll',
             'llvm/test/CodeGen/X86/ia16/far-call-address-spaces.ll'):
    def llc_runs(s):
        lines = s.splitlines(keepends=True)
        count = 0
        for i, line in enumerate(lines):
            if '-mabi=' in line:
                if not line.lstrip().startswith('; RUN:') or 'llc ' not in line:
                    raise RuntimeError('unexpected non-llc ABI option')
                lines[i] = line.replace('-mabi=', '-target-abi=')
                count += 1
        if not count:
            raise RuntimeError('missing llc ABI anchor')
        return ''.join(lines)
    edit(path, llc_runs)

# Validate every replacement before writing any file. The initial checkpoint
# is exactly BASE plus this one-shot repair workflow and its payload files.
for path, (_, text) in changes.items():
    Path(path).write_text(text, encoding='utf-8')

out = Path(os.environ['IA16_EVIDENCE'])
out.mkdir(parents=True, exist_ok=True)
manifest = {path: {'before': git('rev-parse', BASE + ':' + path),
                   'after': git('hash-object', path)} for path in changes}
(out / 'changed-blobs.json').write_text(json.dumps(manifest, indent=2) + '\n')
(out / 'modified-paths.txt').write_text(''.join(p + '\n' for p in sorted(changes)))
print(json.dumps(manifest, indent=2))
