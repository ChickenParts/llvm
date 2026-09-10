#!/usr/bin/env python3
"""Check raw-entry snapshots, stack setup, and bounds in QEMU real mode."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import time
from lanes import select_lanes

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--build', type=Path)
parser.add_argument('--out', type=Path)
parser.add_argument('--negative-control', action='store_true')
parser.add_argument('--linker-segments', action='store_true')
parser.add_argument('--optimization', choices=('O0', 'O2', 'Oz'))
parser.add_argument('--memory-model', choices=('tiny', 'small'))
parser.add_argument('--enable-if', type=int, choices=(0, 1))
parser.add_argument('--stack-pointer', type=lambda value: int(value, 0))
parser.add_argument('--list-lanes', action='store_true')
args = parser.parse_args()
try:
    lanes = select_lanes(optimization=args.optimization,
                         memory_model=args.memory_model,
                         enable_if=args.enable_if,
                         stack_pointer=args.stack_pointer,
                         negative_control=args.negative_control)
except ValueError as error:
    parser.error(str(error))
if args.list_lanes:
    print(json.dumps(lanes))
    raise SystemExit(0)
if args.build is None or args.out is None:
    parser.error('--build and --out are required unless --list-lanes is used')
root = Path(__file__).resolve().parent
build = args.build.resolve()
out = args.out.resolve()
out.mkdir(parents=True, exist_ok=False)
inputs = [root/n for n in ('run.py', 'lanes.py', 'start.S', 'entry.c', 'boot.asm', 'runtime.ld')]
inputs += [build/'bin'/n for n in ('clang', 'ld.lld', 'llvm-nm')]
resource = Path(subprocess.check_output([str(build/'bin/clang'), '-print-resource-dir'], text=True).strip())
inputs.append(resource/'include/ia16intrin.h')
def hashes():
    return {str(p): hashlib.sha256(p.read_bytes()).hexdigest() for p in inputs}
before = hashes()
results = []
fields = ('ax', 'bx', 'cx', 'dx', 'si', 'di', 'bp', 'ds', 'es', 'ss', 'sp', 'cs', 'ip', 'flags')
for opt, model, enable, sp in lanes:
    lane = out/f'{opt}-{model}-if{enable}-sp{sp:04x}'
    lane.mkdir()
    commands = []
    def run(command, **kwargs):
        commands.append(command)
        with (lane/'commands.log').open('a') as log:
            return subprocess.run(command, stdout=log, stderr=subprocess.STDOUT,
                                  check=True, **kwargs)
    try:
        common = [str(build/'bin/clang'), '--target=ia16-none-elf', '-march=8086',
                  '-mmemory-model='+model, '-'+opt, '-ffreestanding', '-fno-builtin',
                  '-fno-stack-protector', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables']
        run(common+['-DENTRY_SP='+str(sp), '-DENTRY_FLAGS=0xe45', '-c', str(root/'start.S'), '-o', str(lane/'start.o')])
        run(common+['-std=gnu23', '-DENABLE_IF='+str(enable), '-DNEGATIVE='+str(int(args.negative_control)),
                    '-DLINKER_SEGMENTS='+str(int(args.linker_segments)),
                    '-c', str(root/'entry.c'), '-o', str(lane/'entry.o')])
        link = [str(build/'bin/ld.lld'), '-m', 'elf_ia16', '-T', str(root/'runtime.ld'),
                str(lane/'start.o'), str(lane/'entry.o')]
        run(link+['-o', str(lane/'program.elf')])
        run(link+['--oformat=binary', '-o', str(lane/'program.bin')])
        run(['nasm', '-f', 'bin', str(root/'boot.asm'), '-o', str(lane/'boot.bin')])
        disk = (lane/'boot.bin').read_bytes()+(lane/'program.bin').read_bytes()
        assert len(disk) < 121*512
        (lane/'boot.img').write_bytes(disk.ljust(1474560, b'\0'))
        nm = subprocess.check_output([str(build/'bin/llvm-nm'), str(lane/'program.elf')], text=True)
        symbols = {line.split()[-1]: int(line.split()[0], 16) for line in nm.splitlines() if len(line.split()) == 3}
        sock = lane/'qemu.sock'
        captured = lane/'registers.json'
        script = 'set pagination off\nset debuginfod enabled off\ntarget remote '+str(sock)+'\n'
        script += 'hbreak *'+hex(0x10000+symbols['observed_ready'])+'\ncontinue\npython\nimport json,struct\n'
        script += 'r={n:int(gdb.parse_and_eval("$"+n))&65535 for n in ["ds","es","ss","esp","eflags"]}\n'
        script += 'm=gdb.selected_inferior()\n'
        script += 'r["snapshot"]=list(struct.unpack("<14H",bytes(m.read_memory('+str(0x10000+symbols['observed'])+',28))))\n'
        script += 'r["scratch"]=list(struct.unpack("<14H",bytes(m.read_memory('+str(0x10000+symbols['__raw_snapshot_scratch'])+',28))))\n'
        addresses = [0x40000+sp, 0x40000+((sp-24)&0xffff), 0x1e000, 0x1f000, 0x18ffe, 0x1901c]
        script += 'r["canaries"]=[int.from_bytes(bytes(m.read_memory(a,2)),"little") for a in '+repr(addresses)+']\n'
        script += 'open('+repr(str(captured))+',"w").write(json.dumps(r))\nend\ndetach\n'
        (lane/'capture.gdb').write_text(script)
        qcmd = ['qemu-system-i386', '-m', '64', '-drive', 'file='+str(lane/'boot.img')+',format=raw,if=floppy',
                '-boot', 'a', '-snapshot', '-display', 'none', '-serial', 'none', '-monitor', 'none',
                '-S', '-gdb', 'unix:'+str(sock)+',server=on,wait=off']
        commands.append(qcmd)
        with (lane/'qemu.log').open('w') as log:
            q = subprocess.Popen(qcmd, stdout=log, stderr=log,
                                 env=dict(os.environ, TMPDIR=str(lane)))
            try:
                for _ in range(600):
                    if sock.exists():
                        break
                    if q.poll() is not None:
                        raise RuntimeError('QEMU exited during startup')
                    time.sleep(.05)
                else:
                    raise RuntimeError('QEMU did not expose its GDB socket within 30 seconds')
                run(['gdb', '-q', '-nx', '-batch', '-x', str(lane/'capture.gdb')], timeout=30)
            finally:
                q.terminate()
                try:
                    q.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    q.kill()
                    q.wait()
        got = json.loads(captured.read_text())
        want = [0x1111,0x2222,0x3333,0x4444,0x5555,0x6666,0x7777,0x2000,0x3000,0x4000,sp,0x1000,symbols['raw_entry'],0xe47]
        observed = list(got['snapshot'])
        observed[-1] &= 0xfd7
        errors = {name: [a,b] for name,a,b in zip(fields,want,observed) if a != b}
        scratch = list(got['scratch'])
        scratch[-1] &= 0xfd7
        if scratch != want:
            errors['scratch-snapshot'] = [want, scratch]
        for reg in ('ds', 'es', 'ss'):
            if got[reg] != 0x1000:
                errors['body-'+reg] = [0x1000, got[reg]]
        if not 0xe000 < got['esp'] < 0xf000:
            errors['body-sp'] = got['esp']
        if got['eflags'] & 0x600 != enable*0x200:
            errors['body-if-df'] = got['eflags'] & 0x600
        if got['canaries'] != [0x55aa,0xaa55,0x7654,0x4567,0xabcd,0xdcba]:
            errors['canaries'] = got['canaries']
        expected_errors = {'sp': [sp, (sp-1)&0xffff]} if args.negative_control else {}
        assert errors == expected_errors, errors
        result = dict(lane=lane.name, passed=True, registers=got)
    except Exception as error:
        result = dict(lane=lane.name, passed=False, error=repr(error))
    (lane/'commands.json').write_text(json.dumps(commands, indent=2))
    results.append(result)
    print(json.dumps(result), flush=True)
stable = before == hashes()
(out/'manifest.json').write_text(json.dumps(dict(inputs_sha256=before, inputs_unchanged=stable,
                                                negative_control=args.negative_control, linker_segments=args.linker_segments, results=results), indent=2))
raise SystemExit(not stable or any(not r['passed'] for r in results))
