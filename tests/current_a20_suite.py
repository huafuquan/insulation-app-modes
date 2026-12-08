"""Current inherited assertions; obsolete entry visuals remain in history logs."""
import unittest
import test_a15, test_a16, test_a17, test_a19
suite=unittest.TestSuite()
for module in [test_a15,test_a16,test_a17,test_a19]:
 for name in dir(module):
  cls=getattr(module,name)
  if not isinstance(cls,type) or not issubclass(cls,unittest.TestCase): continue
  for method in unittest.defaultTestLoader.getTestCaseNames(cls):
   if method in {'test_button_coverage','test_single_strategy','test_shared_feedback','test_immediate_navigation','test_white_and_original_gray','test_feedback_cleanup','test_reference_geometry','test_narrow_scope'}: continue
   suite.addTest(cls(method))
result=unittest.TextTestRunner(verbosity=2).run(suite)
raise SystemExit(not result.wasSuccessful())
