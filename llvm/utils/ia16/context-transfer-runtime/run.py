#!/usr/bin/env python3
"""Verify complete IA16 handoffs with a QEMU destination-register oracle."""
import argparse, hashlib, json, os, pathlib, subprocess, time
p = argparse.ArgumentParser()
p.add_argument('--build', type=pathlib.Path, required=True)
p.add_argument('--out', type=pathlib.Path, required=True)
p.add_argument('--negative-control', action='store_true')
p.add_argument('--optimization', choices=['O0', 'O2', 'Oz'])
p.add_argument('--memory-model', choices=['tiny', 'small'])
p.add_argument('--input-mode', type=int, choices=range(3))
def word(value):
    result = int(value, 0)
    if not 0 <= result <= 0xffff:
        raise argparse.ArgumentTypeError('expected a 16-bit unsigned value')
    return result
p.add_argument('--flags', type=word)
p.add_argument('--stack-pointer', type=word, default=0xe000)
a = p.parse_args()
root = pathlib.Path(__file__).resolve().parent
b = a.build.resolve()
out = a.out.resolve()
out.mkdir(exist_ok=False, parents=True)
temporary = out / 'tmp'
temporary.mkdir()
env = dict(os.environ, TMPDIR=str(temporary))

def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()
inputs = [root / n for n in ['boot.asm', 'start.S', 'runtime.ld', 'context.c', 'run.py']] + [b / 'bin' / n for n in ['clang', 'ld.lld', 'llvm-nm']]
hashes = {str(p): digest(p) for p in inputs}
results = []
expected = dict(eax=4369, ebx=8738, ecx=13107, edx=17476, esi=21845, edi=26214, ebp=30583, ds=17767, es=22136, ss=12288, esp=a.stack_pointer, cs=8192, eip=256)
for opt in [a.optimization] if a.optimization else (['Oz'] if a.negative_control else ['O0', 'O2', 'Oz']):
    for model in [a.memory_model] if a.memory_model else (['small'] if a.negative_control else ['tiny', 'small']):
        for mode in [a.input_mode] if a.input_mode is not None else (range(1) if a.negative_control else range(3)):
            for flags in [a.flags] if a.flags is not None else ([3141] if a.negative_control else [3141, 3653]):
                lane = out / f'{opt}-{model}-{mode}-{flags:04x}'
                lane.mkdir()
                commands = []

                def run(cmd, **kwargs):
                    commands.append(cmd)
                    with (lane / 'commands.log').open('a') as log:
                        return subprocess.run(cmd, env=env, stdout=log, stderr=subprocess.STDOUT, check=True, **kwargs)
                try:
                    common = [str(b / 'bin/clang'), '--target=ia16-none-elf', '-march=8086', '-mmemory-model=' + model, '-ffreestanding', '-fno-builtin', '-fno-stack-protector', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables', '-' + opt]
                    run(common + ['-c', str(root / 'start.S'), '-o', str(lane / 'start.o')])
                    run(common + ['-std=gnu23', f'-DTEST_MODE={mode}', f'-DNEGATIVE={int(a.negative_control)}', f'-DTEST_FLAGS={flags}', f'-DTEST_SP={a.stack_pointer}', '-c', str(root / 'context.c'), '-o', str(lane / 'context.o')])
                    link = [str(b / 'bin/ld.lld'), '-m', 'elf_ia16', '-T', str(root / 'runtime.ld'), str(lane / 'start.o'), str(lane / 'context.o')]
                    run(link + ['-o', str(lane / 'program.elf')])
                    run(link + ['--oformat=binary', '-o', str(lane / 'program.bin')])
                    run(['nasm', '-f', 'bin', str(root / 'boot.asm'), '-o', str(lane / 'boot.bin')])
                    data = (lane / 'boot.bin').read_bytes() + (lane / 'program.bin').read_bytes()
                    assert len(data) < 121 * 512
                    (lane / 'boot.img').write_bytes(data.ljust(1474560, b'\x00'))
                    nm = subprocess.check_output([str(b / 'bin/llvm-nm'), str(lane / 'program.elf')], text=True)
                    counter = int(next((x.split()[0] for x in nm.splitlines() if x.endswith(' evaluations'))), 16)
                    sock = lane / 'qemu.sock'
                    dump = lane / 'registers.json'
                    script = 'set pagination off\nset debuginfod enabled off\ntarget remote ' + str(sock) + '\nhbreak *0x20100\ncontinue\npython\nimport json\nr={n:int(gdb.parse_and_eval("$"+n)) & 65535 for n in ' + repr(list(expected) + ['eflags']) + '}\nr["evaluations"]=int.from_bytes(bytes(gdb.selected_inferior().read_memory(' + str(65536 + counter) + ',2)),"little")\nopen(' + repr(str(dump)) + ',"w").write(json.dumps(r))\nend\ndetach\n'
                    (lane / 'capture.gdb').write_text(script)
                    qcmd = ['qemu-system-i386', '-m', '64', '-drive', 'file=' + str(lane / 'boot.img') + ',format=raw,if=floppy', '-boot', 'a', '-snapshot', '-display', 'none', '-serial', 'none', '-monitor', 'none', '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04', '-S', '-gdb', 'unix:' + str(sock) + ',server=on,wait=off']
                    commands.append(qcmd)
                    with (lane / 'qemu.log').open('w') as qlog:
                        q = subprocess.Popen(qcmd, env=env, stdout=qlog, stderr=qlog)
                        try:
                            for _ in range(200):
                                if sock.exists():
                                    break
                                if q.poll() is not None:
                                    raise RuntimeError('QEMU exited during startup')
                                time.sleep(0.05)
                            run(['gdb', '-q', '-nx', '-batch', '-x', str(lane / 'capture.gdb')], timeout=30)
                        finally:
                            q.terminate()
                            q.wait(timeout=5)
                    got = json.loads(dump.read_text())
                    want = dict(expected, evaluations=int(mode != 0))
                    errors = {k: {'want': v, 'got': got.get(k)} for k, v in want.items() if got.get(k) != v}
                    if got['eflags'] & 4055 != (flags & 0xfd5) | 2:
                        errors['eflags'] = {'want': (flags & 0xfd5) | 2, 'got': got['eflags'] & 4055}
                    if a.negative_control:
                        assert errors == {'eax': {'want': 4369, 'got': 4368}}, errors
                    else:
                        assert not errors, errors
                    result = {'lane': lane.name, 'result': 'passed', 'registers': got, 'negative_control': a.negative_control}
                except Exception as e:
                    result = {'lane': lane.name, 'result': 'failed', 'error': repr(e)}
                (lane / 'commands.json').write_text(json.dumps(commands, indent=2))
                results.append(result)
                print(json.dumps(result), flush=True)
assert hashes == {str(p): digest(p) for p in inputs}, 'Tools or fixtures changed during execution'
(out / 'manifest.json').write_text(json.dumps({'inputs_sha256': hashes, 'results': results, 'passed': sum((x['result'] == 'passed' for x in results)), 'total': len(results)}, indent=2))
raise SystemExit(any((x['result'] != 'passed' for x in results)))
