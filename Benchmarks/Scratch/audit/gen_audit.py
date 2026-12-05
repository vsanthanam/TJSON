import os
import collections

NAMES = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'api_names.txt')
OUT = os.path.dirname(os.path.abspath(__file__)) + '/'

names = [n.strip() for n in open(NAMES).read().split('\n') if n.strip()]
assert len(names) == 413, len(names)
assert len(set(names)) == 413

S = 'Sources/TJSON/'
V = S + 'Values/UnsafeJSONValue.swift'
VM = S + 'Values/UnsafeJSONValue+Mutation.swift'
VA = S + 'Values/UnsafeJSONArray.swift'
VO = S + 'Values/UnsafeJSONObject.swift'
MV = S + 'Mutable/UnsafeMutableJSONValue.swift'
MD = S + 'Mutable/UnsafeMutableJSONDocument.swift'
MA = S + 'Mutable/UnsafeMutableJSONArray.swift'
MO = S + 'Mutable/UnsafeMutableJSONObject.swift'
MW = S + 'Mutable/UnsafeMutableJSONValue+Writing.swift'
MMV = S + 'Mutable/MutableJSONValue.swift'
MMA = S + 'Mutable/MutableJSONArray.swift'
MMO = S + 'Mutable/MutableJSONObject.swift'
MAA = S + 'Mutable/UnsafeMutableJSONArray+Appending.swift'
MOA = S + 'Mutable/UnsafeMutableJSONObject+Adding.swift'
W = S + 'Writing/UnsafeJSONValue+Writing.swift'
WF = S + 'Writing/JSONFileStreamWriting.swift'
RD = S + 'Reading/UnsafeJSONDocument.swift'
RF = S + 'Reading/JSONFileStream.swift'
RN = S + 'Reading/JSONNumber.swift'
RL = S + 'Reading/JSONTextLocation.swift'
RI = S + 'Reading/UnsafeJSONIncrementalReader.swift'
P = S + 'Pointers/JSONPointer.swift'
PC = S + 'Pointers/UnsafeJSONPointerContext.swift'
PD = S + 'Pointers/JSONPointer+Deprecated.swift'
YV = S + 'YYJSONVersion.swift'
PA = S + 'Patching/JSONPatch.swift'
AL = S + 'Core/Allocator.swift'
CMV = S + 'Core/MutableValue.swift'
CMD = S + 'Core/MutableDocument.swift'
CMA = S + 'Core/MutableArray.swift'
CMO = S + 'Core/MutableObject.swift'
CP = S + 'Core/Pointer.swift'
CRV = S + 'Core/RawValue.swift'

PUBLIC, INTERNAL, NA, MISSING = 'PUBLIC', 'INTERNAL_ONLY', 'NOT_APPLICABLE', 'MISSING'


def dS(f):
    return 'tjson-diff/%s.swift [SPI]' % f


def dP(f):
    return 'tjson-diff/%s.swift [public]' % f


def dI(f):
    return 'tjson-diff/%s.swift [indirect]' % f


def dM(f):
    return 'tjson-diff/%s.swift [managed]' % f


def tP(f):
    return 'Tests/TJSONTests/%s.swift [public]' % f


def tM(f):
    return 'Tests/TJSONTests/%s.swift [managed]' % f


def tI(f):
    return 'Tests/TJSONTests/%s.swift [indirect]' % f


R = {}


def row(name, status, sym='-', loc='-', tested=None, notes=''):
    assert name not in R, name
    assert name in names, name
    if isinstance(tested, (list, tuple)):
        tested = '; '.join(tested)
    if isinstance(notes, (list, tuple)):
        notes = ' | '.join(n for n in notes if n)
    R[name] = (status, sym, loc, tested or 'none found', notes)


LIMSTR = 'LIMIT: String-only argument (no UTF-8 buffer overload), so key or pointer bytes that are not valid UTF-8 cannot be passed.'

# ---------------------------------------------------------------- C-only helpers
row('yyjson_has_attribute', NA, notes='INFO: compiler-feature probe macro (yyjson.h:218), not a library function.')
for n in ('memcpy', 'memmove', 'memset', 'memcmp'):
    row('yyjson_' + n, NA, notes='INFO: inline libc fallback that exists only when YYJSON_FREESTANDING=1 (yyjson.h:411-430); the port uses Swift pointer APIs.')
row('yyjson_strlen', NA, notes='INFO: inline libc fallback that exists only when YYJSON_FREESTANDING=1 (yyjson.h:431); the port has an internal cStringLength (Sources/TJSON/Core/MutableValue.swift:217).')
row('yyjson_version', PUBLIC, 'YYJSONVersion.hex', YV + ':15', [dP('LegacyChecks'), tP('ExtrasTests')],
    'INFO: a constant rather than a function (the C function returns YYJSON_VERSION_HEX); typed UInt32 like the C return value. Compared against yyjson_version() in runVersionChecks. The other members of the YYJSONVersion enum (:2) are listed in constants.tsv.')

# ---------------------------------------------------------------- allocators
row('yyjson_alc_pool_init', PUBLIC, 'JSONAllocator.pool(buffer:)', AL + ':77',
    [tP('ExtrasTests'), tP('ReadingTests')],
    'INFO: returns an optional allocator instead of bool + out-param. Never compared against the C pool allocator in tjson-diff (yyjson_alc_pool_init is not called by the harness).')
DYN_INFO = 'INFO: unit-tested only (HelperTests.dynamicAllocator); never compared against the C dynamic allocator in tjson-diff (the C function is not called by the harness).'
row('yyjson_alc_dyn_new', PUBLIC, 'JSONAllocator.makeDynamic()', AL + ':89', [tP('HelperTests')],
    DYN_INFO + ' Returns a by-value copy of the heap-allocated allocator header rather than the pointer C returns.')
row('yyjson_alc_dyn_free', PUBLIC, 'JSONAllocator.destroyDynamic(_:)', AL + ':98', [tP('HelperTests')],
    [DYN_INFO, 'LIMIT: recovers the heap header as context - MemoryLayout<JSONAllocator>.stride, so passing any allocator with a non-nil context that did not come from makeDynamic() is undefined behaviour (C takes the typed pointer).'])

# ---------------------------------------------------------------- reading
row('yyjson_locate_pos', PUBLIC, 'JSONTextLocation.init?(byteOffset:in:)', RL + ':23',
    [dS('MiscChecks'), tP('ExtrasTests')],
    'INFO: also a String overload (:39) and JSONReadError.location(in:) (:53). The differential test goes through the SPI shim to the internal locatePos; the public initialisers are unit-tested only.')
row('yyjson_read_opts', PUBLIC, 'UnsafeJSONDocument.read(_:options:allocator:); UnsafeJSONDocument.read(inPlace:count:options:allocator:); JSONDocument.init(reading:options:allocator:)', RD + ':27; ' + RD + ':52',
    [dP('ReadChecks'), tP('ReadingTests')],
    'INFO: YYJSON_READ_INSITU is expressed by read(inPlace:...), which also zero-fills the 4 padding bytes; read(_:) masks the flag off. Errors are thrown as JSONReadError.')
row('yyjson_read_file', PUBLIC, 'UnsafeJSONDocument.read(contentsOfFile:options:allocator:); JSONDocument.init(contentsOfFile:options:allocator:)', RF + ':32',
    [dS('MiscChecks'), tP('ExtrasTests')])
row('yyjson_read_fp', PUBLIC, 'UnsafeJSONDocument.read(from:options:allocator:)', RF + ':54',
    [dS('MiscChecks'), tP('ExtrasTests')],
    'INFO: unsafe tier only; JSONFileStream is a typealias for UnsafeMutablePointer<FILE> (:17).')
row('yyjson_read', PUBLIC, 'UnsafeJSONDocument.read(_:options:allocator:); JSONDocument.init(reading:options:allocator:)', RD + ':27',
    [dP('ReadChecks'), tP('ReadingTests')],
    'INFO: same Swift entry point as yyjson_read_opts; the harness calls yyjson_read_opts on the C side, never yyjson_read by name.')
row('yyjson_incr_new', PUBLIC, 'UnsafeJSONIncrementalReader.make(_:options:allocator:); UnsafeJSONIncrementalReader.make(inPlace:count:options:allocator:); JSONIncrementalReader.init(capacity:options:allocator:)', RI + ':24; ' + RI + ':49',
    [dS('IncrChecks'), tP('IncrementalTests')])
row('yyjson_incr_read', PUBLIC, 'UnsafeJSONIncrementalReader.read(availableCount:); JSONIncrementalReader.read()', RI + ':66',
    [dS('IncrChecks'), tP('IncrementalTests')],
    'INFO: YYJSON_READ_ERROR_MORE is reported as a nil return, not as a thrown error.')
row('yyjson_incr_free', PUBLIC, 'UnsafeJSONIncrementalReader.free()', RI + ':80',
    [dS('IncrChecks'), tP('IncrementalTests')])
row('yyjson_read_max_memory_usage', PUBLIC, 'UnsafeJSONDocument.maximumMemoryUsage(forInputLength:options:inPlace:)', RF + ':76',
    [dS('MiscChecks'), tP('ExtrasTests')],
    'INFO: the INSITU flag is the inPlace: parameter.')
row('yyjson_read_number', PUBLIC, 'JSONNumber.read(from:options:); JSONNumber.init(parsing:options:)', RN + ':27; ' + RN + ':55',
    [dS('MiscChecks'), tP('ExtrasTests')],
    'GAP: cannot fill a caller-supplied immutable value in place (C writes into a yyjson_val); the result is returned as a JSONNumber enum and a raw result is copied into a String instead of pointing into the input. No allocator parameter (C only uses it when fast FP conversion is disabled).')
row('yyjson_mut_read_number', PUBLIC, 'UnsafeMutableJSONValue.setNumber(parsing:options:)', RN + ':83',
    [dS('MiscChecks'), tP('ExtrasTests')],
    'INFO: no allocator parameter (C only uses it when fast FP conversion is disabled).')

# ---------------------------------------------------------------- writing
FILE_DIFF = 'INFO: the differential check (runStreamWriteChecks) goes through the managed %s, which forwards to this unsafe-tier method; it compares the file bytes, the error code and the error message with C%s.'
STREAM_DIFF = 'INFO: unsafe tier only. The differential check (runStreamWriteChecks) compares the stream bytes, the error code and the error message with C%s.'
row('yyjson_write_opts', PUBLIC, 'UnsafeJSONDocument.write(options:allocator:); UnsafeJSONDocument.jsonString(options:); UnsafeJSONDocument.jsonBytes(options:); JSONDocument.jsonString(options:)', W + ':108',
    [dP('WriteChecks'), dP('AccessorChecks'), tP('WritingTests')],
    'INFO: AccessorChecks compares jsonBytes(options:) with yyjson_write_opts after the in-place setters.')
row('yyjson_write_file', PUBLIC, 'UnsafeJSONDocument.write(toFile:options:allocator:); JSONDocument.write(toFile:options:)', W + ':135',
    [dM('AccessorChecks'), tP('ExtrasTests'), tP('WritingTests')],
    FILE_DIFF % ('JSONDocument.write(toFile:options:)', ', including a path in a missing directory'))
row('yyjson_write_fp', PUBLIC, 'UnsafeJSONDocument.write(to:options:allocator:)', WF + ':33',
    [dP('AccessorChecks'), tP('ExtrasTests')],
    STREAM_DIFF % ', including a read-only stream')
row('yyjson_write_buf', PUBLIC, 'UnsafeJSONDocument.write(into:options:)', W + ':122',
    [dP('WriteChecks'), tP('WritingTests')],
    'INFO: throws JSONWriteError instead of returning 0.')
row('yyjson_write', PUBLIC, 'UnsafeJSONDocument.write(options:allocator:); UnsafeJSONDocument.jsonString(options:)', W + ':108',
    [dP('WriteChecks'), tP('WritingTests')],
    'INFO: same Swift entry point as yyjson_write_opts; the harness calls yyjson_write_opts on the C side.')
row('yyjson_mut_write_opts', PUBLIC, 'UnsafeMutableJSONDocument.write(options:allocator:); UnsafeMutableJSONDocument.jsonBytes(options:); MutableJSONDocument.jsonString(options:)', MW + ':103',
    [dP('MutWriteChecks'), dP('AccessorChecks'), tP('MutableTests')],
    'INFO: AccessorChecks compares jsonBytes(options:) with yyjson_mut_write_opts after the in-place setters.')
row('yyjson_mut_write_file', PUBLIC, 'UnsafeMutableJSONDocument.write(toFile:options:allocator:); MutableJSONDocument.write(toFile:options:)', MW + ':135',
    [dM('AccessorChecks'), tP('ExtrasTests')],
    FILE_DIFF % ('MutableJSONDocument.write(toFile:options:)', ' (successful writes only; the failure path is only compared for yyjson_write_file)'))
row('yyjson_mut_write_fp', PUBLIC, 'UnsafeMutableJSONDocument.write(to:options:allocator:)', WF + ':74',
    [dP('AccessorChecks'), tP('ExtrasTests')],
    STREAM_DIFF % '')
