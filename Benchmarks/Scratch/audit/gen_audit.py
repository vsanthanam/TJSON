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
W = S + 'Writing/UnsafeJSONValue+Writing.swift'
WF = S + 'Writing/JSONFileStreamWriting.swift'
RD = S + 'Reading/UnsafeJSONDocument.swift'
RF = S + 'Reading/JSONFileStream.swift'
RN = S + 'Reading/JSONNumber.swift'
RL = S + 'Reading/JSONTextLocation.swift'
RI = S + 'Reading/UnsafeJSONIncrementalReader.swift'
P = S + 'Pointers/JSONPointer.swift'
PC = S + 'Pointers/UnsafeJSONPointerContext.swift'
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
row('yyjson_version', MISSING, notes='No version function or constant exists anywhere in Sources/TJSON (searched for version, 0x000D00 and 0.13.0).')

# ---------------------------------------------------------------- allocators
row('yyjson_alc_pool_init', PUBLIC, 'JSONAllocator.pool(buffer:)', AL + ':76',
    [tP('ExtrasTests'), tP('ReadingTests')],
    'INFO: returns an optional allocator instead of bool + out-param. Never compared against the C pool allocator in tjson-diff.')
row('yyjson_alc_dyn_new', PUBLIC, 'JSONAllocator.makeDynamic()', AL + ':88', None,
    'GAP: no test of any kind. Returns a by-value copy of the heap-allocated allocator header rather than the pointer C returns.')
row('yyjson_alc_dyn_free', PUBLIC, 'JSONAllocator.destroyDynamic(_:)', AL + ':97', None,
    'GAP: no test of any kind. Recovers the heap header as context - MemoryLayout<JSONAllocator>.stride, so passing any allocator with a non-nil context that did not come from makeDynamic() is undefined behaviour (C takes the typed pointer).')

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
row('yyjson_write_opts', PUBLIC, 'UnsafeJSONDocument.write(options:allocator:); UnsafeJSONDocument.jsonString(options:); JSONDocument.jsonString(options:)', W + ':107',
    [dP('WriteChecks'), tP('WritingTests')])
row('yyjson_write_file', PUBLIC, 'UnsafeJSONDocument.write(toFile:options:allocator:); JSONDocument.write(toFile:options:)', W + ':134',
    [tP('ExtrasTests'), tP('WritingTests')],
    'INFO: file output is never compared against C (no differential test, no SPI shim for writeFile).')
row('yyjson_write_fp', PUBLIC, 'UnsafeJSONDocument.write(to:options:allocator:)', WF + ':33',
    [tP('ExtrasTests')],
    'INFO: unsafe tier only; stream output is never compared against C.')
row('yyjson_write_buf', PUBLIC, 'UnsafeJSONDocument.write(into:options:)', W + ':121',
    [dP('WriteChecks'), tP('WritingTests')],
    'INFO: throws JSONWriteError instead of returning 0.')
row('yyjson_write', PUBLIC, 'UnsafeJSONDocument.write(options:allocator:); UnsafeJSONDocument.jsonString(options:)', W + ':107',
    [dP('WriteChecks'), tP('WritingTests')],
    'INFO: same Swift entry point as yyjson_write_opts; the harness calls yyjson_write_opts on the C side.')
