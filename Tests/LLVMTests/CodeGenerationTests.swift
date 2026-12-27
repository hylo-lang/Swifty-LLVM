import XCTest

@testable import SwiftyLLVM

final class CodeGenerationTests: XCTestCase {

  func testO0() throws {
    var m = try Module("foo", targetMachine: .host())
    try m.emitTest()
    m.runDefaultModulePasses(optimization: .none)
    XCTAssertNoThrow(try m.verify())
  }

  func testO1() throws {
    var m = try Module("foo", targetMachine: .host())
    try m.emitTest()
    m.runDefaultModulePasses(optimization: .less)
    XCTAssertNoThrow(try m.verify())
  }

  func testO2() throws {
    var m = try Module("foo", targetMachine: .host())
    try m.emitTest()
    m.runDefaultModulePasses(optimization: .default)
    XCTAssertNoThrow(try m.verify())
  }

  func testO3() throws {
    var m = try Module("foo", targetMachine: .host())
    try m.emitTest()
    m.runDefaultModulePasses(optimization: .aggressive)
    XCTAssertNoThrow(try m.verify())
  }

}

extension Module {

  /// Emits contents in `self` to prepare the tests in `CodeGenerationTests`.
  ///
  /// Three functions are added to `self`, two of which have semantics equivalent the following
  /// Hylo definitions:
  ///
  ///     subscript degrees(_ radians: inout Float64): Float64 {
  ///       inout {
  ///         var d = radians * 180.0 / Float64.pi()
  ///         yield &d
  ///         &radians = d * Float64.pi() / 180.0
  ///       }
  ///     }
  ///
  ///     public fun main() -> Int32 {
  ///       var r = Float64.pi()
  ///       &degrees[&r] -= 180.0
  ///       return if r == 0 { 0 } else { 1 }
  ///     }
  ///
  /// The third function is filled with all supported atomic operations.
  ///
  /// - Requires: `self` is empty.
  fileprivate mutating func emitTest() throws {
    let r2d = try emitProjectDegrees()
    _ = try emitMain(projectingDegreesWith: r2d)
    _ = try emitTestAtomics()
  }

  /// Defines a function `main` that calls the coroutine created by `emitProjectDegrees`.
  private mutating func emitMain(
    projectingDegreesWith projectDegrees: Function.UnsafeReference
  ) throws -> Function.UnsafeReference {
    let s = functionType(from: [], to: i32.t)
    let f = declareFunction("main", s)

    let entry = appendBlock(named: "b0", to: f)
    let end = endOf(entry)

    // %0 = alloca [16 x i8], align 8
    // %1 = alloca double, align 8
    let x0 = insertAlloca(arrayType(16, i8), at: end)
    setAlignment(8, for: x0)
    let x1 = insertAlloca(double, at: end)

    // store double 0x400921FB54442D18, ptr %1, align 8
    insertStore(double.unsafe[].constant(.pi), to: x1, at: end)

    // %2 = call ptr @llvm.coro.prepare.retcon(ptr @deg)
    // %3 = call { ptr, ptr } %2(ptr %0, ptr %1)
    let prepare = try XCTUnwrap(intrinsic(named: IntrinsicFunction.llvm.coro.prepare.retcon))
    let x2 = insertCall(prepare, on: [projectDegrees.v], at: end)
    let projectDegreesType: AnyType.UnsafeReference = projectDegrees.unsafe[].valueType
    let x3 = insertCall(
      x2.v, typed: projectDegreesType, on: [x0.v, x1.v], at: end)

    // %4 = extractvalue { ptr, ptr } %3, 1
    // %5 = load double, ptr %4, align 8
    // %6 = fsub double %5, 1.800000e+02
    // store double %6, ptr %4, align 8
    let x4 = insertExtractValue(from: x3, at: 1, at: end)
    let x5 = insertLoad(double, from: x4, at: end)
    let x6 = insertFSub(x5, double.unsafe[].constant(180), at: end)
    insertStore(x6, to: x4, at: end)

    // %7 = extractvalue { ptr, ptr } %3, 0
    // call void %7(ptr %0, i1 false
    let x7 = insertExtractValue(from: x3, at: 0, at: end)
    let resumeType = functionType(from: [ptr.t, i1.t])
    let i1False = i1.unsafe[].constant(0)
    _ = insertCall(
      x7.v, typed: resumeType.t, on: [x0.v, i1False.v], at: end)

    // %8 = load double, ptr %1, align 8
    // %9 = fcmp ueq double %8, 0.000000e+00
    // %10 = zext i1 %9 to i32
    let x8 = insertLoad(double, from: x1, at: end)
    let x9 = insertFloatingPointComparison(
      .ueq, x8, double.unsafe[].constant(0), at: end)
    let xa = insertZeroExtend(x9, to: i32, at: end)

    // ret i32 %10
    insertReturn(xa, at: end)

    return f
  }

