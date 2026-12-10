import sys
# usage: nops.py <bytes> <count> : hex of <count> no-ops that fill <bytes> bytes, as evenly as they divide, for
# the insertF-B-HEX and cinsert-B-HEX options of hand-build.sh. Builds that differ only in <count> have every
# later instruction at the same address, so a row that differs between them answers to the number of
# instructions that run and not to where they are.
N = {1: '90', 2: '6690', 3: '0f1f00', 4: '0f1f4000', 5: '0f1f440000', 6: '660f1f440000', 7: '0f1f8000000000',
     8: '0f1f840000000000', 9: '660f1f840000000000', 10: '662e0f1f840000000000', 11: '66662e0f1f840000000000',
     12: '6666662e0f1f840000000000'}
total, count = int(sys.argv[1]), int(sys.argv[2])
base, extra = divmod(total, count)
if base < 1 or base + (1 if extra else 0) > 12: sys.exit('each no-op must be 1 to 12 bytes')
print(''.join(N[base + 1] for _ in range(extra)) + ''.join(N[base] for _ in range(count - extra)))
