import SwiftUI

struct OnboardingProviderPicker: View {
    @Binding var provider: AIProvider?
    @Binding var model: String
    @Binding var credential: String
    let connecting: Bool

    var body: some View {
        VStack(spacing: 8) {
            ForEach(AIProvider.allCases) { choice in
                Button {
                    provider = choice
                } label: {
                    HStack(spacing: 16) {
                        Image(systemName: icon(for: choice))
                            .font(.system(size: 21))
                            .frame(width: 26)
                            .accessibilityHidden(true)
                        Text(choice.displayName)
                        Spacer()
                        Image(systemName: provider == choice ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20))
                            .foregroundStyle(provider == choice ? Color.accentColor : Color.secondary.opacity(0.4))
                            .accessibilityHidden(true)
                    }
                    .font(.system(size: 14))
                    .padding(.horizontal, 17)
                    .frame(height: 56)
                    .background(provider == choice ? Color.primary.opacity(0.02) : Color.primary.opacity(0.045),
                                in: RoundedRectangle(cornerRadius: 19))
                    .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(.quaternary) }
                    .contentShape(RoundedRectangle(cornerRadius: 19))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(provider == choice ? .isSelected : [])
            }
            VStack(spacing: 7) {
                if let provider {
                    if provider.requiresKey {
                        SecureField("Paste your \(provider.displayName) API key", text: $credential)
                            .padding(.horizontal, 14)
                            .frame(height: 38)
                            .background(.background, in: RoundedRectangle(cornerRadius: 10))
                            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.quaternary) }
                    }
                    TextField(provider == .ollama ? "Installed local model ID" : "Model ID", text: $model)
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(.background, in: RoundedRectangle(cornerRadius: 8))
                        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary) }
                }
            }
            .textFieldStyle(.plain)
            .frame(height: 75, alignment: .top)
            .padding(.top, 16)
        }
        .frame(width: 400)
        .offset(y: -5)
        .disabled(connecting)
    }

    private func icon(for provider: AIProvider) -> String {
        switch provider {
        case .openAI: "circle.hexagongrid"
        case .anthropic: "asterisk"
        case .gemini: "sparkle"
        case .openRouter: "arrow.triangle.branch"
        case .ollama: "desktopcomputer"
        }
    }
}
