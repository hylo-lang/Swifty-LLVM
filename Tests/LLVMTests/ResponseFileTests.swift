import Foundation
import SwiftyLLVM
import XCTest

final class ResponseFileTests: XCTestCase {

  func testExpansion() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).rsp")
    defer { try? FileManager.default.removeItem(at: file) }
    #if os(Windows)
      let contents = #""C:\source files\main.hylo" -v"#
      let path = #"C:\source files\main.hylo"#
    #else
      let contents = #"'source files/main.hylo' -v"#
      let path = "source files/main.hylo"
    #endif
    try contents.write(to: file, atomically: true, encoding: .utf8)

    let reference = "@\(file.path)"
    XCTAssertEqual(
      try ["a", reference, "b", reference, "c"].expandingResponseFiles(),
      ["a", path, "-v", "b", path, "-v", "c"])

    try "".write(to: file, atomically: true, encoding: .utf8)
    XCTAssertEqual(try ["a", reference, "b"].expandingResponseFiles(), ["a", "b"])
  }

  func testMissingFile() throws {
    let reference = "@\(UUID()).rsp"
    XCTAssertEqual(try [reference].expandingResponseFiles(), [reference])
  }

  func testRecursiveInclusion() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).rsp")
    defer { try? FileManager.default.removeItem(at: file) }

    let reference = "@\(file.path)"
    try "\"\(reference)\"".write(to: file, atomically: true, encoding: .utf8)

    XCTAssertThrowsError(try [reference].expandingResponseFiles())
  }

}
