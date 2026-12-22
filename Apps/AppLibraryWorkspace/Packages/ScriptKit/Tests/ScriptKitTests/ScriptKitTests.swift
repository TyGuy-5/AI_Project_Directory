import XCTest
@testable import ScriptKit

final class ScriptKitTests: XCTestCase {
    private func makeController(output: NSMutableString, plots: NSMutableArray? = nil) -> ScriptDebugController {
        ScriptDebugController(
            debugEnabled: false,
            breakpoints: [],
            onPause: { _ in },
            onOutput: { text, isErr in
                output.append(isErr ? "ERR:\(text)" : text)
            },
            onPlot: { plot in plots?.add(plot) },
            onFileMutated: { }
        )
    }

    func testPythonArithmeticAndLoop() throws {
        let out = NSMutableString()
        let ctrl = makeController(output: out)
        let interp = PythonInterpreter(debug: ctrl)
        try interp.execute(source: """
        total = 0
        for i in range(1, 5):
            total = total + i
        print(total)
        """)
        XCTAssertTrue(out.contains("10"), "Expected 10 in output, got: \(out)")
    }

    func testCArithmeticAndPrintf() throws {
        let out = NSMutableString()
        let ctrl = makeController(output: out)
        let interp = CInterpreter(debug: ctrl)
        try interp.execute(source: """
        #include <stdio.h>
        int main() {
            int sum = 0;
            for (int i = 1; i <= 5; i++) {
                sum = sum + i;
            }
            printf("%d\\n", sum);
            return 0;
        }
        """)
        XCTAssertTrue(out.contains("15"), "Expected 15 in output, got: \(out)")
    }

    func testRVectorMean() throws {
        let out = NSMutableString()
        let ctrl = makeController(output: out)
        let interp = RInterpreter(debug: ctrl)
        try interp.execute(source: """
        x <- c(2, 4, 6, 8)
        cat(mean(x), "\\n")
        """)
        XCTAssertTrue(out.contains("5"), "Expected 5 in output, got: \(out)")
    }

    func testPathTraversalRejected() {
        XCTAssertThrowsError(try ScriptFileStore.resolveSafeURL("../../etc/passwd", forWriting: false))
        XCTAssertThrowsError(try ScriptFileStore.resolveSafeURL("../secret.csv", forWriting: true))
    }

    func testCustomDataDirectoryProvider() {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("ScriptKitTest-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        ScriptFileStore.configureDataDirectory { tmp }
        XCTAssertEqual(ScriptFileStore.dataDirectoryURL().standardizedFileURL, tmp.standardizedFileURL)
    }

    func testLanguageDetection() {
        XCTAssertEqual(ScriptLanguage.detect(from: "analyze.py"), .python)
        XCTAssertEqual(ScriptLanguage.detect(from: "dsp.c"), .c)
        XCTAssertEqual(ScriptLanguage.detect(from: "stats.R"), .r)
        XCTAssertNil(ScriptLanguage.detect(from: "notes.txt"))
    }

    func testEvalQuickPublicAccess() {
        XCTAssertEqual(PythonInterpreter.evalQuick("2 + 3 * 4", locals: [:]), "14")
        XCTAssertEqual(CInterpreter.evalQuick("10 + 5", locals: [:]), "15")
        XCTAssertEqual(RInterpreter.evalQuick("2 + 2", locals: [:]), "4")
    }
}
