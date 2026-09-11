import subprocess,json,os,hashlib,argparse,shutil,sys
from pathlib import Path
fixture=Path(__file__).resolve().parent
parser=argparse.ArgumentParser(description='Run IA-16 bit-count semantic probes')
parser.add_argument('--build',type=Path,required=True)
parser.add_argument('--out',type=Path,required=True)
args=parser.parse_args();r=args.out.resolve();r.mkdir(parents=True,exist_ok=False)
b=args.build.resolve()/'bin';source=fixture.parents[2]/'test/CodeGen/X86/ia16/bit-counts.ll'
for name in ['boot.asm','start.asm','runtime.ld','reference_counts.py','generate.py']:shutil.copy2(fixture/name,r/name)
env=dict(os.environ,TMPDIR=str(r))
subprocess.run([sys.executable,'generate.py'],cwd=r,check=True)

def run(cmd):subprocess.run([str(x) for x in cmd],check=True,cwd=r,env=env,stdout=subprocess.DEVNULL)
run(['nasm','-f','bin','boot.asm','-o','boot.bin']);run(['nasm','-f','elf32','start.asm','-o','start.o'])
results=[]
for cpu in ['8086','80386']:
 for opt in ['0','2','z']:
  for negative in ([False,True] if cpu=='8086' and opt=='2' else [False]):
   lane=r/(cpu+'-O'+opt+('-negative' if negative else ''));lane.mkdir(exist_ok=False)
   run([b/'llc','-mtriple=ia16-none-elf','-mcpu='+cpu,'-O'+('2' if opt=='z' else opt),'-filetype=obj',source,'-o',lane/'counts.o'])
   run([b/'clang','--target=ia16-none-elf','-march='+cpu,'-mmemory-model=small','-ffreestanding','-O'+opt,'-DNEGATIVE='+str(int(negative)),'-c','check.c','-o',lane/'check.o'])
   run([b/'ld.lld','-m','elf_ia16','-T','runtime.ld','start.o',lane/'counts.o',lane/'check.o',args.build.resolve()/'lib/libclang_rt.builtins-ia16.a','-o',lane/'runtime.elf'])
   run([b/'llvm-objcopy','-O','binary',lane/'runtime.elf',lane/'runtime.bin'])
   payload=(lane/'runtime.bin').read_bytes();assert len(payload)<=120*512
   (lane/'runtime.img').write_bytes(((r/'boot.bin').read_bytes()+payload).ljust(1474560,b'\0'))
   cmd=['qemu-system-i386','-display','none','-monitor','none','-serial','none','-no-reboot','-boot','a','-nic','none','-device','isa-debug-exit,iobase=0xf4,iosize=0x04','-drive',f'file={lane}/runtime.img,format=raw,if=floppy']
   with (lane/'qemu.log').open('w') as out:code=subprocess.run(cmd,stdout=out,stderr=subprocess.STDOUT,timeout=20,env=env).returncode
   row={'lane':lane.name,'exit_code':code,'expected':67 if negative else 33,'binary_bytes':len(payload),'binary_sha256':hashlib.sha256(payload).hexdigest()};results.append(row);print(json.dumps(row),flush=True)
   (r/'results.json').write_text(json.dumps(results,indent=2));assert code==row['expected']
