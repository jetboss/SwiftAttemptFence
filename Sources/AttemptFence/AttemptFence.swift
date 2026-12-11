// SPDX-License-Identifier: MIT
import Foundation

/// A captured identity used to reject results from superseded asynchronous work.
///
/// The request must always match. Additional scopes let a caller decide whether
/// a resource selection, user intent, or side-effect intent must also match.
/// Capture and validate under the same actor/lock as the state being protected.
public struct AttemptFence: Equatable, Sendable {
    /// The additional identities on which a continuation depends.
    public struct Scope: OptionSet, Equatable, Sendable {
        public let rawValue: UInt8

        public init(rawValue: UInt8) { self.rawValue = rawValue }

        /// The selected resource must match, including an explicitly absent one.
        public static let resource = Self(rawValue: 1 << 0)
        /// The user's intent must not have changed.
        public static let intent = Self(rawValue: 1 << 1)
        /// Permission for the intended side effect must not have changed.
        public static let sideEffect = Self(rawValue: 1 << 2)
        /// Require all three additional identities to match.
        public static let all: Self = [.resource, .intent, .sideEffect]
    }

    /// A consistent snapshot of the identities owned by a caller.
    ///
    /// Rotate `requestID` for a new request or cancellation. Rotate the other
    /// IDs only when their respective resource or intent changes. Never reuse
    /// an old revision ID when reverting a user action.
    public struct State: Equatable, Sendable {
        public var requestID: UUID
        public var resourceID: UUID?
        public var intentID: UUID
        public var sideEffectID: UUID

        public init(
            requestID: UUID = UUID(),
            resourceID: UUID? = nil,
            intentID: UUID = UUID(),
            sideEffectID: UUID = UUID()
        ) {
            self.requestID = requestID
            self.resourceID = resourceID
            self.intentID = intentID
            self.sideEffectID = sideEffectID
        }
    }

    public let scope: Scope
    public let requestID: UUID
    public let resourceID: UUID?
    public let intentID: UUID?
    public let sideEffectID: UUID?

    /// Capture the request and exactly the additional identities this work needs.
    ///
    /// An empty scope protects only against a changed request. It does not mean
    /// that validation is disabled. Unselected identities are not retained.
    public init(capturing current: State, scope: Scope = []) {
        self.scope = scope
        requestID = current.requestID
        resourceID = scope.contains(.resource) ? current.resourceID : nil
        intentID = scope.contains(.intent) ? current.intentID : nil
        sideEffectID = scope.contains(.sideEffect) ? current.sideEffectID : nil
    }

    /// Capture a request ID already supplied to a callback by its owner.
    public init(requestID: UUID) {
        scope = []
        self.requestID = requestID
        resourceID = nil
        intentID = nil
        sideEffectID = nil
    }

    /// Whether the identities required by this continuation still match.
    ///
    /// Validate immediately before a synchronous state change, on the actor or
    /// under the lock that owns that state. An `await` after this check can let
    /// the state change again; validate again after every suspension point.
    public func isCurrent(in current: State) -> Bool {
        guard current.requestID == requestID else { return false }
        if scope.contains(.resource), current.resourceID != resourceID { return false }
        if scope.contains(.intent), current.intentID != intentID { return false }
        if scope.contains(.sideEffect), current.sideEffectID != sideEffectID { return false }
        return true
    }
}