  /// Defines a coroutine that projects the value in degrees of an angle in radians.
  private mutating func emitProjectDegrees() throws -> Function.UnsafeReference {
    // declare void @slide(ptr, i1 zeroext)
    let slide = declareFunction("slide", functionType(from: [ptr.t, i1.t]))
    let slideParameter1 = slide.unsafe[].parameters[1]
    addParameterAttribute(
      parameterAttribute(.zeroext),
      to: slideParameter1)

    // declare noalias ptr @alloc(i32)
    let alloc = declareFunction("alloc", functionType(from: [i32.t], to: ptr.t))
    addReturnAttribute(returnAttribute(.noalias), to: alloc)

    // declare void @dealloc(ptr)
    let dealloc = declareFunction("dealloc", functionType(from: [ptr.t]))
    // define { ptr, ptr } @deg(ptr %0, ptr %1)
    let pairOfPointers = structType([ptr.t, ptr.t])
    let s = functionType(from: [ptr.t, ptr.t], to: pairOfPointers.t)
    let f = declareFunction("deg", s)
    let r = try XCTUnwrap(f.unsafe[].parameters.last)
    let entry = appendBlock(named: "b0", to: f)
    let end = endOf(entry)

    // %2 = alloca double, align 8
    let x0 = insertAlloca(double, at: end)

    // %3 = call token @llvm.coro.id.retcon.once(
    //   i32 16, i32 8, ptr %0, ptr @slide, ptr @alloc, ptr @dealloc)
    let retconOnce = try XCTUnwrap(intrinsic(named: IntrinsicFunction.llvm.coro.id.retcon.once))
    let i32_16 = i32.unsafe[].constant(16)
    let i32_8 = i32.unsafe[].constant(8)
    let frameBuffer = try XCTUnwrap(f.unsafe[].parameters.first)
    let coroutineID = insertCall(
      retconOnce,
      on: [
        i32_16.v,  // size of the frame buffer
        i32_8.v,  // alignment of the frame buffer
        frameBuffer.v,  // the frame buffer
        slide.v, alloc.v, dealloc.v,
      ],
      at: end)

    // %4 = call ptr @llvm.coro.begin(token %3, ptr null)
    let begin = try XCTUnwrap(intrinsic(named: IntrinsicFunction.llvm.coro.begin))
    let coroutineHandle = insertCall(
      begin,
      on: [coroutineID.v, ptr.unsafe[].null.v],
      at: end)
    let coroutineHandleID = coroutineHandle

    // %5 = load double, ptr %1, align 8
    // %6 = fmul double %5, 1.800000e+02
    // %7 = fdiv double %6, 0x400921FB54442D18
    // store double %7, ptr %2, align 8
    let x1 = insertLoad(double, from: r, at: end)
    let x2 = insertFMul(x1, double.unsafe[].constant(180), at: end)
    let x3 = insertFDiv(x2, double.unsafe[].constant(.pi), at: end)
    insertStore(x3, to: x0, at: end)

    // %8 = call i1 (...) @llvm.coro.suspend.retcon.i1(ptr %2)
    let suspend = try XCTUnwrap(
      intrinsic(named: IntrinsicFunction.llvm.coro.suspend.retcon, for: [i1.t]))
    _ = insertCall(suspend, on: [x0.v], at: end)

    // %9 = load double, ptr %2, align 8
    // %10 = fmul double %9, 0x400921FB54442D18
    // %11 = fdiv double %10, 1.800000e+02
    // store double %11, ptr %1, align 8
    let x4 = insertLoad(double, from: x0, at: end)
    let x5 = insertFMul(x4, double.unsafe[].constant(.pi), at: end)
    let x6 = insertFDiv(x5, double.unsafe[].constant(180), at: end)
    insertStore(x6, to: r, at: end)

    // %12 = call token @llvm.coro.end.results()
    let results = try XCTUnwrap(intrinsic(named: IntrinsicFunction.llvm.coro.end.results))
    let resultToken = insertCall(results, on: [], at: end)

    // %13 = call i1 @llvm.coro.end(ptr %4, i1 false, token %12)
    let finish = try XCTUnwrap(intrinsic(named: IntrinsicFunction.llvm.coro.end))
    _ = insertCall(
      finish,
      on: [
        coroutineHandleID.v,
        i1.unsafe[].constant(0).v,
        resultToken.v,
      ],
      at: end)

    // unreachable
    insertUnreachable(at: end)

    return f
  }

