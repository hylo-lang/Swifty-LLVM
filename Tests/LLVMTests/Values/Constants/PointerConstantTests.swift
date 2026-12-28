import XCTest

@testable import SwiftyLLVM

final class PointerConstantTests: XCTestCase {

  func testPointerToInteger() throws {
    var m = try Module("foo", targetMachine: .host())
    let g = m.addGlobalVariable("g", m.i64)
    let p = m.constantPointerToInteger(bitPattern: g)
    let q = m.constantPointerToInteger(bitPattern: g)
    XCTAssertEqual(p, q)
  }

  func testIntegerToPointer() throws {
    var m = try Module("foo", targetMachine: .host())
    let x = m.iptr.unsafe[].zero
    let p = m.constantIntegerToPointer(bitPattern: x)
    let q = m.constantIntegerToPointer(bitPattern: x)
    XCTAssertEqual(p, q)
  }

  func testGetElementPointer() throws {
    var m = try Module("foo", targetMachine: .host())
    let t = m.arrayType(8, m.i8)
    let g = m.addGlobalVariable("g", t)
    let p = m.constantGetElementPointer(of: g, typed: t, indices: [m.i32.unsafe[].zero.v])
    XCTAssertEqual(p, g.v)
  }

}
