import Foundation
import PXEncCLI

/// `pxenc`: the ProEncrypter engine from the command line. All logic lives in PXEncCLI.
func standardError(_ line: String) {
    FileHandle.standardError.write(Data((line + "\n").utf8))
}

let status: Int32
do {
    let invocation = try ArgumentParser.parse(Array(CommandLine.arguments.dropFirst()))
    let runner = CommandRunner(
        terminal: TerminalPasswordReader(),
        standardInput: StandardInputPasswordReader(),
        print: { Swift.print($0) },
        printError: standardError,
        // Only a terminal can redraw a line; logs and pipes get the result lines alone.
        progress: isatty(STDERR_FILENO) == 1
            ? ProgressDisplay { FileHandle.standardError.write(Data($0.utf8)) }
            : nil
    )
    status = runner.run(invocation)
} catch {
    standardError("pxenc: \(error) Try 'pxenc --help'.")
    status = 2
}
exit(status)
