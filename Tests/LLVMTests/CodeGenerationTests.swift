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
  /// Two functions are emitted, implementing a program equivalent to the one below, which is
  /// written in Hylo:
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
  /// `self` is expected to be empty.
  ///
  /// In addition to these functions, we also emit a function that test atomics operations.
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

    let b0 = appendBlock(named: "b0", to: f)

    // %0 = alloca [16 x i8], align 8
    // %1 = alloca double, align 8
    let x0 = insertAlloca(arrayType(16, i8), at: endOf(b0))
    setAlignment(8, for: x0)
    let x1 = insertAlloca(double, at: endOf(b0))

    // store double 0x400921FB54442D18, ptr %1, align 8
    insertStore(double.unsafe[].constant(.pi), to: x1, at: endOf(b0))

    // %2 = call ptr @llvm.coro.prepare.retcon(ptr @deg)
    // %3 = call { ptr, ptr } %2(ptr %0, ptr %1)
    let prepare = try XCTUnwrap(intrinsic(named: IntrinsicFunction.llvm.coro.prepare.retcon))
    let x2 = insertCall(prepare, on: [projectDegrees.v], at: endOf(b0))
    let projectDegreesType: AnyType.UnsafeReference = projectDegrees.unsafe[].valueType
    let x3 = insertCall(
      x2.v, typed: projectDegreesType, on: [x0.v, x1.v], at: endOf(b0))

    // %4 = extractvalue { ptr, ptr } %3, 1
    // %5 = load double, ptr %4, align 8
    // %6 = fsub double %5, 1.800000e+02
    // store double %6, ptr %4, align 8
    let x4 = insertExtractValue(from: x3, at: 1, at: endOf(b0))
    let x5 = insertLoad(double, from: x4, at: endOf(b0))
    let x6 = insertFSub(x5, double.unsafe[].constant(180), at: endOf(b0))
    insertStore(x6, to: x4, at: endOf(b0))

    // %7 = extractvalue { ptr, ptr } %3, 0
    // call void %7(ptr %0, i1 false
    let x7 = insertExtractValue(from: x3, at: 0, at: endOf(b0))
    let resumeType = functionType(from: [ptr.t, i1.t])
    let i1False = i1.unsafe[].constant(0)
    _ = insertCall(
      x7.v, typed: resumeType.t, on: [x0.v, i1False.v], at: endOf(b0))

    // %8 = load double, ptr %1, align 8
    // %9 = fcmp ueq double %8, 0.000000e+00
    // %10 = zext i1 %9 to i32
    let x8 = insertLoad(double, from: x1, at: endOf(b0))
    let x9 = insertFloatingPointComparison(
      .ueq, x8, double.unsafe[].constant(0), at: endOf(b0))
    let xa = insertZeroExtend(x9, to: i32, at: endOf(b0))

    // ret i32 %10
    insertReturn(xa, at: endOf(b0))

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
    let b0 = appendBlock(named: "b0", to: f)

    // %2 = alloca double, align 8
    let x0 = insertAlloca(double, at: endOf(b0))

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
      at: endOf(b0))

    // %4 = call ptr @llvm.coro.begin(token %3, ptr null)
    let begin = try XCTUnwrap(intrinsic(named: IntrinsicFunction.llvm.coro.begin))
    let coroutineHandle = insertCall(
      begin,
      on: [coroutineID.v, ptr.unsafe[].null.v],
      at: endOf(b0))
    let coroutineHandleID = coroutineHandle

    // %5 = load double, ptr %1, align 8
    // %6 = fmul double %5, 1.800000e+02
    // %7 = fdiv double %6, 0x400921FB54442D18
    // store double %7, ptr %2, align 8
    let x1 = insertLoad(double, from: r, at: endOf(b0))
    let x2 = insertFMul(x1, double.unsafe[].constant(180), at: endOf(b0))
    let x3 = insertFDiv(x2, double.unsafe[].constant(.pi), at: endOf(b0))
    insertStore(x3, to: x0, at: endOf(b0))

    // %8 = call i1 (...) @llvm.coro.suspend.retcon.i1(ptr %2)
    let suspend = try XCTUnwrap(
      intrinsic(named: IntrinsicFunction.llvm.coro.suspend.retcon, for: [i1.t]))
    _ = insertCall(suspend, on: [x0.v], at: endOf(b0))

    // %9 = load double, ptr %2, align 8
    // %10 = fmul double %9, 0x400921FB54442D18
    // %11 = fdiv double %10, 1.800000e+02
    // store double %11, ptr %1, align 8
    let x4 = insertLoad(double, from: x0, at: endOf(b0))
    let x5 = insertFMul(x4, double.unsafe[].constant(.pi), at: endOf(b0))
    let x6 = insertFDiv(x5, double.unsafe[].constant(180), at: endOf(b0))
    insertStore(x6, to: r, at: endOf(b0))

    // %12 = call token @llvm.coro.end.results()
    let results = try XCTUnwrap(intrinsic(named: IntrinsicFunction.llvm.coro.end.results))
    let resultToken = insertCall(results, on: [], at: endOf(b0))

    // %13 = call i1 @llvm.coro.end(ptr %4, i1 false, token %12)
    let end = try XCTUnwrap(intrinsic(named: IntrinsicFunction.llvm.coro.end))
    _ = insertCall(
      end,
      on: [
        coroutineHandleID.v,
        i1.unsafe[].constant(0).v,
        resultToken.v,
      ],
      at: endOf(b0))

    // unreachable
    insertUnreachable(at: endOf(b0))

    return f
  }

  private mutating func emitTestAtomics() throws -> Function.UnsafeReference {
    let s = functionType(from: [])
    let f = declareFunction("testAtomics", s)

    let b0 = appendBlock(named: "b0", to: f)

    // %0 = alloca i64, align 8
    // %1 = alloca double, align 8
    let x0: Alloca.UnsafeReference = insertAlloca(i64, at: endOf(b0))
    let x1 = insertAlloca(double, at: endOf(b0))
    let pi = double.unsafe[].constant(.pi)
    let i64_11 = i64.unsafe[].constant(11)
    let i64_13 = i64.unsafe[].constant(13)
    let i64_17 = i64.unsafe[].constant(17)
    let i64_19 = i64.unsafe[].constant(19)
    let i64_23 = i64.unsafe[].constant(23)
    let i64_29 = i64.unsafe[].constant(29)
    let i64_31 = i64.unsafe[].constant(31)
    let i64_37 = i64.unsafe[].constant(37)
    let i64_41 = i64.unsafe[].constant(41)
    let i64_43 = i64.unsafe[].constant(43)

    // store atomic double 0x400921FB54442D18, ptr %1 monotonic, align 8
    // store atomic double 0x400921FB54442D18, ptr %1 release, align 8
    // store atomic double 0x400921FB54442D18, ptr %1 seq_cst, align 8
    let s1 = insertStore(pi, to: x1, at: endOf(b0))
    setOrdering(.monotonic, for: s1)
    let s2 = insertStore(pi, to: x1, at: endOf(b0))
    setOrdering(.release, for: s2)
    let s3 = insertStore(pi, to: x1, at: endOf(b0))
    setOrdering(.sequentiallyConsistent, for: s3)

    // _ = load atomic double, ptr %1 monotonic, align 8
    // _ = load atomic double, ptr %1 acquire, align 8
    // _ = load atomic double, ptr %1 seq_cst, align 8
    let x2 = insertLoad(double, from: x1, at: endOf(b0))
    setOrdering(.monotonic, for: x2)
    let x3 = insertLoad(double, from: x1, at: endOf(b0))
    setOrdering(.acquire, for: x3)
    let x4 = insertLoad(double, from: x1, at: endOf(b0))
    setOrdering(.sequentiallyConsistent, for: x4)

    // _ = atomicrmw xchg ptr %1, double 0x400921FB54442D18 monotonic, align 8
    // _ = atomicrmw xchg ptr %1, double 0x400921FB54442D18 acquire, align 8
    // _ = atomicrmw xchg ptr %1, double 0x400921FB54442D18 release, align 8
    // _ = atomicrmw xchg ptr %1, double 0x400921FB54442D18 acq_rel, align 8
    // _ = atomicrmw xchg ptr %1, double 0x400921FB54442D18 seq_cst, align 8
    let _ = insertAtomicRMW(
      x1, operation: .xchg, value: pi, ordering: .monotonic, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .xchg, value: pi, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .xchg, value: pi, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .xchg, value: pi, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .xchg, value: pi, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = atomicrmw add ptr %0, i64 11 monotonic, align 8
    // _ = atomicrmw add ptr %0, i64 11 acquire, align 8
    // _ = atomicrmw add ptr %0, i64 11 release, align 8
    // _ = atomicrmw add ptr %0, i64 11 acq_rel, align 8
    // _ = atomicrmw add ptr %0, i64 11 seq_cst, align 8
    let _ = insertAtomicRMW(
      x0, operation: .add, value: i64_11, ordering: .monotonic, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .add, value: i64_11, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .add, value: i64_11, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .add, value: i64_11, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .add, value: i64_11, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = atomicrmw fadd ptr %1, double 0x400921FB54442D18 monotonic, align 8
    // _ = atomicrmw fadd ptr %1, double 0x400921FB54442D18 acquire, align 8
    // _ = atomicrmw fadd ptr %1, double 0x400921FB54442D18 release, align 8
    // _ = atomicrmw fadd ptr %1, double 0x400921FB54442D18 acq_rel, align 8
    // _ = atomicrmw fadd ptr %1, double 0x400921FB54442D18 seq_cst, align 8
    let _ = insertAtomicRMW(
      x1, operation: .fadd, value: pi, ordering: .monotonic, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fadd, value: pi, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fadd, value: pi, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fadd, value: pi, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fadd, value: pi, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = atomicrmw sub ptr %0, i64 13 monotonic, align 8
    // _ = atomicrmw sub ptr %0, i64 13 acquire, align 8
    // _ = atomicrmw sub ptr %0, i64 13 release, align 8
    // _ = atomicrmw sub ptr %0, i64 13 acq_rel, align 8
    // _ = atomicrmw sub ptr %0, i64 13 seq_cst, align 8
    let _ = insertAtomicRMW(
      x0, operation: .sub, value: i64_13, ordering: .monotonic, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .sub, value: i64_13, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .sub, value: i64_13, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .sub, value: i64_13, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .sub, value: i64_13, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = atomicrmw fsub ptr %1, double 0x400921FB54442D18 monotonic, align 8
    // _ = atomicrmw fsub ptr %1, double 0x400921FB54442D18 acquire, align 8
    // _ = atomicrmw fsub ptr %1, double 0x400921FB54442D18 release, align 8
    // _ = atomicrmw fsub ptr %1, double 0x400921FB54442D18 acq_rel, align 8
    // _ = atomicrmw fsub ptr %1, double 0x400921FB54442D18 seq_cst, align 8
    let _ = insertAtomicRMW(
      x1, operation: .fsub, value: pi, ordering: .monotonic, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fsub, value: pi, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fsub, value: pi, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fsub, value: pi, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fsub, value: pi, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = atomicrmw max ptr %0, i64 17 monotonic, align 8
    // _ = atomicrmw max ptr %0, i64 17 acquire, align 8
    // _ = atomicrmw max ptr %0, i64 17 release, align 8
    // _ = atomicrmw max ptr %0, i64 17 acq_rel, align 8
    // _ = atomicrmw max ptr %0, i64 17 seq_cst, align 8
    let _ = insertAtomicRMW(
      x0, operation: .max, value: i64_17, ordering: .monotonic, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .max, value: i64_17, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .max, value: i64_17, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .max, value: i64_17, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .max, value: i64_17, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = atomicrmw umax ptr %0, i64 19 monotonic, align 8
    // _ = atomicrmw umax ptr %0, i64 19 acquire, align 8
    // _ = atomicrmw umax ptr %0, i64 19 release, align 8
    // _ = atomicrmw umax ptr %0, i64 19 acq_rel, align 8
    // _ = atomicrmw umax ptr %0, i64 19 seq_cst, align 8
    let _ = insertAtomicRMW(
      x0, operation: .umax, value: i64_19, ordering: .monotonic, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .umax, value: i64_19, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .umax, value: i64_19, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .umax, value: i64_19, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .umax, value: i64_19, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = atomicrmw fmax ptr %1, double 0x400921FB54442D18 monotonic, align 8
    // _ = atomicrmw fmax ptr %1, double 0x400921FB54442D18 acquire, align 8
    // _ = atomicrmw fmax ptr %1, double 0x400921FB54442D18 release, align 8
    // _ = atomicrmw fmax ptr %1, double 0x400921FB54442D18 acq_rel, align 8
    // _ = atomicrmw fmax ptr %1, double 0x400921FB54442D18 seq_cst, align 8
    let _ = insertAtomicRMW(
      x1, operation: .fmax, value: pi, ordering: .monotonic, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fmax, value: pi, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fmax, value: pi, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fmax, value: pi, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fmax, value: pi, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = atomicrmw min ptr %0, i64 17 monotonic, align 8
    // _ = atomicrmw min ptr %0, i64 17 acquire, align 8
    // _ = atomicrmw min ptr %0, i64 17 release, align 8
    // _ = atomicrmw min ptr %0, i64 17 acq_rel, align 8
    // _ = atomicrmw min ptr %0, i64 17 seq_cst, align 8
    let _ = insertAtomicRMW(
      x0, operation: .min, value: i64_17, ordering: .monotonic, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .min, value: i64_17, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .min, value: i64_17, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .min, value: i64_17, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .min, value: i64_17, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = atomicrmw umin ptr %0, i64 19 monotonic, align 8
    // _ = atomicrmw umin ptr %0, i64 19 acquire, align 8
    // _ = atomicrmw umin ptr %0, i64 19 release, align 8
    // _ = atomicrmw umin ptr %0, i64 19 acq_rel, align 8
    // _ = atomicrmw umin ptr %0, i64 19 seq_cst, align 8
    let _ = insertAtomicRMW(
      x0, operation: .umin, value: i64_19, ordering: .monotonic, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .umin, value: i64_19, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .umin, value: i64_19, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .umin, value: i64_19, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .umin, value: i64_19, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = atomicrmw fmin ptr %1, double 0x400921FB54442D18 monotonic, align 8
    // _ = atomicrmw fmin ptr %1, double 0x400921FB54442D18 acquire, align 8
    // _ = atomicrmw fmin ptr %1, double 0x400921FB54442D18 release, align 8
    // _ = atomicrmw fmin ptr %1, double 0x400921FB54442D18 acq_rel, align 8
    // _ = atomicrmw fmin ptr %1, double 0x400921FB54442D18 seq_cst, align 8
    let _ = insertAtomicRMW(
      x1, operation: .fmin, value: pi, ordering: .monotonic, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fmin, value: pi, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fmin, value: pi, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fmin, value: pi, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x1, operation: .fmin, value: pi, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = atomicrmw and ptr %0, i64 23 monotonic, align 8
    // _ = atomicrmw and ptr %0, i64 23 acquire, align 8
    // _ = atomicrmw and ptr %0, i64 23 release, align 8
    // _ = atomicrmw and ptr %0, i64 23 acq_rel, align 8
    // _ = atomicrmw and ptr %0, i64 23 seq_cst, align 8
    let _ = insertAtomicRMW(
      x0, operation: .and, value: i64_23, ordering: .monotonic, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .and, value: i64_23, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .and, value: i64_23, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .and, value: i64_23, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .and, value: i64_23, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = atomicrmw nand ptr %0, i64 29 monotonic, align 8
    // _ = atomicrmw nand ptr %0, i64 29 acquire, align 8
    // _ = atomicrmw nand ptr %0, i64 29 release, align 8
    // _ = atomicrmw nand ptr %0, i64 29 acq_rel, align 8
    // _ = atomicrmw nand ptr %0, i64 29 seq_cst, align 8
    let _ = insertAtomicRMW(
      x0, operation: .nand, value: i64_29, ordering: .monotonic, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .nand, value: i64_29, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .nand, value: i64_29, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .nand, value: i64_29, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .nand, value: i64_29, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = atomicrmw or ptr %0, i64 31 monotonic, align 8
    // _ = atomicrmw or ptr %0, i64 31 acquire, align 8
    // _ = atomicrmw or ptr %0, i64 31 release, align 8
    // _ = atomicrmw or ptr %0, i64 31 acq_rel, align 8
    // _ = atomicrmw or ptr %0, i64 31 seq_cst, align 8
    let _ = insertAtomicRMW(
      x0, operation: .or, value: i64_31, ordering: .monotonic, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .or, value: i64_31, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .or, value: i64_31, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .or, value: i64_31, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .or, value: i64_31, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = atomicrmw xor ptr %0, i64 37 monotonic, align 8
    // _ = atomicrmw xor ptr %0, i64 37 acquire, align 8
    // _ = atomicrmw xor ptr %0, i64 37 release, align 8
    // _ = atomicrmw xor ptr %0, i64 37 acq_rel, align 8
    // _ = atomicrmw xor ptr %0, i64 37 seq_cst, align 8
    let _ = insertAtomicRMW(
      x0, operation: .xor, value: i64_37, ordering: .monotonic, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .xor, value: i64_37, ordering: .acquire, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .xor, value: i64_37, ordering: .release, singleThread: false, at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .xor, value: i64_37, ordering: .acquireRelease, singleThread: false,
      at: endOf(b0))
    let _ = insertAtomicRMW(
      x0, operation: .xor, value: i64_37, ordering: .sequentiallyConsistent, singleThread: false,
      at: endOf(b0))

    // _ = cmpxchg ptr %0, i64 41, i64 43 monotonic monotonic, align 8
    // _ = cmpxchg ptr %0, i64 41, i64 43 monotonic acquire, align 8
    // _ = cmpxchg ptr %0, i64 41, i64 43 monotonic seq_cst, align 8
    // _ = cmpxchg ptr %0, i64 41, i64 43 acquire monotonic, align 8
    // _ = cmpxchg ptr %0, i64 41, i64 43 acquire acquire, align 8
    // _ = cmpxchg ptr %0, i64 41, i64 43 acquire seq_cst, align 8
    // _ = cmpxchg ptr %0, i64 41, i64 43 release monotonic, align 8
    // _ = cmpxchg ptr %0, i64 41, i64 43 release acquire, align 8
    // _ = cmpxchg ptr %0, i64 41, i64 43 release seq_cst, align 8
    // _ = cmpxchg ptr %0, i64 41, i64 43 acq_rel monotonic, align 8
    // _ = cmpxchg ptr %0, i64 41, i64 43 acq_rel acquire, align 8
    // _ = cmpxchg ptr %0, i64 41, i64 43 acq_rel seq_cst, align 8
    // _ = cmpxchg ptr %0, i64 41, i64 43 seq_cst monotonic, align 8
    // _ = cmpxchg ptr %0, i64 41, i64 43 seq_cst acquire, align 8
    // _ = cmpxchg ptr %0, i64 41, i64 43 seq_cst seq_cst, align 8
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .monotonic, failureOrdering: .monotonic,
      weak: false, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .monotonic, failureOrdering: .acquire,
      weak: false, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .monotonic,
      failureOrdering: .sequentiallyConsistent, weak: false, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .acquire, failureOrdering: .monotonic,
      weak: false, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .acquire, failureOrdering: .acquire,
      weak: false, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .acquire,
      failureOrdering: .sequentiallyConsistent, weak: false, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .release, failureOrdering: .monotonic,
      weak: false, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .release, failureOrdering: .acquire,
      weak: false, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .release,
      failureOrdering: .sequentiallyConsistent, weak: false, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .acquireRelease, failureOrdering: .monotonic,
      weak: false, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .acquireRelease, failureOrdering: .acquire,
      weak: false, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .acquireRelease,
      failureOrdering: .sequentiallyConsistent, weak: false, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .sequentiallyConsistent,
      failureOrdering: .monotonic, weak: false, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .sequentiallyConsistent,
      failureOrdering: .acquire, weak: false, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .sequentiallyConsistent,
      failureOrdering: .sequentiallyConsistent, weak: false, singleThread: false, at: endOf(b0))

    // _ = cmpxchg weak ptr %0, i64 41, i64 43 monotonic monotonic, align 8
    // _ = cmpxchg weak ptr %0, i64 41, i64 43 monotonic acquire, align 8
    // _ = cmpxchg weak ptr %0, i64 41, i64 43 monotonic seq_cst, align 8
    // _ = cmpxchg weak ptr %0, i64 41, i64 43 acquire monotonic, align 8
    // _ = cmpxchg weak ptr %0, i64 41, i64 43 acquire acquire, align 8
    // _ = cmpxchg weak ptr %0, i64 41, i64 43 acquire seq_cst, align 8
    // _ = cmpxchg weak ptr %0, i64 41, i64 43 release monotonic, align 8
    // _ = cmpxchg weak ptr %0, i64 41, i64 43 release acquire, align 8
    // _ = cmpxchg weak ptr %0, i64 41, i64 43 release seq_cst, align 8
    // _ = cmpxchg weak ptr %0, i64 41, i64 43 acq_rel monotonic, align 8
    // _ = cmpxchg weak ptr %0, i64 41, i64 43 acq_rel acquire, align 8
    // _ = cmpxchg weak ptr %0, i64 41, i64 43 acq_rel seq_cst, align 8
    // _ = cmpxchg weak ptr %0, i64 41, i64 43 seq_cst monotonic, align 8
    // _ = cmpxchg weak ptr %0, i64 41, i64 43 seq_cst acquire, align 8
    // _ = cmpxchg weak ptr %0, i64 41, i64 43 seq_cst seq_cst, align 8
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .monotonic, failureOrdering: .monotonic,
      weak: true, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .monotonic, failureOrdering: .acquire,
      weak: true, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .monotonic,
      failureOrdering: .sequentiallyConsistent, weak: true, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .acquire, failureOrdering: .monotonic,
      weak: true, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .acquire, failureOrdering: .acquire,
      weak: true, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .acquire,
      failureOrdering: .sequentiallyConsistent, weak: true, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .release, failureOrdering: .monotonic,
      weak: true, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .release, failureOrdering: .acquire,
      weak: true, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .release,
      failureOrdering: .sequentiallyConsistent, weak: true, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .acquireRelease, failureOrdering: .monotonic,
      weak: true, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .acquireRelease, failureOrdering: .acquire,
      weak: true, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .acquireRelease,
      failureOrdering: .sequentiallyConsistent, weak: true, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .sequentiallyConsistent,
      failureOrdering: .monotonic, weak: true, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .sequentiallyConsistent,
      failureOrdering: .acquire, weak: true, singleThread: false, at: endOf(b0))
    let _ = insertAtomicCmpXchg(
      x0, old: i64_41, new: i64_43, successOrdering: .sequentiallyConsistent,
      failureOrdering: .sequentiallyConsistent, weak: true, singleThread: false, at: endOf(b0))

    // fence acquire
    // fence release
    // fence acq_rel
    // fence seq_cst
    let _ = insertFence(.acquire, singleThread: false, at: endOf(b0))
    let _ = insertFence(.release, singleThread: false, at: endOf(b0))
    let _ = insertFence(.acquireRelease, singleThread: false, at: endOf(b0))
    let _ = insertFence(.sequentiallyConsistent, singleThread: false, at: endOf(b0))

    // fence syncscope("singlethread") acquire
    // fence syncscope("singlethread") release
    // fence syncscope("singlethread") acq_rel
    // fence syncscope("singlethread") seq_cst
    let _ = insertFence(.acquire, singleThread: true, at: endOf(b0))
    let _ = insertFence(.release, singleThread: true, at: endOf(b0))
    let _ = insertFence(.acquireRelease, singleThread: true, at: endOf(b0))
    let _ = insertFence(.sequentiallyConsistent, singleThread: true, at: endOf(b0))

    // ret void
    insertReturn(at: endOf(b0))

    return f
  }

}
