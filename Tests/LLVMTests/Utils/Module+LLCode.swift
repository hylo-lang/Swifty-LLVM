@testable import SwiftyLLVM

extension Module {

  /// Returns the LL code of `self` without its target triple and data layout, which depend on the
  /// machine for which the module is compiled.
  func llCodeSansTarget() -> String {
    llCode()
      .split(separator: "\n", omittingEmptySubsequences: false)
      .filter({ (l) in !l.hasPrefix("target ") })
      .joined(separator: "\n")
  }

}
