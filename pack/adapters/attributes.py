"""Small Darwin xattr wrapper. Mutations use the already checked file descriptor."""
import ctypes
import errno
import os
import sys
from ctypes import c_char_p,c_int,c_size_t,c_ssize_t,c_uint32,c_void_p
from archive import need

INFO=b'com.apple.FinderInfo'
TAGS=b'com.apple.metadata:_kMDItemUserTags'
FORK=b'com.apple.ResourceFork'
CREATE=0x0002
REPLACE=0x0004

if sys.platform=='darwin':
    native=ctypes.CDLL('/usr/lib/libSystem.B.dylib',use_errno=True)
    native.fgetxattr.argtypes=[c_int,c_char_p,c_void_p,c_size_t,c_uint32,c_int]
    native.fgetxattr.restype=c_ssize_t
    native.fsetxattr.argtypes=[c_int,c_char_p,c_void_p,c_size_t,c_uint32,c_int]
    native.fsetxattr.restype=c_int
    native.fremovexattr.argtypes=[c_int,c_char_p,c_int]
    native.fremovexattr.restype=c_int


def _error():
    code=ctypes.get_errno()
    return OSError(code,os.strerror(code))


def read(fd,key,limit=8192):
    need(sys.platform=='darwin' and key in (INFO,TAGS,FORK),'文件外观需要在 Mac 上检查。')
    n=native.fgetxattr(fd,key,None,0,0,0)
    if n<0:
        if ctypes.get_errno()==errno.ENOATTR:return None
        raise _error()
    need(n<=limit,'已有额外文件数据，已保留。')
    buf=ctypes.create_string_buffer(n+1)
    count=native.fgetxattr(fd,key,buf,n+1,0,0)
    if count<0:raise _error()
    need(count==n,'文件属性已变动。')
    return buf.raw[:n]


def change(fd,key,before,after):
    limit=8*1024**2 if key==FORK else 8192
    need(read(fd,key,limit)==before,'文件属性已变动，未覆盖。')
    if before==after:return
    if key==FORK and before is not None and after is not None:
        # On Darwin fsetxattr(ResourceFork) writes at offset 0 without
        # truncating. Only replace an exact, previously journaled ScenePack fork.
        need(len(after)<=limit,'文件属性过大。')
        change(fd,key,before,None)
        try:change(fd,key,None,after)
        except Exception:
            if read(fd,key,limit) is None:change(fd,key,None,before)
            raise
        return
    if after is None:
        if native.fremovexattr(fd,key,0)!=0:raise _error()
    else:
        need(len(after)<=limit,'文件属性过大。')
        if native.fsetxattr(fd,key,after,len(after),0,CREATE if before is None else REPLACE)!=0:raise _error()
    need(read(fd,key,limit)==after,'未能核对保存后的文件属性。')