  private mutating func emitTestAtomics() throws -> Function.UnsafeReference {
    let s = functionType(from: [])
    let f = declareFunction("testAtomics", s)

    let entry = appendBlock(named: "b0", to: f)
    let end = endOf(entry)

    // %0 = alloca i64, align 8
    // %1 = alloca double, align 8
    let x0 = insertAlloca(i64, at: end)
    let x1 = insertAlloca(double, at: end)
    let pi = double.unsafe[].constant(.pi)
    let i64_11 = i64.unsafe[].constant(11)
    let i64_41 = i64.unsafe[].constant(41)
    let i64_43 = i64.unsafe[].constant(43)

    let storeOrderings: [AtomicOrdering] = [
      .monotonic, .release, .sequentiallyConsistent
    ]
    let loadOrderings: [AtomicOrdering] = [
      .monotonic, .acquire, .sequentiallyConsistent
    ]
    let updateOrderings: [AtomicOrdering] = [
      .monotonic, .acquire, .release, .acquireRelease, .sequentiallyConsistent
    ]

    // Atomic stores.
    for o in storeOrderings {
      // store atomic double 0x400921FB54442D18, ptr %1 <ordering>, align 8
      let xx = insertStore(pi, to: x1, at: end)
      setOrdering(o, for: xx)
    }

    // Atomic loads.
    for o in loadOrderings {
      // _ = load atomic double, ptr %1 <ordering>, align 8
      let xx = insertLoad(double, from: x1, at: end)
      setOrdering(o, for: xx)
    }

    // Atomic RMW.
    for o in updateOrderings {
      for f in AtomicRMWBinOp.integerOperations {
        _ = insertAtomicRMW(
          x0, operation: f, value: i64_11, ordering: o, singleThread: false, at: end)
      }
      for f in AtomicRMWBinOp.floatingPointOperations {
        _ = insertAtomicRMW(
          x1, operation: f, value: pi, ordering: o, singleThread: false, at: end)
      }
    }

    // Compare and exchange.
    for success in updateOrderings {
      for failure in loadOrderings {
        for w in [false, true] {
          _ = insertAtomicCmpXchg(
            x0, old: i64_41, new: i64_43,
            successOrdering: success, failureOrdering: failure,
            weak: w, singleThread: false, at: end)
        }
      }
    }

    // Fences.
    for o in [.acquire, .release, .acquireRelease, .sequentiallyConsistent] as [AtomicOrdering] {
      for s in [false, true] {
        _ = insertFence(o, singleThread: s, at: end)
      }
    }

    // ret void
    insertReturn(at: end)

    return f
  }

}
