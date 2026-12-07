#!/usr/bin/env python3
"""Metadata fixtures + source wiring checks; not an on-device LaunchServices test."""
from pathlib import Path
import unittest
SRC = (Path(__file__).resolve().parents[1] / 'addon/UI.m').read_text()
def desktop(info=None, url='/Applications/Example.app', installed=True,
            placeholder=False, prohibited=False):
    if prohibited or placeholder or not installed: return False
    if not url or not url.lower().endswith('.app') or not isinstance(info, dict): return False
    if info.get('CFBundlePackageType') != 'APPL' or not isinstance(info.get('CFBundleExecutable'), str) or not info['CFBundleExecutable']: return False
    tags = info.get('SBAppTags')
    if isinstance(tags, list) and 'hidden' in tags: return False
    if any(info.get(k) in (True, 1, 'YES', '1') for k in ('SBApplicationLaunchProhibited', 'LSBackgroundOnly', 'LSUIElement', 'WKWatchKitApp')): return False
    return not isinstance(info.get('NSExtension'), dict)
def app(**kw): return dict(CFBundlePackageType='APPL', CFBundleExecutable='Example', **kw)
class Tests(unittest.TestCase):
    def test_reported_services_with_desktop_hidden_metadata(self):
        # Synthetic fixtures, NOT plist dumps from the user's device.
        for name in ['CheckerBoardRemoteSetup','ClipViewService','ClockAngel',
                     'CompanionAuthViewService','CompassCalibrationViewService',
                     'CredentialSharingUI','CTCarrierSpaceAuth','CTKUI','CTNotifyUIService']:
            with self.subTest(name=name): self.assertFalse(desktop(app(SBAppTags=['hidden'])))
    def test_normal_apps_regardless_of_id_or_install_source(self):
        for name in ['Chrome','CocoaTop','CPU Dasher','Safari','Clock','TrollStore App']:
            with self.subTest(name=name): self.assertTrue(desktop(app()))
        for url in ['/Applications/CocoaTop.app','/var/jb/Applications/CocoaTop.app',
                    '/var/containers/Bundle/Application/UUID/Chrome.app']:
            self.assertTrue(desktop(app(),url=url))
    def test_all_independent_exclusion_signals(self):
        for key in ['SBApplicationLaunchProhibited','LSBackgroundOnly','LSUIElement','WKWatchKitApp']:
            for value in [True,1,'YES','1']:
                with self.subTest(key=key,value=value): self.assertFalse(desktop(app(**{key:value})))
        self.assertFalse(desktop(app(NSExtension={})))
        for args in [dict(installed=False),dict(placeholder=True),dict(prohibited=True),
                     dict(url=None),dict(url='/Applications/Service.appex')]:
            self.assertFalse(desktop(app(),**args))
    def test_unknown_and_malformed_metadata(self):
        for info in [None,{},[],{'CFBundlePackageType':'XPC!','CFBundleExecutable':'X'},
                     {'CFBundlePackageType':'APPL'}, {'CFBundlePackageType':'APPL','CFBundleExecutable':0}]:
            self.assertFalse(desktop(info))
        self.assertTrue(desktop(app(SBAppTags='not-an-array')))
        self.assertTrue(desktop(app(SBAppTags=['visible'],SBApplicationLaunchProhibited=False)))
    def test_source_is_wired_and_no_name_or_system_blacklist(self):
        self.assertIn('!INDesktopApplication(proxy)',SRC)
        body=SRC.split('static BOOL INDesktopApplication')[1].split('@interface INCPUApp')[0]
        for token in ['isLaunchProhibited','isPlaceholder','isInstalled','bundleURL','Info.plist',
                      'SBAppTags','hidden','SBApplicationLaunchProhibited','CFBundlePackageType',
                      'CFBundleExecutable','NSExtension','LSBackgroundOnly','LSUIElement','WKWatchKitApp']:
            self.assertIn(token,body)
        for token in ['com.apple.', 'applicationType', 'localizedName', 'containerURL', 'isContainerized']:
            self.assertNotIn(token,body)
    def test_native_surface_and_single_heading_all_orientations(self):
        entry=SRC.split('@implementation INCPUEntryCell')[1].split('@end')[0]
        self.assertIn('NSClassFromString(@"InsulationCardCell")',entry)
        self.assertIn('NSSelectorFromString(@"card")',entry)
        self.assertIn('self.textLabel.hidden = YES',entry)
        self.assertIn('preferenceSpecifierNamed:@""',SRC)
        self.assertEqual(entry.count('title.text = @"温控自定义"'),1)
        self.assertNotIn('statusBarOrientation',entry)
        self.assertNotIn('UIScreen.mainScreen.bounds',entry)
        self.assertIn('surface.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor',entry)
if __name__=='__main__': unittest.main(verbosity=2)
