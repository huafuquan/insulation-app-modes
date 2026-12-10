from pathlib import Path
import unittest
R=Path(__file__).resolve().parents[1]
class Scope(unittest.TestCase):
 def test_matrix(self):
  s=(R/'addon/StartupHelper.m').read_text()
  d=s.split('static NSDictionary *INHelperDiagnose(')[1].split('static NSDictionary *INHelperHandle(')[0]
  for label in ['@"O_RDWR"','@"O_RDWR|O_NOFOLLOW"','@"O_RDWR|O_CLOEXEC"','@"O_RDWR|O_NOFOLLOW|O_CLOEXEC"']:
   self.assertIn(label,d)
  for forbidden in ['O_CREAT','O_TRUNC','chmod(', 'chflags(', 'system(', 'posix_spawn(', 'write(']:
   self.assertNotIn(forbidden,d)
  self.assertIn('open(path.fileSystemRepresentation,probeFlags[probe])',d)
  self.assertIn('close(fd)',d)
 def test_entitlements(self):
  import plistlib
  e=plistlib.loads((R/'addon/StartupHelper.entitlements.plist').read_bytes())
  self.assertEqual(e,{'platform-application':True,'com.apple.private.security.no-sandbox':True})
if __name__=='__main__':unittest.main()
