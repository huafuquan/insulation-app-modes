"""Static lifecycle contract; real UIKit animation still requires device validation."""
from pathlib import Path
import unittest

SOURCE = (Path(__file__).resolve().parents[1] / 'addon/MemoryRuntime.m').read_text()

class AnimationContract(unittest.TestCase):
    def test_entry_exit_and_dwell(self):
        self.assertIn('CGAffineTransformMakeScale(.88,.88)', SOURCE)
        self.assertIn('CGAffineTransformMakeScale(.9,.9)', SOURCE)
        self.assertIn('animateWithDuration:.20', SOURCE)
        self.assertIn('animateWithDuration:.16', SOURCE)
        self.assertIn('dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC)', SOURCE)
        self.assertIn('toast.alpha=0', SOURCE)
        self.assertIn('toast.alpha=1', SOURCE)

    def test_accessibility_and_stale_callbacks(self):
        self.assertEqual(SOURCE.count('UIAccessibilityIsReduceMotionEnabled()'), 2)
        self.assertEqual(SOURCE.count('if(activeFeedbackToast!=toast)return;'), 2)
        self.assertLess(SOURCE.index('activeFeedbackToast=nil;\n [previous.layer'), SOURCE.index('[previous.layer removeAllAnimations]'))
        self.assertIn('reduceMotion?CGAffineTransformIdentity:', SOURCE)
        self.assertIn('reduceMotionNow?CGAffineTransformIdentity:', SOURCE)
        layout = SOURCE.split('@implementation INMemoryFeedbackCapsule', 1)[1].split('@end', 1)[0]
        self.assertNotIn('animateWithDuration', layout)

if __name__ == '__main__':
    unittest.main()
