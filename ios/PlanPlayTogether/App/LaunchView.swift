import SwiftUI

/// Shown while the coordinator restores the session; it matches the system launch screen's look.
struct LaunchView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "map")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
            Text("PlanPlayTogether")
                .font(.largeTitle.bold())
            Text("Plan it. Live it. Split it.")
                .foregroundStyle(.secondary)
            ProgressView()
                .padding(.top, 24)
        }
        .padding()
    }
}

#Preview {
    LaunchView()
}
