"""Read-only Mach-O slice parser for artifact verification."""
import struct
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

