import SwiftUI

struct ContentView: View {
    @Bindable var store: ClusterStore
    @State private var search = ""
    @State private var sortOrder = [KeyPathComparator(\Pod.name)]

    private var visiblePods: [Pod] {
        let filtered = search.isEmpty
            ? store.pods
            : store.pods.filter { $0.name.localizedCaseInsensitiveContains(search) }
        return filtered.sorted(using: sortOrder)
    }

    var body: some View {
        NavigationSplitView {
            NamespaceSidebar(store: store)
                .navigationSplitViewColumnWidth(min: 180, ideal: 220)
        } content: {
            podTable
                .navigationSplitViewColumnWidth(min: 420, ideal: 560)
        } detail: {
            if let pod = store.selectedPod {
                PodDetailView(pod: pod, kubectl: store.kubectl)
                    .id(pod.id)
            } else {
                ContentUnavailableView("No Pod Selected", systemImage: "shippingbox", description: Text("Select a pod to see its logs, description and YAML."))
            }
        }
        .navigationTitle(store.selectedNamespace ?? "All Namespaces")
        .navigationSubtitle(store.kubectl.context)
        .searchable(text: $search, placement: .toolbar, prompt: "Filter pods")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if store.isLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Button("Refresh", systemImage: "arrow.clockwise") {
                        Task { await store.refresh() }
                    }
                    .help("Reload namespaces and pods (⌘R)")
                }
            }
        }
        .task(id: store.selectedNamespace) {
            await store.refresh()
        }
    }

    private var podTable: some View {
        Table(visiblePods, selection: $store.selectedPodID, sortOrder: $sortOrder) {
            TableColumn("Name", value: \.name) { pod in
                Text(pod.name).lineLimit(1).truncationMode(.middle)
            }
            .width(min: 160, ideal: 260)
            if store.selectedNamespace == nil {
                TableColumn("Namespace", value: \.namespace)
                    .width(min: 80, ideal: 130)
            }
            TableColumn("Status", value: \.status) { pod in
                StatusLabel(pod: pod)
            }
            .width(min: 90, ideal: 130)
            TableColumn("Ready", value: \.readyCount) { pod in
                Text(pod.ready).monospacedDigit()
            }
            .width(50)
            TableColumn("Restarts", value: \.restarts) { pod in
                Text(pod.restarts, format: .number).monospacedDigit()
            }
            .width(60)
            TableColumn("Age", value: \.createdAt) { pod in
                Text(pod.createdAt.kubeAge).monospacedDigit()
                    .help(pod.createdAt.formatted(date: .abbreviated, time: .standard))
            }
            .width(50)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .overlay {
            if let error = store.errorMessage {
                ContentUnavailableView {
                    Label("Can't Reach Cluster", systemImage: "exclamationmark.icloud")
                } description: {
                    Text(error).textSelection(.enabled)
                } actions: {
                    Button("Try Again") { Task { await store.refresh() } }
                }
                .background(.background)
            } else if visiblePods.isEmpty && !store.isLoading && store.lastRefreshed != nil {
                ContentUnavailableView.search(text: search.isEmpty ? "pods" : search)
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Text("\(visiblePods.count) pods")
                Spacer()
                if let lastRefreshed = store.lastRefreshed {
                    Text("Updated \(lastRefreshed.formatted(date: .omitted, time: .standard))")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.bar)
        }
    }
}

struct NamespaceSidebar: View {
    @Bindable var store: ClusterStore

    var body: some View {
        List(selection: $store.sidebarSelection) {
            Label("All Namespaces", systemImage: "square.grid.2x2")
                .tag(SidebarItem.all)
            Section("Namespaces") {
                ForEach(store.namespaces, id: \.self) { namespace in
                    Label(namespace, systemImage: "folder")
                        .tag(SidebarItem.namespace(namespace))
                }
            }
        }
        .listStyle(.sidebar)
    }
}

/// HIG: don't rely on colour alone, so every status pairs a symbol with its text.
struct StatusLabel: View {
    let pod: Pod

    var body: some View {
        Label {
            Text(pod.status).lineLimit(1)
        } icon: {
            Image(systemName: pod.health.symbol).foregroundStyle(tint)
        }
    }

    private var tint: Color {
        switch pod.health {
        case .healthy: .green
        case .pending: .orange
        case .failing: .red
        case .done: .secondary
        }
    }
}
