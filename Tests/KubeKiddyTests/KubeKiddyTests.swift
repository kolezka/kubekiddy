import Foundation
import Testing
@testable import KubeKiddy

private func pod(_ json: String) throws -> Pod {
    Pod(try JSONDecoder.kubernetes.decode(PodJSON.self, from: Data(json.utf8)))
}

private func podJSON(phase: String, ready: Bool = true, waiting: String? = nil, deleting: Bool = false) -> String {
    let state = waiting.map { #"{"waiting":{"reason":"\#($0)"}}"# } ?? #"{"running":{}}"#
    let deletion = deleting ? #","deletionTimestamp":"2026-12-21T05:00:00Z""# : ""
    return """
    {"metadata":{"name":"web-1","namespace":"kagent","creationTimestamp":"2026-12-20T05:00:00Z"\(deletion)},
     "spec":{"nodeName":"node-a","containers":[{"name":"app"},{"name":"sidecar"}]},
     "status":{"phase":"\(phase)","containerStatuses":[
       {"ready":\(ready),"restartCount":2,"state":\(state)},
       {"ready":true,"restartCount":1,"state":{"running":{}}}]}}
    """
}

@Test func runningPodIsHealthy() throws {
    let p = try pod(podJSON(phase: "Running"))
    #expect(p.status == "Running")
    #expect(p.health == .healthy)
    #expect(p.ready == "2/2")
    #expect(p.restarts == 3)
    #expect(p.containers == ["app", "sidecar"])
    #expect(p.id == "kagent/web-1")
}

@Test func crashLoopReasonWinsOverPhase() throws {
    let p = try pod(podJSON(phase: "Running", ready: false, waiting: "CrashLoopBackOff"))
    #expect(p.status == "CrashLoopBackOff")
    #expect(p.health == .failing)
}

@Test func deletingPodIsTerminating() throws {
    let p = try pod(podJSON(phase: "Running", deleting: true))
    #expect(p.status == "Terminating")
    #expect(p.health == .pending)
}

@Test func notAllReadyIsPending() throws {
    #expect(try pod(podJSON(phase: "Running", ready: false)).health == .pending)
}

/// Read-only check against the real cluster. Run with KUBEKIDDY_LIVE=1 swift test.
@Test(.enabled(if: ProcessInfo.processInfo.environment["KUBEKIDDY_LIVE"] == "1"))
@MainActor func liveClusterRefresh() async throws {
    let store = ClusterStore(context: ClusterStore.defaultContext)
    await store.refresh()
    #expect(store.errorMessage == nil)
    #expect(store.namespaces.contains("kagent"))
    #expect(!store.pods.isEmpty)

    store.sidebarSelection = .namespace("kagent")
    await store.refresh()
    #expect(store.pods.allSatisfy { $0.namespace == "kagent" })

    let first = try #require(store.pods.first)
    let describe = try await store.kubectl.text(["describe", "pod", first.name, "-n", first.namespace])
    #expect(describe.contains("Name:"))
    print("LIVE pods(kagent)=\(store.pods.count) first=\(first.id) status=\(first.status) ready=\(first.ready)")
}
