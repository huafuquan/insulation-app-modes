from pathlib import Path
r=Path(__file__).resolve().parents[1]
s=(r/'addon/MemoryRuntime.m').read_text();u=(r/'addon/MemoryUI.inc').read_text()
assert '@((uint64_t)v.free_count*page)' in s
assert 'v.inactive_count' not in s and 'v.speculative_count' not in s
assert 'INMemoryCanAdmit((unsigned)mask,mbusy,manual,lastEnd,Now(),cooldown)' in s
assert 'lastEnd=Now()' in s
assert 'return 4;' in u and 'return section<2?1:(section==2?2:3);' in u
assert 'NSInteger row=path.section==2?path.row:path.row+2;' in u
assert 'initWithArrangedSubviews:@[self.memoryProgress,self.memoryResult]' in u
assert 'cell.backgroundColor=UIColor.clearColor' in u
assert '轻度优化' in u and '深度优化' in u and 'SB优化' in u
assert 'UISemanticContentAttributeForceLeftToRight' in u
assert '@"优化通知",@"优化间隔",@"锁屏等待",@"内存低于",@"SB  高于"' in u
assert '@"（弹窗）",@"（分钟）",@"（分钟）",@"（MB）",@"（MB）"' in u
assert 'titleWidth' in u and 'unitWidth' in u
assert 'label.titleLabel.minimumScaleFactor=.65' not in u
assert 'INMemoryCapsuleProgress' in u and 'self.fill.layer.cornerRadius=MIN(h,CGRectGetWidth(self.fill.bounds))/2' in u
assert 'flock(fd,LOCK_EX|LOCK_NB)' in s and 'pwrite(fd,recent' in s
assert 'if(!ClaimFeedback(ticket))return NO' in s
assert 'toast.topAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.topAnchor constant:8' in s
assert 'INMemoryFeedbackCapsule' in s and 'self.contentView.clipsToBounds=YES' in s
for old in ['可用内存','titleForFooterInSection','共享同一任务与冷却','0 为关闭','手动与所有自动条件']: assert old not in u
assert 'message:nil preferredStyle:' in u
assert 'toast.userInteractionEnabled=NO' in s and 'UIWindowScene.class' in s
assert 'acknowledged!=ticket' in s and 'now-ticket>300*NSEC_PER_MSEC' in s
assert s.count('UINotificationFeedbackGenerator new')==1
print('PASS Free metric, four native sections, clean labels, scene-aware single-result feedback source contracts')

assert 'if(!lockSource)Feedback(result,failed)' in s
assert 'AdmitFromSource(Number(INCustomCPURead(),@"memoryLockMask",0)&7,NO,YES)' in s
assert '@"lastResult":result,@"lastError":@(failed)' in s
