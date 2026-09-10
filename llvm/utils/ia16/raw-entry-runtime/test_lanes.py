import ast
import json
from pathlib import Path
import runpy
import sys

p = Path(sys.argv[1])
tree = ast.parse(p.read_text())
assert len(tree.body) == 1 and isinstance(tree.body[0], ast.FunctionDef)
assert tree.body[0].name == 'select_lanes'
f = runpy.run_path(str(p))['select_lanes']
checks = 0
def expect(want, **kwargs):
    global checks
    got = f(**kwargs)
    assert got == want, (kwargs, want, got)
    checks += 1

default = f()
assert len(default) == 24 and len(set(default)) == 24
assert default[:8] == [
    ('O0','tiny',0,0xe000), ('O0','tiny',0,0x10),
    ('O0','tiny',1,0xe000), ('O0','tiny',1,0x10),
    ('O0','small',0,0xe000), ('O0','small',0,0x10),
    ('O0','small',1,0xe000), ('O0','small',1,0x10)]
assert [r[0] for r in default] == ['O0']*8+['O2']*8+['Oz']*8
assert [r[1:] for r in default[:8]] == [r[1:] for r in default[8:16]] == [r[1:] for r in default[16:]]
checks += 4
expect([('Oz','small',0,0x10)], negative_control=True)
expect([('O2','tiny',1,0)], optimization='O2', memory_model='tiny', enable_if=1, stack_pointer=0)
expect([('O0','small',0,65535)], optimization='O0', stack_pointer=65535, negative_control=True)
expect([('Oz','tiny',1,0x10)], memory_model='tiny', enable_if=1, negative_control=True)
expect([('O2','small',0,0xe000),('O2','small',0,0x10)], optimization='O2', memory_model='small', enable_if=0)
for key, values in {
    'optimization': ['', 'O1', 'o0', 0],
    'memory_model': ['', 'large', 0],
    'enable_if': [-1,2,True,False,1.0,'1'],
    'stack_pointer': [-1,65536,True,False,1.0,'16'],
}.items():
    for value in values:
        try:
            f(**{key:value})
        except ValueError:
            checks += 1
        else:
            raise AssertionError((key,value,'was accepted'))
print(json.dumps(dict(success=True, examined=checks, refused=0)))
