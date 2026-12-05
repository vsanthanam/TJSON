import re, sys

names = ['charIsSpace', 'charIsSpaceExt', 'charIsNum', 'charIsAsciiSkip', 'charIsAsciiSkipSQ', 'charIsTrivia',
         'charIsEOL', 'charIsEOLExt', 'charIsIDStart', 'charIsIDNext', 'charIsIDAscii', 'charIsNonZero',
         'charIsDigit', 'charIsExp', 'charIsFP', 'charIsDigitOrFP', 'charIsHex', 'signLen', 'hexLoad4', 'hexLoad2',
         'pow10TableGetSig', 'readNum', 'readNumRaw', 'readNumHex', 'readInf', 'readNan', 'readInfOrNan',
         'skipTrivia', 'isTruncatedEnd', 'readStrOpt', 'readStr', 'readStrSQ', 'readStrID', 'readUniEsc',
         'readNumSlow', 'readRootSingle', 'readRootMinify', 'readRootPretty', 'bigintMulPow10',
         'diyFPGetCachedPow10', 'bigintSetBuf']

for path in sys.argv[1:]:
    s = open(path).read()
    for n in names:
        s = re.sub(r'(?<![A-Za-z0-9_.])' + n + r'\((?!t, |_ t: )', n + '(t, ', s)
        s = s.replace('func ' + n + '(t, ', 'func ' + n + '(_ t: Tables, ')
    s = s.replace('readRoot(pretty: false, ', 'readRoot(pretty: false, t, ').replace('readRoot(pretty: true, ', 'readRoot(pretty: true, t, ')
    s = s.replace('    pretty: Bool,\n    _ hdr: BytePtr,', '    pretty: Bool,\n    _ t: Tables,\n    _ hdr: BytePtr,')
    s = re.sub(r'\(_ t: Tables, \n', '(\n    _ t: Tables,\n', s)
    s = s.replace('hexConvTable[Int(', 't.hexConv[Int(')
    s = re.sub(r'f64Pow10Table\[unchecked: ', 't.f64Pow10[', s)
    s = re.sub(r'u64Pow10Table\[unchecked: ', 't.u64Pow10[', s)
    open(path, 'w').write(s)
    print('updated', path)
