"""Build and execute serial ABI acceptance probes for IA-16 atomics."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

fixture = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--build', type=Path, required=True)
parser.add_argument('--out', type=Path, required=True)
args = parser.parse_args()
output = args.out.resolve()
output.mkdir(parents=True, exist_ok=False)
build = args.build.resolve()
bin_dir = build / 'bin'
env = dict(os.environ, TMPDIR=str(output))

for name in ['boot.asm', 'start.asm', 'runtime.ld', 'atomic_oracle.py',
             'verify_oracle.py', 'generate.py']:
    shutil.copy2(fixture / name, output / name)


def run(command):
    subprocess.run([str(arg) for arg in command], check=True, cwd=output,
                   env=env, stdout=subprocess.DEVNULL)


subprocess.run([sys.executable, 'verify_oracle.py'], cwd=output, check=True)
run([sys.executable, 'generate.py'])
run(['nasm', '-f', 'bin', 'boot.asm', '-o', 'boot.bin'])
run(['nasm', '-f', 'elf32', 'start.asm', '-o', 'start.o'])
results = []
for cpu in ['8086', '80386', '80486']:
    for opt in ['0', '2']:
        controls = [False, True] if cpu == '8086' and opt == '2' else [False]
        for negative in controls:
            name = f'{cpu}-O{opt}' + ('-negative' if negative else '')
            lane = output / name
            lane.mkdir()
            run([bin_dir / 'llc', '-mtriple=ia16-none-elf', '-mcpu=' + cpu,
                 '-O' + opt, '-filetype=obj', 'operations.ll',
                 '-o', lane / 'operations.o'])
            for source in ['check', 'helpers']:
                run([bin_dir / 'clang', '--target=ia16-none-elf', '-march=' + cpu,
                     '-mmemory-model=small', '-ffreestanding', '-O' + opt,
                     '-DNEGATIVE=' + str(int(negative)), '-c', source + '.c',
                     '-o', lane / (source + '.o')])
            run([bin_dir / 'ld.lld', '-m', 'elf_ia16', '-T', 'runtime.ld',
                 'start.o', lane / 'operations.o', lane / 'check.o',
                 lane / 'helpers.o', build / 'lib/libclang_rt.builtins-ia16.a',
                 '-o', lane / 'runtime.elf'])
            run([bin_dir / 'llvm-objcopy', '-O', 'binary', lane / 'runtime.elf',
                 lane / 'runtime.bin'])
            payload = (lane / 'runtime.bin').read_bytes()
            if len(payload) > 120 * 512:
                raise RuntimeError('payload exceeds fixed boot-loader capacity')
            disk = (output / 'boot.bin').read_bytes() + payload
            (lane / 'runtime.img').write_bytes(disk.ljust(1474560, b'\0'))
            command = [
                'qemu-system-i386', '-display', 'none', '-monitor', 'none',
                '-serial', 'none', '-no-reboot', '-boot', 'a', '-nic', 'none',
                '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
                '-drive', f'file={lane}/runtime.img,format=raw,if=floppy',
            ]
            with (lane / 'qemu.log').open('w') as log:
                code = subprocess.run(command, stdout=log,
                                      stderr=subprocess.STDOUT, timeout=20,
                                      env=env).returncode
            row = dict(lane=name, exit_code=code, expected=67 if negative else 33,
                       binary_bytes=len(payload),
                       binary_sha256=hashlib.sha256(payload).hexdigest())
            results.append(row)
            print(json.dumps(row), flush=True)
            (output / 'results.json').write_text(json.dumps(results, indent=2))
            if code != row['expected']:
                raise RuntimeError(f'{name}: unexpected QEMU exit {code}')
