import SwiftUI

/// How signing in will look. It does nothing yet, so it is only in versions to try out, see `TryOut`.
struct SignInPreview: View {
    @State private var showsNote = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                StepTitle(
                    "person.crop.circle", "Sign in",
                    "An account is optional. Displini works without one, and what you enter stays on this device."
                )
                VStack(spacing: 12) {
                    Button { showsNote = true } label: {
                        label("Sign in with Apple") { Image(systemName: "apple.logo").font(.title3) }
                            .foregroundStyle(Color("Page"))
                            .background(Color.primary, in: .rect(cornerRadius: 12, style: .continuous))
                    }
                    Button { showsNote = true } label: {
                        label("Sign in with Google") { GoogleMark() }
                            .foregroundStyle(Color.primary)
                            .cardBackground()
                    }
                }
                .buttonStyle(.press)
                Label("This screen is only a preview. Signing in doesn't work yet.", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(Color.muted)
            }
            .frame(maxWidth: 420, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .alert("Signing in doesn't work yet", isPresented: $showsNote) {
            Button("OK") {}
        } message: {
            Text("You can continue without an account.")
        }
    }

    private func label(_ title: LocalizedStringKey, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: 8) {
            icon().accessibilityHidden(true)
            Text(title).fontWeight(.semibold)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 50)
        .contentShape(.rect)
    }
}

/// Stands in for Google's own logo, which the real button needs.
private struct GoogleMark: View {
    private struct Part: Identifiable {
        let from: Double
        let to: Double
        let id: String
    }

    private static let parts = [
        Part(from: 0, to: 0.13, id: "4285F4"), Part(from: 0.13, to: 0.4, id: "34A853"),
        Part(from: 0.4, to: 0.58, id: "FBBC05"), Part(from: 0.58, to: 0.88, id: "EA4335"),
    ]

    var body: some View {
        ZStack {
            ForEach(Self.parts) { part in
                Circle()
                    .trim(from: part.from, to: part.to)
                    .stroke(Color(hex: part.id), lineWidth: 4)
                    .padding(2)
            }
            Rectangle()
                .fill(Color(hex: "4285F4"))
                .frame(width: 10, height: 4)
                .offset(x: 5)
        }
        .frame(width: 20, height: 20)
    }
}
