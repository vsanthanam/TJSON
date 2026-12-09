import CYYJSON
import Foundation
@_spi(Testing) import TJSON

@inline(__always)
func now() -> UInt64 {
    #if canImport(Darwin)
    clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
    #elseif os(Windows)
    DispatchTime.now().uptimeNanoseconds
    #else
    var time = timespec()
    clock_gettime(CLOCK_MONOTONIC, &time)
    return UInt64(time.tv_sec) &* 1_000_000_000 &+ UInt64(time.tv_nsec)
    #endif
}

struct Measurement {
    var best: UInt64 = .max
    var total: UInt64 = 0
    var runs: Int = 0
    var bestOfFirstSite: UInt64 = .max
    var bestOfSecondSite: UInt64 = .max

    var mean: Double {
        Double(total) / Double(max(runs, 1))
    }

    mutating func add(_ ns: UInt64) {
        best = min(best, ns)
        total += ns
        runs += 1
    }

    mutating func add(_ ns: UInt64, secondSite: Bool) {
        add(ns)
        if secondSite {
            bestOfSecondSite = min(bestOfSecondSite, ns)
        } else {
            bestOfFirstSite = min(bestOfFirstSite, ns)
        }
    }
}

@inline(never) @_optimize(none)
func opaque(_ body: @escaping () -> Void) -> () -> Void {
    body
}

func race(budget: Double, _ a: () -> Void, _ b: () -> Void) -> (Measurement, Measurement) {
    #if TJSON_BENCH_SPECIALIZED_RACE
    return timed(budget: budget, a, b)
    #else
    return withoutActuallyEscaping(a) { a in
        withoutActuallyEscaping(b) { b in
            timed(budget: budget, opaque(a), opaque(b))
        }
    }
    #endif
}

func timed(budget: Double, _ a: () -> Void, _ b: () -> Void) -> (Measurement, Measurement) {
    var ma = Measurement()
    var mb = Measurement()
    a()
    b()
    let deadline = now() + UInt64(budget * 1e9)
    var flip = false
    repeat {
        if flip {
            let t0 = now()
            b()
            mb.add(now() - t0, secondSite: true)
            let t1 = now()
            a()
            ma.add(now() - t1, secondSite: true)
        } else {
            let t0 = now()
            a()
            ma.add(now() - t0, secondSite: false)
            let t1 = now()
            b()
            mb.add(now() - t1, secondSite: false)
        }
        flip.toggle()
    } while now() < deadline || ma.runs < 5
    return (ma, mb)
}

func pad(_ s: String, _ n: Int) -> String {
    s.count >= n ? s : s + String(repeating: " ", count: n - s.count)
}

func lpad(_ s: String, _ n: Int) -> String {
    s.count >= n ? s : String(repeating: " ", count: n - s.count) + s
}

func fmt(_ v: Double, _ digits: Int = 2) -> String {
    String(format: "%.\(digits)f", v)
}

var ratios: [String: [Double]] = [:]

let printsSites = ProcessInfo.processInfo.environment["TJSON_BENCH_SITES"] != nil

func siteLine(_ group: String, _ name: String, _ c: Measurement, _ s: Measurement) {
    guard printsSites, c.bestOfSecondSite != .max, s.bestOfSecondSite != .max else { return }
    func spread(_ m: Measurement) -> String {
        fmt(Double(m.bestOfSecondSite) / Double(m.bestOfFirstSite) * 100, 1)
    }
    print("sites \(pad(group, 17)) \(pad(name, 26)) yyjson \(c.bestOfFirstSite) \(c.bestOfSecondSite) ns (\(spread(c))%)  TJSON \(s.bestOfFirstSite) \(s.bestOfSecondSite) ns (\(spread(s))%)")
}