row('yyjson_mut_write_opts', PUBLIC, 'UnsafeMutableJSONDocument.write(options:allocator:); MutableJSONDocument.jsonString(options:)', MW + ':102',
    [dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_write_file', PUBLIC, 'UnsafeMutableJSONDocument.write(toFile:options:allocator:); MutableJSONDocument.write(toFile:options:)', MW + ':134',
    [tP('ExtrasTests')],
    'INFO: file output is never compared against C.')
row('yyjson_mut_write_fp', PUBLIC, 'UnsafeMutableJSONDocument.write(to:options:allocator:)', WF + ':74',
    [tP('ExtrasTests')],
    'INFO: unsafe tier only; stream output is never compared against C.')
row('yyjson_mut_write_buf', PUBLIC, 'UnsafeMutableJSONDocument.write(into:options:)', MW + ':116',
    [dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: throws JSONWriteError instead of returning 0.')
row('yyjson_mut_write', PUBLIC, 'UnsafeMutableJSONDocument.write(options:allocator:); UnsafeMutableJSONDocument.jsonString(options:)', MW + ':102',
    [dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: same Swift entry point as yyjson_mut_write_opts; the C-side yyjson_mut_write in MiscChecks is only a fixture.')
row('yyjson_val_write_opts', PUBLIC, 'UnsafeJSONValue.write(options:allocator:); JSONValue.jsonString(options:)', W + ':11',
    [dP('WriteChecks'), tP('WritingTests')],
    'INFO: the harness reaches it through UnsafeJSONDocument.write(options:), which forwards to the root value; yyjson_val_write_opts is never called by name on the C side.')
row('yyjson_val_write_file', PUBLIC, 'UnsafeJSONValue.write(toFile:options:allocator:); JSONValue.write(toFile:options:)', W + ':48',
    [tP('ExtrasTests'), tP('WritingTests')],
    'INFO: exercised through the document wrappers; file output is never compared against C.')
row('yyjson_val_write_fp', PUBLIC, 'UnsafeJSONValue.write(to:options:allocator:)', WF + ':11',
    [tP('ExtrasTests')],
    'INFO: unsafe tier only; stream output is never compared against C.')
row('yyjson_val_write_buf', PUBLIC, 'UnsafeJSONValue.write(into:options:)', W + ':30',
    [dP('WriteChecks'), tP('WritingTests')],
    'INFO: exercised through UnsafeJSONDocument.write(into:), which forwards to the root value.')
row('yyjson_val_write', PUBLIC, 'UnsafeJSONValue.write(options:allocator:); UnsafeJSONValue.jsonString(options:)', W + ':11',
    [dP('WriteChecks'), tP('WritingTests')],
    'INFO: same Swift entry point as yyjson_val_write_opts.')
row('yyjson_mut_val_write_opts', PUBLIC, 'UnsafeMutableJSONValue.write(options:allocator:); MutableJSONValue.jsonString(options:)', MW + ':11',
    [dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_val_write_file', PUBLIC, 'UnsafeMutableJSONValue.write(toFile:options:allocator:); MutableJSONValue.write(toFile:options:)', MW + ':43',
    [tP('ExtrasTests')],
    'INFO: file output is never compared against C.')
row('yyjson_mut_val_write_fp', PUBLIC, 'UnsafeMutableJSONValue.write(to:options:allocator:)', WF + ':52',
    [tP('ExtrasTests')],
    'INFO: unsafe tier only; stream output is never compared against C.')
row('yyjson_mut_val_write_buf', PUBLIC, 'UnsafeMutableJSONValue.write(into:options:)', MW + ':25', None,
    'INFO: this wrapper is never called by a test; the internal mutWriteBuf it forwards to is diff-tested through UnsafeMutableJSONDocument.write(into:) in tjson-diff/MutWriteChecks.swift.')
row('yyjson_mut_val_write', PUBLIC, 'UnsafeMutableJSONValue.write(options:allocator:); UnsafeMutableJSONValue.jsonString(options:)', MW + ':11',
    [dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: same Swift entry point as yyjson_mut_val_write_opts; the C-side yyjson_mut_val_write calls in the harness are fixtures.')
row('yyjson_write_number', PUBLIC, 'UnsafeJSONValue.writeNumber(into:)', W + ':86',
    [dP('NumberChecks'), tP('WritingTests')],
    'GAP: returns nil for any buffer smaller than 40 bytes, even for integers (C documents 21 bytes as sufficient for integers). Returns the byte count instead of an end pointer.')
row('yyjson_mut_write_number', PUBLIC, 'UnsafeMutableJSONValue.writeNumber(into:)', MW + ':81', None,
    'GAP: same 40-byte minimum as the immutable variant. INFO: this wrapper is never called by a test; it shares the internal writeNumber that NumberChecks diff-tests through UnsafeJSONValue.writeNumber(into:).')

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
    'INFO: compared against the C struct tag byte in the harness. Not exposed on the managed JSONValue (use withUnsafeValue).')
row('yyjson_get_type_desc', PUBLIC, 'UnsafeJSONValue.typeDescription; JSONValue.typeDescription', V + ':37', None,
    'INFO: returns the same strings as C (raw, null, string, array, object, true, false, uint, sint, real, unknown); only the mutable counterpart is unit-tested.')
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
row('yyjson_equals_str', PUBLIC, 'UnsafeJSONValue.equals(_:); JSONValue.equals(_:)', V + ':257', None,
    'INFO: only the mutable counterpart is unit-tested.')
row('yyjson_equals_strn', PUBLIC, 'UnsafeJSONValue.equals(utf8:); UnsafeJSONValue.equals(_:)', V + ':267', None)
row('yyjson_equals', PUBLIC, 'UnsafeJSONValue.isEqual(to:); JSONValue.==', VM + ':9', [dS('MiscChecks'), tP('ExtrasTests'), tP('PointerPatchTests')])

# ---------------------------------------------------------------- immutable in-place setters
SET_INFO = 'INFO: unsafe tier only (the managed JSONValue has no in-place setters); implemented inline in the public layer and unit-tested only, never compared against C.'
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
row('yyjson_set_fp_to_float', PUBLIC, 'UnsafeJSONValue.setSinglePrecision(_:)', VM + ':161', None, SET_INFO + ' This one is not called by any test (only the mutable counterpart is).')
row('yyjson_set_str', PUBLIC, 'UnsafeJSONValue.set(utf8NoCopy:)', VM + ':102', [tP('ExtrasTests')], SET_INFO + ' Takes an explicit-length buffer instead of a NUL-terminated string.')
row('yyjson_set_strn', PUBLIC, 'UnsafeJSONValue.set(utf8NoCopy:)', VM + ':102', [tP('ExtrasTests')], SET_INFO)
row('yyjson_set_str_noesc', PUBLIC, 'UnsafeJSONValue.setStringNeedsNoEscaping(_:)', VM + ':132', [tP('ExtrasTests')], SET_INFO)

# ---------------------------------------------------------------- immutable arrays and objects
IMM_CTN_INFO = 'INFO: implemented in the public layer (no Core port), so there is no SPI-level differential test.'
row('yyjson_arr_size', PUBLIC, 'UnsafeJSONArray.count; JSONArray.count', VA + ':61', [tM('ReadingTests')])
row('yyjson_arr_get', PUBLIC, 'UnsafeJSONArray.subscript(_: Int); UnsafeJSONValue.subscript(_: Int); JSONValue.subscript(_: Int)', VA + ':109; ' + V + ':290', [tP('ReadingTests')], IMM_CTN_INFO)
row('yyjson_arr_get_first', PUBLIC, 'UnsafeJSONArray.first; JSONArray.first', VA + ':79', [tP('ReadingTests')], IMM_CTN_INFO)
row('yyjson_arr_get_last', PUBLIC, 'UnsafeJSONArray.last; JSONArray.last', VA + ':88', [tP('ReadingTests')], IMM_CTN_INFO)
row('yyjson_arr_iter_init', PUBLIC, 'UnsafeJSONArray.makeIterator()', VA + ':125', [dP('Support'), tP('ReadingTests')],
    'INFO: iter_init and iter_with are both makeIterator(); the harness uses yyjson_arr_iter_with on the C side.')
row('yyjson_arr_iter_with', PUBLIC, 'UnsafeJSONArray.makeIterator()', VA + ':125', [dP('Support'), tP('ReadingTests')])
row('yyjson_arr_iter_has_next', PUBLIC, 'UnsafeJSONArray.Iterator.hasNext', VA + ':37', None,
    'INFO: unsafe tier only (the managed JSONArray.Iterator has only next()).')
row('yyjson_arr_iter_next', PUBLIC, 'UnsafeJSONArray.Iterator.next(); JSONArray.Iterator.next()', VA + ':44', [dP('Support'), tP('ReadingTests')])
row('yyjson_obj_size', PUBLIC, 'UnsafeJSONObject.count; JSONObject.count', VO + ':115', [tM('ReadingTests')])
row('yyjson_obj_get', PUBLIC, 'UnsafeJSONObject.subscript(_: String); UnsafeJSONValue.subscript(_: String); JSONValue.subscript(_: String)', VO + ':137; ' + V + ':301', [tP('ReadingTests')], IMM_CTN_INFO)
row('yyjson_obj_getn', PUBLIC, 'UnsafeJSONObject.subscript(utf8:)', VO + ':148', [tP('ReadingTests')],
    IMM_CTN_INFO + ' Exercised through the String subscript, which forwards to it.')
row('yyjson_obj_iter_init', PUBLIC, 'UnsafeJSONObject.makeIterator()', VO + ':161', [dP('Support'), tP('ReadingTests')],
    'INFO: iter_init and iter_with are both makeIterator(); the harness uses yyjson_obj_iter_with on the C side.')
row('yyjson_obj_iter_with', PUBLIC, 'UnsafeJSONObject.makeIterator()', VO + ':161', [dP('Support'), tP('ReadingTests')])
row('yyjson_obj_iter_has_next', PUBLIC, 'UnsafeJSONObject.Iterator.hasNext', VO + ':44', None,
    'INFO: unsafe tier only (the managed JSONObject.Iterator has no hasNext).')
row('yyjson_obj_iter_next', PUBLIC, 'UnsafeJSONObject.Iterator.next(); JSONObject.Iterator.next()', VO + ':51', [dP('Support'), tP('ReadingTests')],
    'INFO: returns the (key, value) pair rather than only the key.')
row('yyjson_obj_iter_get_val', PUBLIC, 'UnsafeJSONObject.Iterator.next() (value of the returned pair)', VO + ':51', [dP('Support'), tP('ReadingTests')],
    'INFO: there is no key-to-value accessor; the iterator yields the pair, so a key value obtained elsewhere cannot be mapped to its value.')
row('yyjson_obj_iter_get', PUBLIC, 'UnsafeJSONObject.Iterator.value(forKey:); JSONObject.Iterator.value(forKey:)', VO + ':67', [tP('ReadingTests')], IMM_CTN_INFO)
row('yyjson_obj_iter_getn', PUBLIC, 'UnsafeJSONObject.Iterator.value(forUTF8Key:)', VO + ':80', [tP('ReadingTests')],
    IMM_CTN_INFO + ' Exercised through value(forKey:), which forwards to it.')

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
row('yyjson_val_mut_copy', PUBLIC, 'UnsafeMutableJSONDocument.copy(_: UnsafeJSONValue); JSONElement.value(_:)', MD + ':276', [dS('MutChecks'), tP('PointerPatchTests')])
row('yyjson_mut_val_mut_copy', PUBLIC, 'UnsafeMutableJSONDocument.copy(_: UnsafeMutableJSONValue); JSONElement.mutableValue(_:)', MD + ':283', [dS('MutChecks'), tM('MutableTests')])
row('yyjson_mut_doc_imut_copy', PUBLIC, 'UnsafeMutableJSONDocument.immutableCopy(allocator:); MutableJSONDocument.immutableCopy(allocator:)', MD + ':51', [dS('MutChecks'), tP('MutableTests')])
row('yyjson_mut_val_imut_copy', PUBLIC, 'UnsafeMutableJSONValue.immutableCopy(allocator:)', PC + ':80', [dS('MutChecks'), tP('PointerPatchTests')])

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

MUT_UNCHK = ' UnsafeMutableJSONValue has no unchecked accessor, so the raw bits need a manual bit cast of the other accessor.'
row('yyjson_mut_get_type', PUBLIC, 'UnsafeMutableJSONValue.type; MutableJSONValue.type', MV + ':24', [dP('MutWriteChecks')])
row('yyjson_mut_get_subtype', PUBLIC, 'UnsafeMutableJSONValue.subtype; MutableJSONValue.subtype', MV + ':30', [tP('MutableTests')])
row('yyjson_mut_get_tag', PUBLIC, 'UnsafeMutableJSONValue.tag; MutableJSONValue.tag', MV + ':36', None)
row('yyjson_mut_get_type_desc', PUBLIC, 'UnsafeMutableJSONValue.typeDescription; MutableJSONValue.typeDescription', MV + ':41', [tP('MutableTests')])
row('yyjson_mut_get_raw', PUBLIC, 'UnsafeMutableJSONValue.rawUTF8; UnsafeMutableJSONValue.rawString; MutableJSONValue.rawString', MV + ':214; ' + MV + ':205', None)
row('yyjson_mut_get_bool', PUBLIC, 'UnsafeMutableJSONValue.bool; MutableJSONValue.bool', MV + ':131', [tP('MutableTests')])
row('yyjson_mut_get_uint', PUBLIC, 'UnsafeMutableJSONValue.uint64; MutableJSONValue.uint64', MV + ':137', [tP('MutableTests')], GET_UINT_GAP + MUT_UNCHK)
row('yyjson_mut_get_sint', PUBLIC, 'UnsafeMutableJSONValue.int64; MutableJSONValue.int64', MV + ':146', [tP('MutableTests')], GET_SINT_GAP + MUT_UNCHK)
row('yyjson_mut_get_int', PUBLIC, 'UnsafeMutableJSONValue.int; MutableJSONValue.int', MV + ':155', [tP('MutableTests')], GET_INT_GAP)
row('yyjson_mut_get_real', PUBLIC, 'UnsafeMutableJSONValue.real; MutableJSONValue.real', MV + ':171', [tP('MutableTests'), tP('ExtrasTests')])
row('yyjson_mut_get_num', PUBLIC, 'UnsafeMutableJSONValue.double; MutableJSONValue.double', MV + ':177', None)
row('yyjson_mut_get_str', PUBLIC, 'UnsafeMutableJSONValue.utf8; UnsafeMutableJSONValue.string; MutableJSONValue.string', MV + ':198; ' + MV + ':189', [tP('MutableTests'), tP('PointerPatchTests')],
    'INFO: string copies and repairs invalid UTF-8; utf8 gives the exact bytes.')
row('yyjson_mut_get_len', PUBLIC, 'UnsafeMutableJSONValue.count; MutableJSONValue.count', MV + ':224', None)
row('yyjson_mut_equals_str', PUBLIC, 'UnsafeMutableJSONValue.equals(_:); MutableJSONValue.equals(_:)', MV + ':232', [tP('MutableTests')])
row('yyjson_mut_equals_strn', PUBLIC, 'UnsafeMutableJSONValue.equals(utf8:)', MV + ':242', None)
row('yyjson_mut_equals', PUBLIC, 'UnsafeMutableJSONValue.isEqual(to:); MutableJSONValue.isEqual(to:); MutableJSONValue.==', MV + ':252', [dS('MutChecks'), dS('PatchChecks'), tP('MutableTests')])

# ---------------------------------------------------------------- mutable setters
MSET = 'INFO: returns Void (C returns false only for NULL).'
MSET_SPI = ' The SPI test covers the checked internal wrapper; this public method is not itself called by a test.'
row('yyjson_mut_set_raw', PUBLIC, 'UnsafeMutableJSONValue.set(rawUTF8NoCopy:)', MV + ':353', [dS('MutChecks')], MSET + MSET_SPI)
row('yyjson_mut_set_null', PUBLIC, 'UnsafeMutableJSONValue.setNull(); MutableJSONValue.set(_:)', MV + ':291', [dS('MutChecks'), tM('MutableTests')], MSET)
row('yyjson_mut_set_bool', PUBLIC, 'UnsafeMutableJSONValue.set(_: Bool); MutableJSONValue.set(_:)', MV + ':298', [dS('MutChecks'), tM('MutableTests')], MSET)
row('yyjson_mut_set_uint', PUBLIC, 'UnsafeMutableJSONValue.set(_: UInt64); MutableJSONValue.set(_:)', MV + ':305', [dS('MutChecks'), dP('MutWriteChecks')], MSET)
row('yyjson_mut_set_sint', PUBLIC, 'UnsafeMutableJSONValue.set(_: Int64); MutableJSONValue.set(_:)', MV + ':312', [dS('MutChecks'), tM('MutableTests')], MSET)
row('yyjson_mut_set_int', PUBLIC, 'UnsafeMutableJSONValue.set(_: Int); MutableJSONValue.set(_:)', MV + ':319', [dS('MutChecks'), tM('MutableTests')],
    MSET + ' The unsafe method always stores a signed integer like C; the managed set(.integer(n)) stores n >= 0 as unsigned.')
row('yyjson_mut_set_float', PUBLIC, 'UnsafeMutableJSONValue.set(_: Float)', MV + ':333', [dS('MutChecks')], MSET + MSET_SPI + ' No managed equivalent (JSONElement has no Float case).')
row('yyjson_mut_set_double', PUBLIC, 'UnsafeMutableJSONValue.set(_: Double); MutableJSONValue.set(_:)', MV + ':326', [dS('MutChecks'), tM('MutableTests')], MSET)
row('yyjson_mut_set_real', PUBLIC, 'UnsafeMutableJSONValue.set(_: Double); MutableJSONValue.set(_:)', MV + ':326', [dS('MutChecks'), tM('MutableTests')], MSET)
row('yyjson_mut_set_fp_to_fixed', PUBLIC, 'UnsafeMutableJSONValue.setFixedPrecision(_:); MutableJSONValue.setFixedPrecision(_:)', MV + ':395', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_set_fp_to_float', PUBLIC, 'UnsafeMutableJSONValue.setSinglePrecision(_:); MutableJSONValue.setSinglePrecision(_:)', MV + ':408', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_set_str', PUBLIC, 'UnsafeMutableJSONValue.set(utf8NoCopy:)', MV + ':343', [dS('MutChecks')], MSET + MSET_SPI + ' Takes an explicit-length buffer instead of a NUL-terminated string.')
row('yyjson_mut_set_strn', PUBLIC, 'UnsafeMutableJSONValue.set(utf8NoCopy:)', MV + ':343', [dS('MutChecks')], MSET + MSET_SPI)
STRCPY_GAP = 'GAP: no copying setter in the unsafe tier; the internal ports mutSetStrcpy/mutSetStrncpy (Sources/TJSON/Core/MutableValue.swift:406 and :398) are reachable only through SPI. Public routes are the managed MutableJSONValue.set(.string(...)), which allocates a fresh value and copies its tag and payload over, or the unsafe composition value.set(utf8NoCopy: document.makeString(...).utf8). The SPI test does not cover either public route.'
row('yyjson_mut_set_strcpy', PUBLIC, 'MutableJSONValue.set(_:) with .string', MMV + ':287', [dS('MutChecks'), tP('MutableTests')], STRCPY_GAP)
row('yyjson_mut_set_strncpy', PUBLIC, 'MutableJSONValue.set(_:) with .string', MMV + ':287', [dS('MutChecks'), tP('MutableTests')], STRCPY_GAP)
row('yyjson_mut_set_str_noesc', PUBLIC, 'UnsafeMutableJSONValue.setStringNeedsNoEscaping(_:)', MV + ':381', [dS('MutChecks'), dP('MutWriteChecks')],
    'INFO: unsafe tier only.')
row('yyjson_mut_set_arr', PUBLIC, 'UnsafeMutableJSONValue.setEmptyArray(); MutableJSONValue.set(_:) with []', MV + ':361', [dS('MutChecks')], MSET + MSET_SPI)
row('yyjson_mut_set_obj', PUBLIC, 'UnsafeMutableJSONValue.setEmptyObject(); MutableJSONValue.set(_:) with [:]', MV + ':369', [dS('MutChecks')], MSET + MSET_SPI)

# ---------------------------------------------------------------- mutable creators
RAWCPY_LIM = 'LIMIT: String-only argument (no UTF-8 buffer overload for a copied raw value), so bytes that are not valid UTF-8 cannot be passed.'
row('yyjson_mut_raw', PUBLIC, 'UnsafeMutableJSONDocument.makeRaw(utf8NoCopy:)', MD + ':200', [dS('MutChecks')],
    'INFO: the public method calls mutRawn; the SPI-tested mutRaw port is not used by public API, and the public method is not called by a test.')
row('yyjson_mut_rawn', PUBLIC, 'UnsafeMutableJSONDocument.makeRaw(utf8NoCopy:)', MD + ':200', [dS('MutChecks')],
    'INFO: the public method forwards to the SPI-tested port but is not itself called by a test.')
row('yyjson_mut_rawcpy', PUBLIC, 'UnsafeMutableJSONDocument.makeRaw(_: String); JSONElement.raw(_:)', MD + ':188', [dS('MutChecks'), tP('MutableTests')],
    [RAWCPY_LIM, 'INFO: the public method calls mutRawncpy; the SPI-tested mutRawcpy port is not used by public API.'])
row('yyjson_mut_rawncpy', PUBLIC, 'UnsafeMutableJSONDocument.makeRaw(_: String); JSONElement.raw(_:)', MD + ':188', [dS('MutChecks'), tP('MutableTests')], RAWCPY_LIM)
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
    'INFO: the public method forwards to the SPI-tested port but is not itself called by a test.')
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
    'INFO: the public property is implemented inline (base.idx < base.max) and does not call the SPI-tested mutArrIterHasNext; the property itself is never called by a test. Unsafe tier only.')
row('yyjson_mut_arr_iter_next', PUBLIC, 'UnsafeMutableJSONArray.Iterator.next(); MutableJSONArray.Iterator.next()', MA + ':38', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_arr_iter_remove', PUBLIC, 'UnsafeMutableJSONArray.Iterator.removeCurrent()', MA + ':46', [dS('MutChecks'), tP('MutableTests')],
    'INFO: removal during iteration is unsafe tier only (the managed MutableJSONArray.Iterator has only next()).')
row('yyjson_mut_arr', PUBLIC, 'UnsafeMutableJSONDocument.makeArray(); JSONElement.array(_:)', MD + ':207', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_arr_with_bool', PUBLIC, 'UnsafeMutableJSONDocument.makeArray(_: UnsafeBufferPointer<Bool>)', MD + ':214', [dS('MutChecks'), tP('MutableTests')])
SG = 'UnsafeMutableJSONDocument.makeArray(_: UnsafeBufferPointer<Integer>) where Integer: FixedWidthInteger & SignedInteger'
UG = 'UnsafeMutableJSONDocument.makeArray(_: UnsafeBufferPointer<Integer>) where Integer: FixedWidthInteger & UnsignedInteger'
row('yyjson_mut_arr_with_sint', PUBLIC, SG, MD + ':221', [dS('MutChecks'), tP('MutableTests')], 'INFO: one generic method covers every signed width; the unit test instantiates it with Int32 only.')
row('yyjson_mut_arr_with_uint', PUBLIC, UG, MD + ':228', [dS('MutChecks'), tP('MutableTests')], 'INFO: one generic method covers every unsigned width; the unit test instantiates it with UInt8 only.')
row('yyjson_mut_arr_with_real', PUBLIC, 'UnsafeMutableJSONDocument.makeArray(_: UnsafeBufferPointer<Double>)', MD + ':235', [dS('MutChecks'), tP('MutableTests')],
    'INFO: the public method calls mutArrWithDouble; the SPI-tested mutArrWithReal port is not used by public API.')
for w in ('8', '16', '32', '64'):
    row('yyjson_mut_arr_with_sint' + w, PUBLIC, SG, MD + ':221', [dS('MutChecks'), tP('MutableTests')] if w == '32' else [dS('MutChecks')],
        '' if w == '32' else 'INFO: the generic public method is unit-tested with Int32 only.')
for w in ('8', '16', '32', '64'):
    row('yyjson_mut_arr_with_uint' + w, PUBLIC, UG, MD + ':228', [dS('MutChecks'), tP('MutableTests')] if w == '8' else [dS('MutChecks')],
        '' if w == '8' else 'INFO: the generic public method is unit-tested with UInt8 only.')
row('yyjson_mut_arr_with_float', PUBLIC, 'UnsafeMutableJSONDocument.makeArray(_: UnsafeBufferPointer<Float>)', MD + ':242', [dS('MutChecks'), tP('MutableTests')])
row('yyjson_mut_arr_with_double', PUBLIC, 'UnsafeMutableJSONDocument.makeArray(_: UnsafeBufferPointer<Double>)', MD + ':235', [dS('MutChecks'), tP('MutableTests')])
ARRSTR_GAP = 'GAP: no public no-copy string-array constructor; the internal ports mutArrWithStr/mutArrWithStrn (Sources/TJSON/Core/MutableArray.swift:259 and :277) are reachable only through SPI. The only public route is composing makeArray() + makeString(utf8NoCopy:) + append(_:) per element, which the SPI test does not cover.'
row('yyjson_mut_arr_with_str', PUBLIC, 'UnsafeMutableJSONDocument.makeArray() + makeString(utf8NoCopy:) + UnsafeMutableJSONArray.append(_:) (composition)', MD + ':207', [dS('MutChecks')], ARRSTR_GAP)
row('yyjson_mut_arr_with_strn', PUBLIC, 'UnsafeMutableJSONDocument.makeArray() + makeString(utf8NoCopy:) + UnsafeMutableJSONArray.append(_:) (composition)', MD + ':207', [dS('MutChecks')], ARRSTR_GAP)
ARRCPY_NOTE = ['LIMIT: String-only argument (a sequence of String; no UTF-8 buffer overload), so bytes that are not valid UTF-8 cannot be passed.',
               'INFO: the public method composes makeArray() + makeString + append and does not call the SPI-tested mutArrWithStrcpy/mutArrWithStrncpy (Sources/TJSON/Core/MutableArray.swift:302 and :323).']
row('yyjson_mut_arr_with_strcpy', PUBLIC, 'UnsafeMutableJSONDocument.makeArray(_: some Sequence<String>)', MD + ':249', [dS('MutChecks'), tP('MutableTests')], ARRCPY_NOTE)
row('yyjson_mut_arr_with_strncpy', PUBLIC, 'UnsafeMutableJSONDocument.makeArray(_: some Sequence<String>)', MD + ':249', [dS('MutChecks'), tP('MutableTests')], ARRCPY_NOTE)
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
    'INFO: C alias of yyjson_mut_arr_append; the SPI test targets yyjson_mut_arr_append.')

ARR_ADD = [
    ('null', 'makeNull()', True, ''),
    ('true', 'makeBool(true)', True, ''),
    ('false', 'makeBool(false)', True, ''),
    ('bool', 'makeBool(_:)', True, ''),
    ('uint', 'makeUnsignedInteger(_:)', True, ''),
    ('sint', 'makeInteger(_:)', True, ' The managed .integer(n) stores n >= 0 as unsigned, unlike C.'),
    ('int', 'makeInteger(_:)', True, ' The managed .integer(n) stores n >= 0 as unsigned, unlike C.'),
    ('float', 'makeReal(_: Float)', False, ' No managed equivalent (JSONElement has no Float case).'),
    ('double', 'makeReal(_: Double)', True, ''),
    ('real', 'makeReal(_: Double)', True, ''),
    ('str', 'makeString(utf8NoCopy:)', False, ' No managed equivalent (managed strings are always copied).'),
    ('strn', 'makeString(utf8NoCopy:)', False, ' No managed equivalent (managed strings are always copied).'),
    ('strcpy', 'makeString(_: String)', True, ''),
    ('strncpy', 'makeString(utf8:)', True, ''),
    ('arr', 'makeArray()', True, ' The new container is the value returned by makeArray() (C returns it from the call).'),
    ('obj', 'makeObject()', True, ' The new container is the value returned by makeObject() (C returns it from the call).'),
]
for c, mk, managed, extra in ARR_ADD:
    sym = 'UnsafeMutableJSONArray.append(_:) + UnsafeMutableJSONDocument.%s (composition)' % mk
    if managed:
        sym += '; MutableJSONArray.append(_:) (managed, one call)'
    note = 'GAP: no dedicated port and no single-call unsafe-tier API; reachable only by composing two calls' + (' or through the managed MutableJSONArray.append(_:)' if managed else '') + '. The combination is never tested against the C function (the C calls of arr_add_uint/sint/real in tjson-diff/WriteChecks.swift are fixtures).' + extra
    row('yyjson_mut_arr_add_' + c, PUBLIC, sym, MA + ':121' + ('; ' + MMA + ':106' if managed else ''), [tM('MutableTests')] if managed else None, note)

# ---------------------------------------------------------------- mutable objects
row('yyjson_mut_obj_size', PUBLIC, 'UnsafeMutableJSONObject.count; MutableJSONObject.count', MO + ':75', [dS('MutChecks'), tP('MutableTests')])
row('yyjson_mut_obj_get', PUBLIC, 'UnsafeMutableJSONObject.subscript(_: String); UnsafeMutableJSONValue.subscript(_: String); MutableJSONObject.subscript(_: String)', MO + ':97', [dS('MutChecks'), tM('MutableTests')],
    [LIMSTR, 'INFO: the public subscript calls mutObjGetn; the SPI-tested mutObjGet port is not used by public API.'])
row('yyjson_mut_obj_getn', PUBLIC, 'UnsafeMutableJSONObject.subscript(_: String); MutableJSONObject.subscript(_: String)', MO + ':97', [dS('MutChecks'), tM('MutableTests')], LIMSTR)
row('yyjson_mut_obj_iter_init', PUBLIC, 'UnsafeMutableJSONObject.makeIterator()', MO + ':104', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: iter_init and iter_with are both makeIterator().')
row('yyjson_mut_obj_iter_with', PUBLIC, 'UnsafeMutableJSONObject.makeIterator()', MO + ':104', [dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_obj_iter_has_next', PUBLIC, 'UnsafeMutableJSONObject.Iterator.hasNext', MO + ':35', [dS('MutChecks')],
    'INFO: the public property is implemented inline (base.idx < base.max) and does not call the SPI-tested mutObjIterHasNext; the property itself is never called by a test. Unsafe tier only.')
row('yyjson_mut_obj_iter_next', PUBLIC, 'UnsafeMutableJSONObject.Iterator.next(); MutableJSONObject.Iterator.next()', MO + ':41', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: returns the (key, value) pair rather than only the key.')
row('yyjson_mut_obj_iter_get_val', PUBLIC, 'UnsafeMutableJSONObject.Iterator.next() (value of the returned pair)', MO + ':41', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: there is no key-to-value accessor; the iterator yields the pair. The SPI-tested mutObjIterGetVal port is not used by public API.')
row('yyjson_mut_obj_iter_remove', PUBLIC, 'UnsafeMutableJSONObject.Iterator.removeCurrent()', MO + ':62', [dS('MutChecks'), tP('MutableTests')],
    'INFO: removal during iteration is unsafe tier only (the managed MutableJSONObject.Iterator has only next()).')
row('yyjson_mut_obj_iter_get', PUBLIC, 'UnsafeMutableJSONObject.Iterator.value(forKey:)', MO + ':53', [dS('MutChecks'), tP('MutableTests')],
    [LIMSTR, 'INFO: unsafe tier only; the public method calls mutObjIterGetn.'])
row('yyjson_mut_obj_iter_getn', PUBLIC, 'UnsafeMutableJSONObject.Iterator.value(forKey:)', MO + ':53', [dS('MutChecks'), tP('MutableTests')], [LIMSTR, 'INFO: unsafe tier only.'])
row('yyjson_mut_obj', PUBLIC, 'UnsafeMutableJSONDocument.makeObject(); JSONElement.object(_:)', MD + ':261', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
OBJWITH_GAP = 'GAP: no public single-call no-copy constructor; the internal port %s (Sources/TJSON/Core/MutableObject.swift:%d) is reachable only through SPI. Public routes are composing makeObject() + makeString(utf8NoCopy:) + add(key:value:) per pair, or make(_:) with a dictionary literal, which copies every key and value. The SPI test covers neither public route.'
row('yyjson_mut_obj_with_str', PUBLIC, 'UnsafeMutableJSONDocument.makeObject() + makeString(utf8NoCopy:) + UnsafeMutableJSONObject.add(key:value:) (composition); UnsafeMutableJSONDocument.make(_:) (copies)', MD + ':261', [dS('MutChecks')], OBJWITH_GAP % ('mutObjWithStr', 165))
row('yyjson_mut_obj_with_kv', PUBLIC, 'UnsafeMutableJSONDocument.makeObject() + makeString(utf8NoCopy:) + UnsafeMutableJSONObject.add(key:value:) (composition); UnsafeMutableJSONDocument.make(_:) (copies)', MD + ':261', [dS('MutChecks')], OBJWITH_GAP % ('mutObjWithKV', 204))
row('yyjson_mut_obj_add', PUBLIC, 'UnsafeMutableJSONObject.add(key:value:); MutableJSONObject.append(key:value:)', MO + ':120', [dS('MutChecks'), dP('MutWriteChecks'), tP('MutableTests')])
row('yyjson_mut_obj_put', PUBLIC, 'UnsafeMutableJSONObject.put(key:value:); MutableJSONObject.setValue(_:forKey:)', MO + ':135', [dS('MutChecks'), tP('MutableTests')])
MGD_OBJ = 'INFO: the managed MutableJSONObject calls the internal ports directly, so the unit test does not go through this unsafe-tier wrapper.'
row('yyjson_mut_obj_insert', PUBLIC, 'UnsafeMutableJSONObject.insert(key:value:at:); MutableJSONObject.insert(key:value:at:)', MO + ':149', [dS('MutChecks'), tM('MutableTests')], MGD_OBJ)
row('yyjson_mut_obj_remove', PUBLIC, 'UnsafeMutableJSONObject.removeValue(forKey:); MutableJSONObject.removeValue(forKey:)', MO + ':160', [dS('MutChecks'), tM('MutableTests')],
    ['GAP: takes a String, not a key value as C does; a caller holding a key value must pass key.string, which repairs invalid UTF-8. The public method calls mutObjRemoveKeyn; the SPI-tested mutObjRemove port (Sources/TJSON/Core/MutableObject.swift:366) is not reachable from public API.', LIMSTR])
REMKEY = [LIMSTR, 'INFO: the public method calls mutObjRemoveKeyn (removes every match, returns the first value); the managed tier calls the internal port directly, so the unit test does not go through this unsafe-tier wrapper.']
row('yyjson_mut_obj_remove_key', PUBLIC, 'UnsafeMutableJSONObject.removeValue(forKey:); MutableJSONObject.removeValue(forKey:)', MO + ':160', [dS('MutChecks'), tM('MutableTests')], REMKEY)
row('yyjson_mut_obj_remove_keyn', PUBLIC, 'UnsafeMutableJSONObject.removeValue(forKey:); MutableJSONObject.removeValue(forKey:)', MO + ':160', [dS('MutChecks'), tM('MutableTests')], REMKEY)
row('yyjson_mut_obj_clear', PUBLIC, 'UnsafeMutableJSONObject.removeAll(); MutableJSONObject.removeAll()', MO + ':167', [dS('MutChecks'), tM('MutableTests')], MGD_OBJ)
row('yyjson_mut_obj_replace', PUBLIC, 'UnsafeMutableJSONObject.replace(key:value:)', MO + ':180', [dS('MutChecks')],
    'INFO: unsafe tier only (no managed equivalent); the wrapper forwards directly to the SPI-tested port but is not itself called by a test.')
row('yyjson_mut_obj_rotate', PUBLIC, 'UnsafeMutableJSONObject.rotate(toStartAt:); MutableJSONObject.rotate(toStartAt:)', MO + ':208', [dS('MutChecks'), tM('MutableTests')], MGD_OBJ)

OBJ_ADD = [
    ('null', 'makeNull()', True, ''),
    ('true', 'makeBool(true)', True, ''),
    ('false', 'makeBool(false)', True, ''),
    ('bool', 'makeBool(_:)', True, ''),
    ('uint', 'makeUnsignedInteger(_:)', True, ''),
    ('sint', 'makeInteger(_:)', True, ' The managed .integer(n) stores n >= 0 as unsigned, unlike C.'),
    ('int', 'makeInteger(_:)', True, ' The managed .integer(n) stores n >= 0 as unsigned, unlike C.'),
    ('float', 'makeReal(_: Float)', False, ' No managed equivalent (JSONElement has no Float case).'),
    ('double', 'makeReal(_: Double)', True, ''),
    ('real', 'makeReal(_: Double)', True, ''),
    ('str', 'makeString(utf8NoCopy:)', False, ' No managed equivalent (managed strings are always copied).'),
    ('strn', 'makeString(utf8NoCopy:)', False, ' No managed equivalent (managed strings are always copied).'),
    ('strcpy', 'makeString(_: String)', True, ''),
    ('strncpy', 'makeString(utf8:)', True, ''),
    ('arr', 'makeArray()', True, ' The new container is the value returned by makeArray() (C returns it from the call).'),
    ('obj', 'makeObject()', True, ' The new container is the value returned by makeObject() (C returns it from the call).'),
    ('val', 'makeString(utf8NoCopy:) for the key', False, ' The managed append(key:value: .mutableValue(v)) deep-copies the value, which C does not.'),
]
for c, mk, managed, extra in OBJ_ADD:
    sym = 'UnsafeMutableJSONObject.add(key:value:) + UnsafeMutableJSONDocument.makeString(utf8NoCopy:) + %s (composition)' % mk
    if c == 'val':
        sym = 'UnsafeMutableJSONObject.add(key:value:) + UnsafeMutableJSONDocument.makeString(utf8NoCopy:) (composition)'
    if managed:
        sym += '; MutableJSONObject.append(key:value:) (managed, one call, copies the key)'
    note = 'GAP: no dedicated port and no single-call unsafe-tier API taking a key string; reachable only by composing calls' + (' or through the managed MutableJSONObject.append(key:value:), which copies the key (C does not)' if managed else '') + '. The combination is never tested against the C function.' + extra
    row('yyjson_mut_obj_add_' + c, PUBLIC, sym, MO + ':120' + ('; ' + MMO + ':121' if managed else ''), [tM('MutableTests')] if managed else None, note)

REMSTR = [LIMSTR, 'INFO: the public method calls mutObjRemoveKeyn (same observable behaviour); the SPI-tested mutObjRemoveStr/mutObjRemoveStrn ports are not used by public API.']
row('yyjson_mut_obj_remove_str', PUBLIC, 'UnsafeMutableJSONObject.removeValue(forKey:); MutableJSONObject.removeValue(forKey:)', MO + ':160', [dS('MutChecks'), tM('MutableTests')], REMSTR)
row('yyjson_mut_obj_remove_strn', PUBLIC, 'UnsafeMutableJSONObject.removeValue(forKey:); MutableJSONObject.removeValue(forKey:)', MO + ':160', [dS('MutChecks'), tM('MutableTests')], REMSTR)
row('yyjson_mut_obj_rename_key', PUBLIC, 'UnsafeMutableJSONObject.renameKey(_:to:in:); MutableJSONObject.renameKey(_:to:)', MO + ':193', [dS('MutChecks'), tP('MutableTests')],
    [LIMSTR, 'INFO: the public method calls mutObjRenameKeyn; the SPI-tested mutObjRenameKey port is not used by public API.'])
row('yyjson_mut_obj_rename_keyn', PUBLIC, 'UnsafeMutableJSONObject.renameKey(_:to:in:); MutableJSONObject.renameKey(_:to:)', MO + ':193', [dS('MutChecks'), tP('MutableTests')], LIMSTR)

# ---------------------------------------------------------------- JSON Pointer
PT = [dS('PtrChecks'), tP('PointerPatchTests')]
PERR = 'INFO: the error out-parameter is the thrown JSONPointerError.'
row('yyjson_doc_ptr_get', PUBLIC, 'UnsafeJSONDocument.value(atPointer:); JSONDocument.value(atPointer:)', P + ':33', PT, LIMSTR)
row('yyjson_doc_ptr_getn', PUBLIC, 'UnsafeJSONDocument.value(atPointer:); JSONDocument.value(atPointer:)', P + ':33', PT, LIMSTR)
row('yyjson_doc_ptr_getx', PUBLIC, 'UnsafeJSONDocument.resolve(pointer:); JSONDocument.resolve(pointer:)', P + ':42', PT, [LIMSTR, PERR])
row('yyjson_ptr_get', PUBLIC, 'UnsafeJSONValue.value(atPointer:); JSONValue.value(atPointer:)', P + ':7', PT, LIMSTR)
row('yyjson_ptr_getn', PUBLIC, 'UnsafeJSONValue.value(atPointer:); JSONValue.value(atPointer:)', P + ':7', PT, LIMSTR)
row('yyjson_ptr_getx', PUBLIC, 'UnsafeJSONValue.resolve(pointer:); JSONValue.resolve(pointer:)', P + ':17', PT, [LIMSTR, PERR])
row('yyjson_mut_doc_ptr_get', PUBLIC, 'UnsafeMutableJSONDocument.value(atPointer:); MutableJSONDocument.value(atPointer:)', P + ':164', PT, LIMSTR)
row('yyjson_mut_doc_ptr_getn', PUBLIC, 'UnsafeMutableJSONDocument.value(atPointer:); MutableJSONDocument.value(atPointer:)', P + ':164', PT, LIMSTR)
GETX_GAP = 'GAP: ctx and err cannot be obtained from one call: resolve(pointer:) reports the error with ctx = nil, value(atPointer:context:) fills the context with err = nil. ctx.pre is not exposed, and the managed tier has no context API.'
row('yyjson_mut_doc_ptr_getx', PUBLIC, 'UnsafeMutableJSONDocument.resolve(pointer:); UnsafeMutableJSONDocument.value(atPointer:context:)', P + ':174; ' + PC + ':93', PT, [GETX_GAP, LIMSTR])
row('yyjson_mut_ptr_get', PUBLIC, 'UnsafeMutableJSONValue.value(atPointer:); MutableJSONValue.value(atPointer:)', P + ':53', PT, LIMSTR)
row('yyjson_mut_ptr_getn', PUBLIC, 'UnsafeMutableJSONValue.value(atPointer:); MutableJSONValue.value(atPointer:)', P + ':53', PT, LIMSTR)
row('yyjson_mut_ptr_getx', PUBLIC, 'UnsafeMutableJSONValue.resolve(pointer:); UnsafeMutableJSONValue.value(atPointer:context:)', P + ':63; ' + PC + ':71', PT, [GETX_GAP, LIMSTR])
CTX_GAP = 'GAP: the ctx out-parameter is not available (the public method always passes nil); the context of the target can only be obtained separately with value(atPointer:context:).'
MUTP = [
    ('add', 'add(_:atPointer:createParents:)', 194, 'add(_:atPointer:in:createParents:)', 83, 'add(_:atPointer:createParents:)'),
    ('set', 'set(_:atPointer:createParents:)', 219, 'set(_:atPointer:in:createParents:)', 110, 'set(_:atPointer:createParents:)'),
    ('replace', 'replace(atPointer:with:)', 242, 'replace(atPointer:with:)', 134, 'replace(atPointer:with:)'),
    ('remove', 'remove(atPointer:)', 256, 'remove(atPointer:)', 148, 'remove(atPointer:)'),
]
for op, dsym, dline, vsym, vline, msym in MUTP:
    extra = ''
    if op == 'add':
        extra = ' createParents defaults to true, as the non-x C functions do.'
    if op == 'set':
        extra = ' A nil value removes the target, like passing NULL in C.'
    for suffix in ('', 'n', 'x'):
        notes = [LIMSTR, PERR + extra]
        if suffix == 'x':
            notes = [CTX_GAP, LIMSTR, PERR + extra]
        row('yyjson_mut_doc_ptr_%s%s' % (op, suffix), PUBLIC, 'UnsafeMutableJSONDocument.%s; MutableJSONDocument.%s' % (dsym, msym), '%s:%d' % (P, dline), PT, notes)
        row('yyjson_mut_ptr_%s%s' % (op, suffix), PUBLIC, 'UnsafeMutableJSONValue.%s; MutableJSONValue.%s' % (vsym, msym), '%s:%d' % (P, vline), PT, notes)
row('yyjson_ptr_ctx_append', PUBLIC, 'UnsafeJSONPointerContext.append(key:value:)', PC + ':41', PT, 'INFO: unsafe tier only.')
row('yyjson_ptr_ctx_replace', PUBLIC, 'UnsafeJSONPointerContext.replace(with:)', PC + ':50', PT, 'INFO: unsafe tier only.')
row('yyjson_ptr_ctx_remove', PUBLIC, 'UnsafeJSONPointerContext.remove()', PC + ':57', PT, 'INFO: unsafe tier only.')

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
    'The predicate is not callable publicly; its effect is only observable through UnsafeMutableJSONDocument.makeString(_: StaticString), which sets the no-escape subtype. The SPI test checks it against an in-harness model, not against the C function.')
row('unsafe_yyjson_u64_to_f64', NA, notes='INFO: workaround for old MSVC uint64-to-double conversion; Swift uses Double(UInt64) directly.')
row('unsafe_yyjson_get_type', PUBLIC, 'UnsafeJSONValue.type; UnsafeMutableJSONValue.type', V + ':20; ' + MV + ':24', [dP('Support'), dP('MutWriteChecks'), tP('ReadingTests')])
row('unsafe_yyjson_get_subtype', PUBLIC, 'UnsafeJSONValue.subtype; UnsafeMutableJSONValue.subtype', V + ':26; ' + MV + ':30', [tP('ReadingTests'), tP('MutableTests')])
row('unsafe_yyjson_get_tag', PUBLIC, 'UnsafeJSONValue.tag; UnsafeMutableJSONValue.tag', V + ':32; ' + MV + ':36', [dP('Support')])
for c, sw, line, tests in IMM_IS:
    mline = [m for m in MUT_IS if m[0] == c][0][2]
    row('unsafe_yyjson_is_' + c, PUBLIC, 'UnsafeJSONValue.%s; UnsafeMutableJSONValue.%s' % (sw, sw), '%s:%d; %s:%d' % (V, line, MV, mline), tests,
        'INFO: same public property as yyjson_is_%s (the Swift types are never null, so there is no separate unchecked form).' % c)
row('unsafe_yyjson_arr_is_flat', INTERNAL, 'UnsafePointer<RawValue>.isFlatArray', CRV + ':139', None,
    'Used internally for the constant-time paths of UnsafeJSONArray.subscript and last; flatness cannot be queried publicly. No SPI shim and no direct test.')
row('unsafe_yyjson_get_raw', PUBLIC, 'UnsafeJSONValue.rawUTF8; UnsafeMutableJSONValue.rawUTF8', V + ':239; ' + MV + ':214', [dP('Support'), tP('ReadingTests')], CHK)
row('unsafe_yyjson_get_bool', PUBLIC, 'UnsafeJSONValue.bool; UnsafeMutableJSONValue.bool', V + ':127; ' + MV + ':131', [tP('ReadingTests'), tP('MutableTests')], CHK)
row('unsafe_yyjson_get_uint', PUBLIC, 'UnsafeJSONValue.uncheckedUInt64', V + ':186', [dP('Support'), dP('NumberChecks')],
    'GAP: immutable values only; UnsafeMutableJSONValue has no unchecked accessor (its uint64 returns nil for a negative sint, where C returns the reinterpreted bits).')
row('unsafe_yyjson_get_sint', PUBLIC, 'UnsafeJSONValue.uncheckedInt64', V + ':195', None,
    'GAP: immutable values only; UnsafeMutableJSONValue has no unchecked accessor (its int64 returns nil for a uint above Int64.max, where C returns the reinterpreted bits). Not called by any test.')
row('unsafe_yyjson_get_int', PUBLIC, 'UnsafeJSONValue.uncheckedInt64 (truncate manually)', V + ':195', None,
    'GAP: no accessor that truncates to a 32-bit int as C does; the caller must truncate uncheckedInt64 (immutable values only). Not called by any test.')
row('unsafe_yyjson_get_real', PUBLIC, 'UnsafeJSONValue.uncheckedReal; UnsafeMutableJSONValue.real', V + ':204; ' + MV + ':171', [tP('MutableTests')],
    'INFO: uncheckedReal exists on immutable values only and is not called by any test; on mutable values the checked real gives the same result for real numbers.')
row('unsafe_yyjson_get_num', PUBLIC, 'UnsafeJSONValue.double; UnsafeMutableJSONValue.double', V + ':173; ' + MV + ':177', [tP('ReadingTests')], CHK)
row('unsafe_yyjson_get_str', PUBLIC, 'UnsafeJSONValue.utf8; UnsafeMutableJSONValue.utf8', V + ':222; ' + MV + ':198', [dP('Support'), tP('ReadingTests')], CHK)
row('unsafe_yyjson_get_len', PUBLIC, 'UnsafeJSONValue.count; UnsafeMutableJSONValue.count', V + ':249; ' + MV + ':224', [dP('Support'), tP('ReadingTests')],
    'INFO: count is unchecked on any value type, like the C function.')
row('unsafe_yyjson_get_first', INTERNAL, 'UnsafePointer<RawValue>.first', CRV + ':134', None,
    'Raw first-child pointer of a container. Publicly only UnsafeJSONArray.first (Sources/TJSON/Values/UnsafeJSONArray.swift:79) and the iterators expose children; there is no equivalent for an object or for an arbitrary container value. No SPI shim; exercised indirectly by every traversal.')
row('unsafe_yyjson_get_next', INTERNAL, 'UnsafePointer<RawValue>.nextSibling', CRV + ':154', None,
    'Raw next-sibling pointer of a value. Publicly a sibling is only reachable by iterating the parent container; nothing takes a value and returns the next one. No SPI shim; exercised indirectly by every traversal.')
row('unsafe_yyjson_equals_strn', PUBLIC, 'UnsafeJSONValue.equals(utf8:); UnsafeMutableJSONValue.equals(utf8:)', V + ':267; ' + MV + ':242', None,
    'INFO: the public method first checks that the value is a string (C compares length and bytes of any value, including raw).')
row('unsafe_yyjson_equals_str', PUBLIC, 'UnsafeJSONValue.equals(_:); UnsafeMutableJSONValue.equals(_:)', V + ':257; ' + MV + ':232', [tP('MutableTests')],
    'INFO: the public method first checks that the value is a string (C compares length and bytes of any value, including raw).')
row('unsafe_yyjson_set_type', INTERNAL, 'UnsafeMutablePointer<RawMutableValue>.setType(_:_:)', CMV + ':115', None,
    'Retags a value while keeping its length bits; no public equivalent (public setters always rewrite the whole tag). No SPI shim.')
row('unsafe_yyjson_set_len', INTERNAL, 'UnsafeMutablePointer<RawMutableValue>.setLen(_:)', CRV + ':244', None,
    'Overwrites the length bits of a value; no public equivalent. No SPI shim.')
row('unsafe_yyjson_set_tag', INTERNAL, 'UnsafeMutablePointer<RawValue>.setTag(_:_:_:); UnsafeMutablePointer<RawMutableValue>.setTag(_:_:_:)', CRV + ':160; ' + CRV + ':239', None,
    'Writes an arbitrary type, subtype and length; no public equivalent (the public tag property is read-only). No SPI shim.')
row('unsafe_yyjson_inc_len', INTERNAL, 'UnsafeMutablePointer<RawMutableValue>.incLen()', CMV + ':120', None,
    'Increments the length bits of a container; only used inside the internal add/insert ports. No SPI shim.')
USET = 'INFO: the UnsafeMutableJSONValue setter is unchecked like the C function; the UnsafeJSONValue setter additionally refuses containers.'
row('unsafe_yyjson_set_raw', PUBLIC, 'UnsafeMutableJSONValue.set(rawUTF8NoCopy:); UnsafeJSONValue.set(rawUTF8NoCopy:)', MV + ':353; ' + VM + ':117', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_null', PUBLIC, 'UnsafeMutableJSONValue.setNull(); UnsafeJSONValue.setNull()', MV + ':291; ' + VM + ':20', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_bool', PUBLIC, 'UnsafeMutableJSONValue.set(_: Bool); UnsafeJSONValue.set(_: Bool)', MV + ':298; ' + VM + ':31', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_uint', PUBLIC, 'UnsafeMutableJSONValue.set(_: UInt64); UnsafeJSONValue.set(_: UInt64)', MV + ':305; ' + VM + ':42', [dP('MutWriteChecks'), tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_sint', PUBLIC, 'UnsafeMutableJSONValue.set(_: Int64); UnsafeJSONValue.set(_: Int64)', MV + ':312; ' + VM + ':54', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_fp_to_fixed', PUBLIC, 'UnsafeMutableJSONValue.setFixedPrecision(_:); UnsafeJSONValue.setFixedPrecision(_:)', MV + ':395; ' + VM + ':147', [dP('MutWriteChecks'), tP('ExtrasTests'), tP('MutableTests')],
    'INFO: both public methods first check that the value is a real number.')
row('unsafe_yyjson_set_fp_to_float', PUBLIC, 'UnsafeMutableJSONValue.setSinglePrecision(_:); UnsafeJSONValue.setSinglePrecision(_:)', MV + ':408; ' + VM + ':161', [dP('MutWriteChecks'), tP('MutableTests')],
    'INFO: both public methods first check that the value is a real number.')
row('unsafe_yyjson_set_float', PUBLIC, 'UnsafeMutableJSONValue.set(_: Float); UnsafeJSONValue.set(_: Float)', MV + ':333; ' + VM + ':87', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_double', PUBLIC, 'UnsafeMutableJSONValue.set(_: Double); UnsafeJSONValue.set(_: Double)', MV + ':326; ' + VM + ':75', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_real', PUBLIC, 'UnsafeMutableJSONValue.set(_: Double); UnsafeJSONValue.set(_: Double)', MV + ':326; ' + VM + ':75', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_str_noesc', PUBLIC, 'UnsafeMutableJSONValue.setStringNeedsNoEscaping(_:); UnsafeJSONValue.setStringNeedsNoEscaping(_:)', MV + ':381; ' + VM + ':132', [dP('MutWriteChecks'), tP('ExtrasTests')],
    'INFO: both public methods first check that the value is a string.')
row('unsafe_yyjson_set_strn', PUBLIC, 'UnsafeMutableJSONValue.set(utf8NoCopy:); UnsafeJSONValue.set(utf8NoCopy:)', MV + ':343; ' + VM + ':102', [tP('ExtrasTests')], USET)
row('unsafe_yyjson_set_str', PUBLIC, 'UnsafeMutableJSONValue.set(utf8NoCopy:); UnsafeJSONValue.set(utf8NoCopy:)', MV + ':343; ' + VM + ':102', [tP('ExtrasTests')],
    USET + ' Takes an explicit-length buffer instead of a NUL-terminated string.')
SETCTN_GAP = 'GAP: partial. C sets an arbitrary element count; the public method only produces an empty container (count 0). The general form is internal only (Sources/TJSON/Core/MutableValue.swift:%d). The public method is not called by any test.'
row('unsafe_yyjson_set_arr', PUBLIC, 'UnsafeMutableJSONValue.setEmptyArray()', MV + ':361', None, SETCTN_GAP % 206)
row('unsafe_yyjson_set_obj', PUBLIC, 'UnsafeMutableJSONValue.setEmptyObject()', MV + ':369', None, SETCTN_GAP % 211)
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
row('unsafe_yyjson_mut_equals', PUBLIC, 'UnsafeMutableJSONValue.isEqual(to:)', MV + ':252', [dS('MutChecks'), tP('MutableTests')])
UNCHK = 'INFO: reachable only through the checked public method, which gives the same result on valid input; the unchecked internal port (%s) has an SPI shim that the harness never calls, so it is only tested indirectly through the checked port.'
row('unsafe_yyjson_mut_obj_add', PUBLIC, 'UnsafeMutableJSONObject.add(key:value:)', MO + ':120', [dI('MutChecks'), tP('MutableTests')], UNCHK % 'unsafeMutObjAdd, Sources/TJSON/Core/MutableObject.swift:237')
row('unsafe_yyjson_mut_obj_remove', PUBLIC, 'UnsafeMutableJSONObject.removeValue(forKey:)', MO + ':160', [dI('MutChecks'), tM('MutableTests')], [LIMSTR, UNCHK % 'unsafeMutObjRemove, Sources/TJSON/Core/MutableObject.swift:252'])
row('unsafe_yyjson_mut_obj_replace', PUBLIC, 'UnsafeMutableJSONObject.replace(key:value:)', MO + ':180', [dI('MutChecks')], UNCHK % 'unsafeMutObjReplace, Sources/TJSON/Core/MutableObject.swift:281')
row('unsafe_yyjson_mut_obj_rotate', PUBLIC, 'UnsafeMutableJSONObject.rotate(toStartAt:)', MO + ':208', [dI('MutChecks'), tM('MutableTests')], UNCHK % 'unsafeMutObjRotate, Sources/TJSON/Core/MutableObject.swift:303')
PI = [dI('PtrChecks'), tP('PointerPatchTests')]
row('unsafe_yyjson_ptr_getx', PUBLIC, 'UnsafeJSONValue.resolve(pointer:)', P + ':17', PI, [LIMSTR, UNCHK % 'unsafePtrGetx, Sources/TJSON/Core/Pointer.swift:373'])
row('unsafe_yyjson_mut_ptr_getx', PUBLIC, 'UnsafeMutableJSONValue.resolve(pointer:); UnsafeMutableJSONValue.value(atPointer:context:)', P + ':63; ' + PC + ':71', PI, [GETX_GAP, LIMSTR, UNCHK % 'unsafeMutPtrGetx, Sources/TJSON/Core/Pointer.swift:410'])
row('unsafe_yyjson_mut_ptr_putx', PUBLIC, 'UnsafeMutableJSONValue.add(_:atPointer:in:createParents:); UnsafeMutableJSONValue.set(_:atPointer:in:createParents:)', P + ':83; ' + P + ':110', PI, [CTX_GAP, LIMSTR, UNCHK % 'mutPtrPutx, Sources/TJSON/Core/Pointer.swift:457'])
row('unsafe_yyjson_mut_ptr_replacex', PUBLIC, 'UnsafeMutableJSONValue.replace(atPointer:with:)', P + ':134', PI, [CTX_GAP, LIMSTR, UNCHK % 'unsafeMutPtrReplacex, Sources/TJSON/Core/Pointer.swift:629'])
row('unsafe_yyjson_mut_ptr_removex', PUBLIC, 'UnsafeMutableJSONValue.remove(atPointer:)', P + ':148', PI, [CTX_GAP, LIMSTR, UNCHK % 'unsafeMutPtrRemovex, Sources/TJSON/Core/Pointer.swift:658'])

# ---------------------------------------------------------------- typed pointer getters
TYPED = [
    ('bool', 'bool', 1312, 'ptrGetBool'),
    ('uint', 'uint64', 1322, 'ptrGetUInt'),
    ('sint', 'int64', 1335, 'ptrGetSInt'),
    ('real', 'real', 1348, 'ptrGetReal'),
    ('num', 'double', 1358, 'ptrGetNum'),
    ('str', 'string (or utf8)', 1377, 'ptrGetStr'),
]
for c, acc, line, port in TYPED:
    row('yyjson_ptr_get_' + c, PUBLIC, 'UnsafeJSONValue.value(atPointer:)?.%s (composition)' % acc, P + ':7', [dS('PtrChecks'), tP('PointerPatchTests')],
        ['GAP: no dedicated public API; reachable only as the optional-chaining composition, which has the same semantics. The dedicated internal port %s (Sources/TJSON/Core/Pointer.swift:%d) is what the SPI test covers and is not reachable from public API.' % (port, line), LIMSTR])

# ---------------------------------------------------------------- deprecated aliases
DEP = 'INFO: deprecated C alias of %s; there is no separately named Swift alias, and the harness never calls the deprecated name.'
row('yyjson_doc_get_pointer', PUBLIC, 'UnsafeJSONDocument.value(atPointer:); JSONDocument.value(atPointer:)', P + ':33', PT, [LIMSTR, DEP % 'yyjson_doc_ptr_get'])
row('yyjson_doc_get_pointern', PUBLIC, 'UnsafeJSONDocument.value(atPointer:); JSONDocument.value(atPointer:)', P + ':33', PT, [LIMSTR, DEP % 'yyjson_doc_ptr_getn'])
row('yyjson_mut_doc_get_pointer', PUBLIC, 'UnsafeMutableJSONDocument.value(atPointer:); MutableJSONDocument.value(atPointer:)', P + ':164', PT, [LIMSTR, DEP % 'yyjson_mut_doc_ptr_get'])
row('yyjson_mut_doc_get_pointern', PUBLIC, 'UnsafeMutableJSONDocument.value(atPointer:); MutableJSONDocument.value(atPointer:)', P + ':164', PT, [LIMSTR, DEP % 'yyjson_mut_doc_ptr_getn'])
row('yyjson_get_pointer', PUBLIC, 'UnsafeJSONValue.value(atPointer:); JSONValue.value(atPointer:)', P + ':7', PT, [LIMSTR, DEP % 'yyjson_ptr_get'])
row('yyjson_get_pointern', PUBLIC, 'UnsafeJSONValue.value(atPointer:); JSONValue.value(atPointer:)', P + ':7', PT, [LIMSTR, DEP % 'yyjson_ptr_getn'])
row('yyjson_mut_get_pointer', PUBLIC, 'UnsafeMutableJSONValue.value(atPointer:); MutableJSONValue.value(atPointer:)', P + ':53', PT, [LIMSTR, DEP % 'yyjson_mut_ptr_get'])
row('yyjson_mut_get_pointern', PUBLIC, 'UnsafeMutableJSONValue.value(atPointer:); MutableJSONValue.value(atPointer:)', P + ':53', PT, [LIMSTR, DEP % 'yyjson_mut_ptr_getn'])
row('unsafe_yyjson_get_pointer', PUBLIC, 'UnsafeJSONValue.value(atPointer:)', P + ':7', PI,
    [LIMSTR, 'INFO: deprecated C alias of unsafe_yyjson_ptr_getx with the error discarded; reachable only through the checked public method. The unchecked internal port (unsafePtrGetx, Sources/TJSON/Core/Pointer.swift:373) is not directly tested.'])
row('unsafe_yyjson_mut_get_pointer', PUBLIC, 'UnsafeMutableJSONValue.value(atPointer:)', P + ':53', PI,
    [LIMSTR, 'INFO: deprecated C alias of unsafe_yyjson_mut_ptr_getx with ctx and err discarded; reachable only through the checked public method. The unchecked internal port (unsafeMutPtrGetx, Sources/TJSON/Core/Pointer.swift:410) is not directly tested.'])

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

VMISS = 'No version constant exists anywhere in Sources/TJSON.'
const('YYJSON_VERSION_MAJOR', MISSING, notes=VMISS + ' C value: 0.')
const('YYJSON_VERSION_MINOR', MISSING, notes=VMISS + ' C value: 13.')
const('YYJSON_VERSION_PATCH', MISSING, notes=VMISS + ' C value: 0.')
const('YYJSON_VERSION_HEX', MISSING, notes=VMISS + ' C value: 0x000D00.')
const('YYJSON_VERSION_STRING', MISSING, notes=VMISS + ' C value: "0.13.0".')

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
MASK = 'Internal let only. The public tag property returns the raw byte, but no public mask or shift constant exists to decode it (type and subtype are exposed as properties instead).'
const('YYJSON_TYPE_MASK', INTERNAL, 'typeMask', CRV + ':59', MASK)
const('YYJSON_TYPE_BIT', INTERNAL, 'typeBit', CRV + ':60', MASK)
const('YYJSON_SUBTYPE_MASK', INTERNAL, 'subtypeMask', CRV + ':61', MASK)
const('YYJSON_SUBTYPE_BIT', INTERNAL, 'subtypeBit', CRV + ':62', MASK)
const('YYJSON_RESERVED_MASK', INTERNAL, 'reservedMask', CRV + ':63', MASK)
const('YYJSON_RESERVED_BIT', MISSING, notes='No reservedBit constant exists, not even internally (reservedMask does).')
const('YYJSON_TAG_MASK', INTERNAL, 'tagMask', CRV + ':64', MASK)
const('YYJSON_TAG_BIT', INTERNAL, 'tagBit', CRV + ':65', MASK)
const('YYJSON_PADDING_SIZE', PUBLIC, 'UnsafeJSONDocument.paddingSize', RD + ':71')

const('yyjson_alc', PUBLIC, 'JSONAllocator', AL + ':20', 'Fields malloc, realloc, free and ctx are the public properties malloc (:51), realloc (:54), free (:57) and context (:60).')
const('yyjson_doc', PUBLIC, 'UnsafeJSONDocument; JSONDocument', RD + ':8', 'Opaque handle. The C struct fields are reachable only as root, readSize and valueCount; alc and str_pool are internal (RawDocument, Sources/TJSON/Core/RawValue.swift:32).')
const('yyjson_val', PUBLIC, 'UnsafeJSONValue; JSONValue', V + ':8', 'Opaque handle. The tag and uni fields are internal (RawValue, Sources/TJSON/Core/RawValue.swift:16); only the low tag byte is public.')
const('yyjson_val_uni', INTERNAL, 'RawValue.uni', CRV + ':16', 'The payload union is stored as a UInt64 inside the internal RawValue; there is no public union type. Its contents are reachable through the typed accessors.')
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
const('YYJSON_WRITE_FP_FLAG_BITS', INTERNAL, 'writeFPFlagBits', CNW + ':13', 'Internal let only; the bit layout is observable through JSONWriteOptions.rawValue but no constant is public.')
const('YYJSON_WRITE_FP_PREC_BITS', INTERNAL, 'writeFPPrecBits', CNW + ':14', 'Internal let only; the bit layout is observable through JSONWriteOptions.rawValue but no constant is public.')
const('YYJSON_WRITE_FP_TO_FIXED', PUBLIC, 'JSONWriteOptions.fixedPrecision(_:)', WO + ':79', 'Function-like macro mapped to a static function.')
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
const('yyjson_ptr_ctx', PUBLIC, 'UnsafeJSONPointerContext', PC + ':7', 'GAP: ctn is container (:21) and old is removed (:27), but pre is not exposed. Unsafe tier only, and it can only be filled by value(atPointer:context:), not by add, set, replace or remove.')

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
