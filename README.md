# KubeKiddy

Minimal native macOS (SwiftUI) GUI for the `agents` GKE cluster. Read-only: namespaces, a sortable pods table, and per-pod logs, `describe` and YAML.

Requires `kubectl` (Homebrew) and the GKE auth plugin with a working kube context.

```bash
./scripts/bundle.sh && open build/KubeKiddy.app   # or: swift run
swift test                                        # unit tests
KUBEKIDDY_LIVE=1 swift test                       # plus read-only live cluster check
```

Default context: `gke_colt-8c126_us-east4_agents`. Override with
`defaults write local.kubekiddy context <context-name>`.
