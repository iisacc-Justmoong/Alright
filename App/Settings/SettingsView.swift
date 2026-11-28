import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Presents the app identity, terminal selection, and macOS login setting.
struct SettingsView: View {
    @ObservedObject var model: SettingsPresentationModel
    @State private var choosingTerminal = false

    /// Loads the actual bundled app artwork, independent of Finder's folder symbol.
    private var appIcon: NSImage {
        if let url = Bundle.main.url(forResource: "Alright", withExtension: "icns"),
           let icon = NSImage(contentsOf: url) {
            return icon
        }
        return NSImage(named: NSImage.applicationIconName) ?? NSImage()
    }

    /// Uses system typography, colors, and the native macOS checkbox style.
    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: appIcon)
                .resizable()
                .interpolation(.high)
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 8, x: 0, y: 3)
                .accessibilityHidden(true)

            Text("Alright")
                .font(.title2.weight(.semibold))
                .padding(.top, 18)

            Text("Create documents and open a terminal from Finder.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 6)

            HStack(spacing: 12) {
                Text("Terminal")
                Spacer(minLength: 12)
                Text(model.terminalName)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Button("Choose…") { choosingTerminal = true }
                    .accessibilityLabel("Choose terminal application")
            }
            .frame(maxWidth: 300)
            .padding(.top, 24)

            Toggle("Launch at login", isOn: Binding(
                get: { model.launchAtLogin },
                set: { model.changeLaunchAtLogin($0) }
            ))
            .toggleStyle(.checkbox)
            .fixedSize()
            .padding(.top, 22)
        }
        .padding(.horizontal, 32)
        .frame(width: 400, height: 370)
        .fileImporter(isPresented: $choosingTerminal, allowedContentTypes: [.applicationBundle]) { result in
            switch result {
            case .success(let url): model.chooseTerminal(at: url)
            case .failure(let error): model.terminalPickerFailed(error)
            }
        }
        .alert("Unable to Use Terminal", isPresented: Binding(
            get: { model.terminalSelectionError != nil },
            set: { if !$0 { model.terminalSelectionError = nil } }
        )) {
            Button("OK", role: .cancel) { model.terminalSelectionError = nil }
        } message: {
            Text(model.terminalSelectionError ?? "")
        }
    }
}
