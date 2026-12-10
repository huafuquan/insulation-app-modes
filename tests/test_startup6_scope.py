from pathlib import Path
import unittest,plistlib
R=Path(__file__).resolve().parents[1]
class MountCompatibility(unittest.TestCase):
 def test_selected_source_only(self):
  s=(R/'addon/StartupSave.h').read_text()
  self.assertLess(s.index('statfs(path.fileSystemRepresentation'),s.index('int fd = open('))
  for x in ['MNT_RDONLY','openError == EROFS','openError == EPERM','openError == EACCES','仅凭 EPERM 不能确定']:
   self.assertIn(x,s)
  for x in ['mount(', 'unmount(', 'chmod(', 'chflags(', 'system(', 'posix_spawn(']: self.assertNotIn(x,s)
  self.assertEqual(s.count('int fd = open('),1)
 def test_fixed_alias_script(self):
  s=(R/'diagnostics/diagnose-startup6.sh').read_text()
  self.assertNotIn('.jbroot-',s)
  self.assertIn('/usr/libexec/insulation-startup-save /var/jb/usr/libexec/insulation-startup-save',s)
  self.assertIn('"$helper" --diagnose',s)
  self.assertNotIn('launchctl',s)
 def test_same_entitlements(self):
  self.assertEqual(plistlib.loads((R/'addon/StartupHelper.entitlements.plist').read_bytes()),{'platform-application':True,'com.apple.private.security.no-sandbox':True})
if __name__=='__main__':unittest.main()
