import struct
import zlib


def png(path, w, h, data, s=1, ch=3):
    if min(w, h, s) <= 0 or ch not in (3, 4) or len(data) != w * h * ch:
        raise ValueError("The pixel buffer does not match the PNG dimensions")

    def u(n):
        return struct.pack(">I", n)

    def c(k, v):
        return u(len(v)) + k + v + u(zlib.crc32(k + v))

    buf = bytearray()
    for y in range(h):
        row = data[y * w * ch : (y + 1) * w * ch]
        if s != 1:
            row = b"".join(row[i : i + ch] * s for i in range(0, w * ch, ch))
        buf.extend((b"\0" + row) * s)
    body = (
        b"\x89PNG\r\n\x1a\n"
        + c(b"IHDR", u(w * s) + u(h * s) + bytes([8, 2 if ch == 3 else 6, 0, 0, 0]))
        + c(b"IDAT", zlib.compress(buf, 6))
        + c(b"IEND", b"")
    )
    with open(path, "xb") as out:
        out.write(body)
