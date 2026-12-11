// SPDX-License-Identifier: MIT
import AttemptFence
import Foundation
import Testing

@Suite("Scoped continuation ownership")
struct ScopeTests {
    @Test("Changing a request invalidates every scope")
    func replacementRequest() {
        var state = AttemptFence.State(resourceID: UUID())
        let fences = [AttemptFence.Scope(), .resource, .intent, .sideEffect, .all]
            .map { AttemptFence(capturing: state, scope: $0) }
        state.requestID = UUID()
        #expect(fences.allSatisfy { !$0.isCurrent(in: state) })
    }

    @Test("A route change preserves request work but invalidates resource work")
    func resourceChange() {
        var state = AttemptFence.State(resourceID: UUID())
        let metadata = AttemptFence(capturing: state)
        let selectedRoute = AttemptFence(capturing: state, scope: .resource)
        state.resourceID = UUID()
        #expect(metadata.isCurrent(in: state))
        #expect(!selectedRoute.isCurrent(in: state))
    }

    @Test("A user pause rejects old intent work without rejecting metadata")
    func userIntentChange() {
        var state = AttemptFence.State(resourceID: UUID())
        let metadata = AttemptFence(capturing: state, scope: .resource)
        let resume = AttemptFence(capturing: state, scope: [.resource, .intent])
        state.intentID = UUID()
        #expect(metadata.isCurrent(in: state))
        #expect(!resume.isCurrent(in: state))
    }

    @Test("A mute change rejects old audio effects without rejecting visual work")
    func sideEffectChange() {
        var state = AttemptFence.State(resourceID: UUID())
        let poster = AttemptFence(capturing: state, scope: [.resource, .intent])
        let unmute = AttemptFence(capturing: state, scope: .all)
        state.sideEffectID = UUID()
        #expect(poster.isCurrent(in: state))
        #expect(!unmute.isCurrent(in: state))
    }

    @Test("No selected resource is a real captured value, not a wildcard")
    func absentResource() {
        var state = AttemptFence.State()
        let fence = AttemptFence(capturing: state, scope: .resource)
        #expect(fence.isCurrent(in: state))
        state.resourceID = UUID()
        #expect(!fence.isCurrent(in: state))
        state.resourceID = nil
        #expect(fence.isCurrent(in: state))
    }

    @Test("Reverting an intent uses a new revision and cannot revive old work")
    func intentRevision() {
        var state = AttemptFence.State()
        let oldPlay = AttemptFence(capturing: state, scope: .intent)
        state.intentID = UUID() // Pause.
        #expect(!oldPlay.isCurrent(in: state))
        state.intentID = UUID() // Play again, with a new revision.
        #expect(!oldPlay.isCurrent(in: state))
        #expect(AttemptFence(capturing: state, scope: .intent).isCurrent(in: state))
    }

    @Test("Capture retains only what the continuation depends on")
    func scopeIsPartOfIdentity() {
        let state = AttemptFence.State(resourceID: UUID())
        let requestOnly = AttemptFence(capturing: state)
        #expect(requestOnly == AttemptFence(requestID: state.requestID))
        #expect(requestOnly.resourceID == nil)
        #expect(requestOnly.intentID == nil)
        #expect(requestOnly.sideEffectID == nil)
        #expect(requestOnly != AttemptFence(capturing: state, scope: .resource))
    }
}

/// A service whose response order is explicitly controlled by each test.
/// It deliberately ignores Task cancellation, like a callback-based API may.
private actor ControlledService {
    private var pending: [String: CheckedContinuation<String, Never>] = [:]
    private var arrivals: [String: CheckedContinuation<Void, Never>] = [:]

    func fetch(_ query: String) async -> String {
        await withCheckedContinuation { continuation in
            precondition(pending[query] == nil)
            pending[query] = continuation
            arrivals.removeValue(forKey: query)?.resume()
        }
    }

    func waitUntilStarted(_ query: String) async {
        if pending[query] != nil { return }
        await withCheckedContinuation { arrivals[query] = $0 }
    }

    func finish(_ query: String, with result: String) {
        guard let continuation = pending.removeValue(forKey: query) else {
            preconditionFailure("The test must wait until the query starts")
        }
        continuation.resume(returning: result)
    }
}

@MainActor
private final class SearchModel {
    private var state = AttemptFence.State()
    private(set) var result: String?
    private(set) var discardedResults = 0

    func search(_ query: String, using service: ControlledService) async {
        state.requestID = UUID()
        let fence = AttemptFence(capturing: state)
        let response = await service.fetch(query)
        guard fence.isCurrent(in: state) else {
            discardedResults += 1
            return
        }
        result = response
    }

    func cancel() {
        state.requestID = UUID()
        result = nil
    }
}

@Suite("Out-of-order callbacks")
@MainActor
struct AsyncOwnershipTests {
    @Test("A late older response cannot overwrite a newer result")
    func staleSearchResponse() async {
        let service = ControlledService()
        let model = SearchModel()
        let older = Task { await model.search("old", using: service) }
        await service.waitUntilStarted("old")
        let newer = Task { await model.search("new", using: service) }
        await service.waitUntilStarted("new")

        await service.finish("new", with: "Current results")
        await newer.value
        #expect(model.result == "Current results")
        await service.finish("old", with: "Stale results")
        await older.value
        #expect(model.result == "Current results")
        #expect(model.discardedResults == 1)
    }

    @Test("Cancellation remains effective when a service ignores Task cancellation")
    func nonCooperativeCancellation() async {
        let service = ControlledService()
        let model = SearchModel()
        let task = Task { await model.search("cancelled", using: service) }
        await service.waitUntilStarted("cancelled")
        task.cancel()
        model.cancel()
        await service.finish("cancelled", with: "This must not publish")
        await task.value
        #expect(model.result == nil)
        #expect(model.discardedResults == 1)
    }

    @Test("An owner must validate again after a second suspension point")
    func checkAfterEachAwait() async {
        let service = ControlledService()
        var state = AttemptFence.State()
        let fence = AttemptFence(capturing: state)
        #expect(fence.isCurrent(in: state))
        let response = Task { await service.fetch("second-stage") }
        await service.waitUntilStarted("second-stage")
        state.requestID = UUID()
        await service.finish("second-stage", with: "Finished")
        _ = await response.value
        #expect(!fence.isCurrent(in: state))
    }
}
