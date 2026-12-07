#!/usr/bin/env python3
"""Executable lifecycle regression: actual initializer forwarding + source wiring.
No UIKit on Linux: minimal classes reproduce PSTableCell's dynamic self dispatch.
"""
from pathlib import Path
import unittest
SRC = (Path(__file__).resolve().parents[1] / 'addon/UI.m').read_text()

class Table:
    def init2(self): self.base_calls += 1; return self
class PSTable(Table):
    def init3(self, spec):
        result = self.init2()  # the dispatch observed at PSTableCell +20
        result.refresh(spec)
        return result
class OldCell(PSTable):
    def init2(self): return self.init3(None)
    def init3(self, spec): return super().init3(spec)
class Cell(PSTable):
    def __init__(self): self.base_calls=0; self.builds=0; self.toggle=False; self.spec=None
    def setup(self):
        if self.toggle: return
        self.toggle=True; self.builds+=1
    def init2(self):
        result=super().init2(); result.setup(); return result
    def init3(self,spec):
        result=super().init3(spec); result.setup(); result.refresh(spec); return result
    def refresh(self,spec): self.spec=spec
class Loader:
    def __init__(self): self.ready=False; self.installed=False; self.pending=True; self.saved=None; self.cache=None; self.hooks=0
    def original(self):
        if self.cache is None: self.cache=['mode','toggles-group']
        return self.cache
    def install(self):
        if self.installed: return True
        if not self.ready: return False
        self.saved=self.original; self.installed=True; self.hooks+=1; return True
    def bundle_loaded(self): self.ready=True; self.install()
    def specs(self):
        result=(self.saved if self.installed else self.original)()
        if self.installed and 'entry' not in result:
            result=result[:1]+['entry']+result[1:]; self.cache=result
        return result

class Tests(unittest.TestCase):
    def test_old_initializer_reproduces_overflow(self):
        with self.assertRaises(RecursionError): OldCell().init3('entry')
    def test_fixed_initializers(self):
        for direct in [True,False]:
            c=Cell(); (c.init3('entry') if direct else c.init2())
            self.assertEqual((c.base_calls,c.builds),(1,1))
            if direct: self.assertEqual(c.spec,'entry')
    def test_first_bundle_load_before_main_queue_and_reentry(self):
        x=Loader(); self.assertFalse(x.install()); x.bundle_loaded()
        for _ in range(200): self.assertTrue(x.install()); self.assertEqual(x.specs(),['mode','entry','toggles-group'])
        self.assertEqual(x.hooks,1); self.assertIs(x.cache,x.specs())
    def test_preexisting_cache_is_upgraded(self):
        x=Loader(); x.original(); x.bundle_loaded(); self.assertEqual(x.specs(),['mode','entry','toggles-group'])
    def test_source_matches_exercised_dispatch(self):
        entry=SRC.split('@implementation INCPUEntryCell')[1].split('@end')[0]
        two=entry.split('specifier:(PSSpecifier *)specifier')[0]
        self.assertNotIn('return [self initWithStyle:',two)
        self.assertIn('[super initWithStyle:style reuseIdentifier:identifier]',two)
        self.assertIn('if (self.toggle) return;',entry)
        self.assertIn('addObserverForName:NSBundleDidLoadNotification object:nil queue:nil',SRC)
        self.assertIn('NSThread.isMainThread && InsulationInstallCustomCPUUI()',SRC)
        self.assertIn('static BOOL installed = NO; if (installed) return YES;',SRC)
        self.assertIn('[self setValue:updated forKey:@"_specifiers"]',SRC)
if __name__=='__main__': unittest.main(verbosity=2)
