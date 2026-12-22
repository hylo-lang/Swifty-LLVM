import XCTest

@testable import SwiftyLLVM

final class ModuleTests: XCTestCase {

  func testModuleName() throws {
    var m = try Module("foo", targetMachine: .host())
    XCTAssertEqual(m.name, "foo")
    m.name = "bar"
    XCTAssertEqual(m.name, "bar")
  }

  func testTypeNamed() throws {
    var m = try Module("foo", targetMachine: .host())
    let t = m.structType(named: "T", [])
    let u = try XCTUnwrap(m.type(named: "T"))
    XCTAssertEqual(t.t, u)
    XCTAssertNil(m.type(named: "U"))
  }

  func testPointerSizedInteger() throws {
    let m = try Module("foo", targetMachine: .host())
    let t = m.iptr
    XCTAssertEqual(m.layout.storageSize(of: t), m.layout.pointerSize)
    XCTAssertEqual(m.layout.storageSize(of: t), MemoryLayout<UnsafeRawPointer>.size)
  }

  func testFunctionNamed() throws {
    var m = try Module("foo", targetMachine: .host())
    let f = m.declareFunction("fn", m.functionType(from: []))
    let g = try XCTUnwrap(m.function(named: "fn"))
    XCTAssertEqual(f, g)
    XCTAssertNil(m.type(named: "gn"))
  }

  func testIntrinsicNamed() throws {
    var m = try Module("foo", targetMachine: .host())
    let f = try XCTUnwrap(m.intrinsic(named: IntrinsicFunction.llvm.trap))
    let g = try XCTUnwrap(m.intrinsic(named: IntrinsicFunction.llvm.trap))
    XCTAssertEqual(f, g)
  }

  func testGlobalNamed() throws {
    var m = try Module("foo", targetMachine: .host())
    let x = m.declareGlobalVariable("gl", m.ptr)
    let y = try XCTUnwrap(m.global(named: "gl"))
    XCTAssertEqual(x, y)
    XCTAssertNil(m.type(named: "gn"))

    let z = m.declareGlobalVariable("gl", m.ptr)
    XCTAssertEqual(x, z)
  }

  func testAddGlobalVariable() throws {
    var m = try Module("foo", targetMachine: .host())
    let x = m.addGlobalVariable("g", m.ptr)
    let y = m.addGlobalVariable("g", m.ptr)
    XCTAssertNotEqual(x, y)
  }

  func testVerify() throws {
    var m = try Module("foo", targetMachine: .host())
    XCTAssertNoThrow(try m.verify())

    let f = m.declareFunction("fn", m.functionType(from: []))
    m.appendBlock(to: f)
    XCTAssertThrowsError(try m.verify())
  }

  func testCompile() throws {
    var m = try Module("foo", targetMachine: .host())
    let i32 = m.integerType(32)

    let f = m.declareFunction("main", m.functionType(from: [], to: i32.t))
    let b = m.appendBlock(to: f)
    m.insertReturn(i32.unsafe[].zero, at: m.endOf(b))

    let a = try m.compile(.assembly)
    XCTAssertNotEqual(a.count, 0)
  }

  func testStandardModulePasses() throws {
    var m = try Module("foo", targetMachine: .host())
    let i32 = m.integerType(32)

    let f = m.declareFunction("main", m.functionType(from: [], to: i32.t))
    let b = m.appendBlock(to: f)
    m.insertReturn(m.i32.unsafe[].zero, at: m.endOf(b))

    m.runDefaultModulePasses()
  }

  func testTargetAndDataLayout() throws {
    let m = try Module("foo", targetMachine: .host())
    let s = m.llCode()
    XCTAssert(s.contains("target triple = \"\(m.targetMachine.triple)\""), s)
    XCTAssert(s.contains("target datalayout = "), s)
  }

  /// Passes must compute offsets using the data layout of the target (32-bit pointers).
  func testModulePassesUseDataLayoutOfTarget() throws {
    #if !SWIFTY_LLVM_CROSS_COMPILATION_ENABLED
      throw XCTSkip()
    #else
      let t = try TargetSpecification(target: .init("armv7-unknown-linux-gnueabihf"))
      var m = Module("foo", targetMachine: .init(target: t))
      let pair = m.structType([m.ptr.t, m.ptr.t])

      // Returns the address of the second pointer in `pair`.
      let f = m.declareFunction("second", m.functionType(from: [m.ptr.t], to: m.ptr.t))
      let b = m.appendBlock(to: f)
      let p = m.insertGetStructElementPointer(
        of: f.unsafe[].parameters[0], typed: pair, index: 1, at: m.endOf(b))
      m.insertReturn(p, at: m.endOf(b))

      m.runDefaultModulePasses(optimization: .default)

      let s = m.llCode()
      // The 1st index is at offset of 4 because the size of `ptr` members in `pair` is 4 bytes.
      XCTAssert(s.contains("getelementptr inbounds nuw i8, ptr %0, i32 4"), s)
    #endif
  }

}
