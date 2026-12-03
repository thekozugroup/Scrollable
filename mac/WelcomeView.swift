import AppKit
import SwiftUI

@MainActor
struct WelcomeView: View {
    @ObservedObject var model: LibraryModel
    let onComplete: () -> Void

    @State private var choosingLibrary = false
    @State private var selectedVault: URL?
    @State private var opening = false
    @State private var error: String?

    private var vault: URL { selectedVault ?? model.vault }

    var body: some View {
        HStack(spacing: 0) {
            illustration
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                if choosingLibrary {
                    Image(systemName: "folder")
                        .font(.system(size: 26))
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                        .padding(.bottom, 20)
                    heading("Set up your library", size: 19)
                    Text("Choose where Scrollable stores your captures on this Mac.")
                        .padding(.top, 8)
                    Spacer()
                    Text(vault.path(percentEncoded: false))
                        .font(.system(size: 12))
                        .textSelection(.enabled)
                        .padding(.bottom, 12)
                    if let error {
                        Text(error)
                            .font(.system(size: 12))
                            .foregroundStyle(.red)
                            .lineLimit(4)
                            .padding(.bottom, 12)
                    }
                    action("Choose folder…", primary: false, perform: chooseFolder)
                        .padding(.bottom, 10)
                    action(opening ? "Opening…" : "Open library", primary: true, perform: openLibrary)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Text("Welcome to")
                    heading("Scrollable", size: 23)
                        .padding(.top, 4)
                    Text("Save notes, links, and files in a library on your Mac.")
                        .padding(.top, 8)
                    Spacer()
                    action("Get started", primary: true) { choosingLibrary = true }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .font(.system(size: 14))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 28)
            .padding(.top, 48)
            .padding(.bottom, 28)
            .frame(width: 290)
            .background(Color(nsColor: .windowBackgroundColor))
            .disabled(opening)
        }
        .frame(width: 820, height: 580)
    }

    private var illustration: some View {
        Color.accentColor.opacity(0.09)
            .overlay {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(0..<4) { column in
                        VStack(spacing: 12) {
                            ForEach(0..<5) { row in
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(Color.accentColor.opacity((column + row).isMultiple(of: 2) ? 0.08 : 0.16))
                                    .frame(width: 168, height: CGFloat(130 + ((column + row) % 3) * 38))
                            }
                        }
                        .offset(y: CGFloat(column * 24 - 125))
                    }
                }
                .fixedSize()
            }
            .overlay {
                Image(systemName: choosingLibrary ? "folder.fill" : "square.stack.fill")
                    .font(.system(size: 31, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 68, height: 68)
                    .background(Color.accentColor.gradient, in: RoundedRectangle(cornerRadius: 18))
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
            }
            .clipped()
    }

    private func heading(_ title: String, size: CGFloat) -> some View {
        Text(title)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.primary)
            .accessibilityAddTraits(.isHeader)
    }

    private func action(_ title: String, primary: Bool, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(primary ? Color(nsColor: .windowBackgroundColor) : Color.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(
                    primary ? Color.primary : Color(nsColor: .controlBackgroundColor),
                    in: Capsule()
                )
                .overlay { Capsule().strokeBorder(.primary.opacity(0.12)) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        if panel.runModal() == .OK, let url = panel.url {
            selectedVault = url
            error = nil
        }
    }

    private func openLibrary() {
        guard !opening else { return }
        let target = vault
        opening = true
        error = nil
        Task {
            defer { opening = false }
            do {
                _ = try await VaultRPC.call("list", ["limit": 1], vault: target)
                model.switchVault(target)
                onComplete()
            } catch {
                self.error = "Couldn’t open the library. \(error.localizedDescription)"
            }
        }
    }
}
