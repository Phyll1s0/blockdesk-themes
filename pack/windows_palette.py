"""Sample a validated local PNG using the Windows GDI+ decoder, without Pillow."""
import colorsys
import ctypes as c
from collections import Counter
from archive import need, png

class Startup(c.Structure):
    _fields_ = [('version',c.c_uint32),('callback',c.c_void_p),('noThread',c.c_int),('noCodecs',c.c_int)]

def swatches(path):
    need(path.is_file() and not path.is_symlink() and 0<path.stat().st_size<=12*1024**2,
         '请选择 12 MiB 以内的本地 PNG。')
    png(path.read_bytes(),browser=True)
    gdi=c.WinDLL('gdiplus',winmode=0x800)
    token=c.c_size_t()
    image=c.c_void_p()
    def checked(status):
        need(not status,'Windows 无法读取这张图片。')
    checked(gdi.GdiplusStartup(c.byref(token),c.byref(Startup(1,None,0,1)),None))
    try:
        checked(gdi.GdipLoadImageFromFile(c.c_wchar_p(str(path.resolve())),c.byref(image)))
        w,h=c.c_uint(),c.c_uint()
        checked(gdi.GdipGetImageWidth(image,c.byref(w)))
        checked(gdi.GdipGetImageHeight(image,c.byref(h)))
        bins=Counter()
        for iy in range(36):
            for ix in range(60):
                pixel=c.c_uint32()
                checked(gdi.GdipBitmapGetPixel(image,int(w.value*(ix+.5)/60),int(h.value*(iy+.5)/36),c.byref(pixel)))
                if pixel.value>>24<192:continue
                bins[tuple(min(255,((pixel.value>>off)&0xf0)+8) for off in (16,8,0))]+=1
        need(bins,'图片没有足够的不透明像素。')
        def score(rgb):
            hue,light,sat=colorsys.rgb_to_hls(*(v/255 for v in rgb))
            return (.12+sat)*max(.18,1-abs(light-.49)*1.8)*bins[rgb]**.27
        ordered=sorted(bins,key=score,reverse=True)
        result=[]
        for rgb in ordered:
            if all(sum((a-b)**2 for a,b in zip(rgb,other))>2500 for other in result):
                result.append(rgb)
            if len(result)==10:break
        return ['#%02X%02X%02X'%rgb for rgb in result]
    finally:
        if image.value:gdi.GdipDisposeImage(image)
        gdi.GdiplusShutdown(token)