func line(_ group: String, _ name: String, _ bytes: Int, _ c: Measurement, _ s: Measurement) {
    let cg = Double(bytes) / Double(c.best)
    let sg = Double(bytes) / Double(s.best)
    let ratio = Double(c.best) / Double(s.best)
    ratios[group, default: []].append(ratio)
    print("\(pad(group, 17)) \(pad(name, 26)) \(lpad(fmt(cg), 7)) GB/s  \(lpad(fmt(sg), 7)) GB/s  \(lpad(fmt(c.mean / s.mean * 100, 1), 6))%  \(lpad(fmt(ratio * 100, 1), 6))%")
    siteLine(group, name, c, s)
}

func operationLine(_ group: String, _ name: String, _ ops: Int, _ c: Measurement, _ s: Measurement) {
    let cn = Double(c.best) / Double(ops)
    let sn = Double(s.best) / Double(ops)
    let ratio = Double(c.best) / Double(s.best)
    ratios[group, default: []].append(ratio)
    print("\(pad(group, 17)) \(pad(name, 26)) \(lpad(fmt(cn), 7)) ns/op \(lpad(fmt(sn), 7)) ns/op  \(lpad(fmt(c.mean / s.mean * 100, 1), 6))%  \(lpad(fmt(ratio * 100, 1), 6))%")
    siteLine(group, name, c, s)
}

func minifyWithC(_ bytes: [UInt8]) -> [UInt8] {
    bytes.withUnsafeBytes { raw in
        let doc = yyjson_read(raw.baseAddress!.assumingMemoryBound(to: CChar.self), raw.count, 0)
        defer { yyjson_doc_free(doc) }
        var len = 0
        let out = yyjson_write(doc, 0, &len)!
        defer { free(out) }
        return [UInt8](UnsafeRawBufferPointer(start: out, count: len))
    }
}

func prettyWithC(_ bytes: [UInt8]) -> [UInt8] {
    bytes.withUnsafeBytes { raw in
        let doc = yyjson_read(raw.baseAddress!.assumingMemoryBound(to: CChar.self), raw.count, 0)
        defer { yyjson_doc_free(doc) }
        var len = 0
        let out = yyjson_write(doc, YYJSON_WRITE_PRETTY, &len)!
        defer { free(out) }
        return [UInt8](UnsafeRawBufferPointer(start: out, count: len))
    }
}

func benchRead(_ name: String, _ bytes: [UInt8], budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let (c, s) = race(
            budget: budget,
            {
                let doc = yyjson_read_opts(cptr, raw.count, 0, nil, nil)
                precondition(doc != nil)
                yyjson_doc_free(doc)
            },
            {
                let doc = try! UnsafeJSONDocument.read(raw)
                doc.free()
            }
        )
        line(group, name, raw.count, c, s)
    }
}

func benchReadInPlace(_ name: String, _ bytes: [UInt8], budget: Double, group: String) {
    let scratch = UnsafeMutableRawBufferPointer.allocate(byteCount: bytes.count + 4, alignment: 16)
    defer { scratch.deallocate() }
    bytes.withUnsafeBytes { raw in
        let cptr = scratch.baseAddress!.assumingMemoryBound(to: CChar.self)
        let (c, s) = race(
            budget: budget,
            {
                memcpy(scratch.baseAddress!, raw.baseAddress!, raw.count)
                memset(scratch.baseAddress! + raw.count, 0, 4)
                let doc = yyjson_read_opts(cptr, raw.count, YYJSON_READ_INSITU, nil, nil)
                precondition(doc != nil)
                yyjson_doc_free(doc)
            },
            {
                memcpy(scratch.baseAddress!, raw.baseAddress!, raw.count)
                let doc = try! UnsafeJSONDocument.read(inPlace: scratch, count: raw.count)
                doc.free()
            }
        )
        line(group, name, raw.count, c, s)
    }
}

