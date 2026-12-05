import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
guard let command = arguments.first else {
    print("usage: tjson-diff <read|write|mutwrite|numbers|incr|misc|mut|ptr|patch> ...")
    exit(2)
}
let rest = Array(arguments.dropFirst())

func run() {
    switch command {
    case "read":
        runReadChecks(rest)
    case "write":
        runWriteChecks(rest)
    case "mutwrite":
        runMutWriteChecks(rest)
    case "numbers":
        runNumberChecks(rest)
    case "incr":
        runIncrChecks(rest)
    case "misc":
        runMiscChecks(rest)
    case "mut":
        runMutChecks(rest)
    case "ptr":
        runPtrChecks(rest)
    case "patch":
        runPatchChecks(rest)
    default:
        print("unknown command \(command)")
        exit(2)
    }
    finish()
}

#if os(Windows)
let done = DispatchSemaphore(value: 0)
let thread = Thread {
    run()
    done.signal()
}
thread.stackSize = 1 << 29
thread.start()
done.wait()
#else
run()
#endif
