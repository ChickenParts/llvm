#!/usr/bin/env python3
"""Confirm intentionally broken controls are rejected by the harness."""
from pathlib import Path
import os
import resource
import subprocess

resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
os.chdir(Path(__file__).resolve().parent)
bin_dir = Path(os.environ['IA16_BIN'])
source = Path('control.asm').read_text()
context_source = Path('context-control.asm').read_text()
subprocess.run(['nasm', '-f', 'bin', 'boot.asm', '-o', 'boot.bin'], check=True)
cases = {
    'missing-cf-edit': (source.replace(' xor word [ss:bp+6],1', ' nop'), 73, False),
    'missing-cld': (source.replace(' cld', ' nop'), 65, False),
    'clobbered-cx': (source.replace(' pop cx', ' pop cx\n mov cx,0'), 67, False),
    'context-missing-ax-edit': (context_source.replace(' mov word [ss:bp+4],0xa123', ' nop'), 67, True),
    'context-missing-ds-edit': (context_source.replace(' mov word [ss:bp+2],0x5000', ' nop'), 69, True),
}
for name, (mutated, expected, context) in cases.items():
    out = Path('negative-' + name)
    out.mkdir(exist_ok=True)
    (out / 'control.asm').write_text(mutated)
    subprocess.run(['nasm', *(['-DCONTEXT_MODE'] if context else []), '-f', 'elf32', 'runtime.asm', '-o', str(out / 'fixture.o')], check=True)
    subprocess.run(['nasm', '-f', 'elf32', str(out / 'control.asm'), '-o', str(out / 'runtime.o')], check=True)
    subprocess.run(['ld', '-m', 'elf_i386', '-T', 'runtime.ld', str(out / 'fixture.o'), str(out / 'runtime.o'), '-o', str(out / 'runtime.elf')], check=True)
    subprocess.run([str(bin_dir / 'llvm-objcopy'), '-O', 'binary', str(out / 'runtime.elf'), str(out / 'runtime.bin')], check=True)
    code = (out / 'runtime.bin').read_bytes()
    assert len(code) <= 8192
    (out / 'runtime.img').write_bytes((Path('boot.bin').read_bytes() + code).ljust(1474560, b'\0'))
    result = subprocess.run(['timeout', '15', 'qemu-system-i386', '-display', 'none', '-monitor', 'none', '-serial', 'none', '-no-reboot', '-boot', 'a', '-nic', 'none', '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04', '-drive', f'file={out}/runtime.img,format=raw,if=floppy'], capture_output=True, text=True)
    (out / 'qemu.log').write_text(result.stdout + result.stderr)
    report = f'{name}: qemu_exit={result.returncode}, expected={expected}'
    (out / 'result.txt').write_text(report + '\n')
    print(report)
    assert result.returncode == expected, report
