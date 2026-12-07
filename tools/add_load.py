#!/usr/bin/env python3
"""Append LC_LOAD_DYLIB to every 64-bit Mach-O slice without relocating data.
Removes LC_CODE_SIGNATURE and zeros its blob; output MUST be re-signed.
Never edits the input. Supports thin MH_MAGIC_64 and FAT_MAGIC/FAT_MAGIC_64,
including byte-swapped fat tables. Fails closed on malformed/insufficient padding.
"""
import argparse, hashlib, json, os, struct, tempfile
from pathlib import Path


def slices(data):
    magic = bytes(data[:4])
    if magic in (b'\xcf\xfa\xed\xfe', b'\xfe\xed\xfa\xcf'):
        return [(0, len(data), None, None, 0)]
    fm = {b'\xca\xfe\xba\xbe':('>',False), b'\xbe\xba\xfe\xca':('<',False),
          b'\xca\xfe\xba\xbf':('>',True), b'\xbf\xba\xfe\xca':('<',True)}
    if magic not in fm: raise ValueError('unsupported Mach-O/fat magic')
    e, wide = fm[magic]; n = struct.unpack_from(e+'I',data,4)[0]
    size = 32 if wide else 20
    end = 8+n*size
    if not n or end > len(data): raise ValueError('invalid fat table')
    result=[]
    for i in range(n):
        vals=struct.unpack_from(e+('IIQQII' if wide else 'IIIII'),data,8+i*size)
        cpu,sub,off,length,align=vals[:5]
        if align>31 or off % (1<<align) or off<end or not length or off+length>len(data):
            raise ValueError('invalid fat slice bounds/alignment')
        if any(off < o+l and o < off+length for o,l,*_ in result):
            raise ValueError('overlapping fat slices')
        result.append((off,length,cpu,sub,align))
    return result


def patch_slice(data, off, length, cpu, sub, align, name):
    b=bytearray(data[off:off+length]); magic=bytes(b[:4])
    if magic not in (b'\xcf\xfa\xed\xfe',b'\xfe\xed\xfa\xcf'):
        raise ValueError('only 64-bit Mach-O slices supported')
    e='<' if magic==b'\xcf\xfa\xed\xfe' else '>'
    def u(fmt,pos): return struct.unpack_from(e+fmt,b,pos)
    if len(b)<32: raise ValueError('short Mach header')
    _,mcpu,msub,ft,ncmds,sz,flags,res=u('8I',0)
    if cpu is not None and (cpu,sub)!=(mcpu,msub): raise ValueError('fat/header CPU mismatch')
    if 32+sz>length or ncmds>sz//8: raise ValueError('invalid load command bounds')
    pos=32; cmds=[]; sigs=[]; limits=[]; found=False
    for _ in range(ncmds):
        cmd,cs=u('II',pos)
        if cs<8 or cs%8 or pos+cs>32+sz: raise ValueError('invalid load command size')
        raw=bytes(b[pos:pos+cs])
        if cmd==0x19: # LC_SEGMENT_64; first file-backed section is safe padding boundary
            if cs<72: raise ValueError('short segment')
            vm,vs,fo,fs=u('QQQQ',pos+24); ns=u('I',pos+64)[0]
            if 72+80*ns>cs or fo+fs>length: raise ValueError('invalid segment bounds')
            if fo: limits.append(fo)
            for j in range(ns):
                p=pos+72+80*j
                ssize=u('Q',p+40)[0]; so=u('I',p+48)[0]; sf=u('I',p+64)[0]&255
                if ssize and sf not in (1,12,18): # zerofill types have no file bytes
                    if not so or so+ssize>length: raise ValueError('invalid file section bounds')
                    limits.append(so)
        if cmd==0x1d:
            if cs!=16: raise ValueError('invalid LC_CODE_SIGNATURE')
            so,ss=u('II',pos+8)
            if not ss or so<32+sz or so+ss>length: raise ValueError('invalid signature bounds')
            sigs.append((so,ss))
        else:
            if cmd in (0xc,0x80000018,0x8000001f,0x20,0x80000023):
                if cs<24: raise ValueError('short dylib command')
                no=u('I',pos+8)[0]
                if no<24 or no>=cs or b'\0' not in raw[no:]: raise ValueError('invalid dylib name')
                existing=raw[no:].split(b'\0',1)[0]
                if existing==name:
                    if cmd!=0xc: raise ValueError('dependency exists with different command semantics')
                    found=True
            cmds.append(raw)
        pos+=cs
    if pos!=32+sz: raise ValueError('load command count/size mismatch')
    if not limits: raise ValueError('cannot prove header padding boundary')
    boundary=min(limits)
    if boundary<32+sz: raise ValueError('sections overlap load commands')
    if any(b[32+sz:boundary]): raise ValueError('header padding is not entirely zero')
    if len(sigs)>1: raise ValueError('multiple signatures')
    for so,ss in sigs:
        if so<boundary: raise ValueError('signature overlaps header padding')
    if not found:
        size=(24+len(name)+1+7)&~7
        cmds.append(struct.pack(e+'6I',0xc,size,24,0,0,0)+name+b'\0'*(size-24-len(name)))
    payload=b''.join(cmds)
    if 32+len(payload)>boundary: raise ValueError(f'insufficient padding: need {32+len(payload)}, boundary {boundary}')
    b[32:boundary]=payload+b'\0'*(boundary-32-len(payload))
    struct.pack_into(e+'II',b,16,len(cmds),len(payload))
    for so,ss in sigs: b[so:so+ss]=b'\0'*ss
    # Preserve all section/linkedit offsets, segment sizes, slice sizes, fat offsets and alignment.
    # Old signature bytes remain an unreferenced zero range until ldid rewrites signatures.
    report={'offset':off,'size':length,'cpu':hex(mcpu),'subtype':hex(msub),
            'fat_alignment_power':align,'old_commands':ncmds,'new_commands':len(cmds),
            'old_sizeofcmds':sz,'new_sizeofcmds':len(payload),'first_data':boundary,
            'remaining_header_padding':boundary-32-len(payload),'removed_signatures':sigs,
            'already_loaded':found}
    return b,report


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('input',type=Path); ap.add_argument('output',type=Path)
    ap.add_argument('--dylib',default='@loader_path/InsulationCustomUI.dylib')
    a=ap.parse_args()
    if a.input.resolve()==a.output.resolve(): raise ValueError('input and output must differ')
    if a.output.exists(): raise ValueError('refusing to overwrite existing output')
    name=a.dylib.encode('utf-8')
    if not name or b'\0' in name: raise ValueError('invalid dylib path')
    data=a.input.read_bytes(); out=bytearray(data); reports=[]
    for args in slices(data):
        b,r=patch_slice(data,*args,name); off,length=args[:2]
        out[off:off+length]=b; reports.append(r)
    assert len(out)==len(data)
    a.output.parent.mkdir(parents=True,exist_ok=True)
    # Exclusive creation: a failed validation above never leaves a partial result.
    with a.output.open('xb') as f: f.write(out)
    os.chmod(a.output,a.input.stat().st_mode&0o777)
    print(json.dumps({'input_sha256':hashlib.sha256(data).hexdigest(),
        'output_sha256':hashlib.sha256(out).hexdigest(),'dylib':a.dylib,
        'requires_resigning':True,'slices':reports},indent=2))

if __name__=='__main__':
    try: main()
    except (ValueError,struct.error,OSError) as exc:
        raise SystemExit('ERROR: '+str(exc))
