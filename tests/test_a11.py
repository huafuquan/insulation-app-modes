"""Source-bound regression and geometry models; not native UIKit/device tests."""
from pathlib import Path
import unittest,json,hashlib,tempfile,shutil,subprocess,sys
R=Path(__file__).resolve().parents[1]
U=(R/'addon/UI.m').read_text()
class Tests(unittest.TestCase):
 def test_exact_frozen_business_and_explicit_ui_delta(self):
  changes=json.loads((R/'tests/ui_a11_changes.json').read_text())
  for rel,want in json.loads((R/'tests/a10_frozen_sha256.json').read_text()).items():
   s=(R/rel).read_text()
   if rel=='addon/UI.m':
    for before,after in reversed(changes):
     self.assertEqual(s.count(after),1);s=s.replace(after,before,1)
   self.assertEqual(hashlib.sha256(s.encode()).hexdigest(),want,rel)
 def test_baseline_regressions_on_exact_reconstructed_a10(self):
  with tempfile.TemporaryDirectory() as d:
   t=Path(d);shutil.copytree(R/'addon',t/'addon');shutil.copytree(R/'tests',t/'tests')
   s=U
   for before,after in reversed(json.loads((R/'tests/ui_a11_changes.json').read_text())):s=s.replace(after,before,1)
   (t/'addon/UI.m').write_text(s)
   for name in ['test_a10.py','test_a9.py','test_a8.py','test_global.py','test_policy.py','test_ui_lifecycle.py']:
    result=subprocess.run([sys.executable,str(t/'tests'/name)],capture_output=True,text=True)
    self.assertEqual(result.returncode,0,name+'\n'+result.stdout+result.stderr)
    print(name+': PASS (exact a10 reconstruction)')
 def test_entry_center_and_surfaces(self):
  entry=U.split('@implementation INCPUEntryCell')[1].split('@end')[0]
  self.assertIn('setTitle:@"按应用设置"',entry);self.assertIn('setTitle:@"按电量设置"',entry)
  self.assertNotIn('›',entry);self.assertNotIn('UIControlContentHorizontalAlignmentLeft',entry)
  for key in ['contentEdgeInsets','titleEdgeInsets','imageEdgeInsets']:self.assertIn('entry.'+key+' = UIEdgeInsetsZero',entry)
  self.assertIn('entries.layoutMargins = UIEdgeInsetsMake(0, 6, 0, 6)',entry)
  self.assertIn('UIStackViewDistributionFillEqually',entry)
  self.assertEqual(entry.count('constraintGreaterThanOrEqualToConstant:44'),2)
  self.assertIn('traitCollectionDidChange:',U)
  self.assertIn('insulation-customcpu-entry-appmode11',U);self.assertIn('insulation-customcpu-group-appmode11',U)
 def test_bulk_symbol_and_spacing_geometry(self):
  self.assertIn('systemImageNamed:@"xmark.circle.fill"',U)
  self.assertIn('text ? INBulkButton.class : UIButton.class',U)
  self.assertIn('UIButton *clear = [INBulkButton',U)
  self.assertIn('start + iconWidth + 8',U)
  # 320pt narrow table through landscape/iPad; 4 equal columns, 6pt gaps.
  for width in [320,375,390,430,568,667,844,1024]:
   column=(width-32-18)/4
   self.assertGreaterEqual(column,44)
   icon=16;available=column-icon-8-4
   for natural in [48,36]:
    text=min(available,natural);start=(column-icon-8-text)/2
    self.assertGreaterEqual(start,2)
    self.assertLessEqual(start+icon+8+text,column-2)
   # Both entry surfaces lose exactly 6pt and remain symmetric.
   old=(width-64-8)/2;new=(width-64-12-8)/2
   self.assertEqual(old-new,6);self.assertGreater(new,44)
if __name__=='__main__':unittest.main(verbosity=2)
