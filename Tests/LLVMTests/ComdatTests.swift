import SwiftyLLVM
import XCTest

/// Tests of comdats on targets with different object file formats, requiring cross-compilation.
final class ComdatTests: XCTestCase {

  /// Targets supporting comdats, paired with the selection kinds that they support.
  private static let targets = [
    ("x86_64-unknown-linux-gnu", ComdatSelection.supportedInELF),
    ("armv7-unknown-linux-gnueabihf", ComdatSelection.supportedInELF),
    ("avr-unknown-unknown", ComdatSelection.supportedInELF),
    ("x86_64-pc-windows-msvc", ComdatSelection.supportedInCOFF),
    ("i686-pc-windows-msvc", ComdatSelection.supportedInCOFF),
    ("aarch64-pc-windows-msvc", ComdatSelection.supportedInCOFF),
    ("wasm32-unknown-wasip1", ComdatSelection.supportedInWASM),
  ]

  override func setUpWithError() throws {
    #if !SWIFTY_LLVM_CROSS_COMPILATION_ENABLED
      throw XCTSkip("requires cross-compilation")
    #endif
  }

  /// Comdat objects are unique per key within a module.
  func testComdatUniqueness() throws {
    for (target, _) in Self.targets {
      var m = try Module(target: target)
      let a = m.demandComdat(key: "a")
      let b = m.demandComdat(key: "b")

      XCTAssertNotEqual(a, b)
      XCTAssertEqual(a, m.demandComdat(key: "a"))
    }
  }

  /// Globals have no comdat by default, and several globals can share the same one.
  func testComdatSharing() throws {
    for (target, _) in Self.targets {
      var m = try Module(target: target)
      let f = m.defineFunction("f")
      let g = m.defineGlobalVariable("g")
      XCTAssertNil(f.unsafe[].comdat)
      XCTAssertNil(g.unsafe[].comdat)

      let c = m.demandComdat(key: "f")
      m.setComdat(c, for: f)
      m.setComdat(c, for: g)
      XCTAssertEqual(f.unsafe[].comdat, c)
      XCTAssertEqual(g.unsafe[].comdat, c)
    }
  }

  /// Setting the comdat of a global replaces its previous one.
  func testComdatReplacement() throws {
    for (target, _) in Self.targets {
      var m = try Module(target: target)
      let g = m.defineGlobalVariable("g")

      m.setComdat(m.demandComdat(key: "old"), for: g)
      m.setComdat(m.demandComdat(key: "g"), for: g)
      XCTAssertEqual(g.unsafe[].comdat, m.demandComdat(key: "g"))
    }
  }

  /// The selection kind is `.any` by default and can be set to any kind that the target supports.
  func testSelectionKind() throws {
    for (target, selections) in Self.targets {
      var m = try Module(target: target)
      let c = m.demandComdat(key: "f")
      m.setComdat(c, for: m.defineFunction("f"))
      XCTAssertEqual(c.unsafe[].selectionKind, .any)

      for s in selections {
        m.setComdatSelection(s, for: c)
        XCTAssertEqual(c.unsafe[].selectionKind, s)
        XCTAssert(m.llCode().contains("$f = comdat \(s)\n"))
      }
    }
  }

  /// Comdats having a member that is not named after their key can be compiled with every selection
  /// kind that the target supports.
  func testCompilation() throws {
    for (target, selections) in Self.targets {
      for s in selections {
        var m = try Module(target: target)
        let c = m.demandComdat(key: "f")
        m.setComdatSelection(s, for: c)
        m.setComdat(c, for: m.defineFunction("f"))
        m.setComdat(c, for: m.defineGlobalVariable("g"))

        // The outcome depends on the target, so failures must identify it.
        XCTAssertNoThrow(try m.verify(), "\(target): \(s)")
        XCTAssertGreaterThan(try m.compile(.objectFile).count, 0, "\(target): \(s)")
      }
    }
  }

}

extension Module {

  /// Creates an empty module for the target identified by `triple`.
  fileprivate init(target triple: String) throws {
    let t = try TargetSpecification(target: .init(triple))
    self.init("foo", targetMachine: .init(target: t))
  }

  /// Defines a function named `name` that does nothing.
  fileprivate mutating func defineFunction(_ name: String) -> Function.UnsafeReference {
    let f = declareFunction(name, functionType(from: []))
    insertReturn(at: endOf(appendBlock(to: f)))
    return f
  }

  /// Defines a zero-initialized global variable named `name`.
  fileprivate mutating func defineGlobalVariable(_ name: String) -> GlobalVariable.UnsafeReference {
    let g = addGlobalVariable(name, i32)
    setInitializer(i32.unsafe[].zero, for: g)
    return g
  }

}
