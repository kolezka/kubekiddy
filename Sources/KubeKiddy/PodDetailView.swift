import SwiftUI

struct PodDetailView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case logs = "Logs", describe = "Describe", yaml = "YAML"
        var id: Self { self }
    }

    let pod: Pod
    let kubectl: Kubectl

    @State private var tab: Tab = .logs
    @State private var container: String
    @State private var output = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var reloadToken = 0

    init(pod: Pod, kubectl: Kubectl) {
        self.pod = pod
        self.kubectl = kubectl
        _container = State(initialValue: pod.containers.first ?? "")
    }

    private var loadKey: String { "\(tab.rawValue)|\(container)|\(reloadToken)" }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView([.vertical, .horizontal]) {
                Text(output.isEmpty && !isLoading ? "(empty)" : output)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(12)
            }
            .defaultScrollAnchor(tab == .logs ? .bottomLeading : .topLeading)
            .overlay {
                if isLoading {
                    ProgressView()
                } else if let errorMessage {
                    ContentUnavailableView("Couldn't Load \(tab.rawValue)", systemImage: "exclamationmark.triangle", description: Text(errorMessage))
                        .background(.background)
                }
            }
        }
        .task(id: loadKey) { await load() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                StatusLabel(pod: pod).labelStyle(.iconOnly)
                Text(pod.name).font(.headline).textSelection(.enabled).lineLimit(1).truncationMode(.middle)
                Spacer()
                Button("Reload", systemImage: "arrow.clockwise") { reloadToken += 1 }
                    .labelStyle(.iconOnly)
                    .help("Reload \(tab.rawValue.lowercased())")
                    .disabled(isLoading)
            }
            Text("\(pod.namespace) · \(pod.node) · \(pod.status) · \(pod.restarts) restarts")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack {
                Picker("View", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                if tab == .logs && pod.containers.count > 1 {
                    Picker("Container", selection: $container) {
                        ForEach(pod.containers, id: \.self) { Text($0).tag($0) }
                    }
                    .fixedSize()
                }
            }
        }
        .padding(12)
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        let arguments: [String] = switch tab {
        case .logs: ["logs", pod.name, "-n", pod.namespace, "-c", container, "--tail=500"]
        case .describe: ["describe", "pod", pod.name, "-n", pod.namespace]
        case .yaml: ["get", "pod", pod.name, "-n", pod.namespace, "-o", "yaml"]
        }
        do {
            output = try await kubectl.text(arguments)
        } catch is CancellationError {
            return
        } catch {
            output = ""
            errorMessage = error.localizedDescription
        }
    }
}