func benchWrite(_ name: String, _ bytes: [UInt8], _ flags: UInt32, budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let cdoc = yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        let sdoc = try! UnsafeJSONDocument.read(raw, allocator: setupAllocator)
        defer {
            yyjson_doc_free(cdoc)
            sdoc.free()
        }
        var outLen = 0
        let (c, s) = race(
            budget: budget,
            {
                var len = 0
                let out = yyjson_write_opts(cdoc, flags, nil, &len, nil)
                precondition(out != nil)
                outLen = len
                free(out)
            },
            {
                let out = try! sdoc.write(options: JSONWriteOptions(rawValue: flags))
                free(out.baseAddress)
            }
        )
        line(group, name, outLen, c, s)
        if ProcessInfo.processInfo.environment["TJSON_BENCH_ADDR"] != nil {
            var len = 0
            let cout = yyjson_write_opts(cdoc, flags, nil, &len, nil)
            free(cout)
            let sout = try! sdoc.write(options: JSONWriteOptions(rawValue: flags))
            free(sout.baseAddress)
            func firstString(_ doc: UnsafeRawPointer) -> UInt {
                doc.load(as: UnsafeRawPointer.self).load(fromByteOffset: 24, as: UInt.self)
            }
            func hex(_ v: UInt) -> String { String(v, radix: 16) }
            print("    addr yyjson: values \(hex(UInt(bitPattern: yyjson_doc_get_root(cdoc)))) first string \(hex(firstString(UnsafeRawPointer(cdoc)))) output \(hex(UInt(bitPattern: cout)))")
            print("    addr TJSON:  values \(hex(UInt(bitPattern: sdoc.spiPointer.load(as: UnsafeRawPointer.self)))) first string \(hex(firstString(UnsafeRawPointer(sdoc.spiPointer)))) output \(hex(UInt(bitPattern: sout.baseAddress)))")
        }
    }
}

func benchMutableWrite(_ name: String, _ bytes: [UInt8], _ flags: UInt32, budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let cdoc = yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        let sdoc = try! UnsafeJSONDocument.read(raw, allocator: setupAllocator)
        let cmut = yyjson_doc_mut_copy(cdoc, setupAllocatorC)!
        let smut = UnsafeMutableJSONDocument.make(copying: sdoc, allocator: setupAllocator)!
        defer {
            yyjson_doc_free(cdoc)
            sdoc.free()
            yyjson_mut_doc_free(cmut)
            smut.free()
        }
        var outLen = 0
        let (c, s) = race(
            budget: budget,
            {
                var len = 0
                let out = yyjson_mut_write_opts(cmut, flags, nil, &len, nil)
                precondition(out != nil)
                outLen = len
                free(out)
            },
            {
                let out = try! smut.write(options: JSONWriteOptions(rawValue: flags))
                free(out.baseAddress)
            }
        )
        line(group, name, outLen, c, s)
    }
}

let args = CommandLine.arguments
guard args.count >= 2 else {
    print("usage: tjson-bench <data-dir> [seconds-per-case] [group-prefix]")
    print("The control-* groups run only when the prefix selects them. They race yyjson against a")
    print("second copy of yyjson compiled from the same source, which shows how far two builds of")
    print("identical code drift apart on this machine.")
    print("Documents that the timed code walks are allocated on a page boundary on both sides, so that")
    print("neither side's document sits better in the cache than the other's. TJSON_BENCH_PLACE=4096+16")
    print("moves both by 16 bytes, TJSON_BENCH_PLACE=malloc leaves the placement to malloc, and")
    print("TJSON_BENCH_ADDR=1 prints where the documents of the merge groups are.")
    exit(2)
}
let dir = args[1]
let budget = args.count >= 3 ? Double(args[2]) ?? 0.5 : 0.5
#if TJSON_BENCH_EXTRA
if ProcessInfo.processInfo.environment["TJSON_BENCH_LONG_STRINGS"] != nil {
    spiReadsWithLongStringReaders = true
    spiWritesWithLongStringWriters = true
}
#endif
let filter = args.count >= 4 ? args[3] : ""

