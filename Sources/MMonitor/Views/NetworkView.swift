import SwiftUI

struct NetworkView: View {
    let network: NetworkUsage

    var body: some View {
        SectionCard {
            // Header
            HStack {
                Image(systemName: "network")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.green)
                Text("Network")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
            }

            // Speed indicators
            HStack(spacing: 20) {
                // Upload
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.blue.opacity(0.7))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Upload")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                        Text(formatSpeed(network.uploadSpeed))
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }

                // Download
                HStack(spacing: 6) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.green.opacity(0.7))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Download")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                        Text(formatSpeed(network.downloadSpeed))
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()
            }
        }
    }
}