row('yyjson_mut_write_buf', PUBLIC, 'UnsafeMutableJSONDocument.write(into:options:)', MW + ':117',
    [dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: throws JSONWriteError instead of returning 0.')
row('yyjson_mut_write', PUBLIC, 'UnsafeMutableJSONDocument.write(options:allocator:); UnsafeMutableJSONDocument.jsonString(options:)', MW + ':103',
    [dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: same Swift entry point as yyjson_mut_write_opts; the C-side yyjson_mut_write in MiscChecks is only a fixture.')
row('yyjson_val_write_opts', PUBLIC, 'UnsafeJSONValue.write(options:allocator:); JSONValue.jsonString(options:)', W + ':11',
    [dP('WriteChecks'), tP('WritingTests')],
    'INFO: the harness reaches it through UnsafeJSONDocument.write(options:), which forwards to the root value; yyjson_val_write_opts is never called by name on the C side.')
row('yyjson_val_write_file', PUBLIC, 'UnsafeJSONValue.write(toFile:options:allocator:); JSONValue.write(toFile:options:)', W + ':48',
    [dI('AccessorChecks'), tP('ExtrasTests'), tP('WritingTests')],
    'INFO: yyjson_val_write_file is never called by name on the C side. The method is exercised through the document wrappers: UnsafeJSONDocument.write(toFile:) forwards to it on the root value, and that path is compared with yyjson_write_file in runStreamWriteChecks.')
row('yyjson_val_write_fp', PUBLIC, 'UnsafeJSONValue.write(to:options:allocator:)', WF + ':11',
    [dP('AccessorChecks'), tP('ExtrasTests')],
    STREAM_DIFF % '')
row('yyjson_val_write_buf', PUBLIC, 'UnsafeJSONValue.write(into:options:)', W + ':30',
    [dP('WriteChecks'), tP('WritingTests')],
    'INFO: exercised through UnsafeJSONDocument.write(into:), which forwards to the root value.')
row('yyjson_val_write', PUBLIC, 'UnsafeJSONValue.write(options:allocator:); UnsafeJSONValue.jsonString(options:)', W + ':11',
    [dP('WriteChecks'), dP('LegacyChecks'), tP('WritingTests')],
    'INFO: same Swift entry point as yyjson_val_write_opts. LegacyChecks writes the values found by the pointer aliases with yyjson_val_write and UnsafeJSONValue.write() and compares the bytes.')
row('yyjson_mut_val_write_opts', PUBLIC, 'UnsafeMutableJSONValue.write(options:allocator:); MutableJSONValue.jsonString(options:)', MW + ':11',
    [dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_val_write_file', PUBLIC, 'UnsafeMutableJSONValue.write(toFile:options:allocator:); MutableJSONValue.write(toFile:options:)', MW + ':43',
    [tP('ExtrasTests')],
    'INFO: file output of this entry point is never compared against C (yyjson_mut_val_write_file is not called by the harness; only the document-level yyjson_mut_write_file is).')
row('yyjson_mut_val_write_fp', PUBLIC, 'UnsafeMutableJSONValue.write(to:options:allocator:)', WF + ':52',
    [dP('AccessorChecks'), tP('ExtrasTests')],
    STREAM_DIFF % '')
row('yyjson_mut_val_write_buf', PUBLIC, 'UnsafeMutableJSONValue.write(into:options:)', MW + ':25', None,
    'INFO: this wrapper is never called by a test; the internal mutWriteBuf it forwards to is diff-tested through UnsafeMutableJSONDocument.write(into:) in tjson-diff/MutWriteChecks.swift.')
row('yyjson_mut_val_write', PUBLIC, 'UnsafeMutableJSONValue.write(options:allocator:); UnsafeMutableJSONValue.jsonString(options:)', MW + ':11',
    [dP('MutWriteChecks'), dP('LegacyChecks'), tP('MutableTests')],
    'INFO: same Swift entry point as yyjson_mut_val_write_opts. LegacyChecks writes the values found by the pointer aliases with yyjson_mut_val_write and UnsafeMutableJSONValue.write() and compares the bytes; the other C-side yyjson_mut_val_write calls in the harness are fixtures.')
WNUM = 'INFO: returns the byte count instead of an end pointer, and nil when the buffer is smaller than the size C documents as required (21 bytes for an integer, 40 for a real number); C cannot check the size.'
row('yyjson_write_number', PUBLIC, 'UnsafeJSONValue.writeNumber(into:)', W + ':87',
    [dP('NumberChecks'), tP('WritingTests'), tP('HelperTests')], WNUM)
row('yyjson_mut_write_number', PUBLIC, 'UnsafeMutableJSONValue.writeNumber(into:)', MW + ':82',
    [dP('HelperChecks'), tP('HelperTests')],
    WNUM + ' runWriteNumberChecks compares the text and length with yyjson_mut_write_number for unsigned, signed, double and float values in buffers of exactly the documented size, and checks that one byte less is refused.')

# ---------------------------------------------------------------- immutable document
row('yyjson_doc_get_root', PUBLIC, 'UnsafeJSONDocument.root; JSONDocument.root', RD + ':77', [dP('ReadChecks'), tP('ReadingTests')])
row('yyjson_doc_get_read_size', PUBLIC, 'UnsafeJSONDocument.readSize; JSONDocument.readSize', RD + ':83', [dP('ReadChecks'), tP('ReadingTests')])
row('yyjson_doc_get_val_count', PUBLIC, 'UnsafeJSONDocument.valueCount; JSONDocument.valueCount', RD + ':89', [dP('ReadChecks'), tP('ReadingTests')])
row('yyjson_doc_free', PUBLIC, 'UnsafeJSONDocument.free()', RD + ':96', [dP('ReadChecks'), tP('ReadingTests')],
    'INFO: the managed JSONDocument frees in deinit.')

# ---------------------------------------------------------------- immutable type checks
IMM_IS = [
    ('raw', 'isRaw', 43, [dI('Support')]),
    ('null', 'isNull', 49, [tP('ReadingTests')]),
    ('true', 'isTrue', 55, None),
    ('false', 'isFalse', 61, None),
    ('bool', 'isBool', 67, [tI('ReadingTests')]),
    ('uint', 'isUnsignedInteger', 73, [tP('ReadingTests')]),
    ('sint', 'isSignedInteger', 79, [tP('ReadingTests')]),
    ('int', 'isInteger', 85, None),
    ('real', 'isReal', 91, [tP('ReadingTests')]),
    ('num', 'isNumber', 97, None),
    ('str', 'isString', 103, [dI('Support')]),
    ('arr', 'isArray', 109, [tP('ReadingTests')]),
    ('obj', 'isObject', 115, [tP('ReadingTests')]),
    ('ctn', 'isContainer', 121, None),
]
IMM_IS_TESTS = {}
for c, sw, line, tests in IMM_IS:
    IMM_IS_TESTS[c] = tests
    row('yyjson_is_' + c, PUBLIC, 'UnsafeJSONValue.%s; JSONValue.%s' % (sw, sw), '%s:%d' % (V, line), tests)

# ---------------------------------------------------------------- immutable getters
GET_UINT_GAP = 'GAP: C returns the stored 64 bits cast to uint64_t for any integer (a negative sint is reinterpreted); Swift returns nil for a negative sint.'
GET_SINT_GAP = 'GAP: C returns the stored 64 bits cast to int64_t for any integer (a uint above Int64.max wraps negative); Swift returns nil for it.'
GET_INT_GAP = 'GAP: C truncates to a 32-bit int (documented as may overflow); Swift returns an exact 64-bit Int, or nil for a uint above Int.max. There is no truncating accessor.'
row('yyjson_get_type', PUBLIC, 'UnsafeJSONValue.type; JSONValue.type', V + ':20', [dP('Support'), tP('ReadingTests')])
row('yyjson_get_subtype', PUBLIC, 'UnsafeJSONValue.subtype; JSONValue.subtype', V + ':26', [tP('ReadingTests'), tP('ExtrasTests')])
row('yyjson_get_tag', PUBLIC, 'UnsafeJSONValue.tag', V + ':32', [dP('Support')],
    'INFO: Support compares it against the C struct tag byte, AccessorChecks against yyjson_get_tag. Not exposed on the managed JSONValue (use withUnsafeValue).')
row('yyjson_get_type_desc', PUBLIC, 'UnsafeJSONValue.typeDescription; JSONValue.typeDescription', V + ':37', None,
    'INFO: returns the same strings as C (raw, null, string, array, object, true, false, uint, sint, real, unknown); compared against C in the harness, but only the mutable counterpart is unit-tested.')
row('yyjson_get_raw', PUBLIC, 'UnsafeJSONValue.rawUTF8; UnsafeJSONValue.rawString; JSONValue.rawString', V + ':239; ' + V + ':229', [dP('Support'), tP('ReadingTests')])
row('yyjson_get_bool', PUBLIC, 'UnsafeJSONValue.bool; JSONValue.bool', V + ':127', [tP('ReadingTests')])
row('yyjson_get_uint', PUBLIC, 'UnsafeJSONValue.uint64; JSONValue.uint64', V + ':133', [tP('ReadingTests')],
    GET_UINT_GAP + ' The raw bits are available as uncheckedUInt64 (:186).')
row('yyjson_get_sint', PUBLIC, 'UnsafeJSONValue.int64; JSONValue.int64', V + ':142', [tP('ReadingTests')],
    GET_SINT_GAP + ' The raw bits are available as uncheckedInt64 (:195).')
row('yyjson_get_int', PUBLIC, 'UnsafeJSONValue.int; JSONValue.int', V + ':151', [tP('ReadingTests'), tP('IncrementalTests')], GET_INT_GAP)
row('yyjson_get_real', PUBLIC, 'UnsafeJSONValue.real; JSONValue.real', V + ':167', [tP('ReadingTests')])
row('yyjson_get_num', PUBLIC, 'UnsafeJSONValue.double; JSONValue.double', V + ':173', [tP('ReadingTests')])
row('yyjson_get_str', PUBLIC, 'UnsafeJSONValue.utf8; UnsafeJSONValue.string; JSONValue.string; JSONValue.withUTF8(_:)', V + ':222; ' + V + ':212', [dP('Support'), tP('ReadingTests')],
    'INFO: string copies and repairs invalid UTF-8; utf8 gives the exact NUL-terminated bytes.')
row('yyjson_get_len', PUBLIC, 'UnsafeJSONValue.count; JSONValue.count', V + ':249', [dP('Support'), tP('ReadingTests')])
row('yyjson_equals_str', PUBLIC, 'UnsafeJSONValue.equals(_:); JSONValue.equals(_:)', V + ':257', [dI('AccessorChecks')],
    'INFO: yyjson_equals_str is never called by name on the C side; AccessorChecks compares equals(_:) with yyjson_equals_strn for the same bytes. Only the mutable counterpart is unit-tested.')
row('yyjson_equals_strn', PUBLIC, 'UnsafeJSONValue.equals(utf8:); UnsafeJSONValue.equals(_:)', V + ':267', None)
row('yyjson_equals', PUBLIC, 'UnsafeJSONValue.isEqual(to:); JSONValue.==', VM + ':9', [dS('MiscChecks'), tP('ExtrasTests'), tP('PointerPatchTests')])

# ---------------------------------------------------------------- immutable in-place setters
SET_INFO = 'INFO: unsafe tier only (the managed JSONValue has no in-place setters); implemented inline in the public layer. AccessorChecks compares the return value and the resulting value with the C function on scalar values of real documents.'
row('yyjson_set_raw', PUBLIC, 'UnsafeJSONValue.set(rawUTF8NoCopy:)', VM + ':117', [tP('ExtrasTests')], SET_INFO)
row('yyjson_set_null', PUBLIC, 'UnsafeJSONValue.setNull()', VM + ':20', [tP('ExtrasTests')], SET_INFO)
row('yyjson_set_bool', PUBLIC, 'UnsafeJSONValue.set(_: Bool)', VM + ':31', [tP('ExtrasTests')], SET_INFO)
row('yyjson_set_uint', PUBLIC, 'UnsafeJSONValue.set(_: UInt64)', VM + ':42', [tP('ExtrasTests')], SET_INFO)
row('yyjson_set_sint', PUBLIC, 'UnsafeJSONValue.set(_: Int64)', VM + ':54', [tP('ExtrasTests')], SET_INFO)
row('yyjson_set_int', PUBLIC, 'UnsafeJSONValue.set(_: Int)', VM + ':66', [tP('ExtrasTests')], SET_INFO + ' Takes a 64-bit Int and always stores a signed integer, like C.')
row('yyjson_set_float', PUBLIC, 'UnsafeJSONValue.set(_: Float)', VM + ':87', [tP('ExtrasTests')], SET_INFO)
row('yyjson_set_double', PUBLIC, 'UnsafeJSONValue.set(_: Double)', VM + ':75', [tP('ExtrasTests')], SET_INFO)
row('yyjson_set_real', PUBLIC, 'UnsafeJSONValue.set(_: Double)', VM + ':75', [tP('ExtrasTests')], SET_INFO + ' yyjson_set_real and yyjson_set_double are identical in 0.13.0.')
row('yyjson_set_fp_to_fixed', PUBLIC, 'UnsafeJSONValue.setFixedPrecision(_:)', VM + ':147', [tP('ExtrasTests')], SET_INFO)
row('yyjson_set_fp_to_float', PUBLIC, 'UnsafeJSONValue.setSinglePrecision(_:)', VM + ':161', None, SET_INFO + ' Not unit-tested (only the mutable counterpart is).')
row('yyjson_set_str', PUBLIC, 'UnsafeJSONValue.set(utf8NoCopy:)', VM + ':102', [tP('ExtrasTests')], SET_INFO + ' Takes an explicit-length buffer instead of a NUL-terminated string.')
row('yyjson_set_strn', PUBLIC, 'UnsafeJSONValue.set(utf8NoCopy:)', VM + ':102', [tP('ExtrasTests')], SET_INFO)
row('yyjson_set_str_noesc', PUBLIC, 'UnsafeJSONValue.setStringNeedsNoEscaping(_:)', VM + ':132', [tP('ExtrasTests')], SET_INFO)

# ---------------------------------------------------------------- immutable arrays and objects
IMM_CTN_INFO = 'INFO: implemented in the public layer (no Core port), so there is no SPI-level differential test.'
IMM_CTN_DIFF = 'INFO: implemented in the public layer (no Core port); compared against C through the public API in AccessorChecks.'
row('yyjson_arr_size', PUBLIC, 'UnsafeJSONArray.count; JSONArray.count', VA + ':61', [tM('ReadingTests')])
row('yyjson_arr_get', PUBLIC, 'UnsafeJSONArray.subscript(_: Int); UnsafeJSONValue.subscript(_: Int); JSONValue.subscript(_: Int)', VA + ':109; ' + V + ':290', [tP('ReadingTests')], IMM_CTN_DIFF)
row('yyjson_arr_get_first', PUBLIC, 'UnsafeJSONArray.first; JSONArray.first', VA + ':79', [tP('ReadingTests')], IMM_CTN_DIFF)
row('yyjson_arr_get_last', PUBLIC, 'UnsafeJSONArray.last; JSONArray.last', VA + ':88', [tP('ReadingTests')], IMM_CTN_DIFF)
row('yyjson_arr_iter_init', PUBLIC, 'UnsafeJSONArray.makeIterator()', VA + ':125', [dP('Support'), tP('ReadingTests')],
    'INFO: iter_init and iter_with are both makeIterator(); the harness uses yyjson_arr_iter_with on the C side.')
row('yyjson_arr_iter_with', PUBLIC, 'UnsafeJSONArray.makeIterator()', VA + ':125', [dP('Support'), tP('ReadingTests')])
row('yyjson_arr_iter_has_next', PUBLIC, 'UnsafeJSONArray.Iterator.hasNext', VA + ':37', None,
    'INFO: unsafe tier only (the managed JSONArray.Iterator has only next()). Compared with C before every step of the iteration in AccessorChecks; not unit-tested.')
row('yyjson_arr_iter_next', PUBLIC, 'UnsafeJSONArray.Iterator.next(); JSONArray.Iterator.next()', VA + ':44', [dP('Support'), tP('ReadingTests')])
row('yyjson_obj_size', PUBLIC, 'UnsafeJSONObject.count; JSONObject.count', VO + ':115', [tM('ReadingTests')])
row('yyjson_obj_get', PUBLIC, 'UnsafeJSONObject.subscript(_: String); UnsafeJSONValue.subscript(_: String); JSONValue.subscript(_: String)', VO + ':137; ' + V + ':301', [dI('AccessorChecks'), tP('ReadingTests')],
    IMM_CTN_INFO + ' yyjson_obj_get is never called by name on the C side; the String subscript forwards to subscript(utf8:), which AccessorChecks compares with yyjson_obj_getn.')
row('yyjson_obj_getn', PUBLIC, 'UnsafeJSONObject.subscript(utf8:)', VO + ':148', [tP('ReadingTests')],
    IMM_CTN_DIFF + ' The unit test exercises it through the String subscript, which forwards to it.')
row('yyjson_obj_iter_init', PUBLIC, 'UnsafeJSONObject.makeIterator()', VO + ':161', [dP('Support'), tP('ReadingTests')],
    'INFO: iter_init and iter_with are both makeIterator(); the harness uses yyjson_obj_iter_with on the C side.')
row('yyjson_obj_iter_with', PUBLIC, 'UnsafeJSONObject.makeIterator()', VO + ':161', [dP('Support'), tP('ReadingTests')])
row('yyjson_obj_iter_has_next', PUBLIC, 'UnsafeJSONObject.Iterator.hasNext', VO + ':44', None,
    'INFO: unsafe tier only (the managed JSONObject.Iterator has no hasNext). Compared with C before every step of the iteration in AccessorChecks; not unit-tested.')
row('yyjson_obj_iter_next', PUBLIC, 'UnsafeJSONObject.Iterator.next(); JSONObject.Iterator.next()', VO + ':51', [dP('Support'), tP('ReadingTests')],
    'INFO: returns the (key, value) pair rather than only the key.')
row('yyjson_obj_iter_get_val', PUBLIC, 'UnsafeJSONObject.Iterator.next() (value of the returned pair)', VO + ':51', [dP('Support'), tP('ReadingTests')],
    'INFO: there is no key-to-value accessor; the iterator yields the pair, so a key value obtained elsewhere cannot be mapped to its value.')
row('yyjson_obj_iter_get', PUBLIC, 'UnsafeJSONObject.Iterator.value(forKey:); JSONObject.Iterator.value(forKey:)', VO + ':67', [tP('ReadingTests')],
    IMM_CTN_INFO + ' Never compared against C (yyjson_obj_iter_get is not called by the harness).')
row('yyjson_obj_iter_getn', PUBLIC, 'UnsafeJSONObject.Iterator.value(forUTF8Key:)', VO + ':80', [tP('ReadingTests')],
    IMM_CTN_INFO + ' Exercised through value(forKey:), which forwards to it. Never compared against C (yyjson_obj_iter_getn is not called by the harness).')

# ---------------------------------------------------------------- mutable document
row('yyjson_mut_doc_get_root', PUBLIC, 'UnsafeMutableJSONDocument.root (get); MutableJSONDocument.root', MD + ':64', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_doc_set_root', PUBLIC, 'UnsafeMutableJSONDocument.root (set); MutableJSONDocument.setRoot(_:)', MD + ':64', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_doc_set_str_pool_size', PUBLIC, 'UnsafeMutableJSONDocument.setStringPoolSize(_:)', MD + ':79', [dS('MutChecks')],
    'INFO: unsafe tier only; the wrapper forwards directly to the SPI-tested port but is not itself called by a test.')
row('yyjson_mut_doc_set_val_pool_size', PUBLIC, 'UnsafeMutableJSONDocument.setValuePoolSize(_:)', MD + ':89', [dS('MutChecks')],
    'INFO: unsafe tier only; the wrapper forwards directly to the SPI-tested port but is not itself called by a test.')
row('yyjson_mut_doc_free', PUBLIC, 'UnsafeMutableJSONDocument.free()', MD + ':58', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_doc_new', PUBLIC, 'UnsafeMutableJSONDocument.make(allocator:); MutableJSONDocument.init(allocator:)', MD + ':25', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_doc_mut_copy', PUBLIC, 'UnsafeMutableJSONDocument.make(copying:allocator:); MutableJSONDocument.init(copying:allocator:)', MD + ':35', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_doc_mut_copy', PUBLIC, 'UnsafeMutableJSONDocument.copy(allocator:); MutableJSONDocument.init(copying:allocator:)', MD + ':43', [dS('MutChecks'), tP('MutableTests')])
row('yyjson_val_mut_copy', PUBLIC, 'UnsafeMutableJSONDocument.copy(_: UnsafeJSONValue); JSONElement.value(_:)', MD + ':315', [dS('MutChecks'), tP('PointerPatchTests')])
row('yyjson_mut_val_mut_copy', PUBLIC, 'UnsafeMutableJSONDocument.copy(_: UnsafeMutableJSONValue); JSONElement.mutableValue(_:)', MD + ':322', [dS('MutChecks'), tM('MutableTests')])
row('yyjson_mut_doc_imut_copy', PUBLIC, 'UnsafeMutableJSONDocument.immutableCopy(allocator:); MutableJSONDocument.immutableCopy(allocator:)', MD + ':51', [dS('MutChecks'), tP('MutableTests')])
row('yyjson_mut_val_imut_copy', PUBLIC, 'UnsafeMutableJSONValue.immutableCopy(allocator:)', PC + ':95', [dS('MutChecks'), tP('PointerPatchTests')])

# ---------------------------------------------------------------- mutable type checks and getters
MUT_IS = [
    ('raw', 'isRaw', 47, None),
    ('null', 'isNull', 53, [tP('MutableTests')]),
    ('true', 'isTrue', 59, [tP('PointerPatchTests')]),
    ('false', 'isFalse', 65, None),
    ('bool', 'isBool', 71, [tI('MutableTests')]),
    ('uint', 'isUnsignedInteger', 77, [tP('MutableTests')]),
    ('sint', 'isSignedInteger', 83, [tP('MutableTests')]),
    ('int', 'isInteger', 89, None),
    ('real', 'isReal', 95, [dP('MutWriteChecks')]),
    ('num', 'isNumber', 101, None),
    ('str', 'isString', 107, [tI('MutableTests')]),
    ('arr', 'isArray', 113, [tP('MutableTests')]),
    ('obj', 'isObject', 119, [tP('MutableTests')]),
    ('ctn', 'isContainer', 125, None),
]
for c, sw, line, tests in MUT_IS:
    row('yyjson_mut_is_' + c, PUBLIC, 'UnsafeMutableJSONValue.%s; MutableJSONValue.%s' % (sw, sw), '%s:%d' % (MV, line), tests)

MUT_UINT_RAW = ' The raw bits are available as uncheckedUInt64 (:190).'
MUT_SINT_RAW = ' The raw bits are available as uncheckedInt64 (:199).'
row('yyjson_mut_get_type', PUBLIC, 'UnsafeMutableJSONValue.type; MutableJSONValue.type', MV + ':24', [dP('MutWriteChecks')])
row('yyjson_mut_get_subtype', PUBLIC, 'UnsafeMutableJSONValue.subtype; MutableJSONValue.subtype', MV + ':30', [tP('MutableTests')])
row('yyjson_mut_get_tag', PUBLIC, 'UnsafeMutableJSONValue.tag; MutableJSONValue.tag', MV + ':36', None)
row('yyjson_mut_get_type_desc', PUBLIC, 'UnsafeMutableJSONValue.typeDescription; MutableJSONValue.typeDescription', MV + ':41', [tP('MutableTests')])
row('yyjson_mut_get_raw', PUBLIC, 'UnsafeMutableJSONValue.rawUTF8; UnsafeMutableJSONValue.rawString; MutableJSONValue.rawString', MV + ':241; ' + MV + ':232', None)
row('yyjson_mut_get_bool', PUBLIC, 'UnsafeMutableJSONValue.bool; MutableJSONValue.bool', MV + ':131', [tP('MutableTests')])
row('yyjson_mut_get_uint', PUBLIC, 'UnsafeMutableJSONValue.uint64; MutableJSONValue.uint64', MV + ':137', [tP('MutableTests')], GET_UINT_GAP + MUT_UINT_RAW)
row('yyjson_mut_get_sint', PUBLIC, 'UnsafeMutableJSONValue.int64; MutableJSONValue.int64', MV + ':146', [tP('MutableTests')], GET_SINT_GAP + MUT_SINT_RAW)
row('yyjson_mut_get_int', PUBLIC, 'UnsafeMutableJSONValue.int; MutableJSONValue.int', MV + ':155', [tP('MutableTests')], GET_INT_GAP)
row('yyjson_mut_get_real', PUBLIC, 'UnsafeMutableJSONValue.real; MutableJSONValue.real', MV + ':171', [tP('MutableTests'), tP('ExtrasTests')])
row('yyjson_mut_get_num', PUBLIC, 'UnsafeMutableJSONValue.double; MutableJSONValue.double', MV + ':177', None)
row('yyjson_mut_get_str', PUBLIC, 'UnsafeMutableJSONValue.utf8; UnsafeMutableJSONValue.string; MutableJSONValue.string', MV + ':225; ' + MV + ':216', [tP('MutableTests'), tP('PointerPatchTests')],
    'INFO: string copies and repairs invalid UTF-8; utf8 gives the exact bytes.')
row('yyjson_mut_get_len', PUBLIC, 'UnsafeMutableJSONValue.count; MutableJSONValue.count', MV + ':251', None)
row('yyjson_mut_equals_str', PUBLIC, 'UnsafeMutableJSONValue.equals(_:); MutableJSONValue.equals(_:)', MV + ':259', [tP('MutableTests')])
row('yyjson_mut_equals_strn', PUBLIC, 'UnsafeMutableJSONValue.equals(utf8:)', MV + ':269', None)
row('yyjson_mut_equals', PUBLIC, 'UnsafeMutableJSONValue.isEqual(to:); MutableJSONValue.isEqual(to:); MutableJSONValue.==', MV + ':279', [dS('MutChecks'), dS('PatchChecks'), tP('MutableTests')])

# ---------------------------------------------------------------- mutable setters
MSET = 'INFO: returns Void (C returns false only for NULL).'
MSET_INLINE = ' The public method is implemented inline; the SPI test covers the checked internal wrapper, and AccessorChecks compares the public method with the C function.'
row('yyjson_mut_set_raw', PUBLIC, 'UnsafeMutableJSONValue.set(rawUTF8NoCopy:)', MV + ':403', [dS('MutChecks')], MSET + MSET_INLINE)
row('yyjson_mut_set_null', PUBLIC, 'UnsafeMutableJSONValue.setNull(); MutableJSONValue.set(_:)', MV + ':318', [dS('MutChecks'), tM('MutableTests')], MSET)
row('yyjson_mut_set_bool', PUBLIC, 'UnsafeMutableJSONValue.set(_: Bool); MutableJSONValue.set(_:)', MV + ':325', [dS('MutChecks'), tM('MutableTests')], MSET)
row('yyjson_mut_set_uint', PUBLIC, 'UnsafeMutableJSONValue.set(_: UInt64); MutableJSONValue.set(_:)', MV + ':332', [dS('MutChecks'), dP('MutWriteChecks')], MSET)
row('yyjson_mut_set_sint', PUBLIC, 'UnsafeMutableJSONValue.set(_: Int64); MutableJSONValue.set(_:)', MV + ':339', [dS('MutChecks'), tM('MutableTests')], MSET)
row('yyjson_mut_set_int', PUBLIC, 'UnsafeMutableJSONValue.set(_: Int); MutableJSONValue.set(_:)', MV + ':346', [dS('MutChecks'), tM('MutableTests')],
    MSET + ' The unsafe method always stores a signed integer like C; the managed set(.integer(n)) stores n >= 0 as unsigned.')
row('yyjson_mut_set_float', PUBLIC, 'UnsafeMutableJSONValue.set(_: Float)', MV + ':360', [dS('MutChecks')], MSET + MSET_INLINE + ' No managed equivalent (JSONElement has no Float case).')
row('yyjson_mut_set_double', PUBLIC, 'UnsafeMutableJSONValue.set(_: Double); MutableJSONValue.set(_:)', MV + ':353', [dS('MutChecks'), tM('MutableTests')], MSET)
row('yyjson_mut_set_real', PUBLIC, 'UnsafeMutableJSONValue.set(_: Double); MutableJSONValue.set(_:)', MV + ':353', [dS('MutChecks'), tM('MutableTests')], MSET)
row('yyjson_mut_set_fp_to_fixed', PUBLIC, 'UnsafeMutableJSONValue.setFixedPrecision(_:); MutableJSONValue.setFixedPrecision(_:)', MV + ':445', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_set_fp_to_float', PUBLIC, 'UnsafeMutableJSONValue.setSinglePrecision(_:); MutableJSONValue.setSinglePrecision(_:)', MV + ':458', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_set_str', PUBLIC, 'UnsafeMutableJSONValue.set(utf8NoCopy:)', MV + ':370', [dS('MutChecks')], MSET + MSET_INLINE + ' Takes an explicit-length buffer instead of a NUL-terminated string.')
row('yyjson_mut_set_strn', PUBLIC, 'UnsafeMutableJSONValue.set(utf8NoCopy:)', MV + ':370', [dS('MutChecks')], MSET + MSET_INLINE)
STRCPY_SYM = 'UnsafeMutableJSONValue.set(utf8:in:); UnsafeMutableJSONValue.set(_: String, in:); MutableJSONValue.set(_:) with .string'
STRCPY_LOC = MV + ':393; ' + MV + ':381; ' + MMV + ':287'
STRCPY_INFO = 'INFO: both unsafe-tier methods call the internal mutSetStrncpy (Sources/TJSON/Core/MutableValue.swift:399) and return false on allocation failure like C. The managed MutableJSONValue.set(.string(...)) instead allocates a fresh value and copies its tag and payload over.'
row('yyjson_mut_set_strcpy', PUBLIC, STRCPY_SYM, STRCPY_LOC, [dS('MutChecks'), tP('HelperTests'), tM('MutableTests')],
    STRCPY_INFO + ' Takes an explicit-length buffer or a String instead of a NUL-terminated string; the SPI-tested mutSetStrcpy port (Sources/TJSON/Core/MutableValue.swift:407) is not used by public API. AccessorChecks compares set(utf8:in:) with yyjson_mut_set_strcpy for bytes without NUL.')
row('yyjson_mut_set_strncpy', PUBLIC, STRCPY_SYM, STRCPY_LOC, [dS('MutChecks'), tP('HelperTests'), tM('MutableTests')],
    STRCPY_INFO + ' AccessorChecks compares set(utf8:in:), and runBuilderChecks compares both set(utf8:in:) and set(_:in:), with yyjson_mut_set_strncpy.')
row('yyjson_mut_set_str_noesc', PUBLIC, 'UnsafeMutableJSONValue.setStringNeedsNoEscaping(_:)', MV + ':431', [dS('MutChecks'), dP('MutWriteChecks')],
    'INFO: unsafe tier only.')
row('yyjson_mut_set_arr', PUBLIC, 'UnsafeMutableJSONValue.setEmptyArray(); MutableJSONValue.set(_:) with []', MV + ':411', [dS('MutChecks')], MSET + MSET_INLINE)
row('yyjson_mut_set_obj', PUBLIC, 'UnsafeMutableJSONValue.setEmptyObject(); MutableJSONValue.set(_:) with [:]', MV + ':419', [dS('MutChecks')], MSET + MSET_INLINE)

# ---------------------------------------------------------------- mutable creators
RAW_NOCOPY = 'INFO: takes an explicit-length buffer. The public method is not called by any test or by the harness; the internal port it forwards to is SPI-tested.'
row('yyjson_mut_raw', PUBLIC, 'UnsafeMutableJSONDocument.makeRaw(utf8NoCopy:)', MD + ':210', [dS('MutChecks')],
    RAW_NOCOPY + ' It calls mutRawn; the SPI-tested mutRaw port is not used by public API.')
row('yyjson_mut_rawn', PUBLIC, 'UnsafeMutableJSONDocument.makeRaw(utf8NoCopy:)', MD + ':210', [dS('MutChecks')], RAW_NOCOPY)
RAWCPY_SYM = 'UnsafeMutableJSONDocument.makeRaw(utf8:); UnsafeMutableJSONDocument.makeRaw(_: String); JSONElement.raw(_:)'
RAWCPY_LOC = MD + ':199; ' + MD + ':188'
row('yyjson_mut_rawcpy', PUBLIC, RAWCPY_SYM, RAWCPY_LOC, [dS('MutChecks'), tP('HelperTests'), tP('MutableTests')],
    'INFO: takes an explicit-length buffer or a String instead of a NUL-terminated string. The public methods call mutRawncpy; the SPI-tested mutRawcpy port is not used by public API, and yyjson_mut_rawcpy is only compared at the SPI level.')
row('yyjson_mut_rawncpy', PUBLIC, RAWCPY_SYM, RAWCPY_LOC, [dS('MutChecks'), tP('HelperTests'), tP('MutableTests')],
    'INFO: runBuilderChecks compares makeRaw(utf8:) with yyjson_mut_rawncpy, including bytes with NUL and injected allocation failures.')
row('yyjson_mut_null', PUBLIC, 'UnsafeMutableJSONDocument.makeNull(); JSONElement.null', MD + ':96', [dS('MutChecks'), tP('MutableTests')])
row('yyjson_mut_true', PUBLIC, 'UnsafeMutableJSONDocument.makeBool(_:); JSONElement.bool(_:)', MD + ':104', [dS('MutChecks'), tP('MutableTests')],
    'INFO: the public method calls mutBool; the SPI-tested mutTrue port is not used by public API.')
row('yyjson_mut_false', PUBLIC, 'UnsafeMutableJSONDocument.makeBool(_:); JSONElement.bool(_:)', MD + ':104', [dS('MutChecks'), tM('MutableTests')],
    'INFO: the public method calls mutBool; the SPI-tested mutFalse port is not used by public API.')
row('yyjson_mut_bool', PUBLIC, 'UnsafeMutableJSONDocument.makeBool(_:); JSONElement.bool(_:)', MD + ':104', [dS('MutChecks'), tP('MutableTests')])
row('yyjson_mut_uint', PUBLIC, 'UnsafeMutableJSONDocument.makeUnsignedInteger(_:); JSONElement.unsignedInteger(_:)', MD + ':112', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_sint', PUBLIC, 'UnsafeMutableJSONDocument.makeInteger(_:)', MD + ':120', [dS('MutChecks'), tP('MutableTests')],
    'INFO: the managed JSONElement.integer(n) stores n >= 0 as unsigned; only the unsafe method always stores signed.')
row('yyjson_mut_int', PUBLIC, 'UnsafeMutableJSONDocument.makeInteger(_:)', MD + ':120', [dS('MutChecks'), tP('MutableTests')],
    'INFO: the public method calls mutSInt; the SPI-tested mutInt port is not used by public API. The managed JSONElement.integer(n) stores n >= 0 as unsigned.')
row('yyjson_mut_float', PUBLIC, 'UnsafeMutableJSONDocument.makeReal(_: Float)', MD + ':136', [dS('MutChecks'), tP('MutableTests')],
    'INFO: unsafe tier only (JSONElement has no Float case).')
row('yyjson_mut_double', PUBLIC, 'UnsafeMutableJSONDocument.makeReal(_: Double); JSONElement.real(_:)', MD + ':128', [dS('MutChecks'), tM('MutableTests')])
row('yyjson_mut_real', PUBLIC, 'UnsafeMutableJSONDocument.makeReal(_: Double); JSONElement.real(_:)', MD + ':128', [dS('MutChecks'), tM('MutableTests')],
    'INFO: the public method calls mutDouble; the SPI-tested mutReal port is not used by public API (the two are identical in 0.13.0).')
row('yyjson_mut_str', PUBLIC, 'UnsafeMutableJSONDocument.makeString(utf8NoCopy:); UnsafeMutableJSONDocument.makeString(_: StaticString)', MD + ':165; ' + MD + ':175', [dS('MutChecks'), tP('MutableTests')],
    'INFO: the public methods call mutStrn; the SPI-tested mutStr port is not used by public API. The StaticString overload detects no-escape strings at run time (C does it only for compile-time constants up to 32 bytes).')
row('yyjson_mut_strn', PUBLIC, 'UnsafeMutableJSONDocument.makeString(utf8NoCopy:)', MD + ':165', [dS('MutChecks')],
    'INFO: the public method forwards to the SPI-tested port. HelperChecks creates the same string on both sides with yyjson_mut_strn and makeString(utf8NoCopy:) and compares the trees it is added to; no unit test calls the method.')
row('yyjson_mut_strcpy', PUBLIC, 'UnsafeMutableJSONDocument.makeString(_: String); UnsafeMutableJSONDocument.makeString(utf8:); JSONElement.string(_:)', MD + ':145; ' + MD + ':154', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: the public methods call mutStrncpy; the SPI-tested mutStrcpy port is not used by public API.')
row('yyjson_mut_strncpy', PUBLIC, 'UnsafeMutableJSONDocument.makeString(utf8:); UnsafeMutableJSONDocument.makeString(_: String)', MD + ':154; ' + MD + ':145', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])

# ---------------------------------------------------------------- mutable arrays
MGD_ITER = 'INFO: the managed MutableJSONArray calls the internal ports directly, so the unit test does not go through this unsafe-tier wrapper.'
row('yyjson_mut_arr_size', PUBLIC, 'UnsafeMutableJSONArray.count; MutableJSONArray.count', MA + ':59', [dS('MutChecks'), tM('MutableTests')])
row('yyjson_mut_arr_get', PUBLIC, 'UnsafeMutableJSONArray.subscript(_: Int); UnsafeMutableJSONValue.subscript(_: Int); MutableJSONArray.subscript(_: Int)', MA + ':93', [dS('MutChecks'), tM('MutableTests')])
row('yyjson_mut_arr_get_first', PUBLIC, 'UnsafeMutableJSONArray.first; MutableJSONArray.first', MA + ':77', [dS('MutChecks'), tM('MutableTests')])
row('yyjson_mut_arr_get_last', PUBLIC, 'UnsafeMutableJSONArray.last; MutableJSONArray.last', MA + ':83', [dS('MutChecks'), tM('MutableTests')])
row('yyjson_mut_arr_iter_init', PUBLIC, 'UnsafeMutableJSONArray.makeIterator()', MA + ':99', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: iter_init and iter_with are both makeIterator().')
row('yyjson_mut_arr_iter_with', PUBLIC, 'UnsafeMutableJSONArray.makeIterator()', MA + ':99', [dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_arr_iter_has_next', PUBLIC, 'UnsafeMutableJSONArray.Iterator.hasNext', MA + ':32', [dS('MutChecks')],
    'INFO: the public property is implemented inline (base.idx < base.max) and does not call the SPI-tested mutArrIterHasNext; AccessorChecks compares the property itself with C before every step of the iteration. Not unit-tested. Unsafe tier only.')
row('yyjson_mut_arr_iter_next', PUBLIC, 'UnsafeMutableJSONArray.Iterator.next(); MutableJSONArray.Iterator.next()', MA + ':38', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_arr_iter_remove', PUBLIC, 'UnsafeMutableJSONArray.Iterator.removeCurrent()', MA + ':46', [dS('MutChecks'), tP('MutableTests')],
    'INFO: removal during iteration is unsafe tier only (the managed MutableJSONArray.Iterator has only next()).')
row('yyjson_mut_arr', PUBLIC, 'UnsafeMutableJSONDocument.makeArray(); JSONElement.array(_:)', MD + ':217', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_arr_with_bool', PUBLIC, 'UnsafeMutableJSONDocument.makeArray(_: UnsafeBufferPointer<Bool>)', MD + ':224', [dS('MutChecks'), tP('MutableTests')])
SG = 'UnsafeMutableJSONDocument.makeArray(_: UnsafeBufferPointer<Integer>) where Integer: FixedWidthInteger & SignedInteger'
UG = 'UnsafeMutableJSONDocument.makeArray(_: UnsafeBufferPointer<Integer>) where Integer: FixedWidthInteger & UnsignedInteger'
row('yyjson_mut_arr_with_sint', PUBLIC, SG, MD + ':231', [dS('MutChecks'), tP('MutableTests')], 'INFO: one generic method covers every signed width; the unit test instantiates it with Int32 only.')
row('yyjson_mut_arr_with_uint', PUBLIC, UG, MD + ':238', [dS('MutChecks'), tP('MutableTests')], 'INFO: one generic method covers every unsigned width; the unit test instantiates it with UInt8 only.')
row('yyjson_mut_arr_with_real', PUBLIC, 'UnsafeMutableJSONDocument.makeArray(_: UnsafeBufferPointer<Double>)', MD + ':245', [dS('MutChecks'), tP('MutableTests')],
    'INFO: the public method calls mutArrWithDouble; the SPI-tested mutArrWithReal port is not used by public API.')
for w in ('8', '16', '32', '64'):
    row('yyjson_mut_arr_with_sint' + w, PUBLIC, SG, MD + ':231', [dS('MutChecks'), tP('MutableTests')] if w == '32' else [dS('MutChecks')],
        '' if w == '32' else 'INFO: the generic public method is unit-tested with Int32 only.')
for w in ('8', '16', '32', '64'):
    row('yyjson_mut_arr_with_uint' + w, PUBLIC, UG, MD + ':238', [dS('MutChecks'), tP('MutableTests')] if w == '8' else [dS('MutChecks')],
        '' if w == '8' else 'INFO: the generic public method is unit-tested with UInt8 only.')
row('yyjson_mut_arr_with_float', PUBLIC, 'UnsafeMutableJSONDocument.makeArray(_: UnsafeBufferPointer<Float>)', MD + ':252', [dS('MutChecks'), tP('MutableTests')])
row('yyjson_mut_arr_with_double', PUBLIC, 'UnsafeMutableJSONDocument.makeArray(_: UnsafeBufferPointer<Double>)', MD + ':245', [dS('MutChecks'), tP('MutableTests')])
ARRSTR_SYM = 'UnsafeMutableJSONDocument.makeArray(utf8NoCopy:)'
ARRSTR_INFO = 'INFO: takes a buffer of explicit-length buffers. The public method calls the internal mutArrWithUTF8 (Sources/TJSON/Core/MutableArray.swift:575); the SPI-tested ports mutArrWithStr and mutArrWithStrn (Sources/TJSON/Core/MutableArray.swift:259 and :277) are not used by public API.'
row('yyjson_mut_arr_with_str', PUBLIC, ARRSTR_SYM, MD + ':281', [dS('MutChecks'), tP('HelperTests')],
    ARRSTR_INFO + ' The public method is only compared against yyjson_mut_arr_with_strn; yyjson_mut_arr_with_str itself is compared at the SPI level only.')
row('yyjson_mut_arr_with_strn', PUBLIC, ARRSTR_SYM, MD + ':281', [dS('MutChecks'), tP('HelperTests')],
    ARRSTR_INFO + ' runBuilderChecks compares the public method with yyjson_mut_arr_with_strn (tree, allocator calls and pools, with injected allocation failures).')
ARRCPY_SYM = 'UnsafeMutableJSONDocument.makeArray(utf8:); UnsafeMutableJSONDocument.makeArray(_: some Sequence<String>)'
ARRCPY_LOC = MD + ':271; ' + MD + ':259'
ARRCPY_INFO = 'INFO: makeArray(utf8:) takes a buffer of explicit-length buffers and calls the internal mutArrWithUTF8 (Sources/TJSON/Core/MutableArray.swift:575); the String-sequence overload composes makeArray() + makeString + append. Neither calls the SPI-tested mutArrWithStrcpy or mutArrWithStrncpy (Sources/TJSON/Core/MutableArray.swift:302 and :323).'
row('yyjson_mut_arr_with_strcpy', PUBLIC, ARRCPY_SYM, ARRCPY_LOC, [dS('MutChecks'), tP('HelperTests'), tP('MutableTests')],
    ARRCPY_INFO + ' The public methods are only compared against yyjson_mut_arr_with_strncpy; yyjson_mut_arr_with_strcpy itself is compared at the SPI level only.')
row('yyjson_mut_arr_with_strncpy', PUBLIC, ARRCPY_SYM, ARRCPY_LOC, [dS('MutChecks'), tP('HelperTests'), tP('MutableTests')],
    ARRCPY_INFO + ' runBuilderChecks compares makeArray(utf8:) with yyjson_mut_arr_with_strncpy (tree, allocator calls and pools, with injected allocation failures); the String-sequence overload is unit-tested only.')
row('yyjson_mut_arr_insert', PUBLIC, 'UnsafeMutableJSONArray.insert(_:at:); MutableJSONArray.insert(_:at:)', MA + ':113', [dS('MutChecks'), tM('MutableTests')], MGD_ITER)
row('yyjson_mut_arr_append', PUBLIC, 'UnsafeMutableJSONArray.append(_:); MutableJSONArray.append(_:)', MA + ':121', [dS('MutChecks'), tP('MutableTests')])
row('yyjson_mut_arr_prepend', PUBLIC, 'UnsafeMutableJSONArray.prepend(_:); MutableJSONArray.prepend(_:)', MA + ':129', [dS('MutChecks'), tM('MutableTests')], MGD_ITER)
row('yyjson_mut_arr_replace', PUBLIC, 'UnsafeMutableJSONArray.replace(at:with:); MutableJSONArray.replace(at:with:)', MA + ':141', [dS('MutChecks'), tM('MutableTests')], MGD_ITER)
row('yyjson_mut_arr_remove', PUBLIC, 'UnsafeMutableJSONArray.remove(at:); MutableJSONArray.remove(at:)', MA + ':150', [dS('MutChecks'), tM('MutableTests')], MGD_ITER)
row('yyjson_mut_arr_remove_first', PUBLIC, 'UnsafeMutableJSONArray.removeFirst(); MutableJSONArray.removeFirst()', MA + ':158', [dS('MutChecks'), tM('MutableTests')], MGD_ITER)
row('yyjson_mut_arr_remove_last', PUBLIC, 'UnsafeMutableJSONArray.removeLast(); MutableJSONArray.removeLast()', MA + ':168', [dS('MutChecks'), tM('MutableTests')], MGD_ITER)
row('yyjson_mut_arr_remove_range', PUBLIC, 'UnsafeMutableJSONArray.removeSubrange(from:count:); MutableJSONArray.removeSubrange(from:count:)', MA + ':179', [dS('MutChecks'), tM('MutableTests')], MGD_ITER)
row('yyjson_mut_arr_clear', PUBLIC, 'UnsafeMutableJSONArray.removeAll(); MutableJSONArray.removeAll()', MA + ':185', [dS('MutChecks'), tM('MutableTests')], MGD_ITER)
row('yyjson_mut_arr_rotate', PUBLIC, 'UnsafeMutableJSONArray.rotate(toStartAt:); MutableJSONArray.rotate(toStartAt:)', MA + ':194', [dS('MutChecks'), tM('MutableTests')], MGD_ITER)
row('yyjson_mut_arr_add_val', PUBLIC, 'UnsafeMutableJSONArray.append(_:)', MA + ':121', [dS('MutChecks'), tP('MutableTests')],
    'INFO: C alias of yyjson_mut_arr_append; the SPI test targets yyjson_mut_arr_append, and runAddHelperChecks compares append(_:) with yyjson_mut_arr_add_val by name.')

MGD_INT = ' The managed .integer(n) stores n >= 0 as unsigned, unlike C.'
ARR_ADD = [
    ('null', ['appendNull(in:)'], [8], True, ''),
    ('true', ['appendBool(_:in:)'], [19], True, ''),
    ('false', ['appendBool(_:in:)'], [19], True, ''),
    ('bool', ['appendBool(_:in:)'], [19], True, ''),
    ('uint', ['appendUnsignedInteger(_:in:)'], [30], True, ''),
    ('sint', ['appendInteger(_:in:)'], [41], True, MGD_INT),
    ('int', ['appendInteger(_:in:)'], [41], True, MGD_INT),
    ('float', ['appendReal(_: Float, in:)'], [64], False, ' No managed equivalent (JSONElement has no Float case).'),
    ('double', ['appendReal(_: Double, in:)'], [52], True, ''),
    ('real', ['appendReal(_: Double, in:)'], [52], True, ''),
    ('str', ['appendString(utf8NoCopy:in:)', 'appendString(_: StaticString, in:)'], [118, 92], False,
     ' Takes an explicit-length buffer or a StaticString instead of a NUL-terminated string; the StaticString overload also marks the value as needing no escaping when it qualifies, as C does for literals. No managed equivalent (managed strings are always copied).'),
    ('strn', ['appendString(utf8NoCopy:in:)'], [118], False, ' No managed equivalent (managed strings are always copied).'),
    ('strcpy', ['appendString(utf8:in:)', 'appendString(_: String, in:)'], [104, 77], True, ' Takes an explicit-length buffer or a String instead of a NUL-terminated string.'),
    ('strncpy', ['appendString(utf8:in:)', 'appendString(_: String, in:)'], [104, 77], True, ''),
    ('arr', ['appendArray(in:)'], [127], True, ''),
    ('obj', ['appendObject(in:)'], [137], True, ''),
]
ARR_ADD_INFO = 'INFO: single-call unsafe-tier helper. runAddHelperChecks compares its return value with the C function on every call and the resulting tree at the end of each round; every second round also compares the allocator calls after each call, with injected allocation failures, and the pools at the end.'
for c, syms, lines, managed, extra in ARR_ADD:
    sym = '; '.join('UnsafeMutableJSONArray.' + x for x in syms)
    loc = '; '.join('%s:%d' % (MAA, n) for n in lines)
    tests = [tP('HelperTests')]
    if managed:
        sym += '; MutableJSONArray.append(_:)'
        loc += '; ' + MMA + ':106'
        tests.append(tM('MutableTests'))
    row('yyjson_mut_arr_add_' + c, PUBLIC, sym, loc, tests, ARR_ADD_INFO + extra)

# ---------------------------------------------------------------- mutable objects
KEYBUF = 'INFO: takes a String or an explicit-length buffer instead of a NUL-terminated string.'
row('yyjson_mut_obj_size', PUBLIC, 'UnsafeMutableJSONObject.count; MutableJSONObject.count', MO + ':86', [dS('MutChecks'), tP('MutableTests')])
OBJGET_SYM = 'UnsafeMutableJSONObject.subscript(utf8:); UnsafeMutableJSONObject.subscript(_: String); UnsafeMutableJSONValue.subscript(_: String); MutableJSONObject.subscript(_: String)'
OBJGET_LOC = MO + ':119; ' + MO + ':108; ' + MV + ':311'
row('yyjson_mut_obj_get', PUBLIC, OBJGET_SYM, OBJGET_LOC, [dS('MutChecks'), tP('HelperTests'), tM('MutableTests')],
    KEYBUF + ' The public subscripts call mutObjGetn; the SPI-tested mutObjGet port is not used by public API, and yyjson_mut_obj_get is only compared at the SPI level.')
row('yyjson_mut_obj_getn', PUBLIC, OBJGET_SYM, OBJGET_LOC, [dS('MutChecks'), tP('HelperTests'), tM('MutableTests')],
    'INFO: runAddHelperChecks compares both UnsafeMutableJSONObject subscripts with yyjson_mut_obj_getn, including keys with NUL bytes for subscript(utf8:).')
row('yyjson_mut_obj_iter_init', PUBLIC, 'UnsafeMutableJSONObject.makeIterator()', MO + ':125', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: iter_init and iter_with are both makeIterator().')
row('yyjson_mut_obj_iter_with', PUBLIC, 'UnsafeMutableJSONObject.makeIterator()', MO + ':125', [dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_obj_iter_has_next', PUBLIC, 'UnsafeMutableJSONObject.Iterator.hasNext', MO + ':35', [dS('MutChecks')],
    'INFO: the public property is implemented inline (base.idx < base.max) and does not call the SPI-tested mutObjIterHasNext; AccessorChecks compares the property itself with C before every step of the iteration. Not unit-tested. Unsafe tier only.')
row('yyjson_mut_obj_iter_next', PUBLIC, 'UnsafeMutableJSONObject.Iterator.next(); MutableJSONObject.Iterator.next()', MO + ':41', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: returns the (key, value) pair rather than only the key.')
row('yyjson_mut_obj_iter_get_val', PUBLIC, 'UnsafeMutableJSONObject.Iterator.next() (value of the returned pair)', MO + ':41', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: there is no key-to-value accessor; the iterator yields the pair. The SPI-tested mutObjIterGetVal port is not used by public API.')
row('yyjson_mut_obj_iter_remove', PUBLIC, 'UnsafeMutableJSONObject.Iterator.removeCurrent()', MO + ':73', [dS('MutChecks'), tP('MutableTests')],
    'INFO: removal during iteration is unsafe tier only (the managed MutableJSONObject.Iterator has only next()).')
ITERGET_SYM = 'UnsafeMutableJSONObject.Iterator.value(forUTF8Key:); UnsafeMutableJSONObject.Iterator.value(forKey:)'
ITERGET_LOC = MO + ':65; ' + MO + ':53'
row('yyjson_mut_obj_iter_get', PUBLIC, ITERGET_SYM, ITERGET_LOC, [dS('MutChecks'), tP('HelperTests'), tP('MutableTests')],
    KEYBUF + ' Unsafe tier only; the public methods call mutObjIterGetn, and yyjson_mut_obj_iter_get is only compared at the SPI level.')
row('yyjson_mut_obj_iter_getn', PUBLIC, ITERGET_SYM, ITERGET_LOC, [dS('MutChecks'), tP('HelperTests'), tP('MutableTests')],
    'INFO: unsafe tier only. runAddHelperChecks compares value(forUTF8Key:) with yyjson_mut_obj_iter_getn at random iterator positions; value(forKey:) is unit-tested only.')
row('yyjson_mut_obj', PUBLIC, 'UnsafeMutableJSONDocument.makeObject(); JSONElement.object(_:)', MD + ':288', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
OBJWITH_SYM = 'UnsafeMutableJSONDocument.makeObject(utf8NoCopy:)'
OBJWITH_INFO = 'INFO: takes a buffer of (key, value) pairs of explicit-length buffers. The public method calls the internal mutObjWithUTF8 (Sources/TJSON/Core/MutableObject.swift:536); the SPI-tested port %s (Sources/TJSON/Core/MutableObject.swift:%d) is not used by public API.'
row('yyjson_mut_obj_with_str', PUBLIC, OBJWITH_SYM, MD + ':298', [dS('MutChecks'), tP('HelperTests')],
    OBJWITH_INFO % ('mutObjWithStr', 181) + ' C takes two parallel arrays of NUL-terminated strings. runBuilderChecks compares the public method with yyjson_mut_obj_with_str (tree, allocator calls and pools, with injected allocation failures).')
row('yyjson_mut_obj_with_kv', PUBLIC, OBJWITH_SYM, MD + ':298', [dS('MutChecks'), tP('HelperTests')],
    OBJWITH_INFO % ('mutObjWithKV', 220) + ' C takes one array of interleaved NUL-terminated keys and values. The public method is only compared against yyjson_mut_obj_with_str; yyjson_mut_obj_with_kv itself is compared at the SPI level only.')
row('yyjson_mut_obj_add', PUBLIC, 'UnsafeMutableJSONObject.add(key:value:); MutableJSONObject.append(key:value:)', MO + ':141', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_obj_put', PUBLIC, 'UnsafeMutableJSONObject.put(key:value:); MutableJSONObject.setValue(_:forKey:)', MO + ':156', [dS('MutChecks'), tP('MutableTests')])
MGD_OBJ = 'INFO: the managed MutableJSONObject calls the internal ports directly, so the unit test does not go through this unsafe-tier wrapper.'
row('yyjson_mut_obj_insert', PUBLIC, 'UnsafeMutableJSONObject.insert(key:value:at:); MutableJSONObject.insert(key:value:at:)', MO + ':170', [dS('MutChecks'), tM('MutableTests')], MGD_OBJ)
row('yyjson_mut_obj_remove', PUBLIC, 'UnsafeMutableJSONObject.removeValue(forKey: UnsafeMutableJSONValue)', MO + ':206', [dS('MutChecks'), tP('HelperTests')],
    'INFO: unsafe tier only (the managed MutableJSONObject.removeValue(forKey:) takes a String). Takes a key value like C and forwards to the SPI-tested mutObjRemove port (Sources/TJSON/Core/MutableObject.swift:382); runAddHelperChecks compares the public method with yyjson_mut_obj_remove.')
REMKEY_SYM = 'UnsafeMutableJSONObject.removeValue(forUTF8Key:); UnsafeMutableJSONObject.removeValue(forKey: String); MutableJSONObject.removeValue(forKey:)'
REMKEY_LOC = MO + ':193; ' + MO + ':181'
REMKEY = 'INFO: the public methods call mutObjRemoveKeyn (removes every match, returns the first value); the managed tier calls the internal port directly.'
row('yyjson_mut_obj_remove_key', PUBLIC, REMKEY_SYM, REMKEY_LOC, [dS('MutChecks'), tP('HelperTests'), tM('MutableTests')],
    [KEYBUF, REMKEY + ' yyjson_mut_obj_remove_key is only compared at the SPI level.'])
row('yyjson_mut_obj_remove_keyn', PUBLIC, REMKEY_SYM, REMKEY_LOC, [dS('MutChecks'), tP('HelperTests'), tM('MutableTests')],
    REMKEY + ' runAddHelperChecks compares removeValue(forUTF8Key:) with yyjson_mut_obj_remove_keyn, including keys with NUL bytes.')
row('yyjson_mut_obj_clear', PUBLIC, 'UnsafeMutableJSONObject.removeAll(); MutableJSONObject.removeAll()', MO + ':212', [dS('MutChecks'), tM('MutableTests')], MGD_OBJ)
row('yyjson_mut_obj_replace', PUBLIC, 'UnsafeMutableJSONObject.replace(key:value:)', MO + ':225', [dS('MutChecks')],
    'INFO: unsafe tier only (no managed equivalent); the wrapper forwards directly to the SPI-tested port but is not itself called by a test.')
row('yyjson_mut_obj_rotate', PUBLIC, 'UnsafeMutableJSONObject.rotate(toStartAt:); MutableJSONObject.rotate(toStartAt:)', MO + ':270', [dS('MutChecks'), tM('MutableTests')], MGD_OBJ)

OBJ_ADD = [
    ('null', ['addNull(%s)'], [(50, 12, 30)], True, ''),
    ('true', ['addBool(_:%s)'], [(107, 67, 86)], True, ''),
    ('false', ['addBool(_:%s)'], [(107, 67, 86)], True, ''),
    ('bool', ['addBool(_:%s)'], [(107, 67, 86)], True, ''),
    ('uint', ['addUnsignedInteger(_:%s)'], [(164, 124, 143)], True, ''),
    ('sint', ['addInteger(_:%s)'], [(221, 181, 200)], True, MGD_INT),
    ('int', ['addInteger(_:%s)'], [(221, 181, 200)], True, MGD_INT),
    ('float', ['addReal(_: Float, %s)'], [(338, 296, 316)], False, ' No managed equivalent (JSONElement has no Float case).'),
    ('double', ['addReal(_: Double, %s)'], [(278, 238, 257)], True, ''),
    ('real', ['addReal(_: Double, %s)'], [(278, 238, 257)], True, ''),
    ('str', ['addString(utf8NoCopy:%s)', 'addString(_: StaticString, %s)'], [(609, 565, 586), (481, 431, 455)], False,
     ' The value is an explicit-length buffer or a StaticString instead of a NUL-terminated string; a StaticString value is also marked as needing no escaping when it qualifies. No managed equivalent (managed strings are always copied).'),
    ('strn', ['addString(utf8NoCopy:%s)'], [(609, 565, 586)], False, ' No managed equivalent (managed strings are always copied).'),
    ('strcpy', ['addString(utf8:%s)', 'addString(_: String, %s)'], [(545, 501, 522), (407, 356, 380)], True, ' The value is an explicit-length buffer or a String instead of a NUL-terminated string.'),
    ('strncpy', ['addString(utf8:%s)', 'addString(_: String, %s)'], [(545, 501, 522), (407, 356, 380)], True, ''),
    ('arr', ['addArray(%s)'], [(657, 625, 640)], True, ''),
    ('obj', ['addObject(%s)'], [(702, 670, 685)], True, ''),
    ('val', ['add(_:%s)'], [(753, 717, 734)], False, ' The managed append(key:value: .mutableValue(v)) deep-copies the value, which C does not.'),
]
OBJ_ADD_INFO = 'INFO: single-call unsafe-tier helper in three key forms, listed in this order: forUTF8KeyNoCopy (the key bytes are referenced, like C), forKey: StaticString (referenced, and marked as needing no escaping when it qualifies, as C does for literals) and forKey: String (the key is copied, which C does not do). runAddHelperChecks compares the return value of all three forms with the C function on every call and the resulting tree at the end of each round; every second round uses the two no-copy forms only and also compares the allocator calls after each call, with injected allocation failures, and the pools at the end.'
for c, syms, lines, managed, extra in OBJ_ADD:
    forms = ('forUTF8KeyNoCopy:in:', 'forKey: StaticString, in:', 'forKey: String, in:')
    sym = '; '.join('UnsafeMutableJSONObject.' + x % form for x in syms for form in forms)
    loc = '; '.join('%s:%d' % (MOA, n) for triple in lines for n in triple)
    tests = [tP('HelperTests')]
    if managed:
        sym += '; MutableJSONObject.append(key:value:)'
        loc += '; ' + MMO + ':121'
        tests.append(tM('MutableTests'))
        extra += ' The managed append(key:value:) copies the key.'
    row('yyjson_mut_obj_add_' + c, PUBLIC, sym, loc, tests, OBJ_ADD_INFO + extra)

REMSTR = 'INFO: the public methods call mutObjRemoveKeyn (same observable behaviour); the SPI-tested mutObjRemoveStr/mutObjRemoveStrn ports are not used by public API, and the C function is only compared at the SPI level.'
row('yyjson_mut_obj_remove_str', PUBLIC, REMKEY_SYM, REMKEY_LOC, [dS('MutChecks'), tP('HelperTests'), tM('MutableTests')], [KEYBUF, REMSTR])
row('yyjson_mut_obj_remove_strn', PUBLIC, REMKEY_SYM, REMKEY_LOC, [dS('MutChecks'), tP('HelperTests'), tM('MutableTests')], REMSTR)
RENAME_SYM = 'UnsafeMutableJSONObject.renameKey(utf8:to:in:); UnsafeMutableJSONObject.renameKey(_:to:in:); MutableJSONObject.renameKey(_:to:)'
RENAME_LOC = MO + ':257; ' + MO + ':238'
row('yyjson_mut_obj_rename_key', PUBLIC, RENAME_SYM, RENAME_LOC, [dS('MutChecks'), tP('HelperTests'), tP('MutableTests')],
    KEYBUF + ' The public methods call mutObjRenameKeyn; the SPI-tested mutObjRenameKey port is not used by public API, and yyjson_mut_obj_rename_key is only compared at the SPI level.')
row('yyjson_mut_obj_rename_keyn', PUBLIC, RENAME_SYM, RENAME_LOC, [dS('MutChecks'), tP('HelperTests'), tP('MutableTests')],
    'INFO: runAddHelperChecks compares renameKey(utf8:to:in:) with yyjson_mut_obj_rename_keyn, including keys with NUL bytes and injected allocation failures.')

# ---------------------------------------------------------------- JSON Pointer
PT = [dS('PtrChecks'), tP('PointerPatchTests')]
PTH = [dS('PtrChecks'), dP('HelperChecks'), tP('HelperTests'), tP('PointerPatchTests')]
PTI = [dS('PtrChecks'), dI('HelperChecks'), tP('HelperTests'), tP('PointerPatchTests')]
PERR = 'INFO: the error out-parameter is the thrown JSONPointerError.'
PNUL = 'INFO: takes a String instead of a NUL-terminated string.'
PMGD = 'INFO: the managed tier takes a String only.'
PSPI = ' The C function itself is only compared at the SPI level; the public overloads are compared with %s.'
row('yyjson_doc_ptr_get', PUBLIC, 'UnsafeJSONDocument.value(atPointer:); JSONDocument.value(atPointer:)', P + ':114', PT,
    PNUL + ' Explicit-length pointer bytes go through value(atUTF8Pointer:) (see yyjson_doc_ptr_getn).')
row('yyjson_doc_ptr_getn', PUBLIC, 'UnsafeJSONDocument.value(atUTF8Pointer:); UnsafeJSONDocument.value(atPointer:); JSONDocument.value(atPointer:)', P + ':131; ' + P + ':114', PTH,
    PMGD + ' runTypedPointerChecks compares value(atUTF8Pointer:) with yyjson_doc_ptr_getn.')
row('yyjson_doc_ptr_getx', PUBLIC, 'UnsafeJSONDocument.resolve(utf8Pointer:); UnsafeJSONDocument.resolve(pointer:); JSONDocument.resolve(pointer:)', P + ':140; ' + P + ':123', PTH,
    [PERR, PMGD + ' runTypedPointerChecks compares resolve(utf8Pointer:) and its error with yyjson_doc_ptr_getx.'])
row('yyjson_ptr_get', PUBLIC, 'UnsafeJSONValue.value(atPointer:); JSONValue.value(atPointer:)', P + ':7', [dS('PtrChecks'), dP('HelperChecks'), tP('PointerPatchTests')],
    PNUL + ' Explicit-length pointer bytes go through value(atUTF8Pointer:) (see yyjson_ptr_getn).')
row('yyjson_ptr_getn', PUBLIC, 'UnsafeJSONValue.value(atUTF8Pointer:); UnsafeJSONValue.value(atPointer:); JSONValue.value(atPointer:)', P + ':30; ' + P + ':7', PTH,
    PMGD + ' runTypedPointerChecks compares value(atUTF8Pointer:) with yyjson_ptr_getn.')
row('yyjson_ptr_getx', PUBLIC, 'UnsafeJSONValue.resolve(utf8Pointer:); UnsafeJSONValue.resolve(pointer:); JSONValue.resolve(pointer:)', P + ':39; ' + P + ':17', PTH,
    [PERR, PMGD + ' runTypedPointerChecks compares resolve(utf8Pointer:) and its error with yyjson_ptr_getx.'])
CTX_INFO = 'INFO: ctx is the optional context: parameter (UnsafeMutablePointer<UnsafeJSONPointerContext>?, unsafe tier only), so the context and the error come from one call; container, previous and removed correspond to ctn, pre and old. The managed tier has no context API and takes a String only.'
MGETX_SYM = '%s.resolve(utf8Pointer:context:); %s.resolve(pointer:context:); %s.value(atUTF8Pointer:context:); %s.value(atPointer:context:); %s.resolve(pointer:)'
MGETX_CMP = ' runPointerWrapperChecks compares resolve(utf8Pointer:context:) (error requested) and value(atUTF8Pointer:context:) (error not requested) with the C function, with and without a context, including the context fields.'
row('yyjson_mut_doc_ptr_get', PUBLIC, 'UnsafeMutableJSONDocument.value(atPointer:); MutableJSONDocument.value(atPointer:)', P + ':404', PT,
    PNUL + ' Explicit-length pointer bytes go through value(atUTF8Pointer:context:) (see yyjson_mut_doc_ptr_getn).')
row('yyjson_mut_doc_ptr_getn', PUBLIC, 'UnsafeMutableJSONDocument.value(atUTF8Pointer:context:); UnsafeMutableJSONDocument.value(atPointer:); MutableJSONDocument.value(atPointer:)', P + ':535; ' + P + ':404', PTI,
    PMGD + PSPI % 'yyjson_mut_doc_ptr_getx')
row('yyjson_mut_doc_ptr_getx', PUBLIC, MGETX_SYM % (('UnsafeMutableJSONDocument',) * 4 + ('MutableJSONDocument',)), P + ':550; ' + P + ':417; ' + P + ':535; ' + PC + ':108', PTH,
    [PERR, CTX_INFO + MGETX_CMP])
row('yyjson_mut_ptr_get', PUBLIC, 'UnsafeMutableJSONValue.value(atPointer:); MutableJSONValue.value(atPointer:)', P + ':151', PT,
    PNUL + ' Explicit-length pointer bytes go through value(atUTF8Pointer:context:) (see yyjson_mut_ptr_getn).')
row('yyjson_mut_ptr_getn', PUBLIC, 'UnsafeMutableJSONValue.value(atUTF8Pointer:context:); UnsafeMutableJSONValue.value(atPointer:); MutableJSONValue.value(atPointer:)', P + ':282; ' + P + ':151', PTI,
    PMGD + PSPI % 'yyjson_mut_ptr_getx')
row('yyjson_mut_ptr_getx', PUBLIC, MGETX_SYM % (('UnsafeMutableJSONValue',) * 4 + ('MutableJSONValue',)), P + ':297; ' + P + ':164; ' + P + ':282; ' + PC + ':86', PTH,
    [PERR, CTX_INFO + MGETX_CMP])
# (op, document String form, document UTF-8 form, value String form, value UTF-8 form, managed form, document lines, value lines)
MUTP = [
    ('add', 'add(_:atPointer:createParents:context:)', 'add(_:atUTF8Pointer:createParents:context:)', 'add(_:atPointer:in:createParents:context:)', 'add(_:atUTF8Pointer:in:createParents:context:)',
     'add(_:atPointer:createParents:)', (441, 573), (188, 320)),
    ('set', 'set(_:atPointer:createParents:context:)', 'set(_:atUTF8Pointer:createParents:context:)', 'set(_:atPointer:in:createParents:context:)', 'set(_:atUTF8Pointer:in:createParents:context:)',
     'set(_:atPointer:createParents:)', (468, 596), (217, 345)),
    ('replace', 'replace(atPointer:with:context:)', 'replace(atUTF8Pointer:with:context:)', 'replace(atPointer:with:context:)', 'replace(atUTF8Pointer:with:context:)',
     'replace(atPointer:with:)', (493, 617), (243, 367)),
    ('remove', 'remove(atPointer:context:)', 'remove(atUTF8Pointer:context:)', 'remove(atPointer:context:)', 'remove(atUTF8Pointer:context:)',
     'remove(atPointer:)', (516, 636), (263, 386)),
]
MUTX_CMP = ' runPointerWrapperChecks compares the atUTF8Pointer overload with the C function, with and without a context, including the error and the context fields.'
for op, dstr, dutf, vstr, vutf, msym, dlines, vlines in MUTP:
    extra = ''
    if op == 'add':
        extra = ' createParents defaults to true, as the non-x C functions do.'
    if op == 'set':
        extra = ' A nil value removes the target, like passing NULL in C.'
    for level, ustr, uutf, lines in (('doc_', dstr, dutf, dlines), ('', vstr, vutf, vlines)):
        U = 'UnsafeMutableJSONDocument.' if level else 'UnsafeMutableJSONValue.'
        M = 'MutableJSONDocument.' if level else 'MutableJSONValue.'
        cx = 'yyjson_mut_%sptr_%sx' % (level, op)
        row('yyjson_mut_%sptr_%s' % (level, op), PUBLIC, U + ustr + '; ' + M + msym, '%s:%d' % (P, lines[0]), PT,
            [PERR + extra, PNUL + ' Explicit-length pointer bytes go through the atUTF8Pointer overload (see %s).' % cx])
        row('yyjson_mut_%sptr_%sn' % (level, op), PUBLIC, U + uutf + '; ' + U + ustr + '; ' + M + msym, '%s:%d; %s:%d' % (P, lines[1], P, lines[0]), PTI,
            [PERR + extra, PMGD + PSPI % cx])
        row(cx, PUBLIC, U + uutf + '; ' + U + ustr + '; ' + M + msym, '%s:%d; %s:%d' % (P, lines[1], P, lines[0]), PTH,
            [PERR + extra, CTX_INFO + MUTX_CMP])
PCT = [dS('PtrChecks'), dP('HelperChecks'), tP('HelperTests'), tP('PointerPatchTests')]
row('yyjson_ptr_ctx_append', PUBLIC, 'UnsafeJSONPointerContext.append(key:value:)', PC + ':51', PCT, 'INFO: unsafe tier only.')
row('yyjson_ptr_ctx_replace', PUBLIC, 'UnsafeJSONPointerContext.replace(with:)', PC + ':60', PCT, 'INFO: unsafe tier only.')
row('yyjson_ptr_ctx_remove', PUBLIC, 'UnsafeJSONPointerContext.remove()', PC + ':67', PCT, 'INFO: unsafe tier only.')

# ---------------------------------------------------------------- patch
PTT = [dS('PatchChecks'), tP('PointerPatchTests')]
row('yyjson_patch', PUBLIC, 'UnsafeMutableJSONDocument.applyingPatch(_: UnsafeJSONValue, to: UnsafeJSONValue); JSONValue.applyingPatch(_:); JSONDocument.applyingPatch(_:)', PA + ':11', PTT,
    'INFO: the error out-parameter is the thrown JSONPatchError; the unsafe-tier original is non-optional (C accepts NULL only to report an invalid parameter).')
row('yyjson_mut_patch', PUBLIC, 'UnsafeMutableJSONDocument.applyingPatch(_: UnsafeMutableJSONValue, to: UnsafeMutableJSONValue); MutableJSONValue.applyingPatch(_:); MutableJSONDocument.applyingPatch(_:)', PA + ':27', PTT,
    'INFO: the error out-parameter is the thrown JSONPatchError.')
row('yyjson_merge_patch', PUBLIC, 'UnsafeMutableJSONDocument.applyingMergePatch(_: UnsafeJSONValue, to: UnsafeJSONValue); JSONValue.applyingMergePatch(_:); JSONDocument.applyingMergePatch(_:)', PA + ':42', PTT,
    'INFO: the unsafe-tier original is non-optional (C accepts a NULL original); the unsafe tier returns nil on allocation failure like C, the managed tier traps instead.')
row('yyjson_mut_merge_patch', PUBLIC, 'UnsafeMutableJSONDocument.applyingMergePatch(_: UnsafeMutableJSONValue, to: UnsafeMutableJSONValue); MutableJSONValue.applyingMergePatch(_:); MutableJSONDocument.applyingMergePatch(_:)', PA + ':53', PTT,
    'INFO: the unsafe-tier original is non-optional (C accepts a NULL original); the managed tier accepts an empty document.')

# ---------------------------------------------------------------- unsafe_yyjson_*
CHK = 'INFO: reachable only through the checked public accessor, which gives the same result for every input the C function is defined for.'
row('unsafe_yyjson_is_str_noesc', INTERNAL, 'isStrNoEsc(_:_:)', CMV + ':222', ['tjson-diff/MutChecks.swift [SPI]'],
    'The predicate is not callable publicly; its effect is only observable as the no-escape subtype set by UnsafeMutableJSONDocument.makeString(_: StaticString) and by the UnsafeMutableJSONObject add helpers for StaticString keys and StaticString values (Sources/TJSON/Mutable/UnsafeMutableJSONObject+Adding.swift). The SPI test checks it against an in-harness model, not against the C function, which the harness never calls.')
row('unsafe_yyjson_u64_to_f64', NA, notes='INFO: workaround for old MSVC uint64-to-double conversion; Swift uses Double(UInt64) directly.')
row('unsafe_yyjson_get_type', PUBLIC, 'UnsafeJSONValue.type; UnsafeMutableJSONValue.type', V + ':20; ' + MV + ':24', [dP('Support'), dP('MutWriteChecks'), tP('ReadingTests')])
row('unsafe_yyjson_get_subtype', PUBLIC, 'UnsafeJSONValue.subtype; UnsafeMutableJSONValue.subtype', V + ':26; ' + MV + ':30', [tP('ReadingTests'), tP('MutableTests')])
row('unsafe_yyjson_get_tag', PUBLIC, 'UnsafeJSONValue.tag; UnsafeMutableJSONValue.tag', V + ':32; ' + MV + ':36', [dP('Support')])
for c, sw, line, tests in IMM_IS:
    mline = [m for m in MUT_IS if m[0] == c][0][2]
    row('unsafe_yyjson_is_' + c, PUBLIC, 'UnsafeJSONValue.%s; UnsafeMutableJSONValue.%s' % (sw, sw), '%s:%d; %s:%d' % (V, line, MV, mline), tests,
        'INFO: same public property as yyjson_is_%s (the Swift types are never null, so there is no separate unchecked form).' % c)
row('unsafe_yyjson_arr_is_flat', INTERNAL, 'UnsafeMutablePointer<RawValue>.isFlatArray', CRV + ':139', None,
    'Used internally for the constant-time paths of UnsafeJSONArray.subscript and last; flatness cannot be queried publicly. No SPI shim and no direct test.')
row('unsafe_yyjson_get_raw', PUBLIC, 'UnsafeJSONValue.rawUTF8; UnsafeMutableJSONValue.rawUTF8', V + ':239; ' + MV + ':241', [dP('Support'), tP('ReadingTests')], CHK)
row('unsafe_yyjson_get_bool', PUBLIC, 'UnsafeJSONValue.bool; UnsafeMutableJSONValue.bool', V + ':127; ' + MV + ':131', [tP('ReadingTests'), tP('MutableTests')], CHK)
UNCHK_ACC = 'INFO: unchecked on both the immutable and the mutable value, like the C function (which takes either). '
row('unsafe_yyjson_get_uint', PUBLIC, 'UnsafeJSONValue.uncheckedUInt64; UnsafeMutableJSONValue.uncheckedUInt64', V + ':186; ' + MV + ':190',
    [dP('Support'), dP('NumberChecks'), dP('AccessorChecks'), dP('HelperChecks'), tP('HelperTests')],
    UNCHK_ACC + 'AccessorChecks compares it with unsafe_yyjson_get_uint for every number of both tiers; runBuilderChecks compares it on mutable unsigned and signed values. The unit test covers the mutable accessor only.')
row('unsafe_yyjson_get_sint', PUBLIC, 'UnsafeJSONValue.uncheckedInt64; UnsafeMutableJSONValue.uncheckedInt64', V + ':195; ' + MV + ':199',
    [dI('AccessorChecks'), dP('HelperChecks'), tP('HelperTests')],
    UNCHK_ACC + 'runBuilderChecks compares the mutable accessor with unsafe_yyjson_get_sint on signed and unsigned values. The immutable accessor is never compared against unsafe_yyjson_get_sint by name: AccessorChecks only checks that it equals the bits returned by unsafe_yyjson_get_uint. The unit test covers the mutable accessor only.')
row('unsafe_yyjson_get_int', PUBLIC, 'UnsafeJSONValue.uncheckedInt64 (truncate manually); UnsafeMutableJSONValue.uncheckedInt64 (truncate manually)', V + ':195; ' + MV + ':199', None,
    'GAP: no accessor that truncates to a 32-bit int as C does; the caller must truncate uncheckedInt64. The composition is not called by any test and the C function is never called by the harness.')
row('unsafe_yyjson_get_real', PUBLIC, 'UnsafeJSONValue.uncheckedReal; UnsafeMutableJSONValue.uncheckedReal', V + ':204; ' + MV + ':208',
    [dI('AccessorChecks'), dP('HelperChecks'), tP('HelperTests')],
    UNCHK_ACC + 'runBuilderChecks compares the mutable accessor with unsafe_yyjson_get_real on real values. The immutable accessor is never compared against unsafe_yyjson_get_real by name: AccessorChecks only checks that its bit pattern equals the bits returned by unsafe_yyjson_get_uint. The unit test covers the mutable accessor only.')
row('unsafe_yyjson_get_num', PUBLIC, 'UnsafeJSONValue.double; UnsafeMutableJSONValue.double', V + ':173; ' + MV + ':177', [tP('ReadingTests')], CHK)
row('unsafe_yyjson_get_str', PUBLIC, 'UnsafeJSONValue.utf8; UnsafeMutableJSONValue.utf8', V + ':222; ' + MV + ':225', [dP('Support'), tP('ReadingTests')], CHK)
row('unsafe_yyjson_get_len', PUBLIC, 'UnsafeJSONValue.count; UnsafeMutableJSONValue.count', V + ':249; ' + MV + ':251', [dP('Support'), tP('ReadingTests')],
    'INFO: count is unchecked on any value type, like the C function.')
row('unsafe_yyjson_get_first', INTERNAL, 'UnsafeMutablePointer<RawValue>.first', CRV + ':134', None,
    'Raw first-child pointer of a container. Publicly only UnsafeJSONArray.first (Sources/TJSON/Values/UnsafeJSONArray.swift:79) and the iterators expose children; there is no equivalent for an object or for an arbitrary container value. No SPI shim; exercised indirectly by every traversal.')
row('unsafe_yyjson_get_next', INTERNAL, 'UnsafeMutablePointer<RawValue>.nextSibling', CRV + ':154', None,
    'Raw next-sibling pointer of a value. Publicly a sibling is only reachable by iterating the parent container; nothing takes a value and returns the next one. No SPI shim; exercised indirectly by every traversal.')
row('unsafe_yyjson_equals_strn', PUBLIC, 'UnsafeJSONValue.equals(utf8:); UnsafeMutableJSONValue.equals(utf8:)', V + ':267; ' + MV + ':269', [dI('AccessorChecks')],
    'INFO: the public method first checks that the value is a string (C compares length and bytes of any value, including raw). AccessorChecks compares it with the checked yyjson_equals_strn/yyjson_mut_equals_strn, never with the unsafe function; there is no unit test.')
row('unsafe_yyjson_equals_str', PUBLIC, 'UnsafeJSONValue.equals(_:); UnsafeMutableJSONValue.equals(_:)', V + ':257; ' + MV + ':259', [tP('MutableTests')],
    'INFO: the public method first checks that the value is a string (C compares length and bytes of any value, including raw).')
row('unsafe_yyjson_set_type', INTERNAL, 'UnsafeMutablePointer<RawMutableValue>.setType(_:_:)', CMV + ':115', None,
    'Retags a value while keeping its length bits; no public equivalent (public setters always rewrite the whole tag). No SPI shim.')
row('unsafe_yyjson_set_len', INTERNAL, 'UnsafeMutablePointer<RawMutableValue>.setLen(_:)', CRV + ':249', None,
    'Overwrites the length bits of a value; no public equivalent. No SPI shim.')
row('unsafe_yyjson_set_tag', INTERNAL, 'UnsafeMutablePointer<RawValue>.setTag(_:_:_:); UnsafeMutablePointer<RawMutableValue>.setTag(_:_:_:)', CRV + ':160; ' + CRV + ':244', None,
    'Writes an arbitrary type, subtype and length; no public equivalent (the public tag property is read-only). No SPI shim.')
row('unsafe_yyjson_inc_len', INTERNAL, 'UnsafeMutablePointer<RawMutableValue>.incLen()', CMV + ':120', None,
    'Increments the length bits of a container; only used inside the internal add/insert ports. No SPI shim.')
USET = 'INFO: the UnsafeMutableJSONValue setter is unchecked like the C function; the UnsafeJSONValue setter additionally refuses containers.'
row('unsafe_yyjson_set_raw', PUBLIC, 'UnsafeMutableJSONValue.set(rawUTF8NoCopy:); UnsafeJSONValue.set(rawUTF8NoCopy:)', MV + ':403; ' + VM + ':117', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_null', PUBLIC, 'UnsafeMutableJSONValue.setNull(); UnsafeJSONValue.setNull()', MV + ':318; ' + VM + ':20', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_bool', PUBLIC, 'UnsafeMutableJSONValue.set(_: Bool); UnsafeJSONValue.set(_: Bool)', MV + ':325; ' + VM + ':31', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_uint', PUBLIC, 'UnsafeMutableJSONValue.set(_: UInt64); UnsafeJSONValue.set(_: UInt64)', MV + ':332; ' + VM + ':42', [dP('MutWriteChecks'), tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_sint', PUBLIC, 'UnsafeMutableJSONValue.set(_: Int64); UnsafeJSONValue.set(_: Int64)', MV + ':339; ' + VM + ':54', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_fp_to_fixed', PUBLIC, 'UnsafeMutableJSONValue.setFixedPrecision(_:); UnsafeJSONValue.setFixedPrecision(_:)', MV + ':445; ' + VM + ':147', [dP('MutWriteChecks'), tP('ExtrasTests'), tP('MutableTests')],
    'INFO: both public methods first check that the value is a real number.')
row('unsafe_yyjson_set_fp_to_float', PUBLIC, 'UnsafeMutableJSONValue.setSinglePrecision(_:); UnsafeJSONValue.setSinglePrecision(_:)', MV + ':458; ' + VM + ':161', [dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: both public methods first check that the value is a real number.')
row('unsafe_yyjson_set_float', PUBLIC, 'UnsafeMutableJSONValue.set(_: Float); UnsafeJSONValue.set(_: Float)', MV + ':360; ' + VM + ':87', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_double', PUBLIC, 'UnsafeMutableJSONValue.set(_: Double); UnsafeJSONValue.set(_: Double)', MV + ':353; ' + VM + ':75', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_real', PUBLIC, 'UnsafeMutableJSONValue.set(_: Double); UnsafeJSONValue.set(_: Double)', MV + ':353; ' + VM + ':75', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_str_noesc', PUBLIC, 'UnsafeMutableJSONValue.setStringNeedsNoEscaping(_:); UnsafeJSONValue.setStringNeedsNoEscaping(_:)', MV + ':431; ' + VM + ':132', [dP('MutWriteChecks'), tP('ExtrasTests')],
    'INFO: both public methods first check that the value is a string.')
row('unsafe_yyjson_set_strn', PUBLIC, 'UnsafeMutableJSONValue.set(utf8NoCopy:); UnsafeJSONValue.set(utf8NoCopy:)', MV + ':370; ' + VM + ':102', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_str', PUBLIC, 'UnsafeMutableJSONValue.set(utf8NoCopy:); UnsafeJSONValue.set(utf8NoCopy:)', MV + ':370; ' + VM + ':102', [tP('ExtrasTests')],
    USET + ' Takes an explicit-length buffer instead of a NUL-terminated string.')
SETCTN_GAP = 'GAP: partial. C sets an arbitrary element count; the public method only produces an empty container (count 0). The general form is internal only (Sources/TJSON/Core/MutableValue.swift:%d). AccessorChecks compares the public method with %s (the checked function, on a value outside any container), never with the unsafe function; there is no unit test.'
row('unsafe_yyjson_set_arr', PUBLIC, 'UnsafeMutableJSONValue.setEmptyArray()', MV + ':411', [dI('AccessorChecks')], SETCTN_GAP % (206, 'yyjson_mut_set_arr'))
row('unsafe_yyjson_set_obj', PUBLIC, 'UnsafeMutableJSONValue.setEmptyObject()', MV + ':419', [dI('AccessorChecks')], SETCTN_GAP % (211, 'yyjson_mut_set_obj'))
row('unsafe_yyjson_equals', PUBLIC, 'UnsafeJSONValue.isEqual(to:)', VM + ':9', [dS('MiscChecks'), tP('ExtrasTests')],
    'INFO: the harness compares it with yyjson_equals, not with unsafe_yyjson_equals by name.')
row('unsafe_yyjson_str_pool_grow', INTERNAL, 'strPoolGrow(_:_:_:)', CMD + ':39', None,
    'Pool growth happens implicitly when strings are created; it cannot be invoked publicly. An SPI shim (spiStrPoolGrow) exists but the harness never calls it.')
row('unsafe_yyjson_val_pool_grow', INTERNAL, 'valPoolGrow(_:_:_:)', CMD + ':63', None,
    'Pool growth happens implicitly when values are created; it cannot be invoked publicly. An SPI shim (spiValPoolGrow) exists but the harness never calls it.')
row('unsafe_yyjson_mut_str_alc', INTERNAL, 'mutStrAlc(_:_:)', CMV + ':234', [dS('MutChecks')],
    'Allocates uninitialised string storage in the document pool; no public equivalent.')
row('unsafe_yyjson_mut_strncpy', INTERNAL, 'unsafeMutStrncpy(_:_:_:)', CMV + ':246', [dS('MutChecks')],
    'Copies bytes into the document pool and returns the pointer without creating a value; publicly a copy is only obtained together with a new value through makeString(utf8:) or makeRaw(_:).')
row('unsafe_yyjson_mut_val', INTERNAL, 'mutVal(_:_:)', CMV + ':254', [dS('MutChecks')],
    'Allocates a run of uninitialised values in the document pool; no public equivalent (every public creator initialises exactly one value).')
row('unsafe_yyjson_mut_equals', PUBLIC, 'UnsafeMutableJSONValue.isEqual(to:)', MV + ':279', [dS('MutChecks'), tP('MutableTests')])
UNCHK = 'INFO: reachable only through the checked public method, which gives the same result on valid input; the unchecked internal port (%s) has an SPI shim that the harness never calls, so it is only tested indirectly through the checked port.'
row('unsafe_yyjson_mut_obj_add', PUBLIC, 'UnsafeMutableJSONObject.add(key:value:)', MO + ':141', [dI('MutChecks'), tP('MutableTests')], UNCHK % 'unsafeMutObjAdd, Sources/TJSON/Core/MutableObject.swift:253')
row('unsafe_yyjson_mut_obj_remove', PUBLIC, 'UnsafeMutableJSONObject.removeValue(forUTF8Key:); UnsafeMutableJSONObject.removeValue(forKey: String)', MO + ':193; ' + MO + ':181', [dI('MutChecks'), dI('HelperChecks'), tP('HelperTests'), tM('MutableTests')],
    UNCHK % 'unsafeMutObjRemove, Sources/TJSON/Core/MutableObject.swift:268' + ' runAddHelperChecks compares removeValue(forUTF8Key:) with yyjson_mut_obj_remove_keyn.')
row('unsafe_yyjson_mut_obj_replace', PUBLIC, 'UnsafeMutableJSONObject.replace(key:value:)', MO + ':225', [dI('MutChecks')], UNCHK % 'unsafeMutObjReplace, Sources/TJSON/Core/MutableObject.swift:297')
row('unsafe_yyjson_mut_obj_rotate', PUBLIC, 'UnsafeMutableJSONObject.rotate(toStartAt:)', MO + ':270', [dI('MutChecks'), tM('MutableTests')], UNCHK % 'unsafeMutObjRotate, Sources/TJSON/Core/MutableObject.swift:319')
PI = [dI('PtrChecks'), tP('PointerPatchTests')]
PIH = [dI('PtrChecks'), dI('HelperChecks'), tP('HelperTests'), tP('PointerPatchTests')]
UPTR = ' runPointerWrapperChecks compares the UTF-8 overloads with the checked x function (yyjson_mut_ptr_%sx).'
row('unsafe_yyjson_ptr_getx', PUBLIC, 'UnsafeJSONValue.resolve(utf8Pointer:); UnsafeJSONValue.resolve(pointer:)', P + ':39; ' + P + ':17', PIH,
    [PERR, UNCHK % 'unsafePtrGetx, Sources/TJSON/Core/Pointer.swift:394' + ' runTypedPointerChecks compares resolve(utf8Pointer:) with the checked yyjson_ptr_getx.'])
row('unsafe_yyjson_mut_ptr_getx', PUBLIC, MGETX_SYM % (('UnsafeMutableJSONValue',) * 4 + ('MutableJSONValue',)), P + ':297; ' + P + ':164; ' + P + ':282; ' + PC + ':86', PIH,
    [PERR, CTX_INFO, UNCHK % 'unsafeMutPtrGetx, Sources/TJSON/Core/Pointer.swift:431' + UPTR % 'get'])
row('unsafe_yyjson_mut_ptr_putx', PUBLIC, 'UnsafeMutableJSONValue.add(_:atUTF8Pointer:in:createParents:context:); UnsafeMutableJSONValue.set(_:atUTF8Pointer:in:createParents:context:); UnsafeMutableJSONValue.add(_:atPointer:in:createParents:context:); UnsafeMutableJSONValue.set(_:atPointer:in:createParents:context:)',
    P + ':320; ' + P + ':345; ' + P + ':188; ' + P + ':217', PIH,
    [PERR, CTX_INFO, UNCHK % 'mutPtrPutx, Sources/TJSON/Core/Pointer.swift:478' + ' runPointerWrapperChecks compares the UTF-8 overloads with the checked x functions (yyjson_mut_ptr_addx and yyjson_mut_ptr_setx).'])
row('unsafe_yyjson_mut_ptr_replacex', PUBLIC, 'UnsafeMutableJSONValue.replace(atUTF8Pointer:with:context:); UnsafeMutableJSONValue.replace(atPointer:with:context:)', P + ':367; ' + P + ':243', PIH,
    [PERR, CTX_INFO, UNCHK % 'unsafeMutPtrReplacex, Sources/TJSON/Core/Pointer.swift:650' + UPTR % 'replace'])
row('unsafe_yyjson_mut_ptr_removex', PUBLIC, 'UnsafeMutableJSONValue.remove(atUTF8Pointer:context:); UnsafeMutableJSONValue.remove(atPointer:context:)', P + ':386; ' + P + ':263', PIH,
    [PERR, CTX_INFO, UNCHK % 'unsafeMutPtrRemovex, Sources/TJSON/Core/Pointer.swift:679' + UPTR % 'remove'])

# ---------------------------------------------------------------- typed pointer getters
TYPED = [
    ('bool', 'bool(atPointer:)', (50,), 1333, 'ptrGetBool', ''),
    ('uint', 'uint64(atPointer:)', (59,), 1343, 'ptrGetUInt', ''),
    ('sint', 'int64(atPointer:)', (68,), 1356, 'ptrGetSInt', ''),
    ('real', 'real(atPointer:)', (78,), 1369, 'ptrGetReal', ''),
    ('num', 'double(atPointer:)', (86,), 1379, 'ptrGetNum', ''),
    ('str', 'utf8(atPointer:); UnsafeJSONValue.string(atPointer:)', (103, 93), 1398, 'ptrGetStr', ' runTypedPointerChecks compares the bytes of utf8(atPointer:) and the String of string(atPointer:).'),
]
TYPED_INFO = 'INFO: returns an optional instead of a Bool plus an out-parameter. Immutable unsafe tier only, like C. The public method is implemented as value(atPointer:)?.accessor and does not call the dedicated internal port %s (Sources/TJSON/Core/Pointer.swift:%d), which is what the SPI test covers; runTypedPointerChecks compares the public method with the C function.'
for c, sym, lines, line, port, extra in TYPED:
    row('yyjson_ptr_get_' + c, PUBLIC, 'UnsafeJSONValue.' + sym, '; '.join('%s:%d' % (P, n) for n in lines), [dS('PtrChecks'), dP('HelperChecks'), tP('HelperTests')],
        [TYPED_INFO % (port, line) + extra, LIMSTR])

# ---------------------------------------------------------------- deprecated aliases
DEP = 'INFO: deprecated C alias of %s. The Swift alias getPointer(_:) is deprecated too (renamed to value(atPointer:)), exists on the unsafe tier only and forwards to value(atPointer:). runLegacyPointerChecks calls the deprecated C function and the Swift alias and compares both with the output of yyjson_ptr_get for pointers that are valid UTF-8 without NUL bytes. PtrChecks covers the internal port behind value(atPointer:) under the non-deprecated C name only.'
DEPN = ' The Swift alias takes a String only; explicit-length pointer bytes go through the non-deprecated value(atUTF8Pointer:) overloads.'
PL = [dP('LegacyChecks'), dI('PtrChecks'), tP('PointerPatchTests')]
row('yyjson_doc_get_pointer', PUBLIC, 'UnsafeJSONDocument.getPointer(_:); UnsafeJSONDocument.value(atPointer:); JSONDocument.value(atPointer:)', PD + ':20; ' + P + ':114', PL, DEP % 'yyjson_doc_ptr_get')
row('yyjson_doc_get_pointern', PUBLIC, 'UnsafeJSONDocument.getPointer(_:); UnsafeJSONDocument.value(atUTF8Pointer:); JSONDocument.value(atPointer:)', PD + ':20; ' + P + ':131', PL, DEP % 'yyjson_doc_ptr_getn' + DEPN)
row('yyjson_mut_doc_get_pointer', PUBLIC, 'UnsafeMutableJSONDocument.getPointer(_:); UnsafeMutableJSONDocument.value(atPointer:); MutableJSONDocument.value(atPointer:)', PD + ':44; ' + P + ':404', PL, DEP % 'yyjson_mut_doc_ptr_get')
row('yyjson_mut_doc_get_pointern', PUBLIC, 'UnsafeMutableJSONDocument.getPointer(_:); UnsafeMutableJSONDocument.value(atUTF8Pointer:context:); MutableJSONDocument.value(atPointer:)', PD + ':44; ' + P + ':535', PL, DEP % 'yyjson_mut_doc_ptr_getn' + DEPN)
row('yyjson_get_pointer', PUBLIC, 'UnsafeJSONValue.getPointer(_:); UnsafeJSONValue.value(atPointer:); JSONValue.value(atPointer:)', PD + ':8; ' + P + ':7', PL, DEP % 'yyjson_ptr_get')
row('yyjson_get_pointern', PUBLIC, 'UnsafeJSONValue.getPointer(_:); UnsafeJSONValue.value(atUTF8Pointer:); JSONValue.value(atPointer:)', PD + ':8; ' + P + ':30', PL, DEP % 'yyjson_ptr_getn' + DEPN)
row('yyjson_mut_get_pointer', PUBLIC, 'UnsafeMutableJSONValue.getPointer(_:); UnsafeMutableJSONValue.value(atPointer:); MutableJSONValue.value(atPointer:)', PD + ':32; ' + P + ':151', PL, DEP % 'yyjson_mut_ptr_get')
row('yyjson_mut_get_pointern', PUBLIC, 'UnsafeMutableJSONValue.getPointer(_:); UnsafeMutableJSONValue.value(atUTF8Pointer:context:); MutableJSONValue.value(atPointer:)', PD + ':32; ' + P + ':282', PL, DEP % 'yyjson_mut_ptr_getn' + DEPN)
UDEP = 'INFO: deprecated C alias of %s with %s discarded; reachable only through the checked public methods. The unchecked internal port (%s, Sources/TJSON/Core/Pointer.swift:%d) is not directly tested. runLegacyPointerChecks calls the C function (for pointers that start with a slash) and compares it with the output of yyjson_ptr_get, the same reference the Swift getPointer(_:) alias is compared with.'
PLI = [dI('LegacyChecks'), dI('PtrChecks'), tP('PointerPatchTests')]
row('unsafe_yyjson_get_pointer', PUBLIC, 'UnsafeJSONValue.getPointer(_:); UnsafeJSONValue.value(atUTF8Pointer:); UnsafeJSONValue.value(atPointer:)', PD + ':8; ' + P + ':30; ' + P + ':7', PLI,
    UDEP % ('unsafe_yyjson_ptr_getx', 'the error', 'unsafePtrGetx', 394))
row('unsafe_yyjson_mut_get_pointer', PUBLIC, 'UnsafeMutableJSONValue.getPointer(_:); UnsafeMutableJSONValue.value(atUTF8Pointer:context:); UnsafeMutableJSONValue.value(atPointer:)', PD + ':32; ' + P + ':282; ' + P + ':151', PLI,
    UDEP % ('unsafe_yyjson_mut_ptr_getx', 'ctx and err', 'unsafeMutPtrGetx', 431))

# ---------------------------------------------------------------- coverage added by AccessorChecks, HelperChecks and HelperTests
def also(name, tests, note=None):
    """Adds confirmed coverage to a row: harness entries go before the unit-test entries."""
    status, sym, loc, tested, notes = R[name]
    cur = [] if tested == 'none found' else tested.split('; ')
    for t in tests:
        if t not in cur:
            cur.append(t)
    cur = [t for t in cur if t.startswith('tjson-diff/')] + [t for t in cur if not t.startswith('tjson-diff/')]
    if note:
        notes = notes + ' | ' + note if notes else note
    R[name] = (status, sym, loc, '; '.join(cur), notes)


# The C function is called by name in AccessorChecks.swift and its result is compared with the public Swift symbol of the row.
ACC_IS = ('raw', 'null', 'true', 'false', 'bool', 'uint', 'sint', 'int', 'real', 'num', 'str', 'arr', 'obj', 'ctn')
ACC_GET = ('type', 'subtype', 'tag', 'type_desc', 'bool', 'uint', 'real', 'num', 'len', 'str', 'raw')
ACC_SET = ('raw', 'null', 'bool', 'uint', 'sint', 'int', 'float', 'double', 'real', 'fp_to_fixed', 'fp_to_float', 'str', 'strn', 'str_noesc')
for prefix in ('yyjson_', 'yyjson_mut_'):
    for c in ACC_IS:
        also(prefix + 'is_' + c, [dP('AccessorChecks')])
    for c in ACC_GET:
        also(prefix + 'get_' + c, [dP('AccessorChecks')])
    for c in ACC_SET:
        also(prefix + 'set_' + c, [dP('AccessorChecks')])
    also(prefix + 'equals_strn', [dP('AccessorChecks')])
    for c in ('arr_size', 'arr_get', 'arr_get_first', 'arr_get_last', 'arr_iter_with', 'arr_iter_has_next', 'arr_iter_next',
              'obj_size', 'obj_iter_with', 'obj_iter_has_next', 'obj_iter_next', 'obj_iter_get_val'):
        also(prefix + c, [dP('AccessorChecks')])
    RANGE = 'INFO: AccessorChecks never calls %s by name; the Swift accessor is compared with a model built from %sis_uint, %sis_sint and unsafe_yyjson_get_uint.'
    also(prefix + 'get_sint', [dI('AccessorChecks')], RANGE % (prefix + 'get_sint', prefix, prefix))
    also(prefix + 'get_int', [dI('AccessorChecks')], RANGE % (prefix + 'get_int', prefix, prefix))
also('yyjson_obj_getn', [dP('AccessorChecks')])
for c in ('strcpy', 'strncpy', 'arr', 'obj'):
    also('yyjson_mut_set_' + c, [dP('AccessorChecks')])
also('yyjson_mut_equals_str', [dI('AccessorChecks')], 'INFO: AccessorChecks compares equals(_:) with yyjson_mut_equals_strn, never with yyjson_mut_equals_str by name.')
also('yyjson_doc_mut_copy', [dP('AccessorChecks')])

# The C function is called by name in HelperChecks.swift and its result is compared with the public Swift symbol of the row.
for c, _syms, _lines, _managed, _extra in OBJ_ADD:
    also('yyjson_mut_obj_add_' + c, [dP('HelperChecks')])
for c in ('null', 'true', 'false', 'bool', 'uint', 'sint', 'int', 'float', 'double', 'real', 'str', 'strn', 'strcpy', 'strncpy', 'arr', 'obj', 'val'):
    also('yyjson_mut_arr_add_' + c, [dP('HelperChecks')])
for n in ('yyjson_mut_obj_getn', 'yyjson_mut_obj_iter_getn', 'yyjson_mut_obj_rename_keyn', 'yyjson_mut_obj_remove_keyn', 'yyjson_mut_obj_remove',
          'yyjson_mut_arr_with_strn', 'yyjson_mut_arr_with_strncpy', 'yyjson_mut_obj_with_str', 'yyjson_mut_rawncpy', 'yyjson_mut_set_strncpy', 'yyjson_mut_str'):
    also(n, [dP('HelperChecks')])
also('yyjson_mut_get_tag', [tP('HelperTests')])

# unsafe_ functions whose Swift symbol is compared in AccessorChecks.swift against the checked C function of the same name.
UNSAFE_VIA = 'INFO: AccessorChecks compares the Swift symbol with the checked functions (yyjson_%s and yyjson_mut_%s), never with the unsafe function by name.'
for c in ACC_IS:
    also('unsafe_yyjson_is_' + c, [dI('AccessorChecks')], UNSAFE_VIA % ('is_' + c, 'is_' + c))
for c in ('type', 'subtype', 'tag', 'raw', 'bool', 'num', 'str', 'len'):
    also('unsafe_yyjson_get_' + c, [dI('AccessorChecks')], UNSAFE_VIA % ('get_' + c, 'get_' + c))
for c in ('raw', 'null', 'bool', 'uint', 'sint', 'fp_to_fixed', 'fp_to_float', 'float', 'double', 'real', 'str_noesc', 'strn', 'str'):
    also('unsafe_yyjson_set_' + c, [dI('AccessorChecks')], UNSAFE_VIA % ('set_' + c, 'set_' + c))

missing = [n for n in names if n not in R]
assert not missing, missing
assert len(R) == 413, len(R)

with open(OUT + 'audit.tsv', 'w') as f:
    f.write('c_name\tstatus\tswift_symbol\tswift_location\ttested_by\tnotes\n')
    for n in names:
        cells = (n,) + R[n]
        for c in cells:
            assert '\t' not in c and '\n' not in c, n
        f.write('\t'.join(cells) + '\n')

# ================================================================ constants
C = []


def const(name, status, sym='-', loc='-', notes=''):
    assert all(name != c[0] for c in C), name
    for cell in (name, status, sym, loc, notes):
        assert '\t' not in cell and '\n' not in cell, name
    C.append((name, status, sym, loc, notes))


TY = S + 'Values/JSONType.swift'
RO = S + 'Reading/JSONReadOptions.swift'
RE = S + 'Reading/JSONReadError.swift'
WO = S + 'Writing/JSONWriteOptions.swift'
WE = S + 'Writing/JSONWriteError.swift'
PE = S + 'Pointers/JSONPointerError.swift'
PAE = S + 'Patching/JSONPatchError.swift'
CRMD = S + 'Core/RawMutableDocument.swift'
CNW = S + 'Core/NumberWriter.swift'

CFG = 'Compile-time C configuration macro; the Swift package has no build setting for it. '
const('YYJSON_DISABLE_READER', NA, notes=CFG + 'The reader is always built.')
const('YYJSON_DISABLE_WRITER', NA, notes=CFG + 'The writer is always built.')
const('YYJSON_DISABLE_INCR_READER', NA, notes=CFG + 'The incremental reader is always built.')
const('YYJSON_DISABLE_FILE', NA, notes=CFG + 'File and stream APIs are always built.')
const('YYJSON_DISABLE_UTILS', NA, notes=CFG + 'Pointer, patch and merge-patch are always built.')
const('YYJSON_DISABLE_FAST_FP_CONV', NA, notes=CFG + 'Only the built-in fast floating-point conversion exists.')
const('YYJSON_DISABLE_NON_STANDARD', NA, notes=CFG + 'Non-standard features are always available behind read and write options.')
const('YYJSON_DISABLE_UTF8_VALIDATION', NA, notes=CFG + 'UTF-8 validation cannot be compiled out.')
const('YYJSON_READER_DEPTH_LIMIT', NA, notes=CFG + 'The port behaves like the C default of 0 (no limit): rcDepth (Sources/TJSON/Core/ReaderSupport.swift:49) is defined but never produced.')
const('YYJSON_WRITER_DEPTH_LIMIT', NA, notes=CFG + 'The port behaves like the C default of 0 (no limit): wcDepth (Sources/TJSON/Core/Writer.swift:23) is defined but never produced.')
const('YYJSON_FREESTANDING', NA, notes=CFG + 'The port always uses the platform C library for allocation and files.')

VER = 'Member of the public YYJSONVersion enum (:2). runVersionChecks compares it with the C macro; unit-tested in ExtrasTests. C value: %s.'
const('YYJSON_VERSION_MAJOR', PUBLIC, 'YYJSONVersion.major', YV + ':5', VER % '0' + ' Typed Int.')
const('YYJSON_VERSION_MINOR', PUBLIC, 'YYJSONVersion.minor', YV + ':8', VER % '13' + ' Typed Int.')
const('YYJSON_VERSION_PATCH', PUBLIC, 'YYJSONVersion.patch', YV + ':11', VER % '0' + ' Typed Int.')
const('YYJSON_VERSION_HEX', PUBLIC, 'YYJSONVersion.hex', YV + ':15', VER % '0x000D00' + ' Typed UInt32, like the return value of yyjson_version().')
const('YYJSON_VERSION_STRING', PUBLIC, 'YYJSONVersion.string', YV + ':18', VER % '"0.13.0"')

const('yyjson_type', PUBLIC, 'JSONType', TY + ':3', 'Swift enum instead of a uint8_t typedef.')
const('YYJSON_TYPE_NONE', PUBLIC, 'JSONType.invalid', TY + ':6', 'Named invalid rather than none.')
const('YYJSON_TYPE_RAW', PUBLIC, 'JSONType.raw', TY + ':9')
const('YYJSON_TYPE_NULL', PUBLIC, 'JSONType.null', TY + ':12')
const('YYJSON_TYPE_BOOL', PUBLIC, 'JSONType.bool', TY + ':15')
const('YYJSON_TYPE_NUM', PUBLIC, 'JSONType.number', TY + ':18')
const('YYJSON_TYPE_STR', PUBLIC, 'JSONType.string', TY + ':21')
const('YYJSON_TYPE_ARR', PUBLIC, 'JSONType.array', TY + ':24')
const('YYJSON_TYPE_OBJ', PUBLIC, 'JSONType.object', TY + ':27')
const('yyjson_subtype', PUBLIC, 'JSONSubtype', TY + ':32', 'Swift struct with static members (several C subtypes share a raw value).')
const('YYJSON_SUBTYPE_NONE', PUBLIC, 'JSONSubtype.none', TY + ':45')
const('YYJSON_SUBTYPE_FALSE', PUBLIC, 'JSONSubtype.false', TY + ':48')
const('YYJSON_SUBTYPE_TRUE', PUBLIC, 'JSONSubtype.true', TY + ':51')
const('YYJSON_SUBTYPE_UINT', PUBLIC, 'JSONSubtype.unsignedInteger', TY + ':54')
const('YYJSON_SUBTYPE_SINT', PUBLIC, 'JSONSubtype.signedInteger', TY + ':57')
const('YYJSON_SUBTYPE_REAL', PUBLIC, 'JSONSubtype.real', TY + ':60')
const('YYJSON_SUBTYPE_NOESC', PUBLIC, 'JSONSubtype.noEscape', TY + ':63')
MASK = 'Member of the public JSONTag enum (:70), which decodes the byte returned by the public tag property; the internal %s (Sources/TJSON/Core/RawValue.swift:%d) has the same value. Unit-tested in HelperTests. '
MASK_C = MASK + 'runTagConstantChecks does not read the C macro; it checks the constant against %s for every tag byte.'
BITC = MASK + 'Typed Int (C: uint8_t). runTagConstantChecks does not read the C macro; it only checks that the count equals the number of bits set in %s.'
const('YYJSON_TYPE_MASK', PUBLIC, 'JSONTag.typeMask', TY + ':73', MASK_C % ('typeMask', 59, 'yyjson_mut_get_type'))
const('YYJSON_TYPE_BIT', PUBLIC, 'JSONTag.typeBitCount', TY + ':76', BITC % ('typeBit', 60, 'JSONTag.typeMask'))
const('YYJSON_SUBTYPE_MASK', PUBLIC, 'JSONTag.subtypeMask', TY + ':79', MASK_C % ('subtypeMask', 61, 'yyjson_mut_get_subtype'))
const('YYJSON_SUBTYPE_BIT', PUBLIC, 'JSONTag.subtypeBitCount', TY + ':82', BITC % ('subtypeBit', 62, 'JSONTag.subtypeMask'))
const('YYJSON_RESERVED_MASK', PUBLIC, 'JSONTag.reservedMask', TY + ':85', MASK % ('reservedMask', 63) + 'runTagConstantChecks does not read the C macro; it only checks that the three masks are disjoint and together equal JSONTag.mask.')
const('YYJSON_RESERVED_BIT', PUBLIC, 'JSONTag.reservedBitCount', TY + ':88', 'Member of the public JSONTag enum (:70); there is no internal counterpart. Typed Int (C: uint8_t). Unit-tested in HelperTests. runTagConstantChecks does not read the C macro; it only checks that the count equals the number of bits set in JSONTag.reservedMask.')
const('YYJSON_TAG_MASK', PUBLIC, 'JSONTag.mask', TY + ':91', MASK_C % ('tagMask', 64, 'yyjson_mut_get_tag'))
const('YYJSON_TAG_BIT', PUBLIC, 'JSONTag.bitCount', TY + ':94', MASK % ('tagBit', 65) + 'Typed Int (C: uint8_t). runTagConstantChecks does not read the C macro; it checks that shifting a tag word right by the constant gives yyjson_mut_get_len.')
const('YYJSON_PADDING_SIZE', PUBLIC, 'UnsafeJSONDocument.paddingSize', RD + ':71')

const('yyjson_alc', PUBLIC, 'JSONAllocator', AL + ':20', 'Fields malloc, realloc, free and ctx are the public properties malloc (:51), realloc (:54), free (:57) and context (:60).')
const('yyjson_doc', PUBLIC, 'UnsafeJSONDocument; JSONDocument', RD + ':8', 'Opaque handle. The C struct fields are reachable only as root, readSize and valueCount; alc and str_pool are internal (RawDocument, Sources/TJSON/Core/RawValue.swift:32).')
const('yyjson_val', PUBLIC, 'UnsafeJSONValue; JSONValue', V + ':8', 'Opaque handle. The tag and uni fields are internal (RawValue, Sources/TJSON/Core/RawValue.swift:16); only the low tag byte is public.')
const('yyjson_val_uni', INTERNAL, 'RawValue.uni', CRV + ':18', 'The payload union is stored as a UInt64 inside the internal RawValue; there is no public union type. Its contents are reachable through the typed accessors.')
const('yyjson_mut_doc', PUBLIC, 'UnsafeMutableJSONDocument; MutableJSONDocument', MD + ':11', 'Opaque handle. Only root is reachable; alc, str_pool and val_pool are internal (RawMutableDocument, Sources/TJSON/Core/RawMutableDocument.swift:32).')
const('yyjson_mut_val', PUBLIC, 'UnsafeMutableJSONValue; MutableJSONValue', MV + ':12', 'Opaque handle. The tag, uni and next fields are internal (RawMutableValue, Sources/TJSON/Core/RawValue.swift:22).')
const('yyjson_str_chunk', INTERNAL, 'RawStrChunk', CRMD + ':2', 'Mutable-document string pool internals; not public.')
const('yyjson_str_pool', INTERNAL, 'RawStrPool', CRMD + ':8', 'Mutable-document string pool internals; not public.')
const('yyjson_val_chunk', INTERNAL, 'RawValChunk', CRMD + ':17', 'Mutable-document value pool internals; not public.')
const('yyjson_val_pool', INTERNAL, 'RawValPool', CRMD + ':23', 'Mutable-document value pool internals; not public.')

const('yyjson_read_flag', PUBLIC, 'JSONReadOptions', RO + ':7', 'OptionSet with a public rawValue using the C bit values.')
const('YYJSON_READ_NOFLAG', PUBLIC, 'JSONReadOptions() / []', RO + ':7', 'The empty option set; no named constant.')
const('YYJSON_READ_INSITU', PUBLIC, 'UnsafeJSONDocument.read(inPlace:count:options:allocator:); UnsafeJSONIncrementalReader.make(inPlace:count:options:allocator:); maximumMemoryUsage(forInputLength:options:inPlace:)', RD + ':52', 'GAP: no named option. The behaviour is selected by the inPlace API variants; the raw bit is masked off by read(_:) and forced on by read(inPlace:). Unsafe tier only.')
const('YYJSON_READ_STOP_WHEN_DONE', PUBLIC, 'JSONReadOptions.stopWhenDone', RO + ':23')
const('YYJSON_READ_ALLOW_TRAILING_COMMAS', PUBLIC, 'JSONReadOptions.allowTrailingCommas', RO + ':26')
const('YYJSON_READ_ALLOW_COMMENTS', PUBLIC, 'JSONReadOptions.allowComments', RO + ':29')
const('YYJSON_READ_ALLOW_INF_AND_NAN', PUBLIC, 'JSONReadOptions.allowInfAndNaN', RO + ':32')
const('YYJSON_READ_NUMBER_AS_RAW', PUBLIC, 'JSONReadOptions.numberAsRaw', RO + ':38')
const('YYJSON_READ_ALLOW_INVALID_UNICODE', PUBLIC, 'JSONReadOptions.allowInvalidUnicode', RO + ':44')
const('YYJSON_READ_BIGNUM_AS_RAW', PUBLIC, 'JSONReadOptions.bignumAsRaw', RO + ':51')
const('YYJSON_READ_ALLOW_BOM', PUBLIC, 'JSONReadOptions.allowBOM', RO + ':54')
const('YYJSON_READ_ALLOW_EXT_NUMBER', PUBLIC, 'JSONReadOptions.allowExtendedNumbers', RO + ':58')
const('YYJSON_READ_ALLOW_EXT_ESCAPE', PUBLIC, 'JSONReadOptions.allowExtendedEscapes', RO + ':62')
const('YYJSON_READ_ALLOW_EXT_WHITESPACE', PUBLIC, 'JSONReadOptions.allowExtendedWhitespace', RO + ':66')
const('YYJSON_READ_ALLOW_SINGLE_QUOTED_STR', PUBLIC, 'JSONReadOptions.allowSingleQuotedStrings', RO + ':69')
const('YYJSON_READ_ALLOW_UNQUOTED_KEY', PUBLIC, 'JSONReadOptions.allowUnquotedKeys', RO + ':75')
const('YYJSON_READ_ALLOW_UNESCAPED_CTRL', PUBLIC, 'JSONReadOptions.allowUnescapedControlCharacters', RO + ':78')
const('YYJSON_READ_JSON5', PUBLIC, 'JSONReadOptions.json5', RO + ':85')

const('yyjson_read_code', PUBLIC, 'JSONReadError.Code', RE + ':5')
const('YYJSON_READ_SUCCESS', NA, notes='Success is the absence of a thrown error; there is no public success code.')
const('YYJSON_READ_ERROR_INVALID_PARAMETER', PUBLIC, 'JSONReadError.Code.invalidParameter', RE + ':8')
const('YYJSON_READ_ERROR_MEMORY_ALLOCATION', PUBLIC, 'JSONReadError.Code.memoryAllocation', RE + ':11')
const('YYJSON_READ_ERROR_EMPTY_CONTENT', PUBLIC, 'JSONReadError.Code.emptyContent', RE + ':14')
const('YYJSON_READ_ERROR_UNEXPECTED_CONTENT', PUBLIC, 'JSONReadError.Code.unexpectedContent', RE + ':17')
const('YYJSON_READ_ERROR_UNEXPECTED_END', PUBLIC, 'JSONReadError.Code.unexpectedEnd', RE + ':20')
const('YYJSON_READ_ERROR_UNEXPECTED_CHARACTER', PUBLIC, 'JSONReadError.Code.unexpectedCharacter', RE + ':23')
const('YYJSON_READ_ERROR_JSON_STRUCTURE', PUBLIC, 'JSONReadError.Code.jsonStructure', RE + ':26')
const('YYJSON_READ_ERROR_INVALID_COMMENT', PUBLIC, 'JSONReadError.Code.invalidComment', RE + ':29')
const('YYJSON_READ_ERROR_INVALID_NUMBER', PUBLIC, 'JSONReadError.Code.invalidNumber', RE + ':32')
const('YYJSON_READ_ERROR_INVALID_STRING', PUBLIC, 'JSONReadError.Code.invalidString', RE + ':35')
const('YYJSON_READ_ERROR_LITERAL', PUBLIC, 'JSONReadError.Code.literal', RE + ':38')
const('YYJSON_READ_ERROR_FILE_OPEN', PUBLIC, 'JSONReadError.Code.fileOpen', RE + ':41')
const('YYJSON_READ_ERROR_FILE_READ', PUBLIC, 'JSONReadError.Code.fileRead', RE + ':44')
const('YYJSON_READ_ERROR_MORE', PUBLIC, 'JSONReadError.Code.more', RE + ':47', 'GAP: the case exists but is never thrown by public API; both incremental readers report it as a nil return.')
const('YYJSON_READ_ERROR_DEPTH', PUBLIC, 'JSONReadError.Code.depth', RE + ':50', 'GAP: the case exists but is never produced; the port has no reader depth limit (same as the C default build).')
const('yyjson_read_err', PUBLIC, 'JSONReadError', RE + ':2', 'code (:54), msg as message (:57), pos as position (:60).')
const('yyjson_incr_state', PUBLIC, 'UnsafeJSONIncrementalReader; JSONIncrementalReader', RI + ':9', 'Opaque handle, as in C.')

const('yyjson_write_flag', PUBLIC, 'JSONWriteOptions', WO + ':7', 'OptionSet with a public rawValue using the C bit values.')
const('YYJSON_WRITE_NOFLAG', PUBLIC, 'JSONWriteOptions() / []', WO + ':7', 'The empty option set; no named constant.')
const('YYJSON_WRITE_PRETTY', PUBLIC, 'JSONWriteOptions.pretty', WO + ':20')
const('YYJSON_WRITE_ESCAPE_UNICODE', PUBLIC, 'JSONWriteOptions.escapeUnicode', WO + ':23')
const('YYJSON_WRITE_ESCAPE_SLASHES', PUBLIC, 'JSONWriteOptions.escapeSlashes', WO + ':26')
const('YYJSON_WRITE_ALLOW_INF_AND_NAN', PUBLIC, 'JSONWriteOptions.allowInfAndNaN', WO + ':31')
const('YYJSON_WRITE_INF_AND_NAN_AS_NULL', PUBLIC, 'JSONWriteOptions.infAndNaNAsNull', WO + ':36')
const('YYJSON_WRITE_ALLOW_INVALID_UNICODE', PUBLIC, 'JSONWriteOptions.allowInvalidUnicode', WO + ':42')
const('YYJSON_WRITE_PRETTY_TWO_SPACES', PUBLIC, 'JSONWriteOptions.prettyTwoSpaces', WO + ':47')
const('YYJSON_WRITE_NEWLINE_AT_END', PUBLIC, 'JSONWriteOptions.newlineAtEnd', WO + ':50')
const('YYJSON_WRITE_LOWERCASE_HEX', PUBLIC, 'JSONWriteOptions.lowercaseHex', WO + ':53')
const('YYJSON_WRITE_PRETTY_TABS', PUBLIC, 'JSONWriteOptions.prettyTabs', WO + ':58')
const('YYJSON_WRITE_TRAILING_COMMAS', PUBLIC, 'JSONWriteOptions.trailingCommas', WO + ':63')
FPB = 'Typed Int. The internal %s (Sources/TJSON/Core/NumberWriter.swift:%d) has the same value. runTagConstantChecks compares the public constant with the C macro; unit-tested in HelperTests.'
const('YYJSON_WRITE_FP_FLAG_BITS', PUBLIC, 'JSONWriteOptions.realNumberFormatBitCount', WO + ':72', FPB % ('writeFPFlagBits', 13))
const('YYJSON_WRITE_FP_PREC_BITS', PUBLIC, 'JSONWriteOptions.fixedPrecisionBitCount', WO + ':76', FPB % ('writeFPPrecBits', 14))
const('YYJSON_WRITE_FP_TO_FIXED', PUBLIC, 'JSONWriteOptions.fixedPrecision(_:)', WO + ':86', 'Function-like macro mapped to a static function.')
const('YYJSON_WRITE_FP_TO_FLOAT', PUBLIC, 'JSONWriteOptions.singlePrecision', WO + ':69')

const('yyjson_write_code', PUBLIC, 'JSONWriteError.Code', WE + ':5')
const('YYJSON_WRITE_SUCCESS', NA, notes='Success is the absence of a thrown error; there is no public success code.')
const('YYJSON_WRITE_ERROR_INVALID_PARAMETER', PUBLIC, 'JSONWriteError.Code.invalidParameter', WE + ':8')
const('YYJSON_WRITE_ERROR_MEMORY_ALLOCATION', PUBLIC, 'JSONWriteError.Code.memoryAllocation', WE + ':11')
const('YYJSON_WRITE_ERROR_INVALID_VALUE_TYPE', PUBLIC, 'JSONWriteError.Code.invalidValueType', WE + ':14')
const('YYJSON_WRITE_ERROR_NAN_OR_INF', PUBLIC, 'JSONWriteError.Code.nanOrInf', WE + ':17')
const('YYJSON_WRITE_ERROR_FILE_OPEN', PUBLIC, 'JSONWriteError.Code.fileOpen', WE + ':20')
const('YYJSON_WRITE_ERROR_FILE_WRITE', PUBLIC, 'JSONWriteError.Code.fileWrite', WE + ':23')
const('YYJSON_WRITE_ERROR_INVALID_STRING', PUBLIC, 'JSONWriteError.Code.invalidString', WE + ':26')
const('YYJSON_WRITE_ERROR_DEPTH', PUBLIC, 'JSONWriteError.Code.depth', WE + ':29', 'GAP: the case exists but is never produced; the port has no writer depth limit (same as the C default build).')
const('yyjson_write_err', PUBLIC, 'JSONWriteError', WE + ':2', 'code and msg (as message).')

ITF = 'The C struct fields (idx, max, cur and the container) are not public; use next() and hasNext.'
const('yyjson_arr_iter', PUBLIC, 'UnsafeJSONArray.Iterator; JSONArray.Iterator', VA + ':17', ITF)
const('yyjson_arr_foreach', PUBLIC, 'for element in array (UnsafeJSONArray: Sequence)', VA + ':5', 'Macro mapped to Sequence conformance; the index the macro provides comes from enumerated().')
const('yyjson_obj_iter', PUBLIC, 'UnsafeJSONObject.Iterator; JSONObject.Iterator', VO + ':20', ITF)
const('yyjson_obj_foreach', PUBLIC, 'for (key, value) in object (UnsafeJSONObject: Sequence)', VO + ':5', 'Macro mapped to Sequence conformance.')
const('yyjson_mut_arr_iter', PUBLIC, 'UnsafeMutableJSONArray.Iterator; MutableJSONArray.Iterator', MA + ':20', ITF + ' Removal during iteration (removeCurrent()) exists on the unsafe-tier iterator only.')
const('yyjson_mut_arr_foreach', PUBLIC, 'for element in array (UnsafeMutableJSONArray: Sequence)', MA + ':6', 'Macro mapped to Sequence conformance.')
const('yyjson_mut_obj_iter', PUBLIC, 'UnsafeMutableJSONObject.Iterator; MutableJSONObject.Iterator', MO + ':23', ITF + ' Removal during iteration (removeCurrent()) exists on the unsafe-tier iterator only.')
const('yyjson_mut_obj_foreach', PUBLIC, 'for (key, value) in object (UnsafeMutableJSONObject: Sequence)', MO + ':6', 'Macro mapped to Sequence conformance.')

const('yyjson_ptr_code', PUBLIC, 'JSONPointerError.Code', PE + ':5')
const('YYJSON_PTR_ERR_NONE', NA, notes='Success is the absence of a thrown error; there is no public success code.')
const('YYJSON_PTR_ERR_PARAMETER', PUBLIC, 'JSONPointerError.Code.invalidParameter', PE + ':8')
const('YYJSON_PTR_ERR_SYNTAX', PUBLIC, 'JSONPointerError.Code.syntax', PE + ':11')
const('YYJSON_PTR_ERR_RESOLVE', PUBLIC, 'JSONPointerError.Code.resolve', PE + ':14')
const('YYJSON_PTR_ERR_NULL_ROOT', PUBLIC, 'JSONPointerError.Code.nullRoot', PE + ':17')
const('YYJSON_PTR_ERR_SET_ROOT', PUBLIC, 'JSONPointerError.Code.setRoot', PE + ':20')
const('YYJSON_PTR_ERR_MEMORY_ALLOCATION', PUBLIC, 'JSONPointerError.Code.memoryAllocation', PE + ':23')
const('yyjson_ptr_err', PUBLIC, 'JSONPointerError', PE + ':2', 'code, msg (as message) and pos (as position).')
const('yyjson_ptr_ctx', PUBLIC, 'UnsafeJSONPointerContext', PC + ':7', 'ctn is container (:21), pre is previous (:31) and old is removed (:37), all read-only. Unsafe tier only. It is filled by every mutable pointer method that takes the optional context: parameter (value, resolve, add, set, replace and remove, at value and document level).')

const('yyjson_patch_code', PUBLIC, 'JSONPatchError.Code', PAE + ':5')
const('YYJSON_PATCH_SUCCESS', NA, notes='Success is the absence of a thrown error; there is no public success code.')
const('YYJSON_PATCH_ERROR_INVALID_PARAMETER', PUBLIC, 'JSONPatchError.Code.invalidParameter', PAE + ':8')
const('YYJSON_PATCH_ERROR_MEMORY_ALLOCATION', PUBLIC, 'JSONPatchError.Code.memoryAllocation', PAE + ':11')
const('YYJSON_PATCH_ERROR_INVALID_OPERATION', PUBLIC, 'JSONPatchError.Code.invalidOperation', PAE + ':14')
const('YYJSON_PATCH_ERROR_MISSING_KEY', PUBLIC, 'JSONPatchError.Code.missingKey', PAE + ':17')
const('YYJSON_PATCH_ERROR_INVALID_MEMBER', PUBLIC, 'JSONPatchError.Code.invalidMember', PAE + ':20')
const('YYJSON_PATCH_ERROR_EQUAL', PUBLIC, 'JSONPatchError.Code.equal', PAE + ':23')
const('YYJSON_PATCH_ERROR_POINTER', PUBLIC, 'JSONPatchError.Code.pointer', PAE + ':26')
const('yyjson_patch_err', PUBLIC, 'JSONPatchError', PAE + ':2', 'code, idx as operationIndex (:33), msg as message (:36), ptr as pointerError (:39).')

with open(OUT + 'constants.tsv', 'w') as f:
    f.write('c_name\tstatus\tswift_symbol\tswift_location\tnotes\n')
    for c in C:
        f.write('\t'.join(c) + '\n')

print('audit rows', len(R), collections.Counter(v[0] for v in R.values()))
print('constant rows', len(C), collections.Counter(c[1] for c in C))
