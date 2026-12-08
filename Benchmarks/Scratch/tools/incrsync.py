import sys, re
# usage: incrsync.py [Sources/TJSON/Core/IncrementalReader.swift] : incrReadLongStrings must be incrRead with the word loops on
path = sys.argv[1] if len(sys.argv) > 1 else 'Sources/TJSON/Core/IncrementalReader.swift'
lines = open(path).read().split('\n')
def body(name):
    start = next(i for i, l in enumerate(lines) if re.match(r'^(private )?func %s\($' % name, l))
    open_ = next(i for i in range(start, len(lines)) if lines[i].endswith('{'))
    end = next(i for i in range(open_, len(lines)) if lines[i] == '}')
    return [l for l in lines[open_ + 1:end] if not l.strip().startswith('//')]
short, long_ = body('incrRead'), body('incrReadLongStrings')
want = [l.replace('msg, con, false)', 'msg, con, true)') for l in short]
sites = sum(l.count('msg, con, true)') for l in long_)
bad = [(i, a, b) for i, (a, b) in enumerate(zip(want, long_)) if a != b]
if len(want) != len(long_) or bad or sites != 3:
    print('incrRead and incrReadLongStrings differ: %d and %d lines, %d string sites' % (len(short), len(long_), sites))
    for i, a, b in bad[:10]: print('  line %d of the body\n    incrRead:            %s\n    incrReadLongStrings: %s' % (i + 1, a.strip(), b.strip()))
    sys.exit(1)
print('incrRead and incrReadLongStrings: %d lines, the same but for the %d string sites' % (len(short), sites))
