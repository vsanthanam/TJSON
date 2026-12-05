import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
guard let command = arguments.first else {
    print("usage: tjson-diff <read|write|mutwrite|numbers|incr|misc|mut|ptr|patch> ...")
    exit(2)
}
let rest = Array(arguments.dropFirst())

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
