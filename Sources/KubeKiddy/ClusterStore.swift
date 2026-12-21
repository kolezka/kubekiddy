import Foundation
import Observation

enum SidebarItem: Hashable, Sendable {
    case all
    case namespace(String)
}

@MainActor
@Observable
final class ClusterStore {
    static let defaultContext = "gke_colt-8c126_us-east4_agents"

    let kubectl: Kubectl
    var namespaces: [String] = []
    var sidebarSelection: SidebarItem? = .all
    var pods: [Pod] = []
    var selectedPodID: Pod.ID?
    var isLoading = false
    var errorMessage: String?
    var lastRefreshed: Date?

    var selectedPod: Pod? { pods.first { $0.id == selectedPodID } }

    /// nil means all namespaces.
    var selectedNamespace: String? {
        if case let .namespace(name) = sidebarSelection { name } else { nil }
    }

    init(context: String = UserDefaults.standard.string(forKey: "context") ?? ClusterStore.defaultContext) {
        kubectl = Kubectl(context: context)
    }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let namespaceData = kubectl.run(["get", "namespaces", "-o", "json"])
            let scope = selectedNamespace.map { ["-n", $0] } ?? ["--all-namespaces"]
            async let podData = kubectl.run(["get", "pods", "-o", "json"] + scope)

            namespaces = try JSONDecoder.kubernetes
                .decode(NamespaceList.self, from: try await namespaceData)
                .items.map(\.metadata.name).sorted()
            pods = try JSONDecoder.kubernetes
                .decode(PodList.self, from: try await podData)
                .items.map(Pod.init)
            if let selectedPodID, !pods.contains(where: { $0.id == selectedPodID }) {
                self.selectedPodID = nil
            }
            errorMessage = nil
            lastRefreshed = .now
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
