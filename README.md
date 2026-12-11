# SwiftAttemptFence

A small Swift package that prevents late asynchronous results from updating a
newer request, resource selection or user intent.

```swift
let fence = AttemptFence(capturing: state, scope: [.resource, .intent])
let result = await load()
guard fence.isCurrent(in: state) else { return }
publish(result)
```

Cancelling a `Task` is cooperative. A network response, player callback or
third-party operation can still finish after a user starts something else.
AttemptFence lets its owner decide whether that result still belongs to the
current operation.

The package is a standalone adaptation of attempt-scoping logic developed for
Fotty Sports Hub. This is the first independent package release, not a claim of
broad third-party adoption. See [PROVENANCE.md](PROVENANCE.md).

## Install

Requires Swift 6.0 or later. The library depends only on Foundation.

```swift
dependencies: [
    .package(url: "https://github.com/jetboss/SwiftAttemptFence.git", from: "0.1.0")
]
```

Add `.product(name: "AttemptFence", package: "SwiftAttemptFence")` to your
target's dependencies, then `import AttemptFence`.

## Example: the latest search owns the result

```swift
import AttemptFence
import Foundation

@MainActor
final class SearchModel {
    private var state = AttemptFence.State()
    private(set) var results: [String] = []

    func search(
        _ query: String,
        load: @Sendable (String) async throws -> [String]
    ) async throws {
        state.requestID = UUID()
        let fence = AttemptFence(capturing: state)
        let found = try await load(query)
        guard fence.isCurrent(in: state) else { return }
        results = found
    }

    func cancel() {
        state.requestID = UUID()
        results = []
    }
}
```

If an older search completes after a newer one, its request ID no longer
matches and it cannot overwrite the result. Rotating the request ID on cancel
also rejects a service that ignores task cancellation. You should still cancel
work where possible to save resources.

## Choose the identities that matter

Every fence checks `requestID`. Additional scopes are opt-in:

| Scope | Also checks | Example |
| --- | --- | --- |
| `[]` | Nothing else | Metadata belonging to the overall request |
| `.resource` | `resourceID`, including `nil` | A callback for a particular selected route or item |
| `.intent` | `intentID` | Work that must stop being valid after a user pauses |
| `.sideEffect` | `sideEffectID` | An audio effect that must respect a later mute action |
| `.all` | All three additional identities | Work that depends on the full captured state |

Scopes can be combined, for example `[.resource, .sideEffect]`. A narrower
scope intentionally survives changes it does not depend on. Adding a scope
can change application behavior; choose the smallest set that is correct for
that continuation.

The state and fence are ordinary `Equatable`, `Sendable` values. The package
does not own a player, scheduler, network client, task or shared mutable state.

## Ownership and concurrency

Keep the state under one actor or lock, and capture it there. After an `await`,
validate and make the protected synchronous mutation under that same actor or
lock. An `await` between the check and mutation permits another change; check
again after every suspension point. A Sendable snapshot does not make a
check-then-publish sequence atomic across actors.

Apply the same check to error messages, loading-state cleanup and other writes,
not just successful results. An error from a superseded request can be stale too.

Use a fresh revision ID for each new request or intent. If a user pauses and
later plays again, give both actions new intent IDs. Reusing an old revision
can revive work you meant to supersede.

`resourceID` is an identity, not a revision. Returning to the same resource
(including `nil`) can make a resource-scoped fence match again while the
request remains unchanged. If selecting away and back must permanently
invalidate work, also rotate and capture an intent ID.

A fence only validates application state. It is not a security token, an
authorization system or a cancellation mechanism. Reference identity of native
objects remains the caller's responsibility when needed.

## Test

```sh
swift test --jobs 1
```

The tests explicitly control response ordering rather than relying on sleeps.
They exercise stale search results, cancellation ignored by a service, changed
resources and intents, absent resources, and checks across suspension points.

## Contribute

Issues and focused pull requests are welcome. Include a minimal reproduction
and a test for behavior changes. Keep the library independent of UI, networking
and media frameworks, and preserve the documented distinction between scopes.
Please treat other contributors respectfully. This new package is maintained
by Jelani Thomas ([jetboss](https://github.com/jetboss)).

## License

MIT, for the files in this repository. See [LICENSE](LICENSE).
This license does not apply to the Fotty application or to other repositories.
