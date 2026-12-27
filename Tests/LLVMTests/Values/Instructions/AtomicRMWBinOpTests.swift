import XCTest

@testable import SwiftyLLVM

final class AtomicRMWBinOpTests: XCTestCase {

  func testLLVMRoundTrip() {
    for op in AtomicRMWBinOp.allCases {
      XCTAssertEqual(AtomicRMWBinOp(llvm: op.llvm), op)
    }
  }

  func testIntegerOperations() throws {
    var m = try Module("foo", targetMachine: .host())

    for operation in AtomicRMWBinOp.integerOperations {
      let f = m.declareFunction(
        "f_\(operation)", m.functionType(from: [m.ptr.t, m.i64.t], to: m.i64.t))
      let b = m.appendBlock(to: f)
      let p = m.endOf(b)
      let a = f.unsafe[].parameters[0]
      let v = f.unsafe[].parameters[1]
      let r = m.insertAtomicRMW(
        a, operation: operation, value: v, ordering: .monotonic, singleThread: false, at: p)
      m.insertReturn(r, at: m.endOf(b))
    }

    XCTAssertNoThrow(try m.verify())
  }

  func testFloatingPointOperations() throws {
    var m = try Module("foo", targetMachine: .host())

    for operation in AtomicRMWBinOp.floatingPointOperations {
      let f = m.declareFunction(
        "f_\(operation)", m.functionType(from: [m.ptr.t, m.double.t], to: m.double.t))
      let b = m.appendBlock(to: f)
      let p = m.endOf(b)
      let a = f.unsafe[].parameters[0]
      let v = f.unsafe[].parameters[1]
      let r = m.insertAtomicRMW(
        a, operation: operation, value: v, ordering: .monotonic, singleThread: false, at: p)
      m.insertReturn(r, at: m.endOf(b))
    }

    XCTAssertNoThrow(try m.verify())
  }

}
