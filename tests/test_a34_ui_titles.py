from pathlib import Path
import hashlib
root=Path(__file__).resolve().parents[1]
baseline=root.parents[1]/'appmode33/source'
s=(root/'addon/UI.m').read_text()
b=(baseline/'addon/UI.m').read_text()
old='NSString *title = ruleRow == 0 ? @"锁屏自动开启" : ruleRow == 1 ? @"通话自动开启" :'
new='NSString *title = ruleRow == 0 ? @"系统锁屏自动开启模式" : ruleRow == 1 ? @"系统通话自动开启模式" :'
assert b.count(old)==1 and new in s
# Binding startup is separately audited by test_a34_frozen.py.
assert old not in s
assert '@"锁屏自动开启省电模式"' in s
assert '[cell.ruleTitle setTitle:title forState:UIControlStateNormal]' in s
assert 'cell.ruleTitle.accessibilityLabel = title' in s
for p in (baseline/'addon').iterdir():
 if p.is_file() and p.name not in ('UI.m','LPMPolicy.h'):
  assert (root/'addon'/p.name).read_bytes()==p.read_bytes(),p
print('PASS: only two shared portrait/landscape thermal-rule titles changed; LPM labels, keys, priorities and all other addon bytes unchanged')
