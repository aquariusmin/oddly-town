import SwiftUI

/// First-launch Welcome: the two opt-in features, shown ticked, with what each one does.
/// Nothing is recorded and no login item is added until "Start the Town" is pressed.
struct WelcomeView: View {
    var onStart: (_ tracking: Bool, _ openAtLogin: Bool) -> Void
    @State private var tracking = true
    @State private var openAtLogin = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "house.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Welcome to Oddly Town").font(.title2.bold())
                    Text("A tiny town now lives in the bottom-right corner of your screen.")
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                option($tracking,
                       title: "Let the apps I use shape the town",
                       detail: "Notes which kind of app is in front (coding, design, chat, games, …) to pick the buildings that go up behind town. Only the total time per kind is saved, on this Mac. No window contents, websites, keystrokes or screen, no special permissions, nothing sent anywhere.")
                option($openAtLogin,
                       title: "Open Oddly Town when I log in",
                       detail: "The town keeps growing only while the app runs. macOS will show a short \"Login Item Added\" notice.")
            }
            .padding(14)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))

            Text("You can change both any time in Settings, from the house icon in the menu bar.")
                .font(.callout)
                .foregroundStyle(.secondary)

            HStack {
                Spacer()
                Button("Start the Town") { onStart(tracking, openAtLogin) }
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
            }
        }
        .padding(24)
        .frame(width: 460)
    }

    private func option(_ isOn: Binding<Bool>, title: String, detail: String) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.checkbox)
    }
}
