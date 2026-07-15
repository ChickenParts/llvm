#!/usr/bin/env python3
from pathlib import Path

path = Path('utils/ia16/apply_batch2.py')
text = path.read_text()
old = '  CCState CCInfo(CallConv, isVarArg, MF, RVLocs, *DAG.getContext());'
new = ('  CCState CCInfo(CallConv, isVarArg, DAG.getMachineFunction(), RVLocs,\n'
       '                  *DAG.getContext());')
count = text.count(old)
if count != 2:
    raise SystemExit(f'expected two LowerCallResult codemod spellings, found {count}')
path.write_text(text.replace(old, new))
