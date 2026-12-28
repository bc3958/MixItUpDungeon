#!/usr/bin/env python3
"""Packs the release ZIP with zopfli (same ZIP format, deflate, just packed tighter).
Usage: python3 -I pack_zip.py <candidate folder> <output.zip>
The candidate folder holds MixItUpDungeon/, "Installer and Updater.bat" and developer-kit/start-page.html.
The ZIP gets: "START HERE - Setup Checklist.html" (the tiny start page), "Installer and Updater.bat", MixItUpDungeon/...
Needs: pip install zopfli. Never puts config.txt, players.txt, data, logs or backups in (it refuses)."""
import os, sys, struct, zlib, time
import zopfli.zlib
src, out = sys.argv[1], sys.argv[2]
BAD = {'config.txt', 'players.txt', 'log.txt', 'setup-log.md', 'debug report.txt', 'zip-fingerprint.txt', 'experimental.txt',
       'overlay-stamp.js', 'narrator.txt', 'regulars.txt', 'whats-new.md'}
files = [('START HERE - Setup Checklist.html', os.path.join(src, 'developer-kit', 'start-page.html')),
         ('Installer and Updater.bat', os.path.join(src, 'Installer and Updater.bat'))]
root = os.path.join(src, 'MixItUpDungeon')
for d, dirs, fs in os.walk(root):
    dirs.sort()
    for bad in ('data', 'old-scripts', '__pycache__'):
        assert bad not in dirs, 'refusing: folder ' + bad
    for f in sorted(fs):
        assert f.lower() not in BAD and not f.lower().endswith(('.zip', '.tmp', '.bak')), 'refusing: ' + f
        p = os.path.join(d, f)
        files.append(('MixItUpDungeon/' + os.path.relpath(p, root).replace(os.sep, '/'), p))
t = time.localtime()
dt = (t.tm_year - 1980) << 9 | t.tm_mon << 5 | t.tm_mday
tm = t.tm_hour << 11 | t.tm_min << 5 | t.tm_sec // 2
body = bytearray(); central = bytearray()
for name, path in files:
    raw = open(path, 'rb').read()
    comp = zopfli.zlib.compress(raw)[2:-4]   # zlib wrapper off = plain deflate
    assert zlib.decompress(comp, -15) == raw
    method = 8
    if len(comp) >= len(raw): comp, method = raw, 0
    nb = name.encode('utf-8'); crc = zlib.crc32(raw) & 0xffffffff
    flag = 0x800 if any(b > 127 for b in nb) else 0
    off = len(body)
    body += struct.pack('<IHHHHHIIIHH', 0x04034b50, 20, flag, method, tm, dt, crc, len(comp), len(raw), len(nb), 0) + nb + comp
    central += struct.pack('<IHHHHHHIIIHHHHHII', 0x02014b50, 20, 20, flag, method, tm, dt, crc, len(comp), len(raw), len(nb), 0, 0, 0, 0, 0, off) + nb
end = struct.pack('<IHHHHIIH', 0x06054b50, 0, 0, len(files), len(files), len(central), len(body), 0)
open(out, 'wb').write(bytes(body) + bytes(central) + end)
import re
ev = re.search(r'Version = "([0-9.]+)"', open(os.path.join(root, 'source', 'engine.cs'), encoding='utf-8').read())
wv = open(os.path.join(root, 'website', 'version.txt'), encoding='utf-8').read().strip()
if not ev or ev.group(1) != wv:
    print('WARNING: website/version.txt says', wv, 'but the engine is', ev.group(1) if ev else '?',
          '- a RELEASE ZIP needs them equal, or the fingerprint is never uploaded and every Update button refuses it.')
print(len(files), 'files,', os.path.getsize(out), 'bytes ->', out)
