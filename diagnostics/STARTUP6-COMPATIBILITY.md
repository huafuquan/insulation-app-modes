# startup6: namespace and read-only source-view compatibility candidate

## Evidence
- Installed Dopamine Info.plist: 2.4.9.27.662.1789224187, com.zqbb.Dopamine-roothide (read-only USB report, 2026-12-10).
- Public release 2.4.9 asset Dopamine_roothide_whitelist_16.x_2.4.9.27.662.1789224187_5d86846f.tipa identifies source commit 5d86846fd2b2795dc3f4b443c79705bbfa27514e. This is an asset/source correspondence, not a claim that the installed app binary was hash-matched to the asset.
- https://github.com/w2599/Dopamine/blob/5d86846fd2b2795dc3f4b443c79705bbfa27514e/BaseBin/jbctl/src/internal.m lines 236-247: mounted system target uses MNT_RDONLY; source is JBROOT_PATH(@"/mnt") plus target path. We do not implement or invoke that mount operation or its privilege-changing code.
- https://github.com/w2599/Dopamine/blob/5d86846fd2b2795dc3f4b443c79705bbfa27514e/Application/Dopamine/Jailbreak/DOBootstrapper.m lines 1047-1071: root rerandomization; never persist a random root.
- Official https://github.com/roothide/Developer/blob/c53cc199f1bab7d7ea2fd70f0a14e215b1f3461b/roothide.md: bootstrap tools use jbroot as default root and rootfs as the system view.
- Device report: /var/jb -> /, source realpath /mnt/var/db/com.apple.xpc.launchd/disabled.plist, system mirror read-only bindfs. Source and mirror have different dev values; do not treat identical inode alone as identity.

## Actual changes
1. Helper accepts its exact /usr/libexec/insulation-startup-save executable resolving inside the bootstrap namespace (root /), in addition to its prior randomized-root path. Fixed target and parent validation remain; no arbitrary path or command is accepted, no scan, no fallback write chain.
2. Production save checks statfs of the selected source path, not the system mirror; if that view is read-only, stop before O_RDWR. Never switch namespace or remount. EPERM/EACCES/EROFS messages now distinguish observations without claiming a sandbox diagnosis.
3. Package-external diagnose-startup6.sh replaces the stale .jbroot-47F... literal with two fixed installed-tool aliases. It only invokes --diagnose and retains report under /tmp. It does not enumerate roots or call any save operation.
4. Native mocked-read-only preflight regression plus existing native save/validator/diagnostic tests. Existing backup, in-place write, original descriptor readback, inode and metadata checks retained.

## Unresolved
No entitlement added. No shell save, daemon, extra program in deb, chmod/chflags/mount/service control. UI/layout untouched. This does not claim the old helper EPERM is fixed; no on-device save or installed startup6 execution has been performed. A writable source filesystem does not establish that this process has write access. Current formal package lacks the helper; do not call its absence a new regression.

## Temporary cleanup
Existing helper open matrix and Preferences copy-diagnostic entry remain unchanged. Remove after the runtime failure is explained and independently tested. diagnose-startup6.sh and service-capability.sh remain package-external; reports in /tmp are retained for explicit sharing. No added diagnostic probes.