let names = try FileManager.default.contentsOfDirectory(atPath: dir).filter { $0.hasSuffix(".json") }.sorted()
var datasets: [(String, [UInt8])] = []
for name in names {
    guard let data = FileManager.default.contents(atPath: dir + "/" + name) else { continue }
    datasets.append((name, [UInt8](data)))
}

print("\(pad("benchmark", 17)) \(pad("dataset", 26)) \(lpad("yyjson", 12))  \(lpad("TJSON", 12))  \(lpad("mean", 7))  \(lpad("best", 7))")

func enabled(_ group: String) -> Bool {
    if filter.hasSuffix("=") { return group == filter.dropLast() }
    return filter.isEmpty || group.hasPrefix(filter)
}

if enabled("read") {
    for (name, bytes) in datasets {
        benchRead(name, bytes, budget: budget, group: "read")
    }
}
if enabled("read-minified") {
    for (name, bytes) in datasets {
        benchRead(name, minifyWithC(bytes), budget: budget, group: "read-minified")
    }
}
if enabled("read-pretty") {
    for (name, bytes) in datasets {
        benchRead(name, prettyWithC(bytes), budget: budget, group: "read-pretty")
    }
}
if enabled("read-in-place") {
    for (name, bytes) in datasets {
        benchReadInPlace(name, bytes, budget: budget, group: "read-in-place")
    }
}
if enabled("write-minify") {
    for (name, bytes) in datasets {
        benchWrite(name, bytes, 0, budget: budget, group: "write-minify")
    }
}
if enabled("write-pretty") {
    for (name, bytes) in datasets {
        benchWrite(name, bytes, YYJSON_WRITE_PRETTY, budget: budget, group: "write-pretty")
    }
}
if enabled("write-float") {
    for (name, bytes) in datasets where ["canada.json", "mesh.json", "numbers.json", "marine_ik.json"].contains(name) {
        benchWrite(name, bytes, 1 << 27, budget: budget, group: "write-float")
    }
}
if enabled("write-fixed") {
    for (name, bytes) in datasets where ["canada.json", "mesh.json", "numbers.json", "marine_ik.json"].contains(name) {
        benchWrite(name, bytes, 6 << 28, budget: budget, group: "write-fixed")
    }
}
if enabled("write-escape") {
    for (name, bytes) in datasets {
        benchWrite(name, bytes, YYJSON_WRITE_ESCAPE_UNICODE | YYJSON_WRITE_ESCAPE_SLASHES, budget: budget, group: "write-escape")
    }
}
if enabled("mut-write-minify") {
    for (name, bytes) in datasets {
        benchMutableWrite(name, bytes, 0, budget: budget, group: "mut-write-minify")
    }
}
if enabled("mut-write-pretty") {
    for (name, bytes) in datasets {
        benchMutableWrite(name, bytes, YYJSON_WRITE_PRETTY, budget: budget, group: "mut-write-pretty")
    }
}
if enabled("incr-64k") {
    for (name, bytes) in datasets {
        benchIncremental(name, bytes, chunk: 64 * 1024, budget: budget, group: "incr-64k")
    }
}
if enabled("incr-whole") {
    for (name, bytes) in datasets {
        benchIncremental(name, bytes, chunk: Int.max, budget: budget, group: "incr-whole")
    }
}
runMutableBenchmarks(dataDir: dir, budget: budget)
runControlBenchmarks(datasets, budget: budget)
runPhaseBenchmarks(budget: budget)
#if TJSON_BENCH_EXTRA
runExtraBenchmarks(datasets, budget: budget)
#endif

print("")
for group in ratios.keys.sorted() {
    let values = ratios[group]!
    let geo = exp(values.map { log($0) }.reduce(0, +) / Double(values.count))
    print("\(pad(group, 17)) geometric mean TJSON/yyjson speed: \(fmt(geo * 100, 1))%  (min \(fmt(values.min()! * 100, 1))%, max \(fmt(values.max()! * 100, 1))%)")
}
