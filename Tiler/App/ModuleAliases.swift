import TilerKit

/// SwiftUI also exports a `Layout` protocol. A module-level alias takes precedence over
/// both imports, so `Layout` always means Tiler's saved window layout in this target.
typealias Layout = TilerKit.Layout
