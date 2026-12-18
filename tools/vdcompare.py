#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""vdcompare.py DEVICE.vdc MODEL.vdc [--expected tools/vd-expected.txt]

Sets two vdcollect.sh snapshots side by side, section by section, and prints every line found on only one side.
A line that matches a rule in the expected-differences file (section, side, regular expression, reason; the
README's "What is not modelled" list) is shown as EXPECTED with its reason; every other one is UNEXPLAINED.
Exit status 1 when anything is unexplained. Python 3 standard library only.
"""
import re
import sys


def load(path):
    secs, cur = {}, None
    for line in open(path, encoding='utf-8', errors='replace'):
        line = line.rstrip('\n')
        if line.startswith('### '):
            cur = secs.setdefault(line[4:].strip(), [])
        elif cur is not None and line.strip():
            cur.append(line.strip())
    return secs


def rules(path):
    out = []
    for line in open(path, encoding='utf-8'):
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        sec, side, rx, why = (p.strip() for p in line.rstrip('\n').split('|', 3))
        out.append((sec, side, re.compile(rx), why))
    return out


def main(argv):
    exp = 'tools/vd-expected.txt'
    if '--expected' in argv:
        i = argv.index('--expected')
        exp = argv[i + 1]
        del argv[i:i + 2]
    if len(argv) != 2:
        sys.exit(__doc__)
    dev, mod = load(argv[0]), load(argv[1])
    rs = rules(exp)
    bad = 0
    for sec in sorted(set(dev) | set(mod)):
        d, m = dev.get(sec, []), mod.get(sec, [])
        only = [('device', l) for l in d if l not in set(m)] + [('model', l) for l in m if l not in set(d)]
        same = len(set(d) & set(m))
        print('## %s: %d lines the same, %d on one side only' % (sec, same, len(only)))
        for side, l in only:
            why = next((w for s, sd, rx, w in rs if s in (sec, '*') and sd in (side, 'both') and rx.search(l)), None)
            if why is None:
                bad += 1
            print('  %-11s %-6s %s%s' % ('EXPECTED' if why else 'UNEXPLAINED', side, l, '  (%s)' % why if why else ''))
    print('== vdcompare: %d unexplained line(s)' % bad)
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
