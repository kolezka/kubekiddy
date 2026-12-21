import Foundation

// Minimal slices of the Kubernetes JSON we actually read.

struct NamespaceList: Decodable {
    struct Item: Decodable {
        struct Metadata: Decodable { let name: String }
        let metadata: Metadata
    }
    let items: [Item]
}

struct PodList: Decodable {
    let items: [PodJSON]
}

struct PodJSON: Decodable {
    struct Metadata: Decodable {
        let name: String
        let namespace: String
        let creationTimestamp: Date?
        let deletionTimestamp: Date?
    }

    struct Spec: Decodable {
        struct Container: Decodable { let name: String }
        let nodeName: String?
        let containers: [Container]
    }

    struct Status: Decodable {
        struct ContainerStatus: Decodable {
            struct State: Decodable {
                struct Reason: Decodable { let reason: String? }
                let waiting: Reason?
                let terminated: Reason?
            }
            let ready: Bool
            let restartCount: Int
            let state: State?
        }
        let phase: String?
        let reason: String?
        let containerStatuses: [ContainerStatus]?
    }

    let metadata: Metadata
    let spec: Spec
    let status: Status
}

enum PodHealth: Sendable {
    case healthy, pending, failing, done

    var symbol: String {
        switch self {
        case .healthy: "checkmark.circle.fill"
        case .pending: "clock.fill"
        case .failing: "exclamationmark.triangle.fill"
        case .done: "stop.circle"
        }
    }
}

struct Pod: Identifiable, Hashable, Sendable {
    let namespace: String
    let name: String
    let status: String
    let health: PodHealth
    let readyCount: Int
    let containerCount: Int
    let restarts: Int
    let createdAt: Date
    let node: String
    let containers: [String]

    var id: String { "\(namespace)/\(name)" }
    var ready: String { "\(readyCount)/\(containerCount)" }

    init(_ json: PodJSON) {
        let statuses = json.status.containerStatuses ?? []
        namespace = json.metadata.namespace
        name = json.metadata.name
        readyCount = statuses.filter(\.ready).count
        containerCount = json.spec.containers.count
        restarts = statuses.map(\.restartCount).reduce(0, +)
        createdAt = json.metadata.creationTimestamp ?? .distantPast
        node = json.spec.nodeName ?? "-"
        containers = json.spec.containers.map(\.name)

        // Same precedence kubectl uses for its STATUS column, simplified.
        let containerReason = statuses.lazy.compactMap { $0.state?.waiting?.reason ?? $0.state?.terminated?.reason }.first
        let phase = json.status.phase ?? "Unknown"
        if json.metadata.deletionTimestamp != nil {
            status = "Terminating"
        } else if let containerReason, phase != "Succeeded" {
            status = containerReason
        } else {
            status = json.status.reason ?? phase
        }

        health = switch (status, phase) {
        case ("Running", _) where readyCount == containerCount: .healthy
        case (_, "Succeeded"), ("Completed", _): .done
        case ("Pending", _), ("ContainerCreating", _), ("PodInitializing", _), ("Terminating", _), ("Running", _): .pending
        default: .failing
        }
    }
}

extension JSONDecoder {
    static let kubernetes: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

extension Date {
    /// Compact age like kubectl: 42s, 7m, 5h, 18d.
    var kubeAge: String {
        let seconds = max(0, Int(Date.now.timeIntervalSince(self)))
        switch seconds {
        case ..<60: return "\(seconds)s"
        case ..<3600: return "\(seconds / 60)m"
        case ..<86_400: return "\(seconds / 3600)h"
        default: return "\(seconds / 86_400)d"
        }
    }
}
