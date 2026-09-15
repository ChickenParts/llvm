#!/usr/bin/env python3
"""Verify a complete IA16 builtins archive with real 8086 DOS execution."""
import argparse,hashlib,json,os,pathlib,subprocess
p=argparse.ArgumentParser()
p.add_argument('--tools',type=pathlib.Path,required=True)
p.add_argument('--archive',type=pathlib.Path,required=True)
p.add_argument('--sysroot',type=pathlib.Path,required=True)
p.add_argument('--dos-link-script',type=pathlib.Path,required=True)
p.add_argument('--dosbox',type=pathlib.Path,required=True)
p.add_argument('--out',type=pathlib.Path,required=True)
a=p.parse_args(); src=pathlib.Path(__file__).resolve().parent; out=a.out.resolve(); out.mkdir()
commands = []
def run(v):
    command = [str(x) for x in v]
    result = subprocess.run(command, capture_output=True, text=True, timeout=60)
    commands.append(dict(command=command, exit=result.returncode,
                         stdout=result.stdout, stderr=result.stderr))
    (out/'commands.json').write_text(json.dumps(commands, indent=2))
    if result.returncode:
        raise RuntimeError(f'{command}: {result.stderr}')
resource=pathlib.Path(subprocess.check_output([str(a.tools/'bin/clang'),'-print-resource-dir'],text=True).strip())
cc=[a.tools/'bin/clang','--target=ia16-pc-msdos','-march=8086','-mmemory-model=tiny','-Os','-ffreestanding','-fno-builtin','-nostdinc','-isystem',resource/'include','-isystem',a.sysroot/'include','-isystem',a.sysroot/'include/newlib']
ld=[a.tools/'bin/ld.lld','-m','elf_ia16']
for name,cfile,extra in [('FORMAT','format.c',[]),('SOFT','softfloat.c',[]),('NEG','softfloat.c',['-DNEGATIVE'])]:
 run(cc+extra+['-c',src/cfile,'-o',out/(name+'.o')])
 run(ld+['-T',a.dos_link_script,'-L',a.sysroot/'lib',a.sysroot/'lib/dos-t-c0.o',out/(name+'.o'),'--start-group','-lc','-ldos-t','-lm',a.archive,'--end-group','-o',out/(name+'.COM')])
run(cc+['-c',src/'abort.S','-o',out/'abort.o'])
run(ld+['-T',src/'abort.ld',out/'abort.o',a.archive,'-o',out/'ABORT.COM'])
(out/'return.S').write_text('.code16\n.text\n.globl __compilerrt_abort_impl\n__compilerrt_abort_impl:\nretw\n')
run(cc+['-c',out/'return.S','-o',out/'return.o'])
run(ld+['-T',src/'abort.ld',out/'abort.o',out/'return.o','-o',out/'RET.COM'])
expected={'FORMAT':(42,'IA16 DOS CRT PASS'),'SOFT':(42,'SOFTFLOAT PASS'),'NEG':(70,''),'ABORT':(42,'ABORT TRAP PASS'),'RET':(71,'')}
for name,(code,marker) in expected.items():
 (out/(name+'.BAT')).write_bytes(f'@echo off\r\n{name}.COM > {name}.OUT\r\nif errorlevel {code+1} goto fail\r\nif not errorlevel {code} goto fail\r\necho EXIT{code}> {name}.STA\r\ngoto end\r\n:fail\r\necho WRONGEXIT> {name}.STA\r\n:end\r\n'.encode())
(out/'dosbox.conf').write_text('[cpu]\ncputype=8086\ncycles=fixed 3000\n')
cmd=[str(a.dosbox),'-silent','-conf',str(out/'dosbox.conf'),'-c',f'mount c "{out}"','-c','c:']
for name in expected: cmd+=['-c','call '+name+'.BAT']
cmd+=['-c','exit']
env=dict(os.environ,SDL_VIDEODRIVER='dummy',SDL_AUDIODRIVER='dummy')
with (out/'dosbox.log').open('w') as f: subprocess.run(cmd,env=env,stdout=f,stderr=f,check=True,timeout=60)
result={}
for name,(code,marker) in expected.items():
 output=(out/(name+'.OUT')).read_text().strip(); status=(out/(name+'.STA')).read_text().strip()
 result[name]={'output':output,'status':status,'ok':output==marker and status==f'EXIT{code}'}
report={'archive':str(a.archive),'archive_sha256':hashlib.sha256(a.archive.read_bytes()).hexdigest(),'compiler_sha256':hashlib.sha256((a.tools/'bin/clang').read_bytes()).hexdigest(),'results':result}
(out/'results.json').write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps(report,indent=2))
assert all(x['ok'] for x in result.values())
