from pathlib import Path
import subprocess,json
root=Path(__file__).resolve().parents[1]
bin=Path('/mnt/build/metachicken-build/bin/clang-tblgen')
try:
 p=subprocess.run([str(bin),'-gen-clang-attr-classes','-I',str(root/'clang/include'),'-I',str(root/'llvm/include'),str(root/'clang/include/clang/Basic/Attr.td')],capture_output=True,text=True,check=True)
 assert 'IA16PrivateStackAttr : public InheritableAttr' in p.stdout
 for arg in ['getStackBottom','getStackTop','getScratch']:
  assert arg in p.stdout,arg
 subprocess.run(['git','diff','--check'],cwd=root,check=True,capture_output=True)
 assert (root/'clang/test/Sema/ia16-private-stack.c').exists()
 assert (root/'clang/test/CodeGen/X86/ia16-private-stack.c').exists()
 print(json.dumps({'examined':5,'refused':0,'success':True}))
except Exception as e:
 print(json.dumps({'examined':5,'refused':0,'success':False,'error':str(e)}));raise SystemExit(1)
