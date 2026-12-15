#!/usr/bin/env python3
"""Fails if an APK/AAB contains a 64-bit native library that is not 16 KB compatible.

Google Play requires 16 KB page-size support for apps targeting Android 15+. Two things must hold
for every arm64-v8a / x86_64 .so:
  * every PT_LOAD segment has p_align >= 16384 (the linker flag -Wl,-z,max-page-size=16384);
  * in an APK, stored (uncompressed) libraries start at a 16384-byte aligned zip offset.

Usage: check_16kb.py <file.apk|file.aab>
"""
import struct
import sys
import zipfile

PAGE = 16384


def load_aligns(data):
    if data[:4] != b'\x7fELF' or data[4] != 2:  # only 64-bit ELF
        return None
    phoff = struct.unpack_from('<Q', data, 0x20)[0]
    phentsize, phnum = struct.unpack_from('<HH', data, 0x36)
    aligns = []
    for i in range(phnum):
        base = phoff + i * phentsize
        if struct.unpack_from('<I', data, base)[0] == 1:  # PT_LOAD
            aligns.append(struct.unpack_from('<Q', data, base + 0x30)[0])
    return aligns


def main(path):
    is_apk = path.endswith('.apk')
    bad = 0
    checked = 0
    with zipfile.ZipFile(path) as z, open(path, 'rb') as raw:
        for zi in z.infolist():
            name = zi.filename
            if not name.endswith('.so'):
                continue
            if not any(f'/{abi}/' in name for abi in ('arm64-v8a', 'x86_64')):
                continue
            aligns = load_aligns(z.read(name))
            if aligns is None:
                continue
            checked += 1
            problems = []
            if not aligns or min(aligns) < PAGE:
                problems.append(f'ELF p_align {min(aligns) if aligns else "?"} < {PAGE}')
            if is_apk and zi.compress_type == 0:
                raw.seek(zi.header_offset)
                header = raw.read(30)
                name_len, extra_len = struct.unpack('<HH', header[26:30])
                offset = zi.header_offset + 30 + name_len + extra_len
                if offset % PAGE:
                    problems.append(f'zip offset {offset} not a multiple of {PAGE}')
            status = 'OK ' if not problems else 'BAD'
            print(f'{status} {name}  ' + ('; '.join(problems) if problems else f'p_align={min(aligns)}'))
            bad += bool(problems)
    print(f'{checked} 64-bit libraries checked, {bad} not 16 KB compatible')
    return 1 if bad or checked == 0 else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1]))
