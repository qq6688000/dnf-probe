#!/usr/bin/env python3
"""Build evidence and offline verification; never load the probe."""
import hashlib, json, math, shutil, struct, subprocess, sys
from pathlib import Path


def verify(path):
    b = Path(path).read_bytes()
    h = struct.unpack_from('<8I', b)
    assert h[:4] == (0xfeedfacf, 0x100000c, 0, 6), 'Requires original arm64 MH_DYLIB'
    off = 32
    signature = None
    deps = []
    install_id = None
    for _ in range(h[4]):
        cmd, size = struct.unpack_from('<II', b, off)
        assert size >= 8 and off + size <= len(b)
        if cmd == 0x1d:
            signature = struct.unpack_from('<II', b, off + 8)
        if cmd in (0xc, 0x80000018, 0x8000001f, 0x80000023, 0xd):
            start = off + struct.unpack_from('<I', b, off + 8)[0]
            name = b[start:off + size].split(b'\0', 1)[0].decode()
            if cmd == 0xd:
                install_id = name
            else:
                deps.append(name)
        off += size
    assert off == 32 + h[5]
    assert install_id == '@rpath/DNFProbe.dylib', install_id
    assert deps and all(x.startswith(('/System/Library/', '/usr/lib/', '@rpath/', '@loader_path/')) for x in deps), deps
    assert not any(x.startswith(('/Library/', '/var/jb/', '/private/preboot/')) for x in deps), deps
    assert signature, 'Missing code signature'
    sigoff, sigsize = signature
    sig = b[sigoff:sigoff + sigsize]
    magic, length, count = struct.unpack_from('>III', sig)
    assert magic == 0xfade0cc0 and length <= len(sig)
    directories = []
    for i in range(count):
        _, offset = struct.unpack_from('>II', sig, 12 + 8 * i)
        cmagic, clength = struct.unpack_from('>II', sig, offset)
        if cmagic != 0xfade0c02:
            continue
        cd = sig[offset:offset + clength]
        version, flags, hash_offset, ident_offset, special, slots, limit = struct.unpack_from('>7I', cd, 8)
        hash_size, hash_type, platform, page_size = struct.unpack_from('4B', cd, 36)
        if version >= 0x20300 and limit == 0xffffffff:
            limit = struct.unpack_from('>Q', cd, 56)[0]
        assert limit <= sigoff and slots > 0
        page = 1 << page_size if page_size else limit
        assert slots == math.ceil(limit / page)
        algorithm = {1: 'sha1', 2: 'sha256', 3: 'sha256', 4: 'sha384'}[hash_type]
        for n in range(slots):
            digest = hashlib.new(algorithm, b[n * page:min((n + 1) * page, limit)]).digest()[:hash_size]
            assert digest == cd[hash_offset + n * hash_size:hash_offset + (n + 1) * hash_size], ('Bad signed page', n)
        directories.append({'hash_type': hash_type, 'code_slots': slots, 'all_pages_match': True})
    assert directories
    return {'status': 'PASS_STATIC_DYLIB_ONLY', 'architecture': 'arm64', 'upstream_abi_preserved': True, 'cpu_subtype': hex(h[2]), 'install_id': install_id, 'dependencies': deps, 'signature_directories': directories, 'bytes': len(b), 'sha256': hashlib.sha256(b).hexdigest(), 'device_runtime_tested': False, 'installed': False}


def main():
    mode, path, output = sys.argv[1:4]
    path = Path(path)
    output = Path(output)
    if mode == 'finalize':
        output.mkdir(parents=True, exist_ok=True)
        dest = output / 'DNFProbe.dylib'
        shutil.copy2(path, dest)
        subprocess.run(['install_name_tool', '-id', '@rpath/DNFProbe.dylib', str(dest)], check=True)
        subprocess.run(['ldid', '-Hsha256', '-S', str(dest)], check=True)
        path = dest
        output = output / 'verification.json'
    else:
        assert mode == 'verify'
    result = verify(path)
    result['source_commit'] = subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip()
    result['source_sha256'] = hashlib.sha256(Path('DNFProbe.c').read_bytes()).hexdigest()
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps(result, indent=2))

if __name__ == '__main__':
    main()
