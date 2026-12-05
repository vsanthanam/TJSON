# usage: synth.py <data-dir>
# Writes synthetic datasets next to the real ones, each about 200 KB of minified JSON. They
# separate causes a real file mixes: with every string the same length the writer's branches
# are perfectly predictable, so a gap that survives is throughput and one that disappears was
# branch prediction.
import json, random, sys

out = sys.argv[1]
rng = random.Random(1)
alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789'


def text(n):
    return ''.join(rng.choice(alphabet) for _ in range(n))


def emit(name, value):
    with open('%s/synth-%s.json' % (out, name), 'w') as f:
        f.write(json.dumps(value, separators=(',', ':')))


target = 200_000
for n in (2, 4, 6, 8, 12, 15, 16, 24, 40, 100):
    emit('str%03d' % n, [text(n) for _ in range(target // (n + 3))])
emit('strmix15', [text(rng.randint(1, 15)) for _ in range(target // 11)])
emit('strmix40', [text(rng.randint(1, 40)) for _ in range(target // 23)])
emit('strcycle', [text(4 + i % 8) for i in range(target // 11)])
emit('uint', [rng.randint(0, 99) for _ in range(target // 3)])
emit('obj', [{'name': text(rng.randint(3, 12)), 'id': rng.randint(0, 9999), 'on': True} for _ in range(target // 40)])
