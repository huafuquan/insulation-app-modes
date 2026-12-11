"""Host transaction regression, not iOS UI proof. No shared semaphores required."""
import fcntl, os, struct, subprocess, sys, tempfile
from pathlib import Path

def attempt(path, ticket):
    fd=os.open(path,os.O_RDWR|os.O_CREAT|os.O_NOFOLLOW,0o600)
    won=False
    try:
        fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
        previous=os.pread(fd,8,0)
        if not previous or struct.unpack('Q',previous)[0]!=ticket:
            won=os.pwrite(fd,struct.pack('Q',ticket),0)==8
        fcntl.flock(fd,fcntl.LOCK_UN)
    except BlockingIOError:
        pass
    finally:
        os.close(fd)
    return won

if __name__=='__main__':
    if len(sys.argv)>1:
        sys.stdin.read(1)
        print(int(attempt(sys.argv[1],int(sys.argv[2]))))
    else:
        with tempfile.TemporaryDirectory() as directory:
            path=str(Path(directory)/'claim')
            for ticket in (100,101,99):
                workers=[subprocess.Popen([sys.executable,__file__,path,str(ticket)],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True) for _ in range(8)]
                for p in workers:p.stdin.write('x');p.stdin.flush()
                winners=0
                for p in workers:
                    out=p.stdout.read();p.wait(timeout=20)
                    assert p.returncode==0
                    winners+=int(out)
                assert winners==1
                assert not attempt(path,ticket)
        print('PASS atomic cross-process claim: one winner, duplicate suppression, next batch and clock rollback')
